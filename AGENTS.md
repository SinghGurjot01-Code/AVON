# AGENTS.md — AI Coding Agent Guide for AVON (`v2.5.0`)

This file gives coding agents and LLMs the exact rules, commands, and language gotchas needed to write, check, and build valid **AVON** (`.av`) code on the first try. See also `skills/avon/SKILL.md` for the agent skill reference.

---

## 1. Project Identity
- **Language:** AVON (`v2.5.0`, by LaRoft / `SinghGurjot01-Code/AVON`), dual-licensed `MIT OR Apache-2.0`.
- **Compiler:** 22-module pure-AVON Stage 3 self-hosted native compiler (`av` / `av.exe`), zero LLVM, zero CRT/libc, verified byte-for-byte SHA-256 fixpoint (`gen2 == gen3`), with `.av-cache/` SHA-256 incremental caching (`--no-cache` to bypass).
- **Website:** https://avon.laroft.site/ · **CLI:** `av` · **WinGet:** `LaRoft.AVON` · **npm:** `avon-lang` · **VS Code:** `LaRoft.avon-lang`.

---

## 2. Fast Agent Verification Loop

AVON compiles and checks files in ~18 ms (and warms `.av-cache/` in `< 20 ms`). Prefer `--json` (or `--format json`) for machine-readable diagnostics:

```powershell
av check --json file.av                 # Structured JSON diagnostics + "hint" on stdout (0 stderr noise)
av check --json --deny-warnings file.av # Fail on warnings (W001–W003 -> W000)
av build --json --release file.av -o app.exe
av build --no-cache --release file.av -o app.exe # Bypass .av-cache/
av run file.av                          # Compile & execute immediately
av test --json                          # Run test suite with structured JSON results
av bench --runs 9 --json file.av        # Built-in release benchmark with min/q1/median/q3/iqr/max JSON
av fmt --check file.av                  # Verify canonical formatting
av doctor --json                        # Inspect host, stdlib sentinels, av.toml, av.lock
av inspect --json file.av               # Fast AST/types/layout/imports JSON (< 20 ms)
av inspect --unsafe --json file.av      # Audit all unsafe blocks/fns/casts/derefs/externs
av guide all --json                     # Instant topic reference (syntax|memory|errors|ffi|targets|cli|gotchas|all)
av mcp                                  # Native stdio JSON-RPC 2.0 MCP server (6 tools)
```

JSON output schema (`av check --json` / `av build --json`):
```json
{"ok":false,"version":"2.5.0","file":"bad.av","errors":1,"warnings":0,"diagnostics":[{"severity":"error","code":"E021","message":"...","file":"bad.av","line":3,"col":12,"hint":"..."}]}
```
On `av build --json` success, `"output"` and `"bytes"` are also included (and `"cached":true` on `.av-cache/` hit).

---

## 3. Critical Language Syntax & Gotchas (Read Before Writing `.av`)

AVON looks clean and Rust-adjacent, **not** identical to Rust. Avoid these common mistakes:

1. **Bindings:** Use `let x = 1` (immutable) and `mut y = 2` (mutable) — **not** `let mut y = 2`. Semicolons are optional.
2. **Error variant name:** `Result<T, E>` uses `Ok(v)` and **`Error(e)`** — **not** `Err(e)`. `Option<T>` uses `Some(v)` and `None`.
3. **No duplicate `let _` in the same scope (`E022`):** Use distinct discard names (`let _w1 = ...`, `let _w2 = ...`).
4. **`?` operator must be bound:** Write `let _w = write_file(p, s)?`, not a bare statement `write_file(p, s)?;`.
5. **`match` statement vs expression (`E076`):**
   - Statement form `match r { Ok(v) => { x = v }, Error(e) => { return 1 } }` allows `return` inside arms.
   - Expression form `let x = match r { Ok(v) => v, Error(e) => 0 }` requires every arm to evaluate to a value.
6. **Pointer casts from references:** Cast `&T` to an integer address via `(&x as *const T) as i64`, not `&x as *const u8`.
7. **Integer & float widening:** Only lossless same-signedness widening is implicit (`E021` otherwise); use explicit `as` casts.
8. **Safety stays ON in `--release`:** Checked integer overflow, division by zero, bounds checks, and `unwrap()` traps stay active in `--release`, exiting with code `101` and a source-mapped message: `runtime panic: <kind> at <file>:<line>:<col>` (minimal `ud2`/`brk #1` in `--freestanding`).
9. **C ABI struct layout & Win64 FFI:** Default native structs use uniform 8-byte scalar slots. Add `#[repr(C)]` above a `struct` for true C-ABI natural alignment, field offsets, padding, and tail rounding across sub-64-bit fields (`i8`/`i16`/`i32`/`u8`/`u16`/`u32`/`f32`/`bool`) and nested structs (`tools/test/c_abi_parity.py --strict-sub64`, 18/18). Win64 `extern "C"` passes `#[repr(C)]` structs by value (`1/2/4/8B` in regs, `>8B` hidden ptr/`sret`).
10. **Derives, assets & closures (`v2.5.0`):** Use `#[derive(Eq, Clone, Debug)]` above structs for zero-cost `eq`/`clone`/`debug_str`, `include_bytes("path")` / `include_str("path")` for compile-time `.rdata` asset embedding, and capturing closures `|x: T| x + outer` (by-value immutable capture; references/`Drop` types rejected with `E112`).
11. **No `try`/`catch`, no class inheritance, no `Any`/reflection, no tracing GC.** Use `struct` + `impl` + `trait` + `enum` + `Drop`.

---

## 4. 24 Pure-AVON Standard Library Modules (`std/`)

`std.io` (`BufReader`, `BufWriter`) · `std.math` · `std.string` · `std.array` · `std.collections` (`Map`, `Set`, `Stack`) · `std.fs` (`Mmap`) · `std.path` · `std.env` · `std.time` · `std.memory` (`Arena`, `Rc`) · `std.process` · `std.net` (`TcpListener`, `TcpStream`, `UdpSocket`) · `std.http` (`http_get`, `http_post`, `HttpServer`) · `std.thread` (`spawn`, `JoinHandle`) · `std.sync` (`AtomicI64`, `Mutex`, `Channel`) · `std.crypto` (OS CNG / `getrandom`+`AF_ALG` SHA-256, HMAC, CSPRNG) · `std.ffi` · `std.alloc` (`BumpBuffer`, `FixedPool`) · `std.gpio` · `std.i2c` · `std.spi` · `std.uart` · `std.hal` (`Lm3sUart0`, `SysTick`) · `std.json` (`JsonValue`, `JsonDoc`).

---

## 5. 7 Built-In Native Targets

| Target Flag | Output | Honest Verification Status |
| --- | --- | --- |
| `windows-x64` | PE32+ `.exe` (`kernel32.dll` only) | Supported — native host + fixpoint + CI |
| `linux-x64` | Static ELF64 (zero libc) | Supported — native host + fixpoint + CI |
| `linux-arm64` | Static AArch64 ELF64 (zero libc) | Supported — native host + fixpoint + CI (physical Pi pins pending) |
| `macos-arm64` | Mach-O + built-in SHA-256 CodeSig | Supported (subset) — live `macos-15` CI |
| `android-arm64` | 16 KB aligned PIC `.so` + `DT_SONAME` | Supported (library) — glibc `aarch64` `dlopen` CI (Bionic pending) |
| `thumbv7m-none-eabi` | Bare-metal Cortex-M3 ELF32 / `.bin` | Supported — QEMU `lm3s6965evb` CI (physical silicon pending) |
| `wasm32` | Wasm 1.0 MVP `.wasm` | Supported (MVP) — live Node.js `v24` CI (no WASI, no `call_indirect`, bump heap without `free`) |

---

## 6. Contributing to `compiler/**/*.av` (Bootstrap Rule)

Every file under `compiler/**/*.av` **must remain 100% compatible with the Stage 2 seed (`bootstrap/stage2/av2.av` / `build/compiler/av2.exe`)** so source-only self-hosting (`av1 -> av2 -> av3_gen1 -> av3_gen2 == av3_gen3`) never requires a prebuilt binary seed.

Always verify compiler changes with:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build/build_stage3.ps1
build/compiler/av.exe check --deny-warnings compiler/main.av
$env:AV_COMPILER=(Resolve-Path build/compiler/av.exe).Path; python tools/test/run_tests.py
python tools/test/diff_fuzz.py --av build/compiler/av.exe --iters 300 --jobs 6 --wasm
python tools/test/c_abi_parity.py --av build/compiler/av.exe --strict-sub64
```
