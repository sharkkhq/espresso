# Espresso

**Espresso** is a ground-up, cross-platform, OS-agnostic **ECMAScript** runtime written in **Hydro** and portable dual-arch **Sapphire** assembly (`x86_64` + `aarch64`), with zero libc and zero OS dependencies in its core.

It runs standalone on Linux, macOS, and Windows (via `std/host_exe.asm`) and lives natively on the [Ruby](https://github.com/sharkkhq/ruby) bare-metal capability OS as strict-W^X `EXE1` binaries.

## Architecture

- **8-byte NaN-boxed `Value` (`u64`)** — canonicalized IEEE-754 binary64 (every `f64 -> Value` boundary canonicalizes NaNs to `+qNaN` `0x7FF8_0000_0000_0000` to prevent NaN-boxing type confusion), inline 32-bit signed integers (preserving `-0` distinctly as IEEE-754), and 48-bit tagged GC pointers.
- **No artificial caps** — segmented boundary-tag allocator with immediate bidirectional coalescing, segregated free-list bins, and pluggable host page hooks (`alloc_pages` / `free_pages`) alongside caller-supplied arena mode.
- **Tri-color mark-sweep GC** — growable shadow root stack, growable gray worklist (with OOM-safe fallback scan), fixed-point ephemeron tracing (`WeakMap`/`WeakSet`/`WeakRef`), and weak string intern table sweeping.
- **Compact Latin-1 / UTF-16 Strings** — 1-byte Latin-1 for ASCII/Latin-1 and 2-byte UTF-16 code units (preserving lone surrogates per ECMA-262), uniform FNV-1a hashing, and weak interning.
- **Zero-byte-on-import embedding API** — `import "espresso/lib.asm" as espresso` emits 0 bytes until caller emits `espresso.rodata` and `espresso.text`.

## Build & Verify

Requires [Sapphire](https://github.com/sharkkhq/sapphire) (`sapphire` + `hydro`):

```bash
make all      # Compile .hydro -> .asm, prove multi-ABI contracts, run x86_64 + aarch64 tests, build dual-arch EXE1
make check    # Static contract proofs across sysv_x64, aapcs64, darwin_a64
make test     # Run native x86_64 and QEMU aarch64 verification suites
make exe      # Build dual-arch (x86_64 + aarch64) strict-W^X EXE1 binaries
```

## License

MIT — see [`LICENSE`](LICENSE).
