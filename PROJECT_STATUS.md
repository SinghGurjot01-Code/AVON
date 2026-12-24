# Project AVON — Status Report (`v0.0.2` Variables & Primitive Types)

**Date:** 2026-12-24
**Current Version:** **`v0.0.2`** (Stage 1 Intel x86-64 assembly seed compiler `av1`)
**Target Version:** `v0.1.0` — First Usable Language (Stage 2 pivot to AVON after `v0.0.5`)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status

| Artifact | Size | SHA-256 | Notes |
| --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` | **25,088 B** | `EBCCD53469F7EB64FDB7CF009DA66A3FF65A8AAED21EE97175EA8C4FCE71021D` | Native PE32+, imports **`kernel32.dll` only**, zero LLVM, deterministic rebuild verified |
| `D:\AVON\build\binaries\hello.exe` | **2,048 B** | `F2A2B8B11A081700A050C12CCB0D06953079D9806FF790A9C5DE371D8B7E9918` | `v0.0.1` regression binary intact |

---

## 2. Test Totals

**`53/53 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`, exit code `0`)

- All `v0.0.1` regression checks pass (PE32+ headers, `kernel32.dll`-only, zero LLVM, determinism, CLI, escapes, CRLF, embedded NUL `b"A\x00B\n"`, multi-sector PE32+, string dedup, `E002`–`E014`).
- All `v0.0.2` tests pass: `variables_and_types.av` (9 lines, 2,560 B native PE32+), `print(123)`, all 17 integer min/max/hex/bin/underscore boundaries (including `-9223372036854775808` and `18446744073709551615`), `bool`/`char`/`str` copy & mutation, string dedup across locals + literals, 30-local large stack frame (`disp32`), lossless widening chains (`i8->i64`, `u8->u64`), multi-line source-excerpt diagnostics with `= note:`, and 17 negative tests (`E020`–`E026`).

---

## 3. Completed Features (`v0.0.1` + `v0.0.2`)

- Full finalized `v0.1.0` specification suite (13 docs under `docs/`, including new `TYPE_SYSTEM.md`, `ERROR_HANDLING.md`, `STANDARD_LIBRARY.md`, `MODULES.md`, `BUILD_SYSTEM.md`).
- Dynamic lazy Win32 `VirtualAlloc` compiler arenas (`kernel32.dll` only).
- Multi-line source-excerpt diagnostics preserving `error[E0xx]: <msg> at line L, col C` plus `--> file:L:C`, gutter, `^`, and `= note:`.
- `let` (immutable) and `mut` (mutable) bindings with inference, explicit `: <type>`, reassignment checks (`E020`), same-block redeclaration checks (`E022`), undeclared checks (`E023`).
- Primitive types: `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `bool`, `char`, `str`, `void` (`void` variables rejected with `E026`).
- Literals: decimal, `0x` hex, `0b` binary, `_` digit separators, unary `-`, `true`/`false`, char literals with escapes, UTF-8 string literals.
- Bidirectional integer literal range checking (`E024`), default `i32`, strictly lossless same-signedness widening (`i8->i64`, `u8->u64`), rejecting narrowing / signed-unsigned / `isize`-`usize` / cross-type assignments (`E021`).
- Honest `E025` rejection for `f32`/`f64` literals and annotations (scheduled for Stage 2 / `v0.0.6`).
- On-demand zero-CRT x86-64 print helpers (`rt_print_u64`, `rt_print_i64`, `rt_print_bool`, `rt_print_char`) — emitted only when used, keeping `hello.exe` at 2,048 bytes.

---

## 4. Not Yet Implemented

- `v0.0.3`: Arithmetic (`+ - * / %`), comparisons (`== != < > <= >=`), logical (`&& || !`), precedence, explicit casts (`as`), **checked overflow in Debug & Release** (exit `101`), constant folding.
- `v0.0.4`: `if` / `else if` / `else`, `while`, `for` (`..` and `..=`), `break`, `continue`, nested loops.
- `v0.0.5`: User-defined `fn` with params, return types, recursion, inner-scope shadowing, `av run`, `av check`.
- Stage 2 pivot (after `v0.0.5`): Rewrite compiler in AVON (`av2`), then build `v0.0.6`–`v0.1.0` (`f32`/`f64`, UTF-8 string ops, arrays/slices/bounds checks, structs/enums, heap/`Option`/`Result`, `import` modules, `std.io`/`std.math`/`std.string`/`std.array`, `av test`).
- `v0.2.0+`: Full borrow checker/lifetimes, `std.fs`, `std.path`, `std.collections`, `av fmt`, `av clean`.

---

## 5. Technical Decisions Recorded (Owner-Approved)

1. Pivot to self-hosted AVON (`av2`) right after `v0.0.5` rather than growing raw x86-64 assembly past `v0.0.5`.
2. Checked integer overflow in **both** Debug and Release by default (+ explicit `wrapping_*`/`saturating_*`/`checked_*` later).
3. Bidirectional literal inference + strictly lossless same-signedness widening (`i8->i16->i32->i64`, `u8->u16->u32->u64`); everything else requires explicit `as`.
4. Canonical naming: `void` (not `()`), `import` (not `use`/`mod`), `Ok`/`Error`, singular `std.string`/`std.array`/`std.path`/`std.sync`, slogan *"Simple to write. Fast to run. Powerful when needed."*
5. Same-block re-declaration forbidden (`E022`); inner lexical-scope shadowing allowed (arrives with nested blocks in `v0.0.4`/`v0.0.5`).
6. No hidden allocations: `str` stays an immutable UTF-8 slice `{ ptr, len }`.
7. Pending owner actions: select final license in `LICENSE` (`Apache-2.0` / dual `MIT OR Apache-2.0` / `MIT`) and confirm `git init` / initial commit identity.

---

## 6. Files Changed in `v0.0.2`

- **New docs:** `docs/TYPE_SYSTEM.md`, `docs/ERROR_HANDLING.md`, `docs/STANDARD_LIBRARY.md`, `docs/MODULES.md`, `docs/BUILD_SYSTEM.md`, `std/array/README.md`, `std/path/README.md`, `std/sync/README.md`
- **Updated docs:** `README.md`, `ROADMAP.md`, `CHANGELOG.md`, `docs/LANGUAGE_SPEC.md`, `docs/SYNTAX.md`, `docs/BOOTSTRAP.md`, `PROJECT_STATUS.md`
- **Compiler (`bootstrap/assembly/`):** new `types.asm`; updated `defs.inc`, `av_stage1.asm`, `win32.asm`, `diag.asm`, `lexer.asm`, `parser.asm`, `semantic.asm`, `ir.asm`, `optimizer.asm`, `codegen_x64.asm`, `pe_writer.asm`, `main.asm`
- **Examples & Tests:** new `examples/basics/variables_and_types.av`; updated `tests/parser/non_string_arg.av`, `tools/test/run_tests.py`

---

## 7. Next Recommended Task

Begin **`v0.0.3` — Arithmetic, Comparisons, Logical Operators, Explicit Casts (`as`), Precedence & Checked Overflow**:
1. Extend `lexer.asm` with `+`, `*`, `/`, `%`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, `as`.
2. Replace `parse_atom` with a clean precedence-climbing / Pratt expression parser in `parser.asm`.
3. Add checked x86-64 arithmetic (`jo`/`jc` -> trap handler printing diagnostic to stderr & exiting `101`, plus divide-by-zero & `INT_MIN / -1` guards) in `codegen_x64.asm` and constant folding in `optimizer.asm`.
4. Add `v0.0.3` positive, negative, precedence, short-circuit, cast, and overflow-trap tests to `tools/test/run_tests.py`.
