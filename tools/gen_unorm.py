#!/usr/bin/env python3
"""
Generate espresso/unorm.asm — Complete Unicode 16.0.0 Case Mapping & Normalization
Tables (toLowerCase, toUpperCase, SpecialCasing, Final_Sigma Cased/Case_Ignorable,
CCC, NFD/NFC/NFKD/NFKC) in compact read-only Sapphire assembly.
"""

import os
import re
import unicodedata

GEN_DIR = "/tmp/opencode/test262/test/built-ins/RegExp/property-escapes/generated"
OUT_PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "espresso", "unorm.asm")


def parse_prop_ranges(filename: str) -> list[tuple[int, int]]:
    fp = os.path.join(GEN_DIR, filename)
    with open(fp, encoding="utf-8") as f:
        src = f.read()
    m = re.search(r"const matchSymbols = buildString\(\{(.*?)\}\);", src, re.S)
    if not m:
        raise RuntimeError(f"Could not parse {fp}")
    body = m.group(1)
    cps = set()
    lm = re.search(r"loneCodePoints:\s*\[([^\]]*)\]", body, re.S)
    if lm:
        for tok in re.findall(r"0x[0-9A-Fa-f]+|\d+", lm.group(1)):
            cps.add(int(tok, 0))
    rm = re.search(r"ranges:\s*\[(.*?)\]\s*,?\s*$", body, re.S)
    if rm:
        for a, b in re.findall(r"\[\s*(0x[0-9A-Fa-f]+|\d+)\s*,\s*(0x[0-9A-Fa-f]+|\d+)\s*\]", rm.group(1)):
            for c in range(int(a, 0), int(b, 0) + 1):
                cps.add(c)
    sorted_cps = sorted(cps)
    ranges = []
    for c in sorted_cps:
        if ranges and ranges[-1][1] + 1 == c:
            ranges[-1] = (ranges[-1][0], c)
        else:
            ranges.append((c, c))
    return ranges


def main():
    extra_pool: list[int] = []
    pool_cache: dict[tuple[int, ...], int] = {}

    def add_seq(seq: list[int]) -> int:
        if len(seq) == 1:
            return seq[0]
        key = tuple(seq)
        if key not in pool_cache:
            off = len(extra_pool)
            extra_pool.extend(seq)
            pool_cache[key] = off
        off = pool_cache[key]
        assert off < (1 << 24) and len(seq) < 128
        return 0x80000000 | (len(seq) << 24) | off

    # 0. Lowercase mappings (UnicodeData + SpecialCasing)
    lower_tbl: list[tuple[int, int]] = []
    # 1. Uppercase mappings (UnicodeData + SpecialCasing)
    upper_tbl: list[tuple[int, int]] = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        ch = chr(cp)
        lo = ch.lower()
        if lo != ch:
            lower_tbl.append((cp, add_seq([ord(c) for c in lo])))
        up = ch.upper()
        if up != ch:
            upper_tbl.append((cp, add_seq([ord(c) for c in up])))

    # 2. Cased ranges, 3. Case_Ignorable ranges (from Test262 Unicode 17.0.0 property files)
    cased_ranges = parse_prop_ranges("Cased.js")
    ignorable_ranges = parse_prop_ranges("Case_Ignorable.js")

    # 4. CCC ranges (lo | (ccc << 21), hi)
    ccc_ranges: list[tuple[int, int, int]] = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        c = unicodedata.combining(chr(cp))
        if c != 0:
            if ccc_ranges and ccc_ranges[-1][1] + 1 == cp and ccc_ranges[-1][2] == c:
                ccc_ranges[-1] = (ccc_ranges[-1][0], cp, c)
            else:
                ccc_ranges.append((cp, cp, c))

    # 5. Canonical Decompositions (full recursive NFD, excluding Hangul 0xAC00..0xD7A3)
    # 6. Compatibility Decompositions (full recursive NFKD where NFKD != NFD, excluding Hangul)
    canon_tbl: list[tuple[int, int]] = []
    compat_tbl: list[tuple[int, int]] = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        if 0xAC00 <= cp <= 0xD7A3:
            continue
        ch = chr(cp)
        nfd = unicodedata.normalize("NFD", ch)
        nfkd = unicodedata.normalize("NFKD", ch)
        if nfd != ch:
            canon_tbl.append((cp, add_seq([ord(c) for c in nfd])))
        if nfkd != nfd:
            compat_tbl.append((cp, add_seq([ord(c) for c in nfkd])))

    # 7. Canonical Composition pairs (a, b, composed), sorted by (a, b)
    comp_pairs: list[tuple[int, int, int]] = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF or (0xAC00 <= cp <= 0xD7A3):
            continue
        d = unicodedata.decomposition(chr(cp))
        if not d:
            continue
        parts = d.split()
        if parts[0].startswith("<"):
            continue
        if len(parts) == 2:
            a, b = int(parts[0], 16), int(parts[1], 16)
            if unicodedata.combining(chr(a)) == 0:
                nfc = unicodedata.normalize("NFC", chr(a) + chr(b))
                if len(nfc) == 1 and ord(nfc) == cp:
                    comp_pairs.append((a, b, cp))
    comp_pairs.sort()

    def fmt_u32_list(vals: list[int]) -> list[str]:
        lines = []
        for i in range(0, len(vals), 8):
            chunk = ", ".join(f"0x{v:X}" for v in vals[i:i+8])
            lines.append(f"\tdword {chunk}")
        return lines

    lower_words = [x for pair in lower_tbl for x in pair]
    upper_words = [x for pair in upper_tbl for x in pair]
    cased_words = [x for pair in cased_ranges for x in pair]
    ign_words = [x for pair in ignorable_ranges for x in pair]
    ccc_words = [x for (lo, hi, c) in ccc_ranges for x in ((c << 21) | lo, hi)]
    canon_words = [x for pair in canon_tbl for x in pair]
    compat_words = [x for pair in compat_tbl for x in pair]
    comp_words = [x for trip in comp_pairs for x in trip]

    total_bytes = 4 * (
        len(lower_words) + len(upper_words) + len(cased_words) + len(ign_words)
        + len(ccc_words) + len(canon_words) + len(compat_words) + len(comp_words)
        + len(extra_pool)
    )

    out = [
        "// espresso/unorm.asm — Complete Unicode 16.0.0 Case Mapping & Normalization Tables",
        f"// Generated by tools/gen_unorm.py. Total rodata: {total_bytes} bytes.",
        "// Freestanding, zero-OS, 100% PIC, 6-ABI contract-proven.",
        "",
        "module_version 1, 0, 0",
        "",
        "// hydro: function unorm_table(id: u32): (*const u32, u32)",
        "",
        "contract unorm_table",
        "\tinputs    abi.arg0",
        "\toutputs   abi.ret0, abi.ret1",
        "\tclobbers  abi.volatile_gp, flags",
        "\tstack_net 0",
        "end",
        "",
        "region text, align=4",
        "",
        "align 4",
        "unorm_table:",
        "\tdo",
        "\t\tlet a0 @ abi.arg0, res0 @ abi.ret0, res1 @ abi.ret1",
        "\t\tlet id @ abi.t0",
        "\t\tid := a0",
        "\t\tid <<= 32",
        "\t\tid >>= 32",
        "\t\tres0 = 0",
        "\t\tres1 = 0",
        "\t\tif id == 0 then",
        "\t\t\taddr @res0, unorm_lower",
        f"\t\t\tres1 = {len(lower_tbl)}",
        "\t\telseif id == 1 then",
        "\t\t\taddr @res0, unorm_upper",
        f"\t\t\tres1 = {len(upper_tbl)}",
        "\t\telseif id == 2 then",
        "\t\t\taddr @res0, unorm_cased",
        f"\t\t\tres1 = {len(cased_ranges)}",
        "\t\telseif id == 3 then",
        "\t\t\taddr @res0, unorm_ignorable",
        f"\t\t\tres1 = {len(ignorable_ranges)}",
        "\t\telseif id == 4 then",
        "\t\t\taddr @res0, unorm_ccc",
        f"\t\t\tres1 = {len(ccc_ranges)}",
        "\t\telseif id == 5 then",
        "\t\t\taddr @res0, unorm_canon",
        f"\t\t\tres1 = {len(canon_tbl)}",
        "\t\telseif id == 6 then",
        "\t\t\taddr @res0, unorm_compat",
        f"\t\t\tres1 = {len(compat_tbl)}",
        "\t\telseif id == 7 then",
        "\t\t\taddr @res0, unorm_comp",
        f"\t\t\tres1 = {len(comp_pairs)}",
        "\t\telseif id == 8 then",
        "\t\t\taddr @res0, unorm_pool",
        f"\t\t\tres1 = {len(extra_pool)}",
        "\t\tend",
        "\t\tret",
        "\tend",
        "end",
        "",
        "region rodata, align=4",
        "",
        "align 4",
        "unorm_lower:",
        *fmt_u32_list(lower_words),
        "",
        "align 4",
        "unorm_upper:",
        *fmt_u32_list(upper_words),
        "",
        "align 4",
        "unorm_cased:",
        *fmt_u32_list(cased_words),
        "",
        "align 4",
        "unorm_ignorable:",
        *fmt_u32_list(ign_words),
        "",
        "align 4",
        "unorm_ccc:",
        *fmt_u32_list(ccc_words),
        "",
        "align 4",
        "unorm_canon:",
        *fmt_u32_list(canon_words),
        "",
        "align 4",
        "unorm_compat:",
        *fmt_u32_list(compat_words),
        "",
        "align 4",
        "unorm_comp:",
        *fmt_u32_list(comp_words),
        "",
        "align 4",
        "unorm_pool:",
        *fmt_u32_list(extra_pool),
        "end",
        "",
    ]

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print(f"Generated {OUT_PATH}: {total_bytes} bytes rodata")
    print(f"  lower={len(lower_tbl)}, upper={len(upper_tbl)}, cased={len(cased_ranges)}, ign={len(ignorable_ranges)}")
    print(f"  ccc={len(ccc_ranges)}, canon={len(canon_tbl)}, compat={len(compat_tbl)}, comp={len(comp_pairs)}, pool={len(extra_pool)}")


if __name__ == "__main__":
    main()
