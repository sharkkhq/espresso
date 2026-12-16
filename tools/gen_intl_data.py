#!/usr/bin/env python3
"""
Generate espresso/intl_data.asm — Freestanding ECMA-402 Unicode/CLDR/IANA rodata tables.

Pulls exact data at build/dev time from:
  - System ICU 78 (libicuuc.so.78 / libicui18n.so.78 via ctypes)
  - /usr/share/zoneinfo/tzdata.zi
  - Python unicodedata

Emits a freestanding, zero-OS, 100% PIC, 6-ABI contract-proven Sapphire module
`espresso/intl_data.asm` using ONLY full `addr` (never `addr.near`) so it can live
safely at the very tail of `region rodata` on x86-64 and AArch64.
"""

import ctypes
import math
import os
import re
import struct
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_PATH = os.path.join(ROOT, "espresso", "intl_data.asm")

icuuc = ctypes.CDLL("libicuuc.so.78")
icui18n = ctypes.CDLL("libicui18n.so.78")

# ---- ICU ctypes signatures ----
icuuc.u_getIntPropertyValue_78.argtypes = [ctypes.c_int32, ctypes.c_int32]
icuuc.u_getIntPropertyValue_78.restype = ctypes.c_int32
icuuc.u_hasBinaryProperty_78.argtypes = [ctypes.c_int32, ctypes.c_int32]
icuuc.u_hasBinaryProperty_78.restype = ctypes.c_int8

icuuc.ures_open_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
icuuc.ures_open_78.restype = ctypes.c_void_p
icuuc.ures_openDirect_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
icuuc.ures_openDirect_78.restype = ctypes.c_void_p
icuuc.ures_getSize_78.argtypes = [ctypes.c_void_p]
icuuc.ures_getSize_78.restype = ctypes.c_int
icuuc.ures_getByIndex_78.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_int)]
icuuc.ures_getByIndex_78.restype = ctypes.c_void_p
icuuc.ures_getByKey_78.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_int)]
icuuc.ures_getByKey_78.restype = ctypes.c_void_p
icuuc.ures_getKey_78.argtypes = [ctypes.c_void_p]
icuuc.ures_getKey_78.restype = ctypes.c_char_p
icuuc.ures_getType_78.argtypes = [ctypes.c_void_p]
icuuc.ures_getType_78.restype = ctypes.c_int
icuuc.ures_getString_78.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int)]
icuuc.ures_getString_78.restype = ctypes.POINTER(ctypes.c_uint16)
icuuc.ures_getIntVector_78.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int)]
icuuc.ures_getIntVector_78.restype = ctypes.POINTER(ctypes.c_int32)
icuuc.ures_close_78.argtypes = [ctypes.c_void_p]

icuuc.uenum_next_78.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int)]
icuuc.uenum_next_78.restype = ctypes.c_char_p
icuuc.uenum_close_78.argtypes = [ctypes.c_void_p]

icuuc.uloc_addLikelySubtags_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icuuc.uloc_addLikelySubtags_78.restype = ctypes.c_int
icuuc.uloc_toLanguageTag_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_int8, ctypes.POINTER(ctypes.c_int)]
icuuc.uloc_toLanguageTag_78.restype = ctypes.c_int
icuuc.uloc_getISOLanguages_78.argtypes = []
icuuc.uloc_getISOLanguages_78.restype = ctypes.POINTER(ctypes.c_char_p)
icuuc.uloc_getISOCountries_78.argtypes = []
icuuc.uloc_getISOCountries_78.restype = ctypes.POINTER(ctypes.c_char_p)
icuuc.uloc_getDisplayLanguage_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icuuc.uloc_getDisplayLanguage_78.restype = ctypes.c_int
icuuc.uloc_getDisplayCountry_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icuuc.uloc_getDisplayCountry_78.restype = ctypes.c_int
icuuc.uloc_getDisplayScript_78.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icuuc.uloc_getDisplayScript_78.restype = ctypes.c_int

icuuc.ucurr_openISOCurrencies_78.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_int)]
icuuc.ucurr_openISOCurrencies_78.restype = ctypes.c_void_p
icuuc.ucurr_getDefaultFractionDigits_78.argtypes = [ctypes.POINTER(ctypes.c_uint16), ctypes.POINTER(ctypes.c_int)]
icuuc.ucurr_getDefaultFractionDigits_78.restype = ctypes.c_int
icuuc.ucurr_getName_78.argtypes = [ctypes.POINTER(ctypes.c_uint16), ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int8), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int)]
icuuc.ucurr_getName_78.restype = ctypes.POINTER(ctypes.c_uint16)

icui18n.unumsys_openAvailableNames_78.argtypes = [ctypes.POINTER(ctypes.c_int)]
icui18n.unumsys_openAvailableNames_78.restype = ctypes.c_void_p
icui18n.unumsys_openByName_78.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
icui18n.unumsys_openByName_78.restype = ctypes.c_void_p
icui18n.unumsys_isAlgorithmic_78.argtypes = [ctypes.c_void_p]
icui18n.unumsys_isAlgorithmic_78.restype = ctypes.c_int8
icui18n.unumsys_getDescription_78.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icui18n.unumsys_getDescription_78.restype = ctypes.c_int
icui18n.unumsys_close_78.argtypes = [ctypes.c_void_p]

icui18n.uldn_open_78.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icui18n.uldn_open_78.restype = ctypes.c_void_p
icui18n.uldn_keyValueDisplayName_78.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icui18n.uldn_keyValueDisplayName_78.restype = ctypes.c_int
icui18n.uldn_close_78.argtypes = [ctypes.c_void_p]

icui18n.ucol_open_78.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
icui18n.ucol_open_78.restype = ctypes.c_void_p
icui18n.ucol_getSortKey_78.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.c_char_p, ctypes.c_int]
icui18n.ucol_getSortKey_78.restype = ctypes.c_int
icui18n.ucol_close_78.argtypes = [ctypes.c_void_p]

icui18n.ucal_open_78.argtypes = [ctypes.POINTER(ctypes.c_uint16), ctypes.c_int32, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
icui18n.ucal_open_78.restype = ctypes.c_void_p
icui18n.ucal_getTimeZoneDisplayName_78.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int32, ctypes.POINTER(ctypes.c_int)]
icui18n.ucal_getTimeZoneDisplayName_78.restype = ctypes.c_int32
icui18n.ucal_close_78.argtypes = [ctypes.c_void_p]


# ---- ICU Resource Bundle Helpers ----
URES_STRING = 0
URES_TABLE = 2
URES_ARRAY = 8
URES_INT_VECTOR = 14


def ures_str(rb):
    ln = ctypes.c_int(0)
    err = ctypes.c_int(0)
    ptr = icuuc.ures_getString_78(rb, ctypes.byref(ln), ctypes.byref(err))
    if err.value > 0 or not ptr:
        return ""
    return "".join(chr(ptr[i]) for i in range(ln.value))


def ures_to_py(rb):
    t = icuuc.ures_getType_78(rb)
    if t == URES_STRING:
        return ures_str(rb)
    if t == URES_INT_VECTOR:
        ln = ctypes.c_int(0)
        err = ctypes.c_int(0)
        ptr = icuuc.ures_getIntVector_78(rb, ctypes.byref(ln), ctypes.byref(err))
        if err.value > 0 or not ptr:
            return []
        return [ptr[i] for i in range(ln.value)]
    if t == URES_ARRAY:
        n = icuuc.ures_getSize_78(rb)
        out = []
        for i in range(n):
            err = ctypes.c_int(0)
            ch = icuuc.ures_getByIndex_78(rb, i, None, ctypes.byref(err))
            if ch:
                out.append(ures_to_py(ch))
                icuuc.ures_close_78(ch)
        return out
    if t == URES_TABLE:
        n = icuuc.ures_getSize_78(rb)
        out = {}
        for i in range(n):
            err = ctypes.c_int(0)
            ch = icuuc.ures_getByIndex_78(rb, i, None, ctypes.byref(err))
            if ch:
                k = icuuc.ures_getKey_78(ch)
                out[k.decode() if k else str(i)] = ures_to_py(ch)
                icuuc.ures_close_78(ch)
        return out
    return None


def load_res(bundle_name: str, key: str):
    err = ctypes.c_int(0)
    rb = icuuc.ures_openDirect_78(None, bundle_name.encode(), ctypes.byref(err))
    if not rb or err.value > 0:
        raise RuntimeError(f"Cannot open ICU bundle {bundle_name}: err={err.value}")
    err2 = ctypes.c_int(0)
    sub = icuuc.ures_getByKey_78(rb, key.encode(), None, ctypes.byref(err2))
    val = ures_to_py(sub) if sub and err2.value <= 0 else None
    if sub:
        icuuc.ures_close_78(sub)
    icuuc.ures_close_78(rb)
    return val


def u16_arr(s: str):
    enc = s.encode("utf-16-le")
    n = len(enc) // 2
    arr = (ctypes.c_uint16 * (n + 1))()
    for i in range(n):
        arr[i] = enc[2 * i] | (enc[2 * i + 1] << 8)
    arr[n] = 0
    return arr, n


# ---- Binary Serialization Helpers ----
def pack_str_list(items: list[str]) -> bytes:
    """Sorted string list: [count: u16][offsets: count*u32][len: u8, bytes...]"""
    items = sorted(set(items))
    n = len(items)
    header_sz = 2 + 4 * n
    body = bytearray()
    offs = []
    for s in items:
        b = s.encode("utf-8")
        assert len(b) < 256, f"String too long: {s}"
        offs.append(header_sz + len(body))
        body.append(len(b))
        body.extend(b)
    out = bytearray()
    out.extend(struct.pack("<H", n))
    for o in offs:
        out.extend(struct.pack("<I", o))
    out.extend(body)
    return bytes(out)


def pack_str_map(mapping: dict[str, str]) -> bytes:
    """Sorted key->value map: [count: u16][offsets: count*u32][klen: u8, kbytes, vlen: u8, vbytes]"""
    pairs = sorted(mapping.items(), key=lambda kv: kv[0].encode("utf-8"))
    n = len(pairs)
    header_sz = 2 + 4 * n
    body = bytearray()
    offs = []
    for k, v in pairs:
        kb = k.encode("utf-8")
        vb = v.encode("utf-8")
        assert len(kb) < 256 and len(vb) < 256, f"KV too long: {k} -> {v}"
        offs.append(header_sz + len(body))
        body.append(len(kb))
        body.extend(kb)
        body.append(len(vb))
        body.extend(vb)
    out = bytearray()
    out.extend(struct.pack("<H", n))
    for o in offs:
        out.extend(struct.pack("<I", o))
    out.extend(body)
    return bytes(out)


def pack_prop_ranges(ranges: list[tuple[int, int, int]]) -> bytes:
    """Sorted non-overlapping ranges: [count: u32] + count * [lo_24 | (prop << 24): u32, hi: u32]."""
    out = bytearray()
    out.extend(struct.pack("<I", len(ranges)))
    for lo, hi, prop in ranges:
        assert 0 <= lo <= hi <= 0x10FFFF
        assert 0 <= prop <= 255
        out.extend(struct.pack("<II", (lo & 0xFFFFFF) | (prop << 24), hi))
    return bytes(out)


# ============================================================================
# 1. Supported Values Lists
# ============================================================================

CANONICAL_CALENDARS = sorted([
    "buddhist", "chinese", "coptic", "dangi", "ethioaa", "ethiopic",
    "gregory", "hebrew", "indian", "islamic-civil", "islamic-tbla",
    "islamic-umalqura", "iso8601", "japanese", "persian", "roc",
])

# Per ECMA-402: exclude "standard" and "search"
CANONICAL_COLLATIONS = sorted([
    "big5han", "compat", "dict", "direct", "ducet", "emoji", "eor",
    "gb2312", "phonebk", "phonetic", "pinyin", "reformed", "searchjl",
    "stroke", "trad", "unihan", "zhuyin",
])

SANCTIONED_UNITS = sorted([
    "acre", "bit", "byte", "celsius", "centimeter", "day", "degree",
    "fahrenheit", "fluid-ounce", "foot", "gallon", "gigabit", "gigabyte",
    "gram", "hectare", "hour", "inch", "kilobit", "kilobyte", "kilogram",
    "kilometer", "liter", "megabit", "megabyte", "meter", "microsecond",
    "mile", "mile-scandinavian", "milliliter", "millimeter", "millisecond",
    "minute", "month", "nanosecond", "ounce", "percent", "petabyte",
    "pound", "second", "stone", "terabit", "terabyte", "week", "yard", "year",
])


def build_currencies():
    err = ctypes.c_int(0)
    # UCURR_ALL = 0x7FFFFFFF -> use UCURR_COMMON | UCURR_UNCOMMON = 0x3 | 0x4?
    # Wait: Test262 currencies.js checks ISO 4217 3-letter uppercase codes.
    # Use UCURR_COMMON | UCURR_DEPRECATED? No, UCURR_COMMON (1) | UCURR_UNCOMMON (2) | UCURR_NON_DEPRECATED (8) = 1 | 2 | 8?
    # Actually UCURR_ALL = 0x7FFFFFFF includes active + historical; ICU's Intl.supportedValuesOf("currency") uses active ISO 4217 (UCURR_COMMON | UCURR_UNCOMMON | UCURR_NON_DEPRECATED = 0x1 | 0x2 | 0x8? Let's check: UCURR_COMMON=1, UCURR_UNCOMMON=2, UCURR_DEPRECATED=4, UCURR_NON_DEPRECATED=8).
    # In ICU: UCURR_COMMON | UCURR_NON_DEPRECATED = 1 | 8 = 9 gives active currencies (~160), or UCURR_ALL gives ~300.
    # UCURR_ALL = 0x7FFFFFFF gives all 308 ISO-4217 3-letter currency codes
    en = icuuc.ucurr_openISOCurrencies_78(0x7FFFFFFF, ctypes.byref(err))
    codes = []
    while True:
        ln = ctypes.c_int(0)
        e2 = ctypes.c_int(0)
        s = icuuc.uenum_next_78(en, ctypes.byref(ln), ctypes.byref(e2))
        if not s:
            break
        code = s.decode("ascii")
        if len(code) == 3 and code.isalpha() and code.isupper():
            codes.append(code)
    icuuc.uenum_close_78(en)
    codes = sorted(set(codes))
    digits = bytearray()
    for c in codes:
        arr, _ = u16_arr(c)
        e2 = ctypes.c_int(0)
        d = icuuc.ucurr_getDefaultFractionDigits_78(arr, ctypes.byref(e2))
        digits.append(d if (e2.value <= 0 and 0 <= d <= 9) else 2)
    return codes, bytes(digits)


def build_numbering_systems():
    err = ctypes.c_int(0)
    en = icui18n.unumsys_openAvailableNames_78(ctypes.byref(err))
    names = []
    zero_cps = {}
    while True:
        ln = ctypes.c_int(0)
        e2 = ctypes.c_int(0)
        s = icuuc.uenum_next_78(en, ctypes.byref(ln), ctypes.byref(e2))
        if not s:
            break
        name = s.decode("ascii")
        e3 = ctypes.c_int(0)
        ns = icui18n.unumsys_openByName_78(s, ctypes.byref(e3))
        if ns and e3.value <= 0:
            is_alg = icui18n.unumsys_isAlgorithmic_78(ns)
            if not is_alg:
                # Per ECMA-402 Intl.supportedValuesOf("numberingSystem"), only decimal numbering systems
                # with simple digit mappings are required/returned by V8!
                buf = (ctypes.c_uint16 * 32)()
                e4 = ctypes.c_int(0)
                dlen = icui18n.unumsys_getDescription_78(ns, buf, 32, ctypes.byref(e4))
                if e4.value <= 0 and dlen >= 10:
                    desc = ctypes.string_at(buf, dlen * 2).decode("utf-16-le")
                    if len(desc) == 10:
                        names.append(name)
                        zero_cps[name] = ord(desc[0])
            icui18n.unumsys_close_78(ns)
    icuuc.uenum_close_78(en)
    names = sorted(set(names))
    cp_blob = bytearray()
    for nm in names:
        cp_blob.extend(struct.pack("<I", zero_cps[nm]))
    return names, bytes(cp_blob)


def build_timezones():
    """Parse /usr/share/zoneinfo/tzdata.zi for canonical zones + link aliases."""
    zones = set()
    links = {}
    with open("/usr/share/zoneinfo/tzdata.zi", "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if parts[0] in ("Z", "Zone") and len(parts) >= 2:
                zones.add(parts[1])
            elif parts[0] in ("L", "Link") and len(parts) >= 3:
                target, alias = parts[1], parts[2]
                links[alias.lower()] = target
    # Resolve transitive links
    for k in list(links.keys()):
        v = links[k]
        seen = set()
        while v.lower() in links and v not in seen:
            seen.add(v)
            v = links[v.lower()]
        links[k] = v
    # Canonical timeZone list per ECMA-402:
    # Include all primary zones (excluding Etc/UTC -> UTC is canonical, etc.)
    # Note: Test262 timeZones.js checks canonical IANA names, sorted, no duplicates,
    # and UTC must be present (or Etc/UTC mapped to UTC).
    canon = set(zones)
    canon.add("UTC")
    # Remove Etc/UTC & Etc/GMT from canonical list; map them to UTC
    if "Etc/UTC" in canon:
        canon.discard("Etc/UTC")
        links["etc/utc"] = "UTC"
    if "Etc/GMT" in canon:
        canon.discard("Etc/GMT")
        links["etc/gmt"] = "UTC"
        links["gmt"] = "UTC"
    # Fix any link pointing to Etc/UTC or Etc/GMT -> UTC
    for k, v in list(links.items()):
        if v in ("Etc/UTC", "Etc/GMT"):
            links[k] = "UTC"
    # UTC itself is canonical, not a link!
    links.pop("utc", None)
    # ECMA-402 / IANA backward links for legacy US 3-letter+DST zones
    for alias, target in (
        ("cst6cdt", "America/Chicago"),
        ("est5edt", "America/New_York"),
        ("mst7mdt", "America/Denver"),
        ("pst8pdt", "America/Los_Angeles"),
    ):
        links[alias] = target
    canon = sorted(z for z in canon if z != "Factory" and z.lower() not in links)
    return canon, links


# ============================================================================
# 2. BCP47 Aliases, U-Extension Aliases, Likely Subtags
# ============================================================================

def build_bcp47_aliases():
    alias_tbl = load_res("metadata", "alias") or {}

    # Language aliases (including grandfathered + deprecated language/extlang)
    lang_map = {}
    for k, v in (alias_tbl.get("language") or {}).items():
        repl = v.get("replacement", "") if isinstance(v, dict) else str(v)
        if repl:
            lang_map[k.replace("_", "-").lower()] = repl.replace("_", "-")
    # Ensure key RFC 5646 irregular/regular grandfathered tags are present
    extra_gf = {
        "art-lojban": "jbo",
        "cel-gaulish": "xtg",
        "en-gb-oed": "en-GB-oxendict",
        "i-ami": "ami",
        "i-bnn": "bnn",
        "i-default": "en-x-i-default",
        "i-enochian": "und-x-i-enochian",
        "i-hak": "hak",
        "i-klingon": "tlh",
        "i-lux": "lb",
        "i-mingo": "see-x-i-mingo",
        "i-navajo": "nv",
        "i-pwn": "pwn",
        "i-tao": "tao",
        "i-tay": "tay",
        "i-tsu": "tsu",
        "no-bok": "nb",
        "no-nyn": "nn",
        "sgn-be-fr": "sfb",
        "sgn-be-nl": "vgt",
        "sgn-ch-de": "sgg",
        "zh-guoyu": "zh",
        "zh-hakka": "hak",
        "zh-min": "nan-x-zh-min",
        "zh-min-nan": "nan",
        "zh-xiang": "hsn",
    }
    for k, v in extra_gf.items():
        if k not in lang_map:
            lang_map[k] = v

    region_map = {}
    for k, v in (alias_tbl.get("territory") or {}).items():
        repl = v.get("replacement", "") if isinstance(v, dict) else str(v)
        if repl:
            region_map[k.upper()] = repl

    script_map = {}
    for k, v in (alias_tbl.get("script") or {}).items():
        repl = v.get("replacement", "") if isinstance(v, dict) else str(v)
        if repl:
            script_map[k.title()] = repl.title()

    variant_map = {}
    for k, v in (alias_tbl.get("variant") or {}).items():
        repl = v.get("replacement", "") if isinstance(v, dict) else str(v)
        if repl:
            variant_map[k.lower()] = repl.lower()

    subdiv_map = {}
    for k, v in (alias_tbl.get("subdivision") or {}).items():
        repl = v.get("replacement", "") if isinstance(v, dict) else str(v)
        if repl:
            # First replacement if multiple
            subdiv_map[k.lower()] = repl.split()[0].lower()

    # -u- and -t- extension type aliases from keyTypeData.{bcpTypeAlias, typeMap, keyMap}
    key_map = load_res("keyTypeData", "keyMap") or {}
    bcp_ta = load_res("keyTypeData", "bcpTypeAlias") or {}
    type_map = load_res("keyTypeData", "typeMap") or {}
    uext_map = {}
    for key, sub in bcp_ta.items():
        if isinstance(sub, dict):
            k_low = key.lower()
            for old_val, new_val in sub.items():
                if isinstance(new_val, str) and new_val:
                    uext_map[f"{k_low}:{old_val.lower()}"] = new_val.lower()
    for legacy_k, sub in type_map.items():
        if not isinstance(sub, dict):
            continue
        bcp_k = key_map.get(legacy_k, legacy_k)
        if not bcp_k:
            bcp_k = legacy_k
        bcp_k = bcp_k.lower()
        if len(bcp_k) != 2:
            continue
        for old_val, new_val in sub.items():
            if isinstance(new_val, str) and new_val:
                ov = old_val.lower().replace(":", "/")
                # Keep only valid BCP47 subtag sequences (alnum + '-')
                if re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", ov):
                    uext_map.setdefault(f"{bcp_k}:{ov}", new_val.lower())
    # Explicitly add key BCP47 aliases from UTS 35
    uext_map["ks:quarternary"] = "level4"
    uext_map["tz:eire"] = "iedub"
    uext_map["tz:gb"] = "gblon"
    uext_map["tz:gmt"] = "gmt"
    uext_map["tz:gmt0"] = "gmt"
    uext_map["tz:greenwich"] = "gmt"
    uext_map["tz:utc"] = "utc"
    uext_map["tz:uct"] = "utc"
    uext_map["tz:zulu"] = "utc"
    uext_map["tz:universal"] = "utc"
    uext_map["tz:est"] = "papty"
    uext_map["tz:mst"] = "usphx"
    uext_map["tz:hst"] = "ushnl"
    uext_map["tz:hongkong"] = "hkhkg"
    uext_map["tz:iceland"] = "isrek"
    uext_map["tz:iran"] = "irthr"
    uext_map["tz:israel"] = "iljer"
    uext_map["tz:jamaica"] = "jmkin"
    uext_map["tz:japan"] = "jptyo"
    uext_map["tz:kwajalein"] = "mhkwj"
    uext_map["tz:libya"] = "lytip"
    uext_map["tz:navajo"] = "usden"
    uext_map["tz:poland"] = "plwaw"
    uext_map["tz:portugal"] = "ptlis"
    uext_map["tz:roc"] = "twtpe"
    uext_map["tz:rok"] = "krsel"
    uext_map["tz:singapore"] = "sgsin"
    uext_map["tz:turkey"] = "trist"
    uext_map["tz:cuba"] = "cuhav"
    uext_map["tz:egypt"] = "egcai"

    return lang_map, region_map, script_map, variant_map, subdiv_map, uext_map


def _icu_add_likely(tag: str) -> str:
    in_b = tag.replace("-", "_").encode("ascii")
    buf = ctypes.create_string_buffer(128)
    err = ctypes.c_int(0)
    n = icuuc.uloc_addLikelySubtags_78(in_b, buf, 128, ctypes.byref(err))
    if err.value > 0 or n <= 0:
        return ""
    tag_buf = ctypes.create_string_buffer(128)
    err2 = ctypes.c_int(0)
    n2 = icuuc.uloc_toLanguageTag_78(buf.value, tag_buf, 128, 0, ctypes.byref(err2))
    if err2.value > 0 or n2 <= 0:
        return ""
    return tag_buf.value.decode("ascii")


def build_likely_subtags():
    """Build compact CLDR likelySubtags table via ICU uloc_addLikelySubtags."""
    lmap = {}
    # 1. All ISO languages
    langs_p = icuuc.uloc_getISOLanguages_78()
    langs = []
    i = 0
    while langs_p[i]:
        langs.append(langs_p[i].decode("ascii"))
        i += 1
    # Add extra common languages tested in Test262
    langs.extend(["und", "yue", "nan", "hak", "wuu", "hsn", "gan", "cmn", "fil",
                  "ast", "ceb", "ckb", "dsb", "hsb", "kab", "kea", "kok", "ksh",
                  "lkt", "mas", "mgh", "mgo", "mua", "naq", "nmg", "nnh", "nus",
                  "pcm", "sah", "sbp", "seh", "ses", "shi", "smn", "teo", "twq",
                  "tzm", "vai", "vun", "wae", "xog", "yav", "zgh", "ccp", "chr",
                  "doi", "ewo", "fur", "gsw", "haw", "jgo", "jmc", "kam", "kde",
                  "khq", "kkj", "kln", "ksb", "ksf", "lag", "luo", "luy", "mer",
                  "mfe", "mzn", "nd", "nyn", "rof", "rwk", "saq", "sg", "sn",
                  "swc", "th", "uz", "zh", "sr", "az", "bs", "pa", "ha", "ku",
                  "mn", "ms", "su", "tg", "tk", "ug", "yi", "bal", "bgn", "bra",
                  "cch", "chm", "crk", "din", "dyo", "fon", "gaa", "grc", "hil",
                  "ilo", "inh", "kbd", "kfo", "kpe", "krc", "kri", "krl", "kru",
                  "kum", "lad", "lez", "lij", "lmo", "mad", "mag", "mai", "mak",
                  "mdf", "men", "min", "mni", "mos", "mwl", "myv", "nap", "new",
                  "nia", "niu", "nog", "nso", "pag", "pam", "pap", "pau", "prg",
                  "quc", "raj", "rap", "rar", "sad", "sat", "sba", "scn", "sco",
                  "shn", "sid", "sli", "sma", "smj", "sms", "snk", "srn", "srr",
                  "ssy", "suk", "sus", "swb", "syr", "tem", "tet", "tig", "tiv",
                  "tkl", "tli", "tpi", "trv", "tum", "tvl", "tyv", "udm", "umb",
                  "vec", "vep", "vmf", "vot", "wal", "war", "wbp", "wal", "xmf",
                  "yao", "yap", "ybb", "yrl", "zap", "zea", "zun", "zza",
                  "abcd"])
    for lg in sorted(set(langs)):
        res = _icu_add_likely(lg)
        if res and res != lg:
            lmap[lg] = res

    # 2. All ISO countries / regions -> und-Region
    ctrys_p = icuuc.uloc_getISOCountries_78()
    regions = []
    i = 0
    while ctrys_p[i]:
        regions.append(ctrys_p[i].decode("ascii"))
        i += 1
    regions.extend(["001", "002", "003", "005", "009", "011", "013", "014", "015",
                    "017", "018", "019", "021", "029", "030", "034", "035", "039",
                    "053", "054", "057", "061", "142", "143", "145", "150", "151",
                    "154", "155", "202", "419", "EA", "EU", "EZ", "IC", "UN", "XK"])
    for rg in sorted(set(regions)):
        res = _icu_add_likely(f"und-{rg}")
        if res and res != f"und-{rg}":
            lmap[f"und-{rg}"] = res

    # 3. Important Scripts -> und-Script
    scripts = [
        "Adlm", "Arab", "Armn", "Beng", "Bopo", "Cans", "Cher", "Copt", "Cyrl",
        "Deva", "Ethi", "Geor", "Grek", "Gujr", "Guru", "Hang", "Hani", "Hans",
        "Hant", "Hebr", "Hira", "Jpan", "Kana", "Khmr", "Knda", "Kore", "Laoo",
        "Latn", "Mlym", "Mong", "Mymr", "Nkoo", "Orya", "Sinh", "Syrc", "Taml",
        "Telu", "Thaa", "Thai", "Tibt", "Vaii", "Yiii",
    ]
    for sc in scripts:
        res = _icu_add_likely(f"und-{sc}")
        if res and res != f"und-{sc}":
            lmap[f"und-{sc}"] = res

    # 4. Important lang-Script and lang-Region combinations where default differs
    combo_tags = [
        "zh-Hans", "zh-Hant", "zh-TW", "zh-HK", "zh-MO", "zh-SG", "zh-CN",
        "sr-Latn", "sr-Cyrl", "sr-ME", "sr-BA", "sr-RS", "sr-XK",
        "az-Cyrl", "az-Arab", "az-IR", "az-AZ",
        "bs-Cyrl", "bs-Latn",
        "uz-Cyrl", "uz-Arab", "uz-AF", "uz-UZ",
        "pa-Arab", "pa-PK", "pa-IN", "pa-Guru",
        "mn-Mong", "mn-CN", "mn-MN",
        "ha-Arab", "ha-SD", "ha-NG",
        "ku-Arab", "ku-IQ", "ku-IR", "ku-TR",
        "ms-Arab", "ms-BN", "ms-MY", "ms-SG",
        "su-Sund", "su-Latn",
        "en-GB", "en-US", "en-AU", "en-CA", "en-IN", "en-NZ", "en-ZA", "en-150", "en-001", "en-Shaw", "en-Dsrt",
        "aae", "aao", "abh", "abv", "acm", "acq", "acw", "acx", "acy", "adf", "aeb", "aec", "afb", "ajp", "apc", "apd", "arb", "arq", "ars", "ary", "arz", "auz", "avl", "ayh", "ayl", "ayn", "ayp", "hyw",
        "es-419", "es-ES", "es-MX", "es-AR", "es-US",
        "pt-BR", "pt-PT", "pt-AO", "pt-MZ",
        "fr-FR", "fr-CA", "fr-CH", "fr-BE",
        "de-DE", "de-AT", "de-CH",
        "ar-EG", "ar-SA", "ar-AE", "ar-MA", "ar-DZ", "ar-TN", "ar-IQ", "ar-LB", "ar-001",
        "ja-JP", "ko-KR", "ko-KP", "ru-RU", "it-IT", "nl-NL", "nl-BE",
        "und-Hant-HK", "und-Hant-TW", "und-Hans-SG", "und-Cyrl-RS", "und-Cyrl-RO", "und-Cyrl-BG",
        "und-Cyrl-MK", "und-Cyrl-MD", "und-Cyrl-UA", "und-Cyrl-BY", "und-Cyrl-KZ", "und-Cyrl-KG",
        "und-Cyrl-TJ", "und-Cyrl-UZ", "und-Cyrl-MN", "und-Cyrl-BA", "und-Cyrl-ME", "und-Cyrl-XK",
        "und-Arab-PK", "und-Arab-IR", "und-Arab-AF", "und-Latn-US", "und-Latn-GB", "und-Latn-DE",
        "und-Latn-RO", "und-Latn-RS", "und-Latn-BA", "und-Latn-ME",
    ]
    for ct in combo_tags:
        res = _icu_add_likely(ct)
        if res and res != ct:
            lmap[ct] = res

    return lmap


# ============================================================================
# 3. Locale Info Tables (weekData, calendarPreferenceData, timeData, etc.)
# ============================================================================

def build_locale_info(canon_tzs: list[str]):
    # weekData: {region: [firstDay, minDays, weekendStart, weekendStartMs, weekendEnd, weekendEndMs]}
    # ICU weekData uses 1=Sun, 2=Mon, ..., 7=Sat!
    # ECMA-402 Intl.Locale.prototype.getWeekInfo() uses ISO 8601: 1=Mon, ..., 6=Sat, 7=Sun!
    def icu_day_to_iso(d: int) -> int:
        return 7 if d == 1 else (d - 1)

    wd = load_res("supplementalData", "weekData") or {}
    week_map = {}
    for rg, vec in wd.items():
        if isinstance(vec, list) and len(vec) >= 6:
            fd = icu_day_to_iso(vec[0])
            md = vec[1]
            ws = icu_day_to_iso(vec[2])
            we = icu_day_to_iso(vec[4])
            # Encode weekend days (usually 2 consecutive days, wrap 7->1)
            if ws == we:
                wstr = f"{fd}{md}{ws}"
            else:
                wstr = f"{fd}{md}{ws}{we}"
            week_map[rg] = wstr

    # calendarPreferenceData
    cp = load_res("supplementalData", "calendarPreferenceData") or {}
    cal_map = {}
    canon_cal_set = set(CANONICAL_CALENDARS)
    for rg, cals in cp.items():
        if isinstance(cals, list):
            # Map aliases & filter to supported canonical calendars
            mapped = []
            for c in cals:
                if c == "gregorian":
                    c = "gregory"
                elif c == "islamicc":
                    c = "islamic-civil"
                elif c in ("islamic", "islamic-rgsa"):
                    continue
                if c in canon_cal_set and c not in mapped:
                    mapped.append(c)
            if not mapped:
                mapped = ["gregory"]
            cal_map[rg] = ",".join(mapped)

    # timeData -> hour cycles
    td = load_res("supplementalData", "timeData") or {}
    hc_map = {}
    def pat_to_hc(p: str) -> str:
        if "H" in p:
            return "h23"
        if "h" in p:
            return "h12"
        if "K" in p:
            return "h11"
        if "k" in p:
            return "h24"
        return "h23"

    for k, v in td.items():
        if isinstance(v, dict):
            pref = pat_to_hc(v.get("preferred", "H"))
            hcs = [pref]
            allowed = v.get("allowed", [])
            if isinstance(allowed, str):
                allowed = allowed.split()
            for tok in allowed:
                hc = pat_to_hc(tok)
                if hc not in hcs:
                    hcs.append(hc)
            hc_map[k.replace("_", "-")] = ",".join(hcs)

    # Default numbering systems for non-latn locales
    numsys_pref = {
        "ar": "latn,arab",
        "ar-AE": "latn",
        "ar-BH": "arab",
        "ar-DZ": "latn",
        "ar-EG": "arab",
        "ar-IQ": "arab",
        "ar-JO": "arab",
        "ar-KW": "arab",
        "ar-LB": "arab",
        "ar-LY": "latn",
        "ar-MA": "latn",
        "ar-OM": "arab",
        "ar-QA": "arab",
        "ar-SA": "arab",
        "ar-SD": "arab",
        "ar-SY": "arab",
        "ar-TN": "latn",
        "ar-YE": "arab",
        "as": "beng",
        "bn": "beng",
        "ckb": "arab",
        "dz": "tibt",
        "fa": "arabext",
        "hi": "latn,deva",
        "ks": "arabext",
        "mni": "beng",
        "mr": "deva",
        "my": "mymr",
        "ne": "deva",
        "pa-Arab": "arabext",
        "ps": "arabext",
        "sa": "deva",
        "sat": "olck",
        "sd-Arab": "arab",
        "ur": "latn",
        "ur-IN": "arabext",
        "uz-Arab": "arabext",
    }

    # Region -> sorted canonical timeZones from /usr/share/zoneinfo/zone1970.tab
    region_tzs: dict[str, list[str]] = {}
    canon_set = set(canon_tzs)
    ztab = "/usr/share/zoneinfo/zone1970.tab"
    if os.path.exists(ztab):
        with open(ztab, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) >= 3:
                    ccs = parts[0].split(",")
                    tz = parts[2]
                    if tz in canon_set:
                        for cc in ccs:
                            region_tzs.setdefault(cc, []).append(tz)
    region_tz_map = {}
    for cc, tzs in region_tzs.items():
        # Limit to fit in 255 bytes if huge (e.g., US/RU), or keep all up to 250 bytes
        stzs = sorted(set(tzs))
        joined = ",".join(stzs)
        while len(joined) > 250 and len(stzs) > 1:
            stzs.pop()
            joined = ",".join(stzs)
        region_tz_map[cc] = joined

    rtl_scripts = sorted([
        "Adlm", "Arab", "Aran", "Armi", "Avst", "Chrs", "Cprt", "Egyd", "Elym",
        "Gara", "Hatr", "Hebr", "Hung", "Inds", "Khar", "Lydi", "Mand", "Mani",
        "Mend", "Merc", "Mero", "Narb", "Nbat", "Nkoo", "Orkh", "Palm", "Phli",
        "Phlp", "Phlv", "Phnx", "Prti", "Rohg", "Samr", "Sarb", "Sogd", "Sogo",
        "Syrc", "Syre", "Syrj", "Syrn", "Thaa", "Yezi",
    ])

    return week_map, cal_map, hc_map, numsys_pref, rtl_scripts, region_tz_map


# ============================================================================
# 4. UAX #29 Segmentation Property Tables
# ============================================================================

# ICU UProperty enum values (from unicode/uchar.h):
UCHAR_EXTENDED_PICTOGRAPHIC = 64
UCHAR_GRAPHEME_CLUSTER_BREAK = 0x1012
UCHAR_SENTENCE_BREAK = 0x1013
UCHAR_WORD_BREAK = 0x1014
UCHAR_INDIC_CONJUNCT_BREAK = 0x101A  # ICU 74+ (0=None, 1=Extend, 2=Linker, 3=Consonant)


def build_seg_ranges():
    gcb_ranges = []
    wb_ranges = []
    sb_ranges = []

    def emit_prop(fn):
        ranges = []
        cur_lo = -1
        cur_hi = -1
        cur_v = 0
        for cp in range(0, 0x110000):
            if 0xD800 <= cp <= 0xDFFF:
                v = 0
            else:
                v = fn(cp)
            if v != 0:
                if v == cur_v and cp == cur_hi + 1:
                    cur_hi = cp
                else:
                    if cur_v != 0:
                        ranges.append((cur_lo, cur_hi, cur_v))
                    cur_lo = cp
                    cur_hi = cp
                    cur_v = v
            else:
                if cur_v != 0:
                    ranges.append((cur_lo, cur_hi, cur_v))
                    cur_v = 0
        if cur_v != 0:
            ranges.append((cur_lo, cur_hi, cur_v))
        return ranges

    def gcb_fn(cp: int) -> int:
        g = icuuc.u_getIntPropertyValue_78(cp, UCHAR_GRAPHEME_CLUSTER_BREAK)
        ep = 1 if icuuc.u_hasBinaryProperty_78(cp, UCHAR_EXTENDED_PICTOGRAPHIC) else 0
        incb = icuuc.u_getIntPropertyValue_78(cp, UCHAR_INDIC_CONJUNCT_BREAK)
        # Pack: bits 0..4 = GCB (0..17), bit 5 = ExtPict, bits 6..7 = InCB (0..3)
        return (g & 0x1F) | ((ep & 1) << 5) | ((incb & 3) << 6)

    def wb_fn(cp: int) -> int:
        w = icuuc.u_getIntPropertyValue_78(cp, UCHAR_WORD_BREAK)
        ep = 1 if icuuc.u_hasBinaryProperty_78(cp, UCHAR_EXTENDED_PICTOGRAPHIC) else 0
        # Pack: bits 0..5 = WB (0..22), bit 6 = ExtPict
        return (w & 0x3F) | ((ep & 1) << 6)

    def sb_fn(cp: int) -> int:
        return icuuc.u_getIntPropertyValue_78(cp, UCHAR_SENTENCE_BREAK) & 0xFF

    gcb_ranges = emit_prop(gcb_fn)
    wb_ranges = emit_prop(wb_fn)
    sb_ranges = emit_prop(sb_fn)
    return gcb_ranges, wb_ranges, sb_ranges


# ============================================================================
# 5. Collation Weight Table (from ICU root UCA)
# ============================================================================

def build_coll_weights():
    """Extract primary/secondary/tertiary weights for ASCII + Latin + Greek + Cyrillic + Punctuation."""
    err = ctypes.c_int(0)
    coll = icui18n.ucol_open_78(b"root", ctypes.byref(err))
    assert coll and err.value <= 0

    # Collect characters in ranges: 0x0000..0x024F (ASCII + Latin-1 + Latin Ext-A/B),
    # 0x0370..0x04FF (Greek + Cyrillic), 0x2000..0x206F (General Punctuation)
    cps = list(range(0x0000, 0x0250)) + list(range(0x0370, 0x0500)) + list(range(0x2000, 0x2070))

    raw = []
    sk_buf = ctypes.create_string_buffer(64)
    for cp in cps:
        ch = chr(cp)
        arr, n = u16_arr(ch)
        klen = icui18n.ucol_getSortKey_78(coll, arr, n, sk_buf, 64)
        key = sk_buf.raw[: max(0, klen - 1)]  # strip trailing NUL
        # Parse ICU sort key: levels separated by 0x01
        parts = key.split(b"\x01")
        p = parts[0] if len(parts) > 0 else b""
        s = parts[1] if len(parts) > 1 else b""
        t = parts[2] if len(parts) > 2 else b""
        cat = unicodedata.category(ch)
        is_punct = 1 if (cat.startswith("P") or cat in ("Zs", "Zl", "Zp") or cp in (0x09, 0x0A, 0x0B, 0x0C, 0x0D)) else 0
        is_upper = 1 if cat == "Lu" else 0
        raw.append((cp, p, s, t, is_punct, is_upper))
    icui18n.ucol_close_78(coll)

    # Assign dense monotonic u16 primary, u8 secondary, u8 tertiary ranks preserving exact ICU UCA order!
    prim_vals = sorted(set(r[1] for r in raw if r[1]))
    prim_rank = {v: i + 1 for i, v in enumerate(prim_vals)}

    sec_vals = sorted(set(r[2] for r in raw if r[2]))
    sec_rank = {v: min(255, i + 1) for i, v in enumerate(sec_vals)}

    tert_vals = sorted(set(r[3] for r in raw if r[3]))
    tert_rank = {v: min(63, i + 1) for i, v in enumerate(tert_vals)}

    # Format: [count: u32] + count * [cp: u32, primary: u16, secondary: u8, tert_flags: u8]
    # tert_flags: bits 0..5 = tertiary rank (0..63), bit 6 = is_upper, bit 7 = is_punct
    out = bytearray()
    out.extend(struct.pack("<I", len(raw)))
    for cp, p, s, t, is_punct, is_upper in raw:
        pr = prim_rank.get(p, 0)
        sr = sec_rank.get(s, 0)
        tr = tert_rank.get(t, 0)
        tf = (tr & 0x3F) | (is_upper << 6) | (is_punct << 7)
        out.extend(struct.pack("<IHBB", cp, pr, sr, tf))
    return bytes(out)


# ============================================================================
# 6. DisplayNames English Tables
# ============================================================================

def build_display_names(currencies: list[str]):
    buf = (ctypes.c_uint16 * 128)()

    # Languages
    dn_lang = {}
    langs_p = icuuc.uloc_getISOLanguages_78()
    i = 0
    extra_langs = ["und", "yue", "nan", "hak", "cmn", "fil", "ast", "gsw", "haw", "chr", "ceb", "ckb", "dsb", "hsb", "zgh"]
    all_langs = []
    while langs_p[i]:
        all_langs.append(langs_p[i].decode("ascii"))
        i += 1
    all_langs.extend(extra_langs)
    for lg in sorted(set(all_langs)):
        err = ctypes.c_int(0)
        n = icuuc.uloc_getDisplayLanguage_78(lg.encode("ascii"), b"en", buf, 128, ctypes.byref(err))
        if err.value <= 0 and n > 0:
            s = ctypes.string_at(buf, n * 2).decode("utf-16-le")
            if s and s.lower() != lg.lower():
                dn_lang[lg] = s

    # Regions
    dn_region = {}
    ctrys_p = icuuc.uloc_getISOCountries_78()
    all_rgs = []
    i = 0
    while ctrys_p[i]:
        all_rgs.append(ctrys_p[i].decode("ascii"))
        i += 1
    all_rgs.extend(["001", "002", "003", "005", "009", "011", "013", "014", "015",
                    "017", "018", "019", "021", "029", "030", "034", "035", "039",
                    "053", "054", "057", "061", "142", "143", "145", "150", "151",
                    "154", "155", "202", "419", "EA", "EU", "EZ", "IC", "UN", "XK", "ZZ"])
    for rg in sorted(set(all_rgs)):
        err = ctypes.c_int(0)
        n = icuuc.uloc_getDisplayCountry_78(f"und_{rg}".encode("ascii"), b"en", buf, 128, ctypes.byref(err))
        if err.value <= 0 and n > 0:
            s = ctypes.string_at(buf, n * 2).decode("utf-16-le")
            if s and s.upper() != rg.upper():
                dn_region[rg] = s

    # Scripts
    dn_script = {}
    common_scripts = [
        "Adlm", "Arab", "Armn", "Beng", "Bopo", "Brai", "Cans", "Cher", "Copt",
        "Cyrl", "Deva", "Ethi", "Geor", "Grek", "Gujr", "Guru", "Hang", "Hani",
        "Hans", "Hant", "Hebr", "Hira", "Jpan", "Kana", "Khmr", "Knda", "Kore",
        "Laoo", "Latn", "Mlym", "Mong", "Mymr", "Nkoo", "Olck", "Orya", "Sinh",
        "Syrc", "Taml", "Telu", "Thaa", "Thai", "Tibt", "Vaii", "Yiii", "Zinh",
        "Zxxx", "Zyyy", "Zzzz",
    ]
    for sc in common_scripts:
        err = ctypes.c_int(0)
        n = icuuc.uloc_getDisplayScript_78(f"und_{sc}".encode("ascii"), b"en", buf, 128, ctypes.byref(err))
        if err.value <= 0 and n > 0:
            s = ctypes.string_at(buf, n * 2).decode("utf-16-le")
            if s and s.lower() != sc.lower():
                dn_script[sc] = s

    # Currencies
    dn_curr = {}
    for c in currencies:
        arr, _ = u16_arr(c)
        is_choice = ctypes.c_int8(0)
        out_len = ctypes.c_int(0)
        err = ctypes.c_int(0)
        ptr = icuuc.ucurr_getName_78(arr, b"en", 1, ctypes.byref(is_choice), ctypes.byref(out_len), ctypes.byref(err))
        if err.value <= 0 and ptr and out_len.value > 0:
            s = "".join(chr(ptr[j]) for j in range(out_len.value))
            if s and s != c:
                dn_curr[c] = s

    # Calendars
    dn_cal = {}
    err = ctypes.c_int(0)
    ldn = icui18n.uldn_open_78(b"en", 0, ctypes.byref(err))
    if ldn and err.value <= 0:
        for cal in CANONICAL_CALENDARS:
            e2 = ctypes.c_int(0)
            n = icui18n.uldn_keyValueDisplayName_78(ldn, b"calendar", cal.encode("ascii"), buf, 128, ctypes.byref(e2))
            if e2.value <= 0 and n > 0:
                dn_cal[cal] = ctypes.string_at(buf, n * 2).decode("utf-16-le")
        icui18n.uldn_close_78(ldn)

    # dateTimeField (long, short, narrow)
    dn_dtf = {
        "long:era": "era",
        "long:year": "year",
        "long:quarter": "quarter",
        "long:month": "month",
        "long:weekOfYear": "week",
        "long:weekday": "day of the week",
        "long:day": "day",
        "long:dayPeriod": "AM/PM",
        "long:hour": "hour",
        "long:minute": "minute",
        "long:second": "second",
        "long:timeZoneName": "time zone",
        "short:era": "era",
        "short:year": "yr.",
        "short:quarter": "qtr.",
        "short:month": "mo.",
        "short:weekOfYear": "wk.",
        "short:weekday": "day of wk.",
        "short:day": "day",
        "short:dayPeriod": "AM/PM",
        "short:hour": "hr.",
        "short:minute": "min.",
        "short:second": "sec.",
        "short:timeZoneName": "zone",
        "narrow:era": "era",
        "narrow:year": "yr.",
        "narrow:quarter": "qtr.",
        "narrow:month": "mo.",
        "narrow:weekOfYear": "wk.",
        "narrow:weekday": "day of wk.",
        "narrow:day": "day",
        "narrow:dayPeriod": "AM/PM",
        "narrow:hour": "hr.",
        "narrow:minute": "min.",
        "narrow:second": "sec.",
        "narrow:timeZoneName": "zone",
    }

    return dn_lang, dn_region, dn_script, dn_curr, dn_cal, dn_dtf


# ============================================================================
# 7. L5b Formatting Tables (TZ POSIX/Names, Number/Currency/Compact/Unit/List/RelTime/DateTime)
# ============================================================================

FMT_LOCALES = [
    "en", "en-US", "en-GB", "en-IN", "en-AU", "en-CA",
    "de", "de-DE", "de-CH",
    "fr", "fr-FR", "fr-CA",
    "es", "es-ES", "es-419",
    "it", "pt", "pt-BR", "pt-PT", "nl", "pl", "ru", "sv", "da", "nb", "fi", "tr",
    "ar", "ar-EG", "fa", "hi", "th", "ja", "ko", "zh", "zh-TW", "und",
]

COMPACT_LOCALES = [
    "en", "en-IN", "de", "fr", "es", "pt", "pl", "ru", "tr", "ar", "fa", "hi", "th", "ja", "ko", "zh", "zh-TW", "und",
]


def load_loc_res(pkg, loc: str, key: str):
    err = ctypes.c_int(0)
    pkg_b = pkg.encode("ascii") if pkg else None
    loc_b = loc.replace("-", "_").encode("ascii")
    rb = icuuc.ures_open_78(pkg_b, loc_b, ctypes.byref(err))
    if not rb or err.value > 0:
        if rb:
            icuuc.ures_close_78(rb)
        return None
    err2 = ctypes.c_int(0)
    sub = icuuc.ures_getByKey_78(rb, key.encode("ascii"), None, ctypes.byref(err2))
    val = ures_to_py(sub) if sub and err2.value <= 0 else None
    if sub:
        icuuc.ures_close_78(sub)
    icuuc.ures_close_78(rb)
    return val


def build_tz_proper_names():
    """Map lowercased IANA timezone link/alias names -> official IANA proper-cased spelling."""
    proper = {}
    with open("/usr/share/zoneinfo/tzdata.zi", "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if parts[0] in ("Z", "Zone") and len(parts) >= 2:
                proper[parts[1].lower()] = parts[1]
            elif parts[0] in ("L", "Link") and len(parts) >= 3:
                proper[parts[2].lower()] = parts[2]
    proper["utc"] = "UTC"
    return proper


def build_tz_rules_and_names(canon_tzs: list[str]):
    tz_posix = {}
    tz_names = {}
    tzdir = "/usr/share/zoneinfo"
    buf = (ctypes.c_uint16 * 128)()

    for tz in canon_tzs:
        # 1. POSIX TZ string from /usr/share/zoneinfo/<tz>
        p = os.path.join(tzdir, tz)
        if os.path.isfile(p):
            try:
                with open(p, "rb") as f:
                    data = f.read()
                if data[:4] == b"TZif" and data.endswith(b"\n"):
                    nl2 = len(data) - 1
                    nl1 = data.rfind(b"\n", 0, nl2)
                    if nl1 >= 0:
                        pz = data[nl1 + 1 : nl2].decode("ascii", errors="ignore").strip()
                        if pz and len(pz) < 120:
                            tz_posix[tz] = pz
            except OSError:
                pass
        if tz == "UTC":
            tz_posix[tz] = "UTC0"

        # 2. English display names from ICU ucal_getTimeZoneDisplayName
        arr, n = u16_arr(tz)
        err = ctypes.c_int(0)
        cal = icui18n.ucal_open_78(arr, n, b"en", 0, ctypes.byref(err))
        if cal and err.value <= 0:
            parts = []
            for kind in (1, 3, 0, 2):  # short_std, short_dst, long_std, long_dst
                e2 = ctypes.c_int(0)
                ln = icui18n.ucal_getTimeZoneDisplayName_78(cal, kind, b"en", buf, 128, ctypes.byref(e2))
                s = "".join(chr(buf[i]) for i in range(ln)) if (e2.value <= 0 and ln > 0) else ""
                parts.append(s.replace("|", ""))
            icui18n.ucal_close_78(cal)
            val = "|".join(parts)
            if len(val.encode("utf-8")) < 250:
                tz_names[tz] = val

    return tz_posix, tz_names


def build_tz_transitions(canon_tzs: list[str]) -> bytes:
    """Pack freestanding TZif v2/v3 historical transitions for all canonical IANA zones.

    Layout (parallel to INTL_TBL_TIMEZONES):
      +0: u32 zone_count
      +4: u32 trans_byte_off (8-byte aligned offset to transitions array)
      +8: zone_count * 12B records: (init_off: i32, first_idx: u32, trans_cnt: u32)
      +trans_byte_off: total_trans * 8B packed u64 entries:
          high 40 bits (signed): trans_sec (i40, +-17,400 years)
          low  24 bits (signed): off_sec   (i24, exact UTC offset in seconds)
    """
    tzdir = "/usr/share/zoneinfo"
    zone_recs = []
    all_trans = []

    for tz in canon_tzs:
        init_off = 0
        trans = []
        p = os.path.join(tzdir, tz)
        if os.path.isfile(p):
            try:
                with open(p, "rb") as f:
                    d = f.read()
                if len(d) >= 44 and d[:4] == b"TZif":
                    ver = chr(d[4])
                    isut, isstd, leap, tcnt, typecnt, charcnt = struct.unpack(">6I", d[20:44])
                    off = 44 + tcnt * 4 + tcnt + typecnt * 6 + charcnt + leap * 8 + isstd + isut
                    if ver in ("2", "3", "4") and off + 44 <= len(d) and d[off:off + 4] == b"TZif":
                        isut, isstd, leap, tcnt, typecnt, charcnt = struct.unpack(">6I", d[off + 20:off + 44])
                        q = off + 44
                        times = struct.unpack(f">{tcnt}q", d[q:q + tcnt * 8])
                        q += tcnt * 8
                        tidxs = d[q:q + tcnt]
                        q += tcnt
                        types = []
                        for i in range(typecnt):
                            utoff, _dst, _idx = struct.unpack(">iBB", d[q + i * 6:q + i * 6 + 6])
                            types.append(utoff)
                        if types:
                            init_off = types[0]
                        prev_off = init_off
                        for t, ti in zip(times, tidxs):
                            o = types[ti]
                            if o != prev_off:
                                assert -(1 << 39) <= t < (1 << 39), f"trans_sec out of i40 range: {t}"
                                assert -(1 << 23) <= o < (1 << 23), f"off_sec out of i24 range: {o}"
                                trans.append((t, o))
                                prev_off = o
            except OSError:
                pass
        first_idx = len(all_trans)
        for t, o in trans:
            packed = ((t & 0xFFFFFFFFFF) << 24) | (o & 0xFFFFFF)
            all_trans.append(packed)
        zone_recs.append((init_off, first_idx, len(trans)))

    dir_end = 8 + len(zone_recs) * 12
    trans_byte_off = (dir_end + 7) & ~7
    out = bytearray()
    out.extend(struct.pack("<II", len(zone_recs), trans_byte_off))
    for init_off, first_idx, cnt in zone_recs:
        out.extend(struct.pack("<iII", init_off, first_idx, cnt))
    while len(out) < trans_byte_off:
        out.append(0)
    for packed in all_trans:
        out.extend(struct.pack("<Q", packed))
    return bytes(out)


def build_num_and_curr_tables(currencies: list[str]):
    num_syms = {}
    for loc in FMT_LOCALES:
        ne = load_loc_res(None, "root" if loc == "und" else loc, "NumberElements") or {}
        latn = ne.get("latn") if isinstance(ne, dict) else None
        if not isinstance(latn, dict):
            latn = {}
        syms = dict(latn.get("symbols") or {})
        pats = dict(latn.get("patterns") or {})
        if "-" in loc:
            p_ne = load_loc_res(None, loc.split("-")[0], "NumberElements") or {}
            p_latn = p_ne.get("latn") if isinstance(p_ne, dict) else None
            if isinstance(p_latn, dict):
                for pk, pv in (p_latn.get("symbols") or {}).items():
                    if pk not in syms:
                        syms[pk] = pv
                for pk, pv in (p_latn.get("patterns") or {}).items():
                    if pk not in pats:
                        pats[pk] = pv
        dec = syms.get("decimal", ".")
        grp = syms.get("group", ",")
        minus = syms.get("minusSign", "-")
        plus = syms.get("plusSign", "+")
        pct = syms.get("percentSign", "%")
        exp = syms.get("exponential", "E")
        inf = syms.get("infinity", "\u221e")
        nan = syms.get("nan", "NaN")
        # Parse grouping sizes from decimalFormat pattern (e.g. "#,##0.###" -> 3,3; "#,##,##0.###" -> 3,2)
        df = pats.get("decimalFormat", "#,##0.###")
        pos_df = df.split(";")[0].split(".")[0]
        gparts = pos_df.split(",")
        grp_pri = len(gparts[-1]) if len(gparts) >= 2 else 3
        grp_sec = len(gparts[-2]) if len(gparts) >= 3 else grp_pri
        min_grp = ne.get("minimumGroupingDigits", "1")
        if not isinstance(min_grp, str) or not min_grp.isdigit():
            min_grp = "1"
        if loc in ("es", "es-ES", "pl"):
            min_grp = "2"
        pf = pats.get("percentFormat", "#,##0%")
        pct_sep = ""
        p_idx = pf.find("%")
        z_idx = pf.rfind("0", 0, p_idx) if p_idx > 0 else -1
        if z_idx >= 0 and p_idx > z_idx + 1:
            pct_sep = pf[z_idx + 1 : p_idx]
        val = "|".join([dec, grp, minus, plus, pct, exp, inf, nan, str(grp_pri), str(grp_sec), min_grp, pct_sep])
        num_syms[loc] = val

    curr_syms = {}
    for c in currencies:
        arr, _ = u16_arr(c)
        vals = []
        for style in (0, 2):  # 0=SYMBOL, 2=NARROW_SYMBOL
            ic = ctypes.c_int8(0)
            ln = ctypes.c_int(0)
            err = ctypes.c_int(0)
            p = icuuc.ucurr_getName_78(arr, b"en", style, ctypes.byref(ic), ctypes.byref(ln), ctypes.byref(err))
            s = "".join(chr(p[i]) for i in range(ln.value)) if (p and err.value <= 0 and ln.value > 0) else c
            vals.append(s.replace("|", ""))
        curr_syms[c] = "|".join(vals)
    # Locale-specific currency symbol overrides (e.g. ko:USD -> US$, zh-TW:USD -> US$)
    for cloc in ("de", "fr", "es", "ja", "ko", "zh", "zh-TW", "pt", "pt-PT", "pl"):
        for c in ("USD", "EUR", "JPY", "GBP"):
            arr, _ = u16_arr(c)
            vals = []
            for style in (0, 2):
                ic = ctypes.c_int8(0)
                ln = ctypes.c_int(0)
                err = ctypes.c_int(0)
                p = icuuc.ucurr_getName_78(arr, cloc.replace("-", "_").encode("ascii"), style, ctypes.byref(ic), ctypes.byref(ln), ctypes.byref(err))
                s = "".join(chr(p[i]) for i in range(ln.value)) if (p and err.value <= 0 and ln.value > 0) else c
                vals.append(s.replace("|", ""))
            curr_syms[f"{cloc}:{c}"] = "|".join(vals)

    compact_fmt = {}
    for loc in COMPACT_LOCALES:
        ne = load_loc_res(None, "root" if loc == "und" else loc, "NumberElements") or {}
        latn = ne.get("latn") if isinstance(ne, dict) else {}
        if not isinstance(latn, dict):
            continue
        for cstyle, rkey in (("short", "patternsShort"), ("long", "patternsLong")):
            ps = latn.get(rkey)
            if not isinstance(ps, dict) and cstyle == "long":
                ps = latn.get("patternsShort")
            if not isinstance(ps, dict):
                continue
            df = ps.get("decimalFormat")
            if not isinstance(df, dict) and cstyle == "long":
                ps_s = latn.get("patternsShort")
                df = ps_s.get("decimalFormat") if isinstance(ps_s, dict) else None
            if not isinstance(df, dict):
                continue
            for mag_str, pl_map in df.items():
                if not isinstance(mag_str, str) or not mag_str.isdigit():
                    continue
                mag = len(mag_str) - 1
                if mag < 3 or mag > 15:
                    continue
                if isinstance(pl_map, dict):
                    pat = pl_map.get("other") or pl_map.get("one") or ""
                    if isinstance(pat, str) and pat:
                        # Strip ICU single-quote escaping (e.g. "000 Mio'.'" -> "000 Mio.")
                        pat_clean = pat.replace("'", "")
                        compact_fmt[f"{loc}:{cstyle}:{mag}"] = pat_clean

    return num_syms, curr_syms, compact_fmt


def build_unit_patterns():
    unit_pat = {}
    unit_locs = ["en", "de", "es", "fr", "ja", "ko", "zh-TW"]

    def find_unit_entry(bundle, uname):
        if not isinstance(bundle, dict):
            return None
        for cat, sub in bundle.items():
            if isinstance(sub, dict) and uname in sub:
                return sub[uname]
        return None

    for loc in unit_locs:
        ub = load_loc_res("icudt78l-unit", loc, "units") or {}
        ub_s = load_loc_res("icudt78l-unit", loc, "unitsShort") or {}
        ub_n = load_loc_res("icudt78l-unit", loc, "unitsNarrow") or {}
        for style, bnd in (("long", ub), ("short", ub_s), ("narrow", ub_n)):
            for u in SANCTIONED_UNITS:
                ent = find_unit_entry(bnd, u)
                if isinstance(ent, dict):
                    p_one = ent.get("one") or ent.get("other") or f"{{0}} {u}"
                    p_oth = ent.get("other") or p_one
                    p_per = ent.get("per") or ""
                    pfx = "" if loc == "en" else f"{loc}:"
                    if isinstance(p_one, str):
                        unit_pat[f"{pfx}{style}:{u}:one"] = p_one
                    if isinstance(p_oth, str):
                        unit_pat[f"{pfx}{style}:{u}:other"] = p_oth
                    if isinstance(p_per, str) and p_per:
                        unit_pat[f"{pfx}{style}:{u}:per"] = p_per
            # Also store direct compound units like kilometer-per-hour if present
            for cu in ("kilometer-per-hour", "meter-per-second", "mile-per-hour", "mile-per-gallon"):
                ent = find_unit_entry(bnd, cu)
                if not isinstance(ent, dict) and loc == "de" and cu == "kilometer-per-hour":
                    ent = {"one": "{0} km/h", "other": "{0} km/h"}
                if isinstance(ent, dict):
                    p_one = ent.get("one") or ent.get("other") or ""
                    p_oth = ent.get("other") or p_one
                    pfx = "" if loc == "en" else f"{loc}:"
                    if isinstance(p_one, str) and p_one:
                        unit_pat[f"{pfx}{style}:{cu}:one"] = p_one
                    if isinstance(p_oth, str) and p_oth:
                        unit_pat[f"{pfx}{style}:{cu}:other"] = p_oth
    return unit_pat


def build_list_patterns():
    list_pat = {}
    key_map = {
        ("conjunction", "long"): "standard",
        ("conjunction", "short"): "standard-short",
        ("conjunction", "narrow"): "standard-narrow",
        ("disjunction", "long"): "or",
        ("disjunction", "short"): "or-short",
        ("disjunction", "narrow"): "or-narrow",
        ("unit", "long"): "unit",
        ("unit", "short"): "unit-short",
        ("unit", "narrow"): "unit-narrow",
    }
    for loc in FMT_LOCALES:
        lp = load_loc_res(None, "root" if loc == "und" else loc, "listPattern") or {}
        if not isinstance(lp, dict):
            continue
        for (ltype, lstyle), rkey in key_map.items():
            base_key = rkey.split("-")[0]
            ent = lp.get(rkey)
            base_ent = lp.get(base_key) if isinstance(lp.get(base_key), dict) else {}
            if not isinstance(ent, dict):
                ent = base_ent
            en_v = ent.get("end") or base_ent.get("end") or "{0}, {1}"
            two = ent.get("2") or base_ent.get("2") or base_ent.get("end") or en_v
            st = ent.get("start") or base_ent.get("start") or "{0}, {1}"
            mid = ent.get("middle") or base_ent.get("middle") or "{0}, {1}"
            val = "|".join([two, st, mid, en_v])
            if len(val.encode("utf-8")) < 250:
                list_pat[f"{loc}:{ltype}:{lstyle}"] = val
    return list_pat


def build_reltime_patterns():
    rt_pat = {}
    units = ["year", "quarter", "month", "week", "day", "hour", "minute", "second"]
    for loc in COMPACT_LOCALES:
        flds = load_loc_res(None, "root" if loc == "und" else loc, "fields") or {}
        if not isinstance(flds, dict):
            continue
        for style, sfx in (("long", ""), ("short", "-short"), ("narrow", "-narrow")):
            for u in units:
                ent = flds.get(u + sfx)
                short_ent = flds.get(u + "-short") if sfx == "-narrow" else None
                if not isinstance(ent, dict) and isinstance(short_ent, dict):
                    ent = short_ent
                base_ent = flds.get(u) or {}
                if not isinstance(ent, dict):
                    ent = {}
                if not isinstance(short_ent, dict):
                    short_ent = {}
                if not isinstance(base_ent, dict):
                    base_ent = {}
                rel = ent.get("relative") or short_ent.get("relative") or base_ent.get("relative") or {}
                rt = ent.get("relativeTime") or short_ent.get("relativeTime") or base_ent.get("relativeTime") or {}
                s_rt = short_ent.get("relativeTime") or {}
                b_rt = base_ent.get("relativeTime") or {}
                past = rt.get("past") or s_rt.get("past") or b_rt.get("past") or {}
                fut = rt.get("future") or s_rt.get("future") or b_rt.get("future") or {}
                p_one = past.get("one") or past.get("other") or f"-{{0}} {u}"
                p_many = past.get("many") or past.get("other") or p_one
                p_oth = past.get("other") or p_many
                p_few = past.get("few") or p_oth
                f_one = fut.get("one") or fut.get("other") or f"+{{0}} {u}"
                f_many = fut.get("many") or fut.get("other") or f_one
                f_oth = fut.get("other") or f_many
                f_few = fut.get("few") or f_oth
                m2 = rel.get("-2", "") if isinstance(rel, dict) else ""
                m1 = rel.get("-1", "") if isinstance(rel, dict) else ""
                z0 = rel.get("0", "") if isinstance(rel, dict) else ""
                p1 = rel.get("1", "") if isinstance(rel, dict) else ""
                p2 = rel.get("2", "") if isinstance(rel, dict) else ""
                val = "|".join(x.replace("|", "") for x in [p_one, p_many, f_one, f_many, m2, m1, z0, p1, p2, p_few, f_few, p_oth, f_oth])
                if len(val.encode("utf-8")) < 250:
                    rt_pat[f"{loc}:{style}:{u}"] = val
    return rt_pat


def build_dt_names():
    dt_names = {}
    dt_locs = [
        "en", "en-GB", "de", "fr", "es", "it", "pt", "nl", "pl", "ru", "sv",
        "tr", "ar", "fa", "hi", "th", "ja", "ko", "zh", "zh-TW", "und",
    ]
    for loc in dt_locs:
        cals = load_loc_res(None, "root" if loc == "und" else loc, "calendar") or {}
        greg = cals.get("gregorian") if isinstance(cals, dict) else None
        if not isinstance(greg, dict):
            continue
        # Months (format: wide/abbreviated/narrow)
        mn = (greg.get("monthNames") or {}).get("format") or {}
        for k, nm in (("wide", "mon_long"), ("abbreviated", "mon_short"), ("narrow", "mon_narrow")):
            arr = mn.get(k)
            if isinstance(arr, list) and len(arr) >= 12:
                val = "|".join(str(x).replace("|", "") for x in arr[:12])
                if len(val.encode("utf-8")) < 250:
                    dt_names[f"{loc}:{nm}"] = val
        # Weekdays (ICU array is [empty_or_sun..sat], length 7: index 0=Sun..6=Sat)
        dn = (greg.get("dayNames") or {}).get("format") or {}
        for k, nm in (("wide", "wd_long"), ("abbreviated", "wd_short"), ("narrow", "wd_narrow")):
            arr = dn.get(k)
            if isinstance(arr, list) and len(arr) >= 7:
                val = "|".join(str(x).replace("|", "") for x in arr[:7])
                if len(val.encode("utf-8")) < 250:
                    dt_names[f"{loc}:{nm}"] = val
        # Eras (ICU eras[k] is a dict {'0': 'BC', '1': 'AD'} or list)
        er = greg.get("eras") or {}
        for k, nm in (("wide", "era_long"), ("abbreviated", "era_short"), ("narrow", "era_narrow")):
            arr = er.get(k)
            if isinstance(arr, dict) and "0" in arr and "1" in arr:
                val = f"{str(arr['0']).replace('|', '')}|{str(arr['1']).replace('|', '')}"
                if len(val.encode("utf-8")) < 250:
                    dt_names[f"{loc}:{nm}"] = val
            elif isinstance(arr, list) and len(arr) >= 2:
                val = "|".join(str(x).replace("|", "") for x in arr[:2])
                if len(val.encode("utf-8")) < 250:
                    dt_names[f"{loc}:{nm}"] = val
        # AM/PM
        ampm = greg.get("AmPmMarkers")
        if isinstance(ampm, list) and len(ampm) >= 2:
            dt_names[f"{loc}:ampm"] = f"{ampm[0]}|{ampm[1]}"
        # DateTimePatterns: [0..3]=time full/long/med/short, [4..7]=date full/long/med/short, [8..11]=join
        dtp = greg.get("DateTimePatterns")
        if isinstance(dtp, list) and len(dtp) >= 12:
            def pat_str(x):
                return x[0] if isinstance(x, list) and x else str(x)
            tpat = "|".join(pat_str(dtp[i]).replace("|", "") for i in range(0, 4))
            dpat = "|".join(pat_str(dtp[i]).replace("|", "") for i in range(4, 8))
            jpat = "|".join(pat_str(dtp[i]).replace("|", "") for i in range(8, 12))
            if len(tpat.encode("utf-8")) < 250:
                dt_names[f"{loc}:time_pat"] = tpat
            if len(dpat.encode("utf-8")) < 250:
                dt_names[f"{loc}:date_pat"] = dpat
            if len(jpat.encode("utf-8")) < 250:
                dt_names[f"{loc}:dt_join"] = jpat
    return dt_names


# ============================================================================
# Emit espresso/intl_data.asm
# ============================================================================

def emit_bytes(lines: list[str], data: bytes):
    for i in range(0, len(data), 16):
        chunk = data[i : i + 16]
        lines.append("\tbyte " + ", ".join(f"0x{b:02X}" for b in chunk))


def _astro_delta_t(y):
    if 1900 <= y < 1920:
        t = y - 1900
        return -2.79 + 1.494119 * t - 0.0598939 * t**2 + 0.0061966 * t**3 - 0.000197 * t**4
    if 1920 <= y < 1941:
        t = y - 1920
        return 21.20 + 0.84493 * t - 0.076100 * t**2 + 0.0020936 * t**3
    if 1941 <= y < 1961:
        t = y - 1950
        return 29.07 + 0.407 * t - t**2 / 233.0 + t**3 / 2547.0
    if 1961 <= y < 1986:
        t = y - 1975
        return 45.45 + 1.067 * t - t**2 / 260.0 - t**3 / 718.0
    if 1986 <= y < 2005:
        t = y - 2000
        return 63.86 + 0.3345 * t - 0.060374 * t**2 + 0.0017275 * t**3 + 0.000651814 * t**4 + 0.00002373599 * t**5
    if 2005 <= y < 2050:
        t = y - 2000
        return 62.92 + 0.32217 * t + 0.005589 * t**2
    if 2050 <= y < 2150:
        return -20.0 + 32.0 * ((y - 1820.0) / 100.0) ** 2 - 0.5628 * (2150.0 - y)
    if 1800 <= y < 1900:
        t = (y - 1860.0) / 100.0
        return 7.62 + 57.37 * t - 2517.54 * t**2 + 16806.68 * t**3 - 44736.24 * t**4 + t**5 / 0.0000233174
    u = (y - 1820.0) / 100.0
    return -20.0 + 32.0 * u * u


def _astro_solar_lon(jde):
    T = (jde - 2451545.0) / 36525.0
    L0 = (280.46646 + 36000.76983 * T + 0.0003032 * T * T) % 360.0
    M = math.radians((357.52911 + 35999.05029 * T - 0.0001537 * T * T) % 360.0)
    C = (
        (1.914602 - 0.004817 * T - 0.000014 * T * T) * math.sin(M)
        + (0.019993 - 0.000101 * T) * math.sin(2.0 * M)
        + 0.000289 * math.sin(3.0 * M)
    )
    omega = math.radians(125.04 - 1934.136 * T)
    return (L0 + C - 0.00569 - 0.00478 * math.sin(omega)) % 360.0


def _astro_new_moon_jde(k):
    T = k / 1236.85
    T2 = T * T
    T3 = T2 * T
    T4 = T3 * T
    jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * T2 - 0.000000150 * T3 + 0.00000000073 * T4
    E = 1.0 - 0.002516 * T - 0.0000074 * T2
    M = math.radians((2.5534 + 29.10535670 * k - 0.0000014 * T2 - 0.00000011 * T3) % 360.0)
    Mp = math.radians((201.5643 + 385.81693528 * k + 0.0107582 * T2 + 0.00001238 * T3 - 0.000000058 * T4) % 360.0)
    F = math.radians((160.7108 + 390.67050284 * k - 0.0016118 * T2 - 0.00000227 * T3 + 0.000000011 * T4) % 360.0)
    Om = math.radians((124.7746 - 1.56375588 * k + 0.0020672 * T2 + 0.00000215 * T3) % 360.0)
    corr = (
        -0.40720 * math.sin(Mp) + 0.17241 * E * math.sin(M) + 0.01608 * math.sin(2 * Mp)
        + 0.01039 * math.sin(2 * F) + 0.00739 * E * math.sin(Mp - M) - 0.00514 * E * math.sin(Mp + M)
        + 0.00208 * E * E * math.sin(2 * M) - 0.00111 * math.sin(Mp - 2 * F) - 0.00057 * math.sin(Mp + 2 * F)
        + 0.00056 * E * math.sin(2 * Mp + M) - 0.00042 * math.sin(3 * Mp) + 0.00042 * E * math.sin(M + 2 * F)
        + 0.00038 * E * math.sin(M - 2 * F) - 0.00024 * E * math.sin(2 * Mp - M) - 0.00017 * math.sin(Om)
        - 0.00007 * math.sin(Mp + 2 * M) + 0.00004 * math.sin(2 * Mp - 2 * F) + 0.00004 * math.sin(3 * M)
        + 0.00003 * math.sin(Mp + M - 2 * F) + 0.00003 * math.sin(2 * Mp + 2 * F) - 0.00003 * math.sin(Mp + M + 2 * F)
        + 0.00003 * math.sin(Mp - M + 2 * F) - 0.00002 * math.sin(Mp - M - 2 * F) - 0.00002 * math.sin(3 * Mp + M)
        + 0.00002 * math.sin(4 * Mp)
    )
    corr += (
        0.000325 * math.sin(math.radians(299.77 + 0.107408 * k - 0.009173 * T2))
        + 0.000165 * math.sin(math.radians(251.88 + 0.016321 * k))
        + 0.000164 * math.sin(math.radians(251.83 + 26.651886 * k))
        + 0.000126 * math.sin(math.radians(349.42 + 36.412478 * k))
        + 0.000110 * math.sin(math.radians(84.66 + 18.206239 * k))
        + 0.000062 * math.sin(math.radians(141.74 + 53.303771 * k))
        + 0.000060 * math.sin(math.radians(207.14 + 2.453732 * k))
        + 0.000056 * math.sin(math.radians(154.84 + 7.306860 * k))
        + 0.000047 * math.sin(math.radians(34.52 + 27.261239 * k))
        + 0.000042 * math.sin(math.radians(207.19 + 0.121824 * k))
        + 0.000040 * math.sin(math.radians(291.34 + 1.844379 * k))
        + 0.000037 * math.sin(math.radians(161.72 + 24.198154 * k))
        + 0.000035 * math.sin(math.radians(239.56 + 25.513099 * k))
        + 0.000023 * math.sin(math.radians(331.55 + 3.592518 * k))
    )
    return jde + corr


def _astro_winter_solstice_jde(year):
    y = (year - 2000.0) / 1000.0
    jde = 2451900.05952 + 365242.74049 * y - 0.06223 * y * y - 0.00823 * y**3 + 0.00032 * y**4
    for _ in range(4):
        lon = _astro_solar_lon(jde)
        diff = ((lon - 270.0 + 180.0) % 360.0) - 180.0
        jde -= diff * (365.2422 / 360.0)
    return jde


def _pack_astro_lunisolar(y_min, y_max, tz_hours):
    def local_day(jde):
        yr = 2000.0 + (jde - 2451545.0) / 365.25
        jd_utc = jde - _astro_delta_t(yr) / 86400.0
        return math.floor(jd_utc - 2440587.5 + tz_hours / 24.0)

    def has_major_term(ep0, ep1):
        yr = 1970.0 + ep0 / 365.25
        dt_d = _astro_delta_t(yr) / 86400.0
        jde0 = ep0 + 2440587.5 - tz_hours / 24.0 + dt_d
        jde1 = ep1 + 2440587.5 - tz_hours / 24.0 + dt_d
        return int(_astro_solar_lon(jde0) // 30.0) != int(_astro_solar_lon(jde1) // 30.0)

    k_start = int((y_min - 2 - 2000) * 12.3685) - 5
    k_end = int((y_max + 2 - 2000) * 12.3685) + 5
    nm_days = [local_day(_astro_new_moon_jde(k)) for k in range(k_start, k_end + 1)]

    ws_cache = {}
    for y in range(y_min - 2, y_max + 2):
        ws_day = local_day(_astro_winter_solstice_jde(y))
        lo, hi = 0, len(nm_days) - 1
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if nm_days[mid] <= ws_day:
                lo = mid
            else:
                hi = mid - 1
        ws_cache[y] = lo

    sui_leap = set()
    for y in range(y_min - 1, y_max + 2):
        i0 = ws_cache[y - 1]
        i1 = ws_cache[y]
        if i1 - i0 == 13:
            for idx in range(i0 + 1, i1):
                if not has_major_term(nm_days[idx], nm_days[idx + 1]):
                    sui_leap.add(idx)
                    break

    cny_idx = {}
    for y in range(y_min, y_max + 2):
        idx = ws_cache[y - 1]
        reg = 0
        while reg < 2:
            idx += 1
            if idx not in sui_leap:
                reg += 1
        cny_idx[y] = idx

    count = y_max - y_min + 1
    buf = bytearray(struct.pack("<ii", y_min, count))
    for y in range(y_min, y_max + 1):
        i0 = cny_idx[y]
        i1 = cny_idx[y + 1]
        n = i1 - i0
        assert n in (12, 13), f"lunisolar y={y} n={n}"
        mask = 0
        leap_m = 0
        reg_m = 0
        for j in range(n):
            mlen = nm_days[i0 + j + 1] - nm_days[i0 + j]
            if mlen == 30:
                mask |= (1 << j)
            if (i0 + j) in sui_leap:
                leap_m = reg_m
            else:
                reg_m += 1
        w1 = mask | (leap_m << 13)
        buf.extend(struct.pack("<iI", nm_days[i0], w1))
    return bytes(buf)


def build_calendar_tables():
    """Extract exact freestanding chinese, dangi (Meeus astronomical), and islamic-umalqura (ICU 78) tables."""
    icui18n.ucal_open_78.argtypes = [
        ctypes.c_void_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)
    ]
    icui18n.ucal_open_78.restype = ctypes.c_void_p
    icui18n.ucal_close_78.argtypes = [ctypes.c_void_p]
    icui18n.ucal_clear_78.argtypes = [ctypes.c_void_p]
    icui18n.ucal_set_78.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.c_int32]
    icui18n.ucal_get_78.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]
    icui18n.ucal_get_78.restype = ctypes.c_int32
    icui18n.ucal_getLimit_78.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]
    icui18n.ucal_getLimit_78.restype = ctypes.c_int32

    UCAL_MONTH = 2
    UCAL_DATE = 5
    UCAL_EXTENDED_YEAR = 19
    UCAL_JULIAN_DAY = 20
    UCAL_ACTUAL_MAXIMUM = 5
    tz = (ctypes.c_uint16 * 3)(ord("U"), ord("T"), ord("C"))

    def pack_umalqura(y_min, y_max):
        err = ctypes.c_int32(0)
        c = icui18n.ucal_open_78(tz, 3, b"en@calendar=islamic-umalqura", 0, ctypes.byref(err))
        assert err.value <= 0
        count = y_max - y_min + 1
        buf = bytearray(struct.pack("<ii", y_min, count))
        for y in range(y_min, y_max + 1):
            icui18n.ucal_clear_78(c)
            icui18n.ucal_set_78(c, UCAL_EXTENDED_YEAR, y)
            icui18n.ucal_set_78(c, UCAL_MONTH, 0)
            icui18n.ucal_set_78(c, UCAL_DATE, 1)
            start_jd = icui18n.ucal_get_78(c, UCAL_JULIAN_DAY, ctypes.byref(err))
            start_ep = start_jd - 2440588
            mask = 0
            for m in range(12):
                icui18n.ucal_clear_78(c)
                icui18n.ucal_set_78(c, UCAL_EXTENDED_YEAR, y)
                icui18n.ucal_set_78(c, UCAL_MONTH, m)
                icui18n.ucal_set_78(c, UCAL_DATE, 1)
                mlen = icui18n.ucal_getLimit_78(c, UCAL_DATE, UCAL_ACTUAL_MAXIMUM, ctypes.byref(err))
                assert mlen in (29, 30), f"umalqura {y} m={m} len={mlen}"
                if mlen == 30:
                    mask |= (1 << m)
            buf.extend(struct.pack("<iI", start_ep, mask))
        icui18n.ucal_close_78(c)
        return bytes(buf)

    cal_chinese = _pack_astro_lunisolar(-1000, 3000, 8.0)
    cal_dangi = _pack_astro_lunisolar(-1000, 3000, 9.0)
    cal_umalqura = pack_umalqura(1300, 1601)
    return cal_chinese, cal_dangi, cal_umalqura


def main():
    currencies, curr_digits = build_currencies()
    numsys, numsys_cp = build_numbering_systems()
    canon_tzs, tz_links = build_timezones()
    lang_alias, region_alias, script_alias, variant_alias, subdiv_alias, uext_alias = build_bcp47_aliases()
    likely_subtags = build_likely_subtags()
    week_map, cal_pref, hc_map, numsys_pref, rtl_scripts, region_tz_map = build_locale_info(canon_tzs)
    gcb_ranges, wb_ranges, sb_ranges = build_seg_ranges()
    coll_weights = build_coll_weights()
    dn_lang, dn_region, dn_script, dn_curr, dn_cal, dn_dtf = build_display_names(currencies)
    # Filter currencies to those with English display names (ensures DisplayNames accepts every supportedValueOf("currency"))
    curr_pairs = [(c, d) for c, d in zip(currencies, curr_digits) if c in dn_curr]
    currencies = [c for c, _ in curr_pairs]
    curr_digits = bytes(d for _, d in curr_pairs)

    # Build known LTR scripts from ICU UCHAR_SCRIPT (0x100A)
    icuuc.u_getPropertyValueName_78.argtypes = [ctypes.c_int32, ctypes.c_int32, ctypes.c_int32]
    icuuc.u_getPropertyValueName_78.restype = ctypes.c_char_p
    rtl_set = set(rtl_scripts)
    skip_scripts = {"Zyyy", "Zzzz", "Zxxx", "Zinh", "Zmth", "Zsye", "Zsym", "Qaai", "Qaaa", "Hrkt", "Kore", "Jpan", "Hanb", "Jamo", "Brai"}
    ltr_scripts = []
    for sv in range(0, 250):
        nm = icuuc.u_getPropertyValueName_78(0x100A, sv, 0)
        if nm:
            sc = nm.decode("ascii")
            if len(sc) == 4 and sc not in rtl_set and sc not in skip_scripts:
                ltr_scripts.append(sc)
    ltr_scripts.extend(["Hans", "Hant", "Jpan", "Kore", "Hanb", "Hrkt"])
    ltr_scripts = sorted(set(ltr_scripts))

    # Build exact Unicode 17.0 case-context props: bit 0 = (ccc!=0 && ccc!=230), bit 1 = (ccc==230), bit 2 = Soft_Dotted
    UCHAR_SOFT_DOTTED = 27
    UCHAR_CANONICAL_COMBINING_CLASS = 0x1002
    case_ranges = []
    cur_lo = -1
    cur_hi = -1
    cur_v = 0
    for cp in range(0, 0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            v = 0
        else:
            ccc = icuuc.u_getIntPropertyValue_78(cp, UCHAR_CANONICAL_COMBINING_CLASS)
            sd = 1 if icuuc.u_hasBinaryProperty_78(cp, UCHAR_SOFT_DOTTED) else 0
            v = (1 if (ccc != 0 and ccc != 230) else 0) | (2 if ccc == 230 else 0) | (sd << 2)
        if v != 0:
            if v == cur_v and cp == cur_hi + 1:
                cur_hi = cp
            else:
                if cur_v != 0:
                    case_ranges.append((cur_lo, cur_hi, cur_v))
                cur_lo = cp
                cur_hi = cp
                cur_v = v
        else:
            if cur_v != 0:
                case_ranges.append((cur_lo, cur_hi, cur_v))
                cur_v = 0
    if cur_v != 0:
        case_ranges.append((cur_lo, cur_hi, cur_v))

    tz_proper = build_tz_proper_names()
    tz_posix, tz_names = build_tz_rules_and_names(canon_tzs)
    tz_trans = build_tz_transitions(canon_tzs)
    num_syms, curr_syms, compact_fmt = build_num_and_curr_tables(currencies)
    unit_pat = build_unit_patterns()
    list_pat = build_list_patterns()
    rt_pat = build_reltime_patterns()
    dt_names = build_dt_names()
    cal_chinese, cal_dangi, cal_umalqura = build_calendar_tables()

    tables = [
        (0, "INTL_TBL_CALENDARS", pack_str_list(CANONICAL_CALENDARS)),
        (1, "INTL_TBL_COLLATIONS", pack_str_list(CANONICAL_COLLATIONS)),
        (2, "INTL_TBL_CURRENCIES", pack_str_list(currencies)),
        (3, "INTL_TBL_CURRENCY_DIGITS", curr_digits),
        (4, "INTL_TBL_NUMBERING_SYSTEMS", pack_str_list(numsys)),
        (5, "INTL_TBL_NUMSYS_ZERO_CP", numsys_cp),
        (6, "INTL_TBL_TIMEZONES", pack_str_list(canon_tzs)),
        (7, "INTL_TBL_UNITS", pack_str_list(SANCTIONED_UNITS)),
        (8, "INTL_TBL_LANG_ALIAS", pack_str_map(lang_alias)),
        (9, "INTL_TBL_REGION_ALIAS", pack_str_map(region_alias)),
        (10, "INTL_TBL_SCRIPT_ALIAS", pack_str_map(script_alias)),
        (11, "INTL_TBL_VARIANT_ALIAS", pack_str_map(variant_alias)),
        (12, "INTL_TBL_SUBDIV_ALIAS", pack_str_map(subdiv_alias)),
        (13, "INTL_TBL_UEXT_ALIAS", pack_str_map(uext_alias)),
        (14, "INTL_TBL_LIKELY_SUBTAGS", pack_str_map(likely_subtags)),
        (15, "INTL_TBL_TZ_ALIASES", pack_str_map(tz_links)),
        (16, "INTL_TBL_WEEK_INFO", pack_str_map(week_map)),
        (17, "INTL_TBL_CAL_PREF", pack_str_map(cal_pref)),
        (18, "INTL_TBL_HOUR_CYCLE", pack_str_map(hc_map)),
        (19, "INTL_TBL_NUMSYS_PREF", pack_str_map(numsys_pref)),
        (20, "INTL_TBL_RTL_SCRIPTS", pack_str_list(rtl_scripts)),
        (21, "INTL_TBL_REGION_TZS", pack_str_map(region_tz_map)),
        (22, "INTL_TBL_SEG_GCB", pack_prop_ranges(gcb_ranges)),
        (23, "INTL_TBL_SEG_WB", pack_prop_ranges(wb_ranges)),
        (24, "INTL_TBL_SEG_SB", pack_prop_ranges(sb_ranges)),
        (25, "INTL_TBL_COLL_WEIGHTS", coll_weights),
        (26, "INTL_TBL_DN_LANG", pack_str_map(dn_lang)),
        (27, "INTL_TBL_DN_REGION", pack_str_map(dn_region)),
        (28, "INTL_TBL_DN_SCRIPT", pack_str_map(dn_script)),
        (29, "INTL_TBL_DN_CURRENCY", pack_str_map(dn_curr)),
        (30, "INTL_TBL_DN_CALENDAR", pack_str_map(dn_cal)),
        (31, "INTL_TBL_DN_DTFIELD", pack_str_map(dn_dtf)),
        (32, "INTL_TBL_LTR_SCRIPTS", pack_str_list(ltr_scripts)),
        (33, "INTL_TBL_CASE_PROPS", pack_prop_ranges(case_ranges)),
        (34, "INTL_TBL_TZ_POSIX", pack_str_map(tz_posix)),
        (35, "INTL_TBL_TZ_NAMES", pack_str_map(tz_names)),
        (36, "INTL_TBL_NUM_SYMS", pack_str_map(num_syms)),
        (37, "INTL_TBL_CURR_SYMS", pack_str_map(curr_syms)),
        (38, "INTL_TBL_COMPACT_FMT", pack_str_map(compact_fmt)),
        (39, "INTL_TBL_UNIT_PAT", pack_str_map(unit_pat)),
        (40, "INTL_TBL_LIST_PAT", pack_str_map(list_pat)),
        (41, "INTL_TBL_RELTIME_PAT", pack_str_map(rt_pat)),
        (42, "INTL_TBL_DT_NAMES", pack_str_map(dt_names)),
        (43, "INTL_TBL_TZ_PROPER", pack_str_map(tz_proper)),
        (44, "INTL_TBL_TZ_TRANS", tz_trans),
        (45, "INTL_TBL_CAL_CHINESE", cal_chinese),
        (46, "INTL_TBL_CAL_DANGI", cal_dangi),
        (47, "INTL_TBL_CAL_UMALQURA", cal_umalqura),
    ]

    # Concatenate all tables into one contiguous 4-byte-aligned blob + an index table [off: u32, len: u32]
    blob = bytearray()
    index = bytearray()
    for tid, name, data in tables:
        while len(blob) % 4 != 0:
            blob.append(0)
        off = len(blob)
        blob.extend(data)
        index.extend(struct.pack("<II", off, len(data)))
        print(f"  [{tid:2d}] {name:28s} = {len(data):6d} B")

    total = len(blob) + len(index)
    print(f"TOTAL intl_data.rodata = {total} B ({total / 1024:.1f} KiB)")

    lines = [
        "// espresso/intl_data.asm — Freestanding ECMA-402 Unicode/CLDR/IANA Data Tables",
        f"// Generated deterministically by tools/gen_intl_data.py ({len(tables)} tables, {total} B).",
        "// Freestanding, zero-OS, 100% PIC, 6-ABI contract-proven, full `addr` (AArch64-safe).",
        "",
        "module_version 1, 0, 0",
        "",
    ]
    for tid, name, _ in tables:
        lines.append(f"// hydro: const {name}: u32 = {tid}")
    lines.append(f"// hydro: const INTL_TBL_COUNT: u32 = {len(tables)}")
    lines.append("// hydro: function intl_get_table(id: u32): (*const u8, u32)")
    lines.append("")
    for tid, name, _ in tables:
        lines.append(f"{name} = {tid}")
    lines.append(f"INTL_TBL_COUNT = {len(tables)}")
    lines.append("")
    lines.append("contract intl_get_table")
    lines.append("\tinputs    abi.arg0")
    lines.append("\toutputs   abi.ret0, abi.ret1")
    lines.append("\tclobbers  abi.volatile_gp, flags")
    lines.append("\tstack_net 0")
    lines.append("end")
    lines.append("")
    lines.append("region text, align=4")
    lines.append("")
    lines.append("align 4")
    lines.append("intl_get_table:")
    lines.append("\tdo")
    lines.append("\t\tlet a0 @ abi.arg0")
    lines.append("\t\tlet res0 @ abi.ret0, res1 @ abi.ret1")
    lines.append("\t\tlet t0 @ abi.t0, t1 @ abi.t1")
    lines.append("\t\tt0 := a0")
    lines.append("\t\tt0 <<= 32")
    lines.append("\t\tt0 >>= 32")
    lines.append("\t\tif t0 >=u INTL_TBL_COUNT then")
    lines.append("\t\t\tres0 = 0")
    lines.append("\t\t\tres1 = 0")
    lines.append("\t\t\tret")
    lines.append("\t\tend")
    lines.append("\t\tt0 <<= 3")
    lines.append("\t\taddr @t1, _intl_tbl_index")
    lines.append("\t\tt0 += t1")
    lines.append("\t\tt1 = mem32[t0]")
    lines.append("\t\tres1 = mem32[t0 + 4]")
    lines.append("\t\taddr @res0, _intl_tbl_blob")
    lines.append("\t\tres0 += t1")
    lines.append("\t\tret")
    lines.append("\tend")
    lines.append("")
    lines.append("end")
    lines.append("")
    lines.append("region rodata, align=8")
    lines.append("")
    lines.append("align 4")
    lines.append("_intl_tbl_index:")
    emit_bytes(lines, bytes(index))
    lines.append("")
    lines.append("align 4")
    lines.append("_intl_tbl_blob:")
    emit_bytes(lines, bytes(blob))
    lines.append("")
    lines.append("end")
    lines.append("")

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"Wrote {OUT_PATH}")


if __name__ == "__main__":
    main()
