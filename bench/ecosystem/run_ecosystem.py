#!/usr/bin/env python3
"""Espresso Version-Pinned Real-World JS Ecosystem Test & Benchmark Suite.

Installs exact version-pinned npm packages (via `bun install --frozen-lockfile`),
bundles 18 real-world production JS workloads as standalone pure-ECMAScript
IIFEs into `bench/ecosystem/dist/`, and verifies exact byte-for-byte output
parity against `expected.json`, V8 (`node`), and JSC (`bun`) while measuring
end-to-end wall-clock and in-JS (`performance.now()`) execution times.
"""

import argparse
import json
import os
import shutil
import statistics
import subprocess
import sys
import time
from typing import Dict, List, Optional, Tuple

ECO_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(ECO_DIR, "..", ".."))
WORKLOAD_DIR = os.path.join(ECO_DIR, "workloads")
DIST_DIR = os.path.join(ECO_DIR, "dist")
EXPECTED_PATH = os.path.join(ECO_DIR, "expected.json")
NODE_MODULES = os.path.join(ECO_DIR, "node_modules")


def discover_workloads(filt: Optional[str]) -> List[Tuple[str, str]]:
    items = []
    for fn in sorted(os.listdir(WORKLOAD_DIR)):
        if not fn.endswith(".js") or fn.startswith("_"):
            continue
        name = fn[:-3]
        if filt and filt not in name:
            continue
        items.append((name, os.path.join(WORKLOAD_DIR, fn)))
    return items


def ensure_deps(bun_bin: str, force_install: bool) -> None:
    if force_install or not os.path.isdir(NODE_MODULES):
        print("[ecosystem] Installing pinned dependencies (bun install --frozen-lockfile)...")
        r = subprocess.run(
            [bun_bin, "install", "--frozen-lockfile"],
            cwd=ECO_DIR,
            capture_output=True,
            text=True,
        )
        if r.returncode != 0:
            sys.stderr.write(r.stdout + r.stderr)
            sys.exit(f"ERROR: bun install --frozen-lockfile failed (rc={r.returncode})")


def ensure_bundles(
    bun_bin: str,
    workloads: List[Tuple[str, str]],
    force_rebuild: bool,
) -> Dict[str, Tuple[str, int]]:
    os.makedirs(DIST_DIR, exist_ok=True)
    helper_path = os.path.join(WORKLOAD_DIR, "_helper.js")
    lock_path = os.path.join(ECO_DIR, "bun.lock")
    base_mtime = max(
        os.path.getmtime(helper_path) if os.path.exists(helper_path) else 0.0,
        os.path.getmtime(lock_path) if os.path.exists(lock_path) else 0.0,
    )
    bundles: Dict[str, Tuple[str, int]] = {}
    built = 0
    for name, src_path in workloads:
        out_path = os.path.join(DIST_DIR, f"{name}.bundle.js")
        need = force_rebuild or not os.path.exists(out_path)
        if not need:
            need = os.path.getmtime(out_path) < max(base_mtime, os.path.getmtime(src_path))
        if need:
            r = subprocess.run(
                [bun_bin, "build", src_path, "--outfile", out_path, "--target=browser", "--format=iife"],
                cwd=ECO_DIR,
                capture_output=True,
                text=True,
            )
            if r.returncode != 0:
                sys.stderr.write(f"[BUNDLE FAIL] {name}:\n{r.stderr}\n")
                sys.exit(1)
            built += 1
        bundles[name] = (out_path, os.path.getsize(out_path))
    if built:
        print(f"[ecosystem] Bundled {built}/{len(workloads)} workloads into {os.path.relpath(DIST_DIR, REPO_ROOT)}/")
    return bundles


def run_once(cmd: List[str], timeout: float) -> Tuple[Optional[str], Optional[float], Optional[float], Optional[str]]:
    t0 = time.perf_counter()
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return None, None, None, "TIMEOUT"
    wall_ms = (time.perf_counter() - t0) * 1000.0
    if p.returncode != 0:
        err = (p.stderr or p.stdout).strip().splitlines()[:3]
        return None, wall_ms, None, f"RC={p.returncode}: " + " | ".join(err)
    res_line = None
    js_ms = None
    for line in p.stdout.splitlines():
        if line.startswith("ECO_RESULT "):
            res_line = line[len("ECO_RESULT "):].strip()
        elif line.startswith("ECO_MS "):
            js_ms = float(line[len("ECO_MS "):].strip())
    if res_line is None:
        return None, wall_ms, js_ms, f"NO_OUTPUT: {p.stdout[:120]}"
    return res_line, wall_ms, js_ms, None


def run_median(cmd: List[str], runs: int, timeout: float) -> Tuple[Optional[str], Optional[float], Optional[float], Optional[str]]:
    walls: List[float] = []
    jss: List[float] = []
    first_res: Optional[str] = None
    for _ in range(runs):
        res, wall, js, err = run_once(cmd, timeout)
        if err is not None:
            return None, wall, js, err
        if first_res is None:
            first_res = res
        elif res != first_res:
            return None, wall, js, f"NONDETERMINISTIC: {first_res!r} != {res!r}"
        if wall is not None:
            walls.append(wall)
        if js is not None:
            jss.append(js)
    return (
        first_res,
        statistics.median(walls) if walls else None,
        statistics.median(jss) if jss else None,
        None,
    )


def fmt_ms(v: Optional[float]) -> str:
    return f"{v:7.1f}ms" if v is not None else "      ---"


def fmt_size(sz: int) -> str:
    return f"{sz / 1024:.0f}K" if sz < 1024 * 1024 else f"{sz / 1024 / 1024:.1f}M"


def main() -> int:
    ap = argparse.ArgumentParser(description="Version-pinned JS ecosystem test & benchmark suite")
    ap.add_argument("--espresso-bin", default=os.path.join(REPO_ROOT, "build", "espresso_x64"))
    ap.add_argument("--qemu", default=None, help="Optional emulator prefix (e.g. qemu-aarch64)")
    ap.add_argument("--no-jit", action="store_true", help="Run Espresso with --no-jit")
    ap.add_argument("--check-both-modes", action="store_true", help="Verify both Espresso JIT and --no-jit parity")
    ap.add_argument("--max-memory", type=int, default=536870912, help="Espresso --max-memory limit in bytes")
    ap.add_argument("--engines", default="espresso,node,bun", help="Comma-separated engines: espresso,node,bun")
    ap.add_argument("--runs", type=int, default=1, help="Measured runs per workload (reports median)")
    ap.add_argument("--timeout", type=float, default=30.0, help="Per-run timeout in seconds")
    ap.add_argument("--filter", default=None, help="Substring filter on workload names")
    ap.add_argument("--install", action="store_true", help="Force `bun install --frozen-lockfile`")
    ap.add_argument("--rebuild", action="store_true", help="Force re-bundling all workloads")
    ap.add_argument("--json", dest="json_out", default=None, help="Write machine-readable JSON results")
    ap.add_argument("--baseline", default=None, help="Compare Espresso JS timings against a baseline JSON")
    ap.add_argument("--update-expected", action="store_true", help="Write/update expected.json from V8==JSC==Espresso")
    args = ap.parse_args()

    bun_bin = shutil.which("bun")
    node_bin = shutil.which("node")
    req_engines = [e.strip().lower() for e in args.engines.split(",") if e.strip()]

    workloads = discover_workloads(args.filter)
    if not workloads:
        sys.exit(f"ERROR: no workloads matched filter={args.filter!r}")

    if bun_bin:
        ensure_deps(bun_bin, args.install)
        bundles = ensure_bundles(bun_bin, workloads, args.rebuild)
    else:
        # Allow running pre-built bundles even when bun is unavailable
        bundles = {}
        for name, _ in workloads:
            out_path = os.path.join(DIST_DIR, f"{name}.bundle.js")
            if not os.path.exists(out_path):
                sys.exit(f"ERROR: bun not found and pre-built bundle missing: {out_path}")
            bundles[name] = (out_path, os.path.getsize(out_path))

    if "espresso" in req_engines and not os.path.exists(args.espresso_bin):
        sys.exit(f"ERROR: Espresso binary not found: {args.espresso_bin}")

    use_node = "node" in req_engines and node_bin is not None
    use_bun = "bun" in req_engines and bun_bin is not None
    use_esp = "espresso" in req_engines

    expected: Dict[str, str] = {}
    if os.path.exists(EXPECTED_PATH):
        with open(EXPECTED_PATH, "r", encoding="utf-8") as f:
            expected = json.load(f)

    baseline_js: Dict[str, float] = {}
    if args.baseline:
        with open(args.baseline, "r", encoding="utf-8") as f:
            bdata = json.load(f)
            for k, v in bdata.get("workloads", {}).items():
                if v.get("espresso_js_ms") is not None:
                    baseline_js[k] = float(v["espresso_js_ms"])

    def esp_cmd(bundle_path: str, no_jit: bool) -> List[str]:
        cmd: List[str] = []
        if args.qemu:
            cmd.append(args.qemu)
        cmd.append(args.espresso_bin)
        if no_jit:
            cmd.append("--no-jit")
        cmd.extend(["--max-memory", str(args.max_memory), bundle_path])
        return cmd

    hdr = (
        f"{'Workload':24s} {'Size':>6s} | {'Match':>6s} | "
        f"{'Esp Wall':>9s} {'V8 Wall':>9s} {'JSC Wall':>9s} | "
        f"{'Esp JS':>9s} {'V8 JS':>9s} {'JSC JS':>9s}"
    )
    if baseline_js:
        hdr += f" | {'vs Base':>8s}"
    print("=" * len(hdr))
    print(hdr)
    print("=" * len(hdr))

    passed = 0
    failures: List[Tuple[str, str]] = []
    json_workloads: Dict[str, dict] = {}
    new_expected: Dict[str, str] = dict(expected)

    for name, _ in workloads:
        dp, sz = bundles[name]
        v8_res = v8_wall = v8_js = v8_err = None
        jsc_res = jsc_wall = jsc_js = jsc_err = None
        esp_res = esp_wall = esp_js = esp_err = None
        nojit_res = nojit_err = None

        if use_node:
            v8_res, v8_wall, v8_js, v8_err = run_median([node_bin, dp], args.runs, args.timeout)
        if use_bun:
            jsc_res, jsc_wall, jsc_js, jsc_err = run_median([bun_bin, dp], args.runs, args.timeout)
        if use_esp:
            esp_res, esp_wall, esp_js, esp_err = run_median(esp_cmd(dp, args.no_jit), args.runs, args.timeout)
            if args.check_both_modes and esp_err is None:
                nojit_res, _, _, nojit_err = run_median(esp_cmd(dp, not args.no_jit), 1, args.timeout)

        # Verify exact equality across every active oracle + expected.json
        errs = []
        if esp_err:
            errs.append(f"espresso={esp_err}")
        if nojit_err:
            errs.append(f"espresso_alt={nojit_err}")
        if v8_err:
            errs.append(f"v8={v8_err}")
        if jsc_err:
            errs.append(f"jsc={jsc_err}")

        observed: Dict[str, str] = {}
        if esp_res is not None:
            observed["espresso"] = esp_res
        if nojit_res is not None:
            observed["espresso_alt"] = nojit_res
        if v8_res is not None:
            observed["v8"] = v8_res
        if jsc_res is not None:
            observed["jsc"] = jsc_res
        if name in expected and not args.update_expected:
            observed["expected"] = expected[name]

        uniq = set(observed.values())
        if errs:
            status = "ERR"
            failures.append((name, "; ".join(errs)))
        elif len(uniq) != 1:
            status = "DIFF"
            failures.append((name, ", ".join(f"{k}={v!r}" for k, v in observed.items())))
        else:
            status = "EXACT"
            passed += 1
            if args.update_expected and esp_res is not None:
                new_expected[name] = esp_res

        row = (
            f"{name:24s} {fmt_size(sz):>6s} | {status:>6s} | "
            f"{fmt_ms(esp_wall)} {fmt_ms(v8_wall)} {fmt_ms(jsc_wall)} | "
            f"{fmt_ms(esp_js)} {fmt_ms(v8_js)} {fmt_ms(jsc_js)}"
        )
        if baseline_js:
            if name in baseline_js and esp_js is not None and baseline_js[name] > 0:
                pct = ((esp_js - baseline_js[name]) / baseline_js[name]) * 100.0
                row += f" | {pct:+7.1f}%"
            else:
                row += f" | {'---':>8s}"
        print(row)

        json_workloads[name] = {
            "bundle_bytes": sz,
            "status": status,
            "result": esp_res or v8_res or jsc_res,
            "espresso_wall_ms": esp_wall,
            "espresso_js_ms": esp_js,
            "v8_wall_ms": v8_wall,
            "v8_js_ms": v8_js,
            "jsc_wall_ms": jsc_wall,
            "jsc_js_ms": jsc_js,
        }

    print("=" * len(hdr))
    print(f"ECOSYSTEM SUMMARY: {passed}/{len(workloads)} EXACT MATCH")

    if args.update_expected and not failures:
        with open(EXPECTED_PATH, "w", encoding="utf-8") as f:
            json.dump(dict(sorted(new_expected.items())), f, indent=2)
            f.write("\n")
        print(f"[ecosystem] Updated {os.path.relpath(EXPECTED_PATH, REPO_ROOT)}")

    if args.json_out:
        payload = {
            "espresso_bin": args.espresso_bin,
            "no_jit": args.no_jit,
            "qemu": args.qemu,
            "runs": args.runs,
            "passed": passed,
            "total": len(workloads),
            "workloads": json_workloads,
        }
        with open(args.json_out, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)
            f.write("\n")
        print(f"[ecosystem] Wrote JSON report to {args.json_out}")

    if failures:
        print("\nFAILURES:")
        for n, detail in failures:
            print(f"  - {n}: {detail}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
