# Project AVON — Status Report (`v0.0.5` Functions & Stage 1 Seed Complete)

**Date:** 2026-12-24
**Current Version:** **`v0.0.5`** (Stage 1 Intel x86-64 assembly seed compiler `av1` **complete**)
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local repository on `main`, tagged `v0.0.2`, `v0.0.3`, `v0.0.4`, `v0.0.5` (remote GitHub repo not yet created)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status

| Artifact | Size | SHA-256 | Notes |
| --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` | **47,616 B** | `09D6122021E3C3E043607C7998E2B10422BC675761964D1109C3016BEAA2343F` | Native PE32+, `kernel32.dll` only, zero LLVM, deterministic rebuild verified |
| `D:\AVON\build\binaries\hello.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | 4-section PE32+ (`.text`, `.rdata`, `.idata`, `.bss` 0B raw), zero CRT, deterministic |

---

## 2. Test Totals

**`112/112 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`, exit code `0`)

- `v0.0.1`–`v0.0.4` regressions: **91/91** passing (note: `tests/compiler/non_main_fn.av` moved to positive test `v005/non_main_fn_now_valid` since helper functions are now valid; `E011` remains covered by `dup_main.av` and bad `main` signature tests).
- `v0.0.5` new tests: **21/21** passing:
  - [functions.av](examples/basics/functions.av) (forward calls, `add`, `factorial(10) = 3628800`, `fib(10) = 55`, mutual recursion `is_even`/`is_odd`, 6-arg stack params `sum6 = 21`, `str` param/return `greet`, nested calls, `void` call)
  - `str` literal return, `str` passed on stack (args 5 & 6), `echo_twice`
  - 16-argument function with multi-line parameter list, early `return` inside `while`/`if`/`void`, discarded return value, implicit widening in args & return, caller/callee local isolation
  - Large frame (`disp32` `[rbp - d]`) combined with 8-arg stack+register call
  - `av check` (pass without emitting exe + fail `E054`) and `av run` (from alternate cwd, exit `0`, trap propagation exit `101`, `av_run_tmp.exe` cleanup verified)
  - 15 negative tests: `E050` dup fn, `E011` `main` params/ret, `E051` wrong argc & >16 params, `E052` value return in `void`, `E053` bare return in non-`void`, `E054` missing return, `E055` `void` call as value, `E026` `void` param, `E022` dup param, `E020` immutable param, `E021` bad arg/ret type, `E012` unknown fn

---

## 3. Completed Features (`v0.0.1`–`v0.0.5`)

- Dual `MIT OR Apache-2.0` licensing with verbatim official Apache-2.0 text and finalized 13-doc `v0.1.0` spec suite.
- CLI: `av build <file.av> [-o <out.exe>] [--emit-tokens] [--emit-ast] [--emit-ir]`, `av run <file.av>`, `av check <file.av>`, `av --version`, `av --help`.
- Lazy Win32 `VirtualAlloc` arenas + multi-line source-excerpt diagnostics with `= note:` (`E001`–`E055`).
- Variables (`let`/`mut`), primitive types (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), bidirectional literal inference, lossless same-signedness widening, explicit `as` casts.
- Full precedence-climbing expressions (`||`, `&&`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `+`, `-`, `*`, `/`, `%`, `as`, unary `-`/`!`), short-circuit IR labels, safe constant folding, checked overflow/div-zero/INT_MIN traps exiting `101` in all builds.
- Control flow: `if`/`else if`/`else`, `while`, `loop`, `for i in a..b` & `a..=b` (overflow-safe at `MAX`), `break`, `continue`, nested loops, lexical scopes with inner shadowing.
- Functions: multi-line params/args, optional `-> RetTy`, forward calls, recursion & mutual recursion, Win64 `RBP`-framed ABI (register + stack args, `str` `{ ptr, len }` pointer-in / `(rax, rdx)`-out), definite return checking, 4-section PE32+ output with `.bss` `g_h_stdout`.

---

## 4. Not Yet Implemented (Stage 2+ in AVON)

- Stage 2 Pivot: Rewrite compiler (`av2`) in AVON itself, compile with `av1`, verify `av2` self-compiles.
- `v0.0.6`: `f32`/`f64` (SSE2), UTF-8 string ops/concat, fixed arrays, slices, bounds checks.
- `v0.0.7`: `struct`, `enum`, tuples, field access, basic pattern matching.
- `v0.0.8`: Heap allocator, `Option<T>`, `Result<T, E>`, ownership/move foundations.
- `v0.0.9`: `import`, multi-file DAG, `pub`, `std.io`, `std.math`, `std.string`, `std.array`, `av.toml`.
- `v0.1.0`: Integrated usable Windows x86-64 release + `av test` + tutorials.

---

## 5. Known Limitations

- Stage 1 (`av1`) caps functions at 16 parameters (per-fn check `E051`).
- `fn main()` must take 0 parameters and return `void`.
- Single-file compilation only (multi-file `import` arrives in `v0.0.9`).
- Windows x86-64 PE32+ only; Stage 0 Python assembler (`bootstrap/stage0/asm64.py`) is used solely to assemble `av1` and is never invoked when compiling `.av` files.

---

## 6. Next Recommended Task

Begin **Stage 2 Early Self-Hosting Pivot (`av2`)**:
1. Design minimal `av2` compiler structure under `compiler/` (or `bootstrap/stage2/`) written purely in `v0.0.5` AVON (note: since `v0.0.5` lacks structs/arrays/file-I/O stdlib yet, first verify whether to add minimal compiler-intrinsic file I/O + byte arrays/`malloc` hooks or implement Stage 2 `v0.0.6` minimal substrate in `av1` first, then rewrite cleanly in AVON — discuss trade-offs before starting!).
2. Optionally create the private GitHub remote (`gh repo create AVON --private --source=. --push`) and push tags if desired.
