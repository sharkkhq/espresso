# Espresso

**Espresso** is a ground-up, cross-platform, OS-agnostic **ECMAScript (ES1–ES2025)** runtime written in **Hydro** and portable dual-arch **Sapphire** assembly (`x86_64` + `aarch64`), with zero libc and zero OS dependencies in its core.

It runs standalone via `cli/espresso.asm` (`std/host_exe.asm`) and lives natively on the [Ruby](https://github.com/sharkkhq/ruby) bare-metal capability OS as strictly confined, 100% PIC, strict-W^X `EXE1` binaries (`user/apps/js.asm`, `run js` / `/System/Commands/js.exe`).

## Architecture

- **8-byte NaN-boxed `Value` (`u64`)** — canonicalized IEEE-754 binary64 (every `f64 -> Value` boundary, including `Float64Array` / `DataView`, canonicalizes NaNs to `+qNaN` `0x7FF8_0000_0000_0000` to block NaN-boxing forgery), inline `i32` (preserving `-0` distinctly as IEEE-754), and 48-bit tagged GC pointers.
- **Uncapped growable memory & GC** — segmented boundary-tag allocator with immediate bidirectional coalescing, 32 segregated free-list bins, and pluggable host page hooks (`alloc_pages` / `free_pages`) alongside caller-supplied arena mode; tri-color mark-sweep GC with growable shadow root stack, OOM-safe gray worklist, weak string intern sweeping, and fixed-point ephemeron tracing (`WeakMap`/`WeakSet`/`WeakRef`, including ES2023 unregistered Symbols).
- **Full ECMAScript pipeline (ES1 through ES2025)**:
  - `src/lexer.hydro` & `src/parser.hydro`: parser-coupled lexing (RegExp vs division, templates, ASI, numeric separators, BigInt, private identifiers) and full recursive-descent AST parser.
  - `src/comp.hydro` & `src/vm.hydro`: scope analyzer, hoisting, TDZ, closures, per-iteration `for (let ...)` bindings, destructuring, classes (`extends`, `super`, `#private`, `static {}`), detachable call frames, stacked `CompletionRec` unwinding (`try/catch/finally` with `return`/`throw`/`break`/`continue`), generators, `async`/`await`, `async function*` + `for await..of`, microtask Promise job queue, and deterministic instruction fuel budgets.
  - `src/str.hydro`, `src/bigint.hydro`, `src/regex.hydro`, `src/date.hydro`: ECMA-262 shortest decimal formatting, arbitrary-precision BigInt, backtracking NFA RegExp VM (flags `g/i/m/s/u/y/d/v`, lookahead/lookbehind, named capture groups, backreferences, zero-length loop guard), and ISO-8601/calendar Date engine.
  - `src/obj.hydro` & `src/builtin_{core,num,str,arr,coll,bin}.hydro`: descriptors, accessors, dense/sparse Arrays, sloppy mapped `arguments`, Proxy traps, `Reflect`, `Object`, `Function`, `Error` (`{ cause }`), `JSON` (reviver/replacer/cycles), `Symbol`, `Number`, `BigInt`, `Math` (incl. `f16round`), `String`, `RegExp`, `Array` (stable TimSort, ES2023 non-mutating methods), `Map`, `Set` (incl. ES2025 set algebra), `WeakMap`/`WeakSet`/`WeakRef`, `Promise` (incl. `withResolvers`), `Iterator` helpers, `ArrayBuffer` (`resize`/`transfer`), `DataView`, all TypedArrays, and `Date`.
- **Zero-byte-on-import embedding API** — `import "espresso/lib.asm" as espresso` emits 0 bytes until the host emits `espresso.rodata` and `espresso.text`.

## Build & Verify

Requires [Sapphire](https://github.com/sharkkhq/sapphire) (`sapphire` + `hydro`):

```bash
make all      # Compile .hydro -> .asm, prove multi-ABI contracts, build CLI, run x86_64 + aarch64 V8-differential tests, build dual-arch EXE1
make cli      # Build build/espresso_x64 and build/espresso_a64 standalone binaries
make check    # Static contract proofs across sysv_x64, aapcs64, darwin_a64
make test     # Run M0 core tests + 51-test V8 differential suite on x86_64 and qemu-aarch64
make exe      # Build dual-arch (x86_64 + aarch64) strict-W^X EXE1 binaries
```

CLI usage:

```bash
./build/espresso_x64 -e 'console.log((2n ** 64n).toString(16))'
./build/espresso_x64 --fuel 10000 -e 'while (true) {}'
./build/espresso_x64 script.js
```

## License

MIT — see [`LICENSE`](LICENSE).
