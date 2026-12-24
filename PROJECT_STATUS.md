# Project AVON — Status Report (`v0.0.3` Expressions & Checked Arithmetic)

**Date:** 2026-12-24
**Current Version:** **`v0.0.3`** (Stage 1 Intel x86-64 assembly seed compiler `av1`)
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local repository initialized (`main`, tagged `v0.0.2` and `v0.0.3`; remote GitHub repo not yet created)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status

| Artifact | Size | SHA-256 | Notes |
| --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` | **35,840 B** | `A7646FBA34EF8354A5FC0E97C43CDAF85C15F1E39E0322F3D023F5DC48E2A000` | Native PE32+, `kernel32.dll` only, zero LLVM, deterministic rebuild verified |
| `D:\AVON\build\binaries\hello.exe` | **2,048 B** | `F2A2B8B11A081700A050C12CCB0D06953079D9806FF790A9C5DE371D8B7E9918` | `v0.0.1` regression binary intact |

---

## 2. Test Totals

**`81/81 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`, exit code `0`)

- All 53 `v0.0.1` + `v0.0.2` regression tests pass (now asserting exact `error[E0xx]:` diagnostic headers!).
- All 28 new `v0.0.3` tests pass:
  - [expressions.av](examples/basics/expressions.av) (precedence, `/`, `%`, casts, short-circuit, constant folding verified via `--emit-ir`)
  - 18 runtime/cast/comparison/logic operations including `u64` max arithmetic & signed/unsigned comparisons & mixed `i8 + i32` widening
  - Runtime short-circuit verification (`false && (10 / z == 1)` and `true || (10 / z == 1)` do not trap)
  - 15 live checked hardware-flag runtime trap tests (all exit `101` with stderr panic): `i8`/`u8`/`i32`/`i64`/`u64` `+`, `-`, `*`, `INT64_MIN/-1`, `INT8_MIN/-1`, `i32`/`u64` `/ 0`, `i32 % 0`, `-INT64_MIN`
  - 10 compile-time negative tests (`E021`, `E027`, `E028`) with exact operator column reporting

---

## 3. Completed Features (`v0.0.1`–`v0.0.3`)

- Dual `MIT OR Apache-2.0` licensing with verbatim official Apache-2.0 text (`SHA256: CFC7749B...`) and clean local git history.
- Finalized `v0.1.0` specification suite (13 documents under `docs/`).
- Lazy Win32 `VirtualAlloc` arenas + multi-line source-excerpt diagnostics with `= note:`.
- `let`/`mut`, inference, explicit annotations (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), lossless widening, same-block redeclaration checks.
- Full precedence-climbing expression parser (`||`, `&&`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `+`, `-`, `*`, `/`, `%`, `as`, unary `-`/`!`, `(expr)`).
- Short-circuit A-IR (`IR_LABEL`, `IR_JMP`, `IR_JZ`, `IR_JNZ`) and safe straight-line constant folding.
- Exact-width checked x86-64 arithmetic (`jo`/`jc`, `/0`, `INT_MIN/-1`) trapping cleanly to stderr with exit code `101`.
- On-demand zero-CRT helpers (`rt_print_*`, `rt_trap_*`) — unused helpers are omitted, keeping `hello.exe` at 2,048 bytes.

---

## 4. Not Yet Implemented

- `v0.0.4`: `if` / `else if` / `else`, `while`, `for` (`..` and `..=`), `break`, `continue`, nested loops, inner-scope shadowing.
- `v0.0.5`: User-defined `fn` with params, return types, recursion, Win64 calling convention frames, `av run`, `av check`.
- Stage 2 pivot (after `v0.0.5`): Rewrite compiler in AVON (`av2`), then build `v0.0.6`–`v0.1.0` (`f32`/`f64`, UTF-8 string ops, arrays/slices/bounds checks, structs/enums, heap/`Option`/`Result`, `import` modules, `std.io`/`std.math`/`std.string`/`std.array`, `av test`).

---

## 5. Next Recommended Task

Begin **`v0.0.4` — Conditions, Loops & Scoped Shadowing**:
1. Extend `lexer.asm` with `if`, `else`, `while`, `for`, `in`, `break`, `continue`, `..`, `..=`.
2. Add block/statement scoping (`scope_depth` in `sym_buf`) enabling inner-scope shadowing while keeping same-block redeclaration `E022`.
3. Parse `if`/`else if`/`else` (strictly `bool` condition), `while`, `for x in a..b` / `a..=b`, `break`, `continue`, and nested loops.
4. Lower directly to the existing `IR_LABEL` / `IR_JMP` / `IR_JZ` / `IR_JNZ` A-IR instructions (already built and verified in `v0.0.3`!).
5. Add comprehensive `v0.0.4` control-flow, shadowing, and boundary tests.
