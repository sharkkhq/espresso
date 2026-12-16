#!/usr/bin/env python3
"""
Generate espresso/uprops.asm from Test262 Unicode 17.0.0 property-escapes tests.

Extracts all 441 Unicode 17.0.0 property range sets and all canonical + alias
names tested in test/built-ins/RegExp/property-escapes/generated/*.js,
deduplicates identical range sets, ULEB128 delta-encodes each unique range set
(delta_lo = lo - prev_hi, span = hi - lo), and emits a freestanding, zero-OS,
6-ABI contract-proven Sapphire module `espresso/uprops.asm`.
"""

import glob
import os
import re
import sys

GEN_DIR = "/tmp/opencode/test262/test/built-ins/RegExp/property-escapes/generated"
STR_GEN_DIR = os.path.join(GEN_DIR, "strings")
OUT_PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "espresso", "uprops.asm")

STRING_PROP_ORDER = [
    "Basic_Emoji",
    "Emoji_Keycap_Sequence",
    "RGI_Emoji_Modifier_Sequence",
    "RGI_Emoji_Flag_Sequence",
    "RGI_Emoji_Tag_Sequence",
    "RGI_Emoji_ZWJ_Sequence",
]


def _decode_js_str(lit: str) -> str:
    def repl(m):
        if m.group(1):
            return chr(int(m.group(1), 16))
        if m.group(2):
            return chr(int(m.group(2), 16))
        if m.group(3):
            return chr(int(m.group(3), 16))
        return m.group(0)
    return re.sub(r"\\u\{([0-9A-Fa-f]+)\}|\\u([0-9A-Fa-f]{4})|\\x([0-9A-Fa-f]{2})", repl, lit)


def parse_string_prop_files(str_dir: str):
    """Parse the 7 Unicode 17.0.0 Properties of Strings from Test262."""
    sub_multi: dict[str, list[str]] = {}
    basic_singles: list[int] = []
    union_check: set[str] = set()

    for name in STRING_PROP_ORDER:
        fp = os.path.join(str_dir, f"{name}.js")
        with open(fp, encoding="utf-8") as f:
            src = f.read()
        m = re.search(r"matchStrings:\s*\[(.*?)\],\s*nonMatchStrings:", src, re.S)
        if not m:
            raise RuntimeError(f"No matchStrings in {fp}")
        strs = [_decode_js_str(x) for x in re.findall(r'"([^"]*)"', m.group(1))]
        union_check.update(strs)
        singles = [ord(s) for s in strs if len(s) == 1]
        multis = [s for s in strs if len(s) > 1]
        if singles:
            assert name == "Basic_Emoji", f"Unexpected single-cp in {name}"
            basic_singles = sorted(set(singles))
        sub_multi[name] = multis

    # Verify RGI_Emoji is exact union of the 6 sub-properties
    rgi_fp = os.path.join(str_dir, "RGI_Emoji.js")
    with open(rgi_fp, encoding="utf-8") as f:
        rgi_src = f.read()
    rm = re.search(r"matchStrings:\s*\[(.*?)\],\s*nonMatchStrings:", rgi_src, re.S)
    rgi_strs = set(_decode_js_str(x) for x in re.findall(r'"([^"]*)"', rm.group(1)))
    if rgi_strs != union_check:
        raise RuntimeError(f"RGI_Emoji mismatch: {len(rgi_strs ^ union_check)} diffs")

    # Merge basic_singles into sorted non-overlapping ranges
    be_ranges: list[tuple[int, int]] = []
    for cp in basic_singles:
        if be_ranges and cp <= be_ranges[-1][1] + 1:
            be_ranges[-1] = (be_ranges[-1][0], max(be_ranges[-1][1], cp))
        else:
            be_ranges.append((cp, cp))

    # Pack multi-cp strings contiguously: [byte_len: u8, utf8_bytes...]
    str_blobs = bytearray()
    str_spans: dict[str, tuple[int, int, int]] = {}  # name -> (off, len, has_ranges)
    for name in STRING_PROP_ORDER:
        off = len(str_blobs)
        for s in sub_multi[name]:
            u8 = s.encode("utf-8")
            assert len(u8) < 256
            str_blobs.append(len(u8))
            str_blobs.extend(u8)
        slen = len(str_blobs) - off
        has_r = 1 if name == "Basic_Emoji" else 0
        str_spans[name] = (off, slen, has_r)
    # RGI_Emoji spans all 6 contiguous sub-blobs with zero duplication!
    str_spans["RGI_Emoji"] = (0, len(str_blobs), 1)

    return tuple(be_ranges), bytes(str_blobs), str_spans


def encode_uleb128(v: int) -> bytes:
    assert v >= 0
    out = bytearray()
    while True:
        b = v & 0x7F
        v >>= 7
        if v:
            out.append(b | 0x80)
        else:
            out.append(b)
            break
    return bytes(out)


def parse_generated_files(gen_dir: str):
    files = sorted(glob.glob(os.path.join(gen_dir, "*.js")))
    if not files:
        raise RuntimeError(f"No .js files found in {gen_dir}")

    props: dict[str, tuple[tuple[int, int], ...]] = {}
    for fp in files:
        with open(fp, encoding="utf-8") as f:
            src = f.read()

        m = re.search(r"const matchSymbols = buildString\(\{(.*?)\}\);", src, re.S)
        if not m:
            raise RuntimeError(f"No matchSymbols block in {fp}")
        blk = m.group(1)

        lones = []
        lm = re.search(r"loneCodePoints:\s*\[([^\]]*)\]", blk, re.S)
        if lm:
            lones = [int(x, 0) for x in re.findall(r"0x[0-9A-Fa-f]+|\d+", lm.group(1))]

        ranges = []
        rm = re.search(r"ranges:\s*\[(.*)\]", blk, re.S)
        if rm:
            for a, b in re.findall(r"\[\s*(0x[0-9A-Fa-f]+|\d+)\s*,\s*(0x[0-9A-Fa-f]+|\d+)\s*\]", rm.group(1)):
                ranges.append((int(a, 0), int(b, 0)))

        for cp in lones:
            ranges.append((cp, cp))
        ranges.sort()
        merged: list[tuple[int, int]] = []
        for lo, hi in ranges:
            if merged and lo <= merged[-1][1] + 1:
                merged[-1] = (merged[-1][0], max(merged[-1][1], hi))
            else:
                merged.append((lo, hi))
        merged_t = tuple(merged)

        names = set(re.findall(r"/\^\\p\{([^}]+)\}\+\$/u", src))
        if not names:
            raise RuntimeError(f"No property names found in {fp}")
        for name in names:
            if name in props and props[name] != merged_t:
                raise RuntimeError(f"Conflicting ranges for {name} in {fp}")
            props[name] = merged_t

    return props, len(files)


def encode_ranges_blob(ranges: tuple[tuple[int, int], ...]) -> bytes:
    out = bytearray()
    prev_hi = 0
    for lo, hi in ranges:
        assert lo >= prev_hi
        assert hi >= lo
        out.extend(encode_uleb128(lo - prev_hi))
        out.extend(encode_uleb128(hi - lo))
        prev_hi = hi
    return bytes(out)


def fmt_bytes(data: bytes, per_line: int = 16) -> list[str]:
    lines = []
    for i in range(0, len(data), per_line):
        chunk = data[i : i + per_line]
        lines.append("\tbyte " + ", ".join(f"0x{b:02X}" for b in chunk))
    return lines


def generate():
    props, nfiles = parse_generated_files(GEN_DIR)
    be_ranges, str_blobs, str_spans = parse_string_prop_files(STR_GEN_DIR)
    be_ranges_blob = encode_ranges_blob(be_ranges)

    # Deduplicate range sets
    blob_offsets: dict[tuple[tuple[int, int], ...], tuple[int, int]] = {}
    blobs_buf = bytearray()
    for rset in sorted(set(props.values())):
        b = encode_ranges_blob(rset)
        assert len(b) < 65536
        blob_offsets[rset] = (len(blobs_buf), len(b))
        blobs_buf.extend(b)

    # Sort names lexicographically by raw ASCII bytes
    sorted_names = sorted(props.keys(), key=lambda s: s.encode("ascii"))
    names_buf = bytearray()
    table_entries = []
    for name in sorted_names:
        nb = name.encode("ascii")
        assert len(nb) < 65536
        key_off = len(names_buf)
        names_buf.extend(nb)
        blob_off, blob_len = blob_offsets[props[name]]
        table_entries.append((key_off, len(nb), blob_len, blob_off, name))

    # Build 7-entry string property table (sorted lexicographically)
    str_sorted_names = sorted(str_spans.keys(), key=lambda s: s.encode("ascii"))
    str_names_buf = bytearray()
    str_table_entries = []
    for name in str_sorted_names:
        nb = name.encode("ascii")
        koff = len(str_names_buf)
        str_names_buf.extend(nb)
        boff, blen, has_r = str_spans[name]
        blen_tagged = blen | (0x80000000 if has_r else 0)
        str_table_entries.append((koff, len(nb), boff, blen_tagged, name))

    out = []
    out.append("// espresso/uprops.asm — Complete Unicode 17.0.0 Property Escape Tables & Lookup")
    out.append(f"// Generated by tools/gen_uprops.py from {nfiles} Test262 Unicode 17.0.0 property files + 7 string properties.")
    out.append(f"// {len(table_entries)} property expressions, {len(blob_offsets)} unique range sets, {len(str_table_entries)} string properties.")
    out.append(f"// Sizes: table={len(table_entries)*12}B, names={len(names_buf)}B, blobs={len(blobs_buf)}B, str_blobs={len(str_blobs)}B.")
    out.append("// Freestanding, zero-OS, 100% PIC, 6-ABI contract-proven.")
    out.append("")
    out.append("module_version 1, 0, 0")
    out.append("")
    out.append("// hydro: function uprop_lookup(name: *const u8, name_len: u32): (*const u8, u32)")
    out.append("// hydro: function uprop_str_lookup(name: *const u8, name_len: u32): (*const u8, u32)")
    out.append("// hydro: function uprop_basic_emoji_ranges(): (*const u8, u32)")
    out.append("")
    out.append(f"UPROP_COUNT = {len(table_entries)}")
    out.append(f"UPROP_STR_COUNT = {len(str_table_entries)}")
    out.append(f"UPROP_BE_RANGES_LEN = {len(be_ranges_blob)}")
    out.append("")
    out.append("contract uprop_lookup")
    out.append("\tinputs    abi.arg0, abi.arg1")
    out.append("\toutputs   abi.ret0, abi.ret1")
    out.append("\tclobbers  abi.volatile_gp, flags")
    out.append("\tstack_net 0")
    out.append("end")
    out.append("")
    out.append("contract uprop_str_lookup")
    out.append("\tinputs    abi.arg0, abi.arg1")
    out.append("\toutputs   abi.ret0, abi.ret1")
    out.append("\tclobbers  abi.volatile_gp, flags")
    out.append("\tstack_net 0")
    out.append("end")
    out.append("")
    out.append("contract uprop_basic_emoji_ranges")
    out.append("\toutputs   abi.ret0, abi.ret1")
    out.append("\tclobbers  abi.volatile_gp, flags")
    out.append("\tstack_net 0")
    out.append("end")
    out.append("")
    out.append("region text, align=4")
    out.append("")
    out.append("align 4")
    out.append("uprop_lookup:")
    out.append("\tdo")
    out.append("\t\tlet a0 @ abi.arg0, a1 @ abi.arg1")
    out.append("\t\tlet res0 @ abi.ret0, res1 @ abi.ret1")
    out.append("\t\tlet name_p @ abi.s0, name_l @ abi.s1, lo @ abi.s2, hi @ abi.s3, mid @ abi.s4")
    out.append("\t\tlet tmp0 @ abi.t0, tmp1 @ abi.t1, tmp2 @ abi.arg3")
    out.append("\t\tframe save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16")
    out.append("\t\t\tname_p := a0")
    out.append("\t\t\tname_l := a1")
    out.append("\t\t\tname_l <<= 32")
    out.append("\t\t\tname_l >>= 32")
    out.append("\t\t\tlo = 0")
    out.append("\t\t\thi = UPROP_COUNT")
    out.append("\t\t\tres0 = 0")
    out.append("\t\t\tres1 = 0")
    out.append("\t\t\twhile lo <u hi do")
    out.append("\t\t\t\t// mid = lo + ((hi - lo) >> 1)")
    out.append("\t\t\t\tmid := hi")
    out.append("\t\t\t\tmid -= lo")
    out.append("\t\t\t\tmid >>= 1")
    out.append("\t\t\t\tmid += lo")
    out.append("\t\t\t\t// entry = &uprop_table[mid] (12 bytes/entry)")
    out.append("\t\t\t\ttmp0 := mid")
    out.append("\t\t\t\ttmp0 <<= 1")
    out.append("\t\t\t\ttmp0 += mid")
    out.append("\t\t\t\ttmp0 <<= 2")
    out.append("\t\t\t\taddr @tmp1, uprop_table")
    out.append("\t\t\t\ttmp0 += tmp1")
    out.append("\t\t\t\t// tmp1 = key_ptr = uprop_names + key_off")
    out.append("\t\t\t\ttmp1 = mem32[tmp0]")
    out.append("\t\t\t\taddr @tmp2, uprop_names")
    out.append("\t\t\t\ttmp1 += tmp2")
    out.append("\t\t\t\t// tmp2 = key_len")
    out.append("\t\t\t\ttmp2 = mem16[tmp0 + 4]")
    out.append("\t\t\t\t// Compare name[0..name_l] vs key_ptr[0..tmp2]")
    out.append("\t\t\t\t// res0 = idx, res1 = cmp (0=eq, 1=lt, 2=gt)")
    out.append("\t\t\t\tres0 = 0")
    out.append("\t\t\t\tres1 = 0")
    out.append("\t\t\t\twhile res0 <u name_l do")
    out.append("\t\t\t\t\tif res0 >=u tmp2 then")
    out.append("\t\t\t\t\t\tres1 = 2")
    out.append("\t\t\t\t\t\tbreak")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\t\ttmp0 = mem8[name_p + res0]")
    out.append("\t\t\t\t\tres1 = mem8[tmp1 + res0]")
    out.append("\t\t\t\t\tif tmp0 <u res1 then")
    out.append("\t\t\t\t\t\tres1 = 1")
    out.append("\t\t\t\t\t\tbreak")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\t\tif tmp0 >u res1 then")
    out.append("\t\t\t\t\t\tres1 = 2")
    out.append("\t\t\t\t\t\tbreak")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\t\tres1 = 0")
    out.append("\t\t\t\t\tres0 += 1")
    out.append("\t\t\t\tend")
    out.append("\t\t\t\tif res1 == 0 then")
    out.append("\t\t\t\t\tif name_l <u tmp2 then")
    out.append("\t\t\t\t\t\tres1 = 1")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\tend")
    out.append("\t\t\t\tif res1 == 0 then")
    out.append("\t\t\t\t\t// Found! Recompute entry = &uprop_table[mid]")
    out.append("\t\t\t\t\ttmp0 := mid")
    out.append("\t\t\t\t\ttmp0 <<= 1")
    out.append("\t\t\t\t\ttmp0 += mid")
    out.append("\t\t\t\t\ttmp0 <<= 2")
    out.append("\t\t\t\t\taddr @tmp1, uprop_table")
    out.append("\t\t\t\t\ttmp0 += tmp1")
    out.append("\t\t\t\t\tres1 = mem16[tmp0 + 6]")
    out.append("\t\t\t\t\ttmp2 = mem32[tmp0 + 8]")
    out.append("\t\t\t\t\taddr @res0, uprop_blobs")
    out.append("\t\t\t\t\tres0 += tmp2")
    out.append("\t\t\t\t\tbreak")
    out.append("\t\t\t\tend")
    out.append("\t\t\t\tif res1 == 1 then")
    out.append("\t\t\t\t\thi := mid")
    out.append("\t\t\t\telse")
    out.append("\t\t\t\t\tlo := mid")
    out.append("\t\t\t\t\tlo += 1")
    out.append("\t\t\t\tend")
    out.append("\t\t\t\tres0 = 0")
    out.append("\t\t\t\tres1 = 0")
    out.append("\t\t\tend")
    out.append("\t\tend")
    out.append("\t\tret")
    out.append("\tend")
    out.append("")
    out.append("align 4")
    out.append("uprop_str_lookup:")
    out.append("\tdo")
    out.append("\t\tlet a0 @ abi.arg0, a1 @ abi.arg1")
    out.append("\t\tlet res0 @ abi.ret0, res1 @ abi.ret1")
    out.append("\t\tlet name_p @ abi.s0, name_l @ abi.s1, idx @ abi.s2")
    out.append("\t\tlet tmp0 @ abi.t0, tmp1 @ abi.t1, tmp2 @ abi.arg3")
    out.append("\t\tframe save abi.s0, abi.s1, abi.s2, align 16")
    out.append("\t\t\tname_p := a0")
    out.append("\t\t\tname_l := a1")
    out.append("\t\t\tname_l <<= 32")
    out.append("\t\t\tname_l >>= 32")
    out.append("\t\t\tidx = 0")
    out.append("\t\t\tres0 = 0")
    out.append("\t\t\tres1 = 0")
    out.append("\t\t\twhile idx <u UPROP_STR_COUNT do")
    out.append("\t\t\t\t// entry = &uprop_str_table[idx] (16 bytes/entry)")
    out.append("\t\t\t\ttmp0 := idx")
    out.append("\t\t\t\ttmp0 <<= 4")
    out.append("\t\t\t\taddr @tmp1, uprop_str_table")
    out.append("\t\t\t\ttmp0 += tmp1")
    out.append("\t\t\t\t// tmp2 = key_len")
    out.append("\t\t\t\ttmp2 = mem32[tmp0 + 4]")
    out.append("\t\t\t\tif tmp2 == name_l then")
    out.append("\t\t\t\t\t// tmp1 = key_ptr = uprop_str_names + key_off")
    out.append("\t\t\t\t\ttmp1 = mem32[tmp0]")
    out.append("\t\t\t\t\taddr @res0, uprop_str_names")
    out.append("\t\t\t\t\ttmp1 += res0")
    out.append("\t\t\t\t\tres0 = 0")
    out.append("\t\t\t\t\tres1 = 1")
    out.append("\t\t\t\t\twhile res0 <u name_l do")
    out.append("\t\t\t\t\t\ttmp0 = mem8[name_p + res0]")
    out.append("\t\t\t\t\t\ttmp2 = mem8[tmp1 + res0]")
    out.append("\t\t\t\t\t\tif tmp0 ~= tmp2 then")
    out.append("\t\t\t\t\t\t\tres1 = 0")
    out.append("\t\t\t\t\t\t\tbreak")
    out.append("\t\t\t\t\t\tend")
    out.append("\t\t\t\t\t\tres0 += 1")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\t\tif res1 ~= 0 then")
    out.append("\t\t\t\t\t\ttmp0 := idx")
    out.append("\t\t\t\t\t\ttmp0 <<= 4")
    out.append("\t\t\t\t\t\taddr @tmp1, uprop_str_table")
    out.append("\t\t\t\t\t\ttmp0 += tmp1")
    out.append("\t\t\t\t\t\ttmp2 = mem32[tmp0 + 8]")
    out.append("\t\t\t\t\t\tres1 = mem32[tmp0 + 12]")
    out.append("\t\t\t\t\t\taddr @res0, uprop_str_blobs")
    out.append("\t\t\t\t\t\tres0 += tmp2")
    out.append("\t\t\t\t\t\tbreak")
    out.append("\t\t\t\t\tend")
    out.append("\t\t\t\t\tres0 = 0")
    out.append("\t\t\t\t\tres1 = 0")
    out.append("\t\t\t\tend")
    out.append("\t\t\t\tidx += 1")
    out.append("\t\t\tend")
    out.append("\t\tend")
    out.append("\t\tret")
    out.append("\tend")
    out.append("")
    out.append("align 4")
    out.append("uprop_basic_emoji_ranges:")
    out.append("\tdo")
    out.append("\t\tlet res0 @ abi.ret0, res1 @ abi.ret1")
    out.append("\t\taddr @res0, uprop_be_ranges")
    out.append("\t\tres1 = UPROP_BE_RANGES_LEN")
    out.append("\t\tret")
    out.append("\tend")
    out.append("")
    out.append("end")
    out.append("")
    out.append("region rodata, align=4")
    out.append("")
    out.append("align 4")
    out.append("uprop_table:")
    for key_off, key_len, blob_len, blob_off, name in table_entries:
        out.append(f"\tdword {key_off}")
        out.append(f"\tword {key_len}, {blob_len}")
        out.append(f"\tdword {blob_off}")
    out.append("")
    out.append("uprop_names:")
    out.extend(fmt_bytes(bytes(names_buf)))
    out.append("")
    out.append("uprop_blobs:")
    out.extend(fmt_bytes(bytes(blobs_buf)))
    out.append("")
    out.append("align 4")
    out.append("uprop_str_table:")
    for koff, klen, boff, blen_tagged, name in str_table_entries:
        out.append(f"\tdword {koff}, {klen}, {boff}, 0x{blen_tagged:08X}")
    out.append("")
    out.append("uprop_str_names:")
    out.extend(fmt_bytes(bytes(str_names_buf)))
    out.append("")
    out.append("uprop_be_ranges:")
    out.extend(fmt_bytes(be_ranges_blob))
    out.append("")
    out.append("uprop_str_blobs:")
    out.extend(fmt_bytes(str_blobs))
    out.append("")
    out.append("end")
    out.append("")

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print(f"Wrote {OUT_PATH}: {len(table_entries)} entries, {len(blob_offsets)} unique blobs, {len(str_table_entries)} string props ({len(str_blobs)}B + {len(be_ranges_blob)}B).")


if __name__ == "__main__":
    generate()
