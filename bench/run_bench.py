#!/usr/bin/env python3
"""Espresso Arbitrary-User-Code Benchmark & Differential Correctness Suite.

Runs self-contained pure-ECMAScript workloads across Espresso (JIT & --no-jit)
and all installed JavaScript engines (Node/V8, Bun/JSC, plus optional QuickJS,
Deno, Boa, SpiderMonkey, etc.), verifying exact deterministic output parity and
comparing:
  - In-script compute time (performance.now())
  - End-to-end wall-clock time (including cold start & teardown)
  - CPU user & system time (rusage)
  - Peak RSS memory (MiB) & page faults (rusage)
  - Binary size on disk
  - JIT speedup & geometric-mean speed/memory ratios
"""

import argparse
import glob
import hashlib
import json
import math
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Tuple


_SHIM_SRC = r"""
#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static volatile pid_t g_child = -1;
static volatile int g_timed_out = 0;

static void on_alarm(int sig) {
    (void)sig;
    g_timed_out = 1;
    if (g_child > 0) kill(g_child, SIGKILL);
}

static long long now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000000000LL + (long long)ts.tv_nsec;
}

int main(int argc, char **argv) {
    if (argc < 4) return 2;
    int timeout_ms = atoi(argv[1]);
    const char *meta_path = argv[2];
    char **cmd = argv + 3;

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_alarm;
    sigaction(SIGALRM, &sa, NULL);

    if (timeout_ms > 0) {
        struct itimerval it;
        memset(&it, 0, sizeof(it));
        it.it_value.tv_sec = timeout_ms / 1000;
        it.it_value.tv_usec = (timeout_ms % 1000) * 1000;
        setitimer(ITIMER_REAL, &it, NULL);
    }

    long long t0 = now_ns();
    pid_t pid = fork();
    if (pid == 0) {
        execvp(cmd[0], cmd);
        _exit(127);
    }
    if (pid < 0) return 3;
    g_child = pid;

    int status = 0;
    struct rusage ru;
    memset(&ru, 0, sizeof(ru));
    while (wait4(pid, &status, 0, &ru) < 0) {
        if (errno == EINTR) continue;
        break;
    }
    long long t1 = now_ns();

    int exit_code = -1;
    if (WIFEXITED(status)) exit_code = WEXITSTATUS(status);
    else if (WIFSIGNALED(status)) exit_code = -WTERMSIG(status);

    FILE *f = fopen(meta_path, "w");
    if (f) {
        fprintf(f, "%d %d %lld %ld %ld %ld %ld %ld %ld\n",
            g_timed_out,
            exit_code,
            t1 - t0,
            (long)(ru.ru_utime.tv_sec * 1000000L + ru.ru_utime.tv_usec),
            (long)(ru.ru_stime.tv_sec * 1000000L + ru.ru_stime.tv_usec),
            ru.ru_maxrss,
            ru.ru_minflt,
            ru.ru_majflt,
            0L);
        fclose(f);
    }
    return 0;
}
"""

_SHIM_BIN: Optional[str] = None


def get_rusage_shim() -> Optional[str]:
    """Compile and cache a tiny C wait4/CLOCK_MONOTONIC shim so child ru_maxrss
    is not inflated by Python's ~19 MiB RSS across fork()."""
    global _SHIM_BIN
    if _SHIM_BIN is not None:
        return _SHIM_BIN if _SHIM_BIN else None
    cc = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")
    if not cc:
        _SHIM_BIN = ""
        return None
    h = hashlib.sha256(_SHIM_SRC.encode()).hexdigest()[:12]
    base_dir = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else tempfile.gettempdir()
    bin_path = os.path.join(base_dir, f"espresso_bench_shim_{h}")
    if os.path.isfile(bin_path) and os.access(bin_path, os.X_OK):
        _SHIM_BIN = bin_path
        return bin_path
    src_path = bin_path + ".c"
    try:
        with open(src_path, "w", encoding="utf-8") as f:
            f.write(_SHIM_SRC)
        subprocess.run([cc, "-O2", src_path, "-o", bin_path], check=True, capture_output=True)
        os.remove(src_path)
        _SHIM_BIN = bin_path
        return bin_path
    except Exception:
        _SHIM_BIN = ""
        return None


@dataclass
class EngineSpec:
    name: str
    label: str
    cmd: List[str]
    env: Dict[str, str] = field(default_factory=dict)
    bin_path: Optional[str] = None
    version: str = ""
    bin_size_mb: float = 0.0


@dataclass
class RunSample:
    ok: bool
    exit_code: int
    wall_ms: float
    compute_ms: Optional[float]
    user_ms: float
    sys_ms: float
    max_rss_mib: float
    minflt: int
    majflt: int
    check_output: str
    stderr: str
    error: str = ""


def _version_of(cmd: List[str], env: Optional[Dict[str, str]] = None) -> str:
    try:
        full_env = os.environ.copy()
        if env:
            full_env.update(env)
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=5, env=full_env)
        out = (p.stdout or p.stderr).strip().splitlines()
        return out[0].strip() if out else ""
    except Exception:
        return ""


def _bin_size_mb(path: Optional[str]) -> float:
    if not path:
        return 0.0
    try:
        real = os.path.realpath(path)
        return os.path.getsize(real) / (1024.0 * 1024.0)
    except OSError:
        return 0.0


def discover_engines(espresso_bin: str) -> List[EngineSpec]:
    engines: List[EngineSpec] = []

    if os.path.isfile(espresso_bin) and os.access(espresso_bin, os.X_OK):
        ver = _version_of([espresso_bin, "--version"])
        sz = _bin_size_mb(espresso_bin)
        engines.append(EngineSpec(
            name="espresso",
            label="Espresso (JIT)",
            cmd=[espresso_bin],
            bin_path=espresso_bin,
            version=ver,
            bin_size_mb=sz,
        ))
        engines.append(EngineSpec(
            name="espresso-nojit",
            label="Espresso (--no-jit)",
            cmd=[espresso_bin, "--no-jit"],
            bin_path=espresso_bin,
            version=ver + " [interp]",
            bin_size_mb=sz,
        ))

    node_bin = shutil.which("node")
    if node_bin:
        ver = _version_of([node_bin, "--version"])
        sz = _bin_size_mb(node_bin)
        engines.append(EngineSpec(
            name="node",
            label="Node / V8",
            cmd=[node_bin],
            bin_path=node_bin,
            version=ver,
            bin_size_mb=sz,
        ))
        engines.append(EngineSpec(
            name="node-jitless",
            label="Node / V8 (--jitless)",
            cmd=[node_bin, "--jitless"],
            bin_path=node_bin,
            version=ver + " [jitless]",
            bin_size_mb=sz,
        ))

    bun_bin = shutil.which("bun")
    if bun_bin:
        ver = _version_of([bun_bin, "--version"])
        sz = _bin_size_mb(bun_bin)
        engines.append(EngineSpec(
            name="bun",
            label="Bun / JSC",
            cmd=[bun_bin, "run"],
            bin_path=bun_bin,
            version=ver,
            bin_size_mb=sz,
        ))
        engines.append(EngineSpec(
            name="bun-jitless",
            label="Bun / JSC (LLInt)",
            cmd=[bun_bin, "run"],
            env={"BUN_JSC_useJIT": "0"},
            bin_path=bun_bin,
            version=ver + " [jitless]",
            bin_size_mb=sz,
        ))

    # Optional additional engines if installed on the system
    for opt_name, label, bins, extra_args, ver_flag in [
        ("qjs", "QuickJS", ["qjs", "quickjs"], [], "--version"),
        ("deno", "Deno / V8", ["deno"], ["run", "--quiet"], "--version"),
        ("boa", "Boa", ["boa", "boa_cli"], [], "--version"),
        ("d8", "V8 d8", ["d8"], [], "-e", ),
        ("sm", "SpiderMonkey", ["sm", "js"], [], "--version"),
    ]:
        found = None
        for b in bins:
            found = shutil.which(b)
            if found:
                break
        if found:
            ver = _version_of([found, ver_flag]) if ver_flag != "-e" else ""
            engines.append(EngineSpec(
                name=opt_name,
                label=label,
                cmd=[found] + extra_args,
                bin_path=found,
                version=ver,
                bin_size_mb=_bin_size_mb(found),
            ))

    return engines


def run_once(engine: EngineSpec, script_path: str, timeout_s: float) -> RunSample:
    """Execute one run and collect exact child rusage via tiny C wait4 shim
    (avoids Python's ~19 MiB fork RSS floor), falling back to os.wait4."""
    full_env = os.environ.copy()
    if engine.env:
        full_env.update(engine.env)

    rss_divisor = (1024.0 * 1024.0) if sys.platform == "darwin" else 1024.0
    shim = get_rusage_shim()

    if shim is not None:
        base_dir = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else tempfile.gettempdir()
        fd, meta_path = tempfile.mkstemp(prefix="eb_meta_", dir=base_dir)
        os.close(fd)
        try:
            timeout_ms = max(1, int(timeout_s * 1000))
            p = subprocess.run(
                [shim, str(timeout_ms), meta_path] + engine.cmd + [script_path],
                capture_output=True,
                env=full_env,
                timeout=timeout_s + 5.0,
            )
            stdout_str = p.stdout.decode("utf-8", errors="replace")
            stderr_str = p.stderr.decode("utf-8", errors="replace").strip()
            with open(meta_path, "r", encoding="utf-8") as mf:
                parts = mf.read().strip().split()
            timed_out = bool(int(parts[0]))
            exit_code = int(parts[1])
            wall_ms = int(parts[2]) / 1e6
            user_ms = int(parts[3]) / 1000.0
            sys_ms = int(parts[4]) / 1000.0
            max_rss_mib = int(parts[5]) / rss_divisor
            minflt = int(parts[6])
            majflt = int(parts[7])
        finally:
            try:
                os.remove(meta_path)
            except OSError:
                pass
    else:
        t0 = time.perf_counter_ns()
        proc = subprocess.Popen(
            engine.cmd + [script_path],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=full_env,
        )

        timed_out = False
        import selectors
        sel = selectors.DefaultSelector()
        assert proc.stdout is not None and proc.stderr is not None
        os.set_blocking(proc.stdout.fileno(), False)
        os.set_blocking(proc.stderr.fileno(), False)
        sel.register(proc.stdout, selectors.EVENT_READ, "out")
        sel.register(proc.stderr, selectors.EVENT_READ, "err")

        out_chunks: List[bytes] = []
        err_chunks: List[bytes] = []
        deadline = time.monotonic() + timeout_s

        while sel.get_map():
            rem = deadline - time.monotonic()
            if rem <= 0:
                timed_out = True
                proc.kill()
                break
            events = sel.select(timeout=min(0.05, rem))
            for key, _ in events:
                data = key.fileobj.read(65536)
                if not data:
                    sel.unregister(key.fileobj)
                elif key.data == "out":
                    out_chunks.append(data)
                else:
                    err_chunks.append(data)

        sel.close()

        try:
            _, status, ru = os.wait4(proc.pid, 0)
        except ChildProcessError:
            status = -1
            ru = None
        t1 = time.perf_counter_ns()
        proc.stdout.close()
        proc.stderr.close()

        wall_ms = (t1 - t0) / 1e6

        if os.WIFEXITED(status):
            exit_code = os.WEXITSTATUS(status)
        elif os.WIFSIGNALED(status):
            exit_code = -os.WTERMSIG(status)
        else:
            exit_code = -1

        if ru is not None:
            user_ms = ru.ru_utime * 1000.0
            sys_ms = ru.ru_stime * 1000.0
            max_rss_mib = ru.ru_maxrss / rss_divisor
            minflt = ru.ru_minflt
            majflt = ru.ru_majflt
        else:
            user_ms = sys_ms = max_rss_mib = 0.0
            minflt = majflt = 0

        stdout_str = b"".join(out_chunks).decode("utf-8", errors="replace")
        stderr_str = b"".join(err_chunks).decode("utf-8", errors="replace").strip()

    compute_ms: Optional[float] = None
    check_lines: List[str] = []
    for line in stdout_str.splitlines():
        if line.startswith("BENCH_TIME_MS="):
            try:
                compute_ms = float(line.split("=", 1)[1].strip())
            except ValueError:
                pass
        else:
            check_lines.append(line)
    check_output = "\n".join(check_lines).strip()

    error = ""
    if timed_out:
        error = f"TIMEOUT ({timeout_s}s)"
    elif exit_code < 0:
        error = f"CRASH (SIG{-exit_code})"
    elif exit_code != 0:
        first_err = stderr_str.splitlines()[0] if stderr_str else ""
        error = f"EXIT {exit_code}: {first_err[:80]}"

    ok = (not timed_out) and (exit_code == 0)
    return RunSample(
        ok=ok,
        exit_code=exit_code,
        wall_ms=wall_ms,
        compute_ms=compute_ms,
        user_ms=user_ms,
        sys_ms=sys_ms,
        max_rss_mib=max_rss_mib,
        minflt=minflt,
        majflt=majflt,
        check_output=check_output,
        stderr=stderr_str,
        error=error,
    )


def aggregate_samples(samples: List[RunSample]) -> Dict:
    ok_samples = [s for s in samples if s.ok]
    if not ok_samples:
        last = samples[-1]
        return {
            "ok": False,
            "error": last.error,
            "stderr": last.stderr,
            "check_output": last.check_output,
        }

    walls = [s.wall_ms for s in ok_samples]
    computes = [s.compute_ms for s in ok_samples if s.compute_ms is not None]
    users = [s.user_ms for s in ok_samples]
    syss = [s.sys_ms for s in ok_samples]
    rss = [s.max_rss_mib for s in ok_samples]
    minflts = [s.minflt for s in ok_samples]
    majflts = [s.majflt for s in ok_samples]

    return {
        "ok": True,
        "runs": len(ok_samples),
        "wall_ms": statistics.median(walls),
        "wall_min_ms": min(walls),
        "wall_max_ms": max(walls),
        "compute_ms": statistics.median(computes) if computes else None,
        "compute_min_ms": min(computes) if computes else None,
        "user_ms": statistics.median(users),
        "sys_ms": statistics.median(syss),
        "max_rss_mib": statistics.median(rss),
        "minflt": int(statistics.median(minflts)),
        "majflt": int(statistics.median(majflts)),
        "check_output": ok_samples[0].check_output,
        "consistent": len({s.check_output for s in ok_samples}) == 1,
    }


def geomean(vals: List[float]) -> Optional[float]:
    pos = [v for v in vals if v is not None and v > 0]
    if not pos:
        return None
    return math.exp(sum(math.log(v) for v in pos) / len(pos))


def fmt_ms(v: Optional[float]) -> str:
    if v is None:
        return "-"
    if v < 10.0:
        return f"{v:.2f}"
    if v < 100.0:
        return f"{v:.1f}"
    return f"{v:.0f}"


def fmt_ratio(num: Optional[float], den: Optional[float]) -> str:
    if num is None or den is None or den <= 0 or num <= 0:
        return "-"
    r = num / den
    if r < 10.0:
        return f"{r:.2f}x"
    return f"{r:.1f}x"


def render_table(headers: List[str], rows: List[List[str]], right_align: Optional[List[bool]] = None) -> str:
    widths = [len(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row):
            widths[i] = max(widths[i], len(cell))
    if right_align is None:
        right_align = [False] + [True] * (len(headers) - 1)

    def fmt_row(cols: List[str]) -> str:
        parts = []
        for i, c in enumerate(cols):
            parts.append(c.rjust(widths[i]) if right_align[i] else c.ljust(widths[i]))
        return "| " + " | ".join(parts) + " |"

    sep = "|-" + "-|-".join("-" * w for w in widths) + "-|"
    lines = [fmt_row(headers), sep]
    for row in rows:
        lines.append(fmt_row(row))
    return "\n".join(lines)


def build_report(
    engines: List[EngineSpec],
    scripts: List[str],
    results: Dict[str, Dict[str, Dict]],
    parity: Dict[str, Dict[str, Tuple[bool, str]]],
    ref_engine: str,
) -> str:
    out: List[str] = []
    eng_names = [e.name for e in engines]

    out.append("## Environment & Engines\n")
    env_rows = []
    for e in engines:
        env_rows.append([e.name, e.label, e.version or "-", f"{e.bin_size_mb:.2f} MiB"])
    out.append(render_table(
        ["Engine", "Runtime", "Version", "Binary Size"],
        env_rows,
        [False, False, False, True],
    ))

    # 1. Correctness & Parity Summary
    out.append("\n## 1. Output Parity & Correctness (vs `" + ref_engine + "`)\n")
    par_headers = ["Workload"] + eng_names
    par_rows = []
    pass_counts = {e: 0 for e in eng_names}
    for s in scripts:
        sname = os.path.basename(s).replace(".js", "")
        row = [sname]
        for en in eng_names:
            ok, msg = parity[sname][en]
            if ok:
                pass_counts[en] += 1
                row.append("PASS")
            else:
                row.append(msg)
        par_rows.append(row)
    par_rows.append(["TOTAL PASS"] + [f"{pass_counts[e]}/{len(scripts)}" for e in eng_names])
    out.append(render_table(par_headers, par_rows, [False] + [True] * len(eng_names)))

    # 2. In-Script Compute Time (ms, median)
    out.append("\n## 2. Compute Time — In-Script `performance.now()` (ms, median, lower is better)\n")
    comp_headers = ["Workload"] + eng_names
    has_jit_cmp = "espresso" in eng_names and "espresso-nojit" in eng_names
    if has_jit_cmp:
        comp_headers.append("JIT Gain")
    comp_rows = []
    comp_vals: Dict[str, List[float]] = {e: [] for e in eng_names}
    jit_gains: List[float] = []
    for s in scripts:
        sname = os.path.basename(s).replace(".js", "")
        if sname == "01_startup_empty":
            continue
        row = [sname]
        for en in eng_names:
            r = results[sname][en]
            if r["ok"] and r.get("compute_ms") is not None:
                v = r["compute_ms"]
                comp_vals[en].append(v)
                row.append(fmt_ms(v))
            else:
                row.append("FAIL")
        if has_jit_cmp:
            rj = results[sname]["espresso"]
            rn = results[sname]["espresso-nojit"]
            if rj["ok"] and rn["ok"] and rj["compute_ms"] and rn["compute_ms"]:
                g = rn["compute_ms"] / rj["compute_ms"]
                jit_gains.append(g)
                row.append(f"{g:.2f}x")
            else:
                row.append("-")
        comp_rows.append(row)

    gm_row = ["GEOMEAN (excl. startup)"] + [fmt_ms(geomean(comp_vals[e])) for e in eng_names]
    if has_jit_cmp:
        gm_g = geomean(jit_gains)
        gm_row.append(f"{gm_g:.2f}x" if gm_g else "-")
    comp_rows.append(gm_row)
    out.append(render_table(comp_headers, comp_rows))

    # 3. End-to-End Wall-Clock Time (ms, median)
    out.append("\n## 3. End-to-End Wall-Clock Time (ms, median — includes startup & parse)\n")
    wall_headers = ["Workload"] + eng_names
    wall_rows = []
    wall_vals: Dict[str, List[float]] = {e: [] for e in eng_names}
    for s in scripts:
        sname = os.path.basename(s).replace(".js", "")
        row = [sname]
        for en in eng_names:
            r = results[sname][en]
            if r["ok"]:
                v = r["wall_ms"]
                wall_vals[en].append(v)
                row.append(fmt_ms(v))
            else:
                row.append("FAIL")
        wall_rows.append(row)
    wall_rows.append(["GEOMEAN (all)"] + [fmt_ms(geomean(wall_vals[e])) for e in eng_names])
    out.append(render_table(wall_headers, wall_rows))

    # 4. Peak RSS Memory (MiB, median)
    out.append("\n## 4. Peak RSS Memory (MiB, median, lower is better)\n")
    rss_headers = ["Workload"] + eng_names
    rss_rows = []
    rss_vals: Dict[str, List[float]] = {e: [] for e in eng_names}
    for s in scripts:
        sname = os.path.basename(s).replace(".js", "")
        row = [sname]
        for en in eng_names:
            r = results[sname][en]
            if r["ok"]:
                v = r["max_rss_mib"]
                rss_vals[en].append(v)
                row.append(f"{v:.1f}")
            else:
                row.append("FAIL")
        rss_rows.append(row)
    rss_rows.append(["GEOMEAN (all)"] + [f"{geomean(rss_vals[e]):.1f}" if geomean(rss_vals[e]) else "-" for e in eng_names])
    out.append(render_table(rss_headers, rss_rows))

    # 5. Relative Comparison Summary (Espresso vs Other Engines)
    if "espresso" in eng_names:
        out.append("\n## 5. Espresso (JIT) Relative Ratios (Geomean across workloads)\n")
        ratio_headers = ["Comparison", "Compute Time", "Wall Time", "Startup Wall", "Peak RSS", "Minor Faults", "Binary Size"]
        ratio_rows = []
        esp_e = next(e for e in engines if e.name == "espresso")
        for other in engines:
            if other.name == "espresso":
                continue
            c_ratios, w_ratios, r_ratios, f_ratios = [], [], [], []
            for s in scripts:
                sname = os.path.basename(s).replace(".js", "")
                re_ = results[sname]["espresso"]
                ro_ = results[sname][other.name]
                if not (re_["ok"] and ro_["ok"]):
                    continue
                if sname != "01_startup_empty" and re_["compute_ms"] and ro_["compute_ms"]:
                    c_ratios.append(re_["compute_ms"] / ro_["compute_ms"])
                if re_["wall_ms"] > 0 and ro_["wall_ms"] > 0:
                    w_ratios.append(re_["wall_ms"] / ro_["wall_ms"])
                if re_["max_rss_mib"] > 0 and ro_["max_rss_mib"] > 0:
                    r_ratios.append(re_["max_rss_mib"] / ro_["max_rss_mib"])
                if re_["minflt"] > 0 and ro_["minflt"] > 0:
                    f_ratios.append(re_["minflt"] / ro_["minflt"])

            startup_ratio = "-"
            if "01_startup_empty" in results:
                se = results["01_startup_empty"]["espresso"]
                so = results["01_startup_empty"][other.name]
                if se["ok"] and so["ok"]:
                    startup_ratio = fmt_ratio(se["wall_ms"], so["wall_ms"])

            bin_ratio = fmt_ratio(esp_e.bin_size_mb, other.bin_size_mb) if other.bin_size_mb > 0 else "-"
            gc = geomean(c_ratios)
            gw = geomean(w_ratios)
            gr = geomean(r_ratios)
            gf = geomean(f_ratios)
            ratio_rows.append([
                f"espresso / {other.name}",
                f"{gc:.2f}x" if gc else "-",
                f"{gw:.2f}x" if gw else "-",
                startup_ratio,
                f"{gr:.2f}x" if gr else "-",
                f"{gf:.2f}x" if gf else "-",
                bin_ratio,
            ])
        out.append(render_table(ratio_headers, ratio_rows))
        out.append("\n*(Values < 1.00x mean Espresso is faster / uses less memory / is smaller than the compared engine.)*")

    # 6. CPU User/Sys & Page Faults summary (geomean per engine)
    out.append("\n## 6. System Resource Footprint Summary (Geomean across all workloads)\n")
    sys_headers = ["Engine", "Startup Wall (ms)", "User CPU (ms)", "Sys CPU (ms)", "Peak RSS (MiB)", "Minor Faults", "Major Faults"]
    sys_rows = []
    for en in eng_names:
        us, ss, rs, mn, mj = [], [], [], [], []
        for s in scripts:
            sname = os.path.basename(s).replace(".js", "")
            r = results[sname][en]
            if r["ok"]:
                if r["user_ms"] > 0:
                    us.append(r["user_ms"])
                if r["sys_ms"] > 0:
                    ss.append(r["sys_ms"])
                if r["max_rss_mib"] > 0:
                    rs.append(r["max_rss_mib"])
                if r["minflt"] > 0:
                    mn.append(r["minflt"])
                mj.append(r["majflt"])
        st_w = "-"
        if "01_startup_empty" in results and results["01_startup_empty"][en]["ok"]:
            st_w = fmt_ms(results["01_startup_empty"][en]["wall_ms"])
        sys_rows.append([
            en,
            st_w,
            fmt_ms(geomean(us)),
            fmt_ms(geomean(ss)),
            f"{geomean(rs):.1f}" if geomean(rs) else "-",
            f"{geomean(mn):.0f}" if geomean(mn) else "-",
            f"{sum(mj)}" if mj else "-",
        ])
    out.append(render_table(sys_headers, sys_rows))

    return "\n".join(out)


def main() -> int:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    default_bin = os.path.join(repo_root, "build", "espresso_x64")
    default_scripts_dir = os.path.join(repo_root, "bench", "scripts")

    ap = argparse.ArgumentParser(description="Run Espresso arbitrary-user-code benchmark & parity suite.")
    ap.add_argument("--espresso-bin", default=default_bin, help="Path to Espresso binary")
    ap.add_argument("--scripts-dir", default=default_scripts_dir, help="Directory containing *.js workloads")
    ap.add_argument("--engines", default="", help="Comma-separated engine names to run (default: all discovered)")
    ap.add_argument("--filter", default="", help="Substring filter for workload filenames")
    ap.add_argument("--runs", type=int, default=5, help="Measured runs per workload/engine (default: 5)")
    ap.add_argument("--warmup", type=int, default=1, help="Warmup runs per workload/engine (default: 1)")
    ap.add_argument("--timeout", type=float, default=30.0, help="Per-run timeout in seconds (default: 30)")
    ap.add_argument("--ref", default="node", help="Reference engine for output parity (default: node)")
    ap.add_argument("--json", default="", help="Write raw JSON results to path")
    ap.add_argument("--markdown", default="", help="Write Markdown report to path")
    ap.add_argument("--list", action="store_true", help="List discovered engines and scripts, then exit")
    args = ap.parse_args()

    engines = discover_engines(args.espresso_bin)
    if args.engines:
        wanted = {x.strip() for x in args.engines.split(",") if x.strip()}
        engines = [e for e in engines if e.name in wanted]
    if not engines:
        print("Error: no JavaScript engines found.", file=sys.stderr)
        return 1

    scripts = sorted(glob.glob(os.path.join(args.scripts_dir, "*.js")))
    if args.filter:
        scripts = [s for s in scripts if args.filter in os.path.basename(s)]
    if not scripts:
        print("Error: no workload scripts matched.", file=sys.stderr)
        return 1

    if args.list:
        print("Engines:")
        for e in engines:
            print(f"  {e.name:16s} {e.label:24s} {e.version:22s} ({e.bin_size_mb:.2f} MiB)")
        print("\nWorkloads:")
        for s in scripts:
            print(f"  {os.path.basename(s)}")
        return 0

    eng_names = [e.name for e in engines]
    ref_engine = args.ref if args.ref in eng_names else eng_names[0]

    results: Dict[str, Dict[str, Dict]] = {}
    parity: Dict[str, Dict[str, Tuple[bool, str]]] = {}
    mismatches: List[str] = []

    print(
        f"Running {len(scripts)} workloads across {len(engines)} engines "
        f"({args.warmup} warmup + {args.runs} measured runs each)...",
        file=sys.stderr,
        flush=True,
    )

    for s in scripts:
        sname = os.path.basename(s).replace(".js", "")
        results[sname] = {}
        parity[sname] = {}
        print(f"  [{sname}]", end="", file=sys.stderr, flush=True)

        for e in engines:
            for _ in range(args.warmup):
                w = run_once(e, s, args.timeout)
                if not w.ok:
                    break

            samples: List[RunSample] = []
            for _ in range(args.runs):
                r = run_once(e, s, args.timeout)
                samples.append(r)
                if not r.ok:
                    break

            agg = aggregate_samples(samples)
            results[sname][e.name] = agg
            status_char = "." if agg["ok"] else "!"
            print(status_char, end="", file=sys.stderr, flush=True)

        # Check parity against reference engine
        ref_res = results[sname][ref_engine]
        ref_out = ref_res.get("check_output", "") if ref_res["ok"] else None
        for e in engines:
            res = results[sname][e.name]
            if not res["ok"]:
                parity[sname][e.name] = (False, res["error"])
                mismatches.append(f"{sname} [{e.name}]: {res['error']}")
            elif not res.get("consistent", True):
                parity[sname][e.name] = (False, "NONDET")
                mismatches.append(f"{sname} [{e.name}]: non-deterministic output across runs")
            elif ref_out is not None and res["check_output"] != ref_out:
                parity[sname][e.name] = (False, "DIFF")
                mismatches.append(
                    f"{sname} [{e.name}] DIFF vs {ref_engine}:\n"
                    f"    ref: {ref_out}\n"
                    f"    got: {res['check_output']}"
                )
            else:
                parity[sname][e.name] = (True, "PASS")
        print(" done", file=sys.stderr, flush=True)

    report = build_report(engines, scripts, results, parity, ref_engine)
    print("\n" + report)

    if mismatches:
        print("\n## Parity / Failure Details\n")
        for m in mismatches:
            print("- " + m)

    if args.markdown:
        os.makedirs(os.path.dirname(os.path.abspath(args.markdown)), exist_ok=True)
        with open(args.markdown, "w", encoding="utf-8") as f:
            f.write(report + "\n")
            if mismatches:
                f.write("\n## Parity / Failure Details\n\n")
                for m in mismatches:
                    f.write("- " + m + "\n")

    if args.json:
        os.makedirs(os.path.dirname(os.path.abspath(args.json)), exist_ok=True)
        payload = {
            "host": {
                "platform": platform.platform(),
                "machine": platform.machine(),
                "python": platform.python_version(),
            },
            "engines": [
                {
                    "name": e.name,
                    "label": e.label,
                    "version": e.version,
                    "bin_size_mb": e.bin_size_mb,
                }
                for e in engines
            ],
            "ref_engine": ref_engine,
            "runs": args.runs,
            "warmup": args.warmup,
            "results": results,
            "parity": {
                sname: {en: {"ok": ok, "msg": msg} for en, (ok, msg) in emap.items()}
                for sname, emap in parity.items()
            },
        }
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)

    return 1 if mismatches else 0


if __name__ == "__main__":
    sys.exit(main())
