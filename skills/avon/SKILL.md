---
name: avon
description: Write, inspect, check, test, benchmark, and build AVON (.av) native programs using the v2.5.0 agentic CLI (av inspect, av check --json, av build --json, av bench --json, av guide, av mcp), capturing closures, #[derive(Eq, Clone, Debug)], include_bytes/include_str, #[repr(C)] Win64 struct-by-value FFI, zero-copy Mmap, buffered I/O, and Stage 2 compiler bootstrap rules.
---

# AVON (`v2.5.0`) Agent Skill

AVON is a pure-native compiled language (`.av`) with a self-hosted Stage 3 compiler (`av` / `av.exe`), zero LLVM, zero CRT/libc, and sub-20 ms agentic tooling.

---

## 1. Fast AI Agent Workflow (`av` v2.5.0 CLI)

Prefer `--json` on all CLI commands for clean, parseable stdout with zero stderr noise:

```powershell
av inspect --json file.av                   # Sub-20 ms symbol/struct/enum/trait/import index
av inspect --unsafe --json file.av          # Audit unsafe blocks/fns, raw ptr casts/derefs, extern "C"
av check --json file.av                     # Typecheck + diagnostics with actionable "hint" field
av check --json --deny-warnings file.av     # Fail on warnings (W001–W003 -> W000)
av check --json --no-cache file.av          # Bypass .av-cache/ SHA-256 incremental skip
av build --json --release file.av -o app.exe
av test --json                              # Run test suite as JSON summary + per-file results
av bench --runs 9 --json file.av            # Release benchmark with min/q1/median/q3/iqr/max/samples_ms JSON
av doctor --json                            # Host, stdlib, av.toml, and av.lock health check
av guide <topic> --json                     # Instant topic docs: syntax|memory|errors|ffi|targets|cli|gotchas|all
av mcp                                      # Native stdio JSON-RPC 2.0 MCP server (zero wrapper scripts)
```

### Key JSON Schemas & Capabilities
- **`av check --json` / `av build --json`:**
  ```json
  {"ok":false,"version":"2.5.0","file":"bad.av","errors":1,"warnings":0,"diagnostics":[{"severity":"error","code":"E021","message":"...","hint":"...","file":"bad.av","line":3,"col":12}]}
  ```
  - Diagnostic `"hint"` guidance is emitted for common errors (`E021`, `E022`, `E076`, `E080`, `E092`, `E100`, `E110`, `E115`).
  - `av build --json` adds `"output"` and `"bytes"` on success.
  - `.av-cache/` caches SHA-256 hashes of compiler version, flags, and the recursive local import graph for `< 20 ms` warm `check`/`build` skips (pass `--no-cache` to bypass).
- **`av inspect --json` / `av inspect --unsafe --json`:**
  - Default returns `functions`, `structs` (with `repr_c`, `size`, `align`, and field offsets), `enums`, `imports`, and `unsafe_regions`.
  - `--unsafe --json` audits every `unsafe { ... }` block, `unsafe fn`, raw pointer cast/deref, `extern "C"` boundary, and low-level memory/mmap intrinsic across parsed modules with exact `file`, `line`, `col`, `kind`, and `detail`.
- **`av guide <topic> [--json]`:** Offline instant reference for `syntax`, `memory`, `errors`, `ffi`, `targets`, `cli`, `gotchas`, or `all`.
- **`av mcp`:** Speaks newline-delimited stdio JSON-RPC 2.0 (`initialize`, `tools/list`, `tools/call`) exposing 6 tools: `avon_check`, `avon_build`, `avon_test`, `avon_inspect`, `avon_guide`, and `avon_doctor`.

---

## 2. Critical AVON Syntax Rules & Gotchas

AVON is Rust-adjacent, **not** identical to Rust. Follow these rules strictly:

1. **Bindings:** `let x = 1` (immutable) and `mut y = 2` (mutable) — **never** `let mut y = 2`. Semicolons are optional.
2. **Result & Option variants:** `Result<T, E>` uses `Ok(v)` and **`Error(e)`** — **not** `Err(e)`. `Option<T>` uses `Some(v)` and `None`.
3. **No duplicate `let _` in the same scope (`E022`):** Use distinct discard names (`let _w1 = ...`, `let _w2 = ...`).
4. **`?` must be bound:** Write `let _w = write_file(p, s)?`, **not** a bare statement `write_file(p, s)?;`.
5. **`match` statement vs expression (`E076`):**
   - Statement form `match r { Ok(v) => { x = v }, Error(e) => { return 1 } }` allows `return` inside arms.
   - Expression form `let x = match r { Ok(v) => v, Error(e) => 0 }` requires every arm to yield a value.
6. **Pointer casts from references:** Cast `&T` to an integer address via `(&x as *const T) as i64`, not `&x as *const u8`.
7. **Widening & casts (`E021`):** Only lossless same-signedness widening is implicit; use explicit `as` casts everywhere else.
8. **Safety stays ON in `--release`:** Checked integer overflow, division by zero, bounds checks, and `unwrap()` traps stay active in `--release`, exiting with code `101` and `runtime panic: <kind> at <file>:<line>:<col>` (minimal `ud2`/`brk #1` in `--freestanding`).
9. **No exceptions, classes, or GC:** No `try`/`catch`, no inheritance, no `Any`/reflection, no tracing GC. Use `struct` + `impl` + `trait` + `enum` + `Drop`.

---

## 3. Memory Layout & Hardware-Saturating I/O

### `#[repr(C)]` Packed C-ABI Structs
- Default `struct` declarations use uniform 8-byte scalar slots for backwards compatibility.
- Annotate FFI/binary-layout structs with `#[repr(C)]` for natural C alignment, exact-width sub-64-bit (`i8`, `u8`, `i16`, `u16`, `i32`, `u32`, `f32`, `bool`) field loads/stores, and byte-exact struct sizes matching Clang C ABI:
  ```avon
  #[repr(C)]
  struct PacketHeader {
      version: u8,
      flags: u8,
      port: u16,
      seq: u32,
  }
  ```

### Zero-Copy `std.fs::Mmap`
- RAII OS virtual-memory file mapping in `std.fs`:
  - `Mmap::open(path: str) -> Result<Mmap, str>`
  - Methods: `len() -> i64`, `as_ptr() -> i64`, `byte_at(idx: i64) -> u8`, `as_bytes() -> str`, `close()` (plus idempotent `Drop`).
  - **Constraint (`E115`):** Compile-time error if used with `--freestanding`, `thumbv7m-none-eabi`, or `wasm32`.

### 64 KiB Buffered Streaming (`std.io::BufReader` / `BufWriter`)
- Cross-platform 64 KiB (`65536` B) buffered I/O backed by fast bulk `__mem_copy` (`cld; rep movsb` on x86-64, 8-byte unrolled loop on ARM64) and RAII `Drop`:
  - `BufReader`: `open(path)`, `from_fd(fd)`, `read_byte()`, `read_line()`, `read_to_end()`, `read_bytes(dst, max_len)`, `close()`.
  - `BufWriter`: `create(path)`, `from_fd(fd)`, `write_byte(b)`, `write_bytes(src, len)`, `write_str(s)`, `flush()`, `close()`.

---

## 4. Seven Built-In Native Targets

Pass `--target <name>` to `av build`:
- `windows-x64` — PE32+ `.exe` (`kernel32.dll` only)
- `linux-x64` — Static ELF64 (zero libc)
- `linux-arm64` — Static AArch64 ELF64 (zero libc)
- `macos-arm64` — Mach-O + built-in SHA-256 CodeSig (subset)
- `android-arm64` — 16 KB aligned PIC `.so` + `DT_SONAME` (library)
- `thumbv7m-none-eabi` — Bare-metal Cortex-M3 ELF32 / `.bin` (use `--freestanding`; no `Mmap`)
- `wasm32` — Wasm 1.0 MVP `.wasm` (no WASI, no `Mmap`, bump heap without `free`)

---

## 5. Compiler Contribution Rule (`compiler/**/*.av`)

Every file under `compiler/**/*.av` **must remain 100% compatible with the Stage 2 seed** (`bootstrap/stage2/av2.av` / `build/compiler/av2.exe`) so source-only self-hosting (`av1 -> av2 -> av3_gen1 -> av3_gen2 == av3_gen3`) works without prebuilt seeds:
- **Forbidden in `compiler/**/*.av`:** Generics (`<T>`), `Option<T>`, `Result<T, E>`, `Box`, `Vec`, closures, `trait`/`impl Trait`, `const`, `type` aliases, `unsafe`, `extern`, `#[...]` attributes (including `#[repr(C)]`), f-strings, `+=`, and intrinsic IDs `> 33`.
- **Verify compiler changes:**
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/build/build_stage3.ps1
  build/compiler/av.exe check --deny-warnings compiler/main.av
  $env:AV_COMPILER=(Resolve-Path build/compiler/av.exe).Path; python tools/test/run_tests.py
  ```
