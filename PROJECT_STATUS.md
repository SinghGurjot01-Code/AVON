# Project AVON — Status Report (`v0.0.9` Verified Self-Hosted Fixpoint!)

**Date:** 2026-12-25
**Current Version:** **`v0.0.9` (self-hosted Stage 2 compiler `av2.av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **private**, branch `main`)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` (`av1`) | `asm64.py` | **53,760 B** | `8321C7CD8BCB2B6223C0D84E310BC379D94BC15BCF46C0D66878AA5B58DCAC46` | Stage 1 Intel x86-64 asm seed (`v0.0.5`) + 22 intrinsics + `_chkstk` |
| `D:\AVON\build\compiler\av2.exe` | `av1` | **692,736 B** | `69D37BBE12135CB4B61FC83D5A5124333C0511126E02CF8FD0C78B3B8B5E1BE4` | Pure AVON (`bootstrap/stage2/av2.av`, `v0.0.9`) |
| `D:\AVON\build\compiler\av2_gen2.exe` | `av2.exe` | **693,248 B** | `2663B5536C4D83044AA0608189990BF0AF9EA9C0035A4C9FA561CDD4B295E811` | **Self-hosted `v0.0.9`** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `D:\AVON\build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **693,248 B** | `2663B5536C4D83044AA0608189990BF0AF9EA9C0035A4C9FA561CDD4B295E811` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `D:\AVON\build\binaries\hello.exe` | `av1` / `av2_gen2` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Stage 2 self-hosted `v0.0.9` (`av2_gen2.exe`):** **`189/189 passed, 0 failed`** (`$env:AV_COMPILER="D:\AVON\build\compiler\av2_gen2.exe"; python D:\AVON\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`av1`):** **`113/113 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`)
- Covers: PE32+ headers, deterministic rebuild / self-host fixpoint, CLI (`build`/`run`/`check`/`--version`/`--help`), `v0.0.1`–`v0.0.7` features, bitwise ops, `f32`/`f64` SSE2 + NaN/inf, string ops + `str_concat`, arrays/slices + OOB traps, `struct`/`enum`/`tuple`, forward references, nested & in-place array-field mutation (`o.arr[1] = 88`), nested tuple indexing (`nested.0.1`), exhaustive `match` stmt/expr, Win64 `sret` aggregate returns with mixed int/float/stack args & recursion, all `E001`–`E077` diagnostics, and all 22 bootstrap intrinsics.

---

## 3. Completed Milestones

- **`v0.0.1`–`v0.0.5`:** Complete native compiled language core with variables, primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), expressions, precedence, casts (`as`), checked overflow traps, `if`/`else`/`while`/`loop`/`for ..` & `..=`/`break`/`continue`, inner-scope shadowing, functions, recursion, mutual recursion, Win64 `RBP`-framed ABI, 4-section PE32+ writer, `av check`, `av run`.
- **Stage 1.5 Intrinsics & Stage 2 Self-Hosting (`av2.av`):** Minimal 22-intrinsic Win32/memory/bitwise/IO substrate; compiler rewritten completely in pure AVON.
- **`v0.0.6` (in pure AVON):** Bitwise ops (`& | ^ << >> ~`), IEEE-754 `f32`/`f64` (SSE2, Win64 `xmm0..3` ABI, NaN-safe comparisons, `rt_print_f64`), zero-alloc string ops + explicit `str_concat`, fixed arrays `[T; N]`, slices `[T]`, `[T; N] -> [T]` coercion, `for x in arr`/`sl`, live bounds-check traps (`101`).
- **`v0.0.7` (in pure AVON):** Unified aggregate layout, `struct`, `enum` (unit & payload, `::` syntax, unit `==`/`!=`), tuples (with `nested.0.1` lexing), nested/indexed field mutation (`o.arr[1] = 88`, `pts[1].x = 99`), exhaustive `match` stmt/expr (enum payload bindings, `_`, `bool`/`int`/`char`/`str`), Win64 hidden `sret` aggregate returns, forward refs, and cycle detection (`E070`–`E077`).

---

## 4. Known Limitations

- Empty array literals (`[]`) are rejected (`E061`) until generics / usage-based inference land.
- `f64 -> u64` cast uses `cvttsd2si` (covers `[0, INT64_MAX]`).
- `str + str` is intentionally disallowed (`E027`) to guarantee zero hidden allocations; use explicit `str_concat(a, b)`.
- No generic `Option<T>` / `Result<T, E>`, heap allocator API, or `import` modules yet (planned in `v0.0.8`–`v0.0.9`).

---

## 5. Next Recommended Task

Implement **`v0.0.8` — Memory & Errors Foundation** (minimal heap allocator, `Option<T>` / `Result<T, E>` foundations, documented ownership/copy/move rules) directly in pure AVON (`bootstrap/stage2/av2.av`).
