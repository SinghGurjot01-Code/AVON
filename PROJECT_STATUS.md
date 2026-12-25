# Project AVON — Status Report (`v0.1.0` — First Usable Language!)

**Date:** 2026-12-25
**Current Version:** **`v0.1.0` (canonical self-hosted compiler `D:\AVON\build\compiler\av.exe`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **private**, branch `main`)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` (`av1`) | `asm64.py` | **53,760 B** | `8321C7CD8BCB2B6223C0D84E310BC379D94BC15BCF46C0D66878AA5B58DCAC46` | Stage 1 Intel x86-64 asm seed (`v0.0.5`) + 22 intrinsics + `_chkstk` |
| `D:\AVON\build\compiler\av2.exe` | `av1` | **698,368 B** | `3027770C15EC604C8731977B2467B0FEC90225636516B432CA2DEDBDDCA460B7` | Pure AVON (`bootstrap/stage2/av2.av`, `v0.1.0`) |
| `D:\AVON\build\compiler\av2_gen2.exe` | `av2.exe` | **698,880 B** | `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399` | **Self-hosted `v0.1.0`** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `D:\AVON\build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **698,880 B** | `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `D:\AVON\build\compiler\av.exe` | `build_stage2.ps1` | **698,880 B** | `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399` | **Canonical `v0.1.0` self-hosted compiler** (verified copy of `av2_gen2.exe`) |
| `D:\AVON\build\binaries\hello.exe` | `av1` / `av.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Canonical self-hosted `v0.1.0` (`D:\AVON\build\compiler\av.exe`):** **`191/191 passed, 0 failed`** (`$env:AV_COMPILER="D:\AVON\build\compiler\av.exe"; python D:\AVON\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`D:\AVON\build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`)
- Covers: PE32+ headers, self-host SHA-256 fixpoint, CLI (`build`/`run`/`check`/`test`/`clean`/`--release`/`--version`/`--help`), `av.toml`, `v0.0.1`–`v0.1.0` features, bitwise ops, `f32`/`f64` SSE2 + NaN/inf, string ops + `str_concat`, arrays/slices + OOB traps, `struct`/`enum`/`tuple`, exhaustive `match`, Win64 `sret` aggregate returns, `Option<T>`/`Result<T, E>`/`?`/`Box<T>`/move tracking (`E080`–`E082`)/`panic`/`assert`, multi-file `import`/`pub` (`E087`–`E089`), pure-AVON `std.io`/`std.math`/`std.string`/`std.array`, full-stack integration, and all 22 bootstrap intrinsics.

---

## 3. Completed Milestones (`v0.0.1` – `v0.1.0`)

- **`v0.0.1`–`v0.0.5`:** Complete native compiled language core with variables, primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), expressions, precedence, casts (`as`), checked overflow traps, `if`/`else`/`while`/`loop`/`for ..` & `..=`/`break`/`continue`, inner-scope shadowing, functions, recursion, mutual recursion, Win64 `RBP`-framed ABI, 4-section PE32+ writer, `av check`, `av run`.
- **Stage 1.5 Intrinsics & Stage 2 Self-Hosting (`av2.av`):** Minimal 22-intrinsic Win32/memory/bitwise/IO substrate; compiler rewritten completely in pure AVON.
- **`v0.0.6` (in pure AVON):** Bitwise ops (`& | ^ << >> ~`), IEEE-754 `f32`/`f64` (SSE2, Win64 `xmm0..3` ABI, NaN-safe comparisons, `rt_print_f64`), zero-alloc string ops + explicit `str_concat`, fixed arrays `[T; N]`, slices `[T]`, `[T; N] -> [T]` coercion, `for x in arr`/`sl`, live bounds-check traps (`101`).
- **`v0.0.7` (in pure AVON):** Unified aggregate layout, `struct`, `enum` (unit & payload, `::` syntax, unit `==`/`!=`), tuples (with `nested.0.1` lexing), nested/indexed field mutation (`o.arr[1] = 88`, `pts[1].x = 99`), exhaustive `match` stmt/expr, Win64 hidden `sret` aggregate returns, forward refs, and cycle detection (`E070`–`E077`).
- **`v0.0.8` (in pure AVON):** `Option<T>`, `Result<T, E>`, `?` propagation, `Box<T>` (`VirtualAlloc`/`VirtualFree`), compile-time use-after-move tracking (`E080`–`E082`), `panic`/`assert`, Windows x86-64 `_chkstk` stack probe.
- **`v0.0.9` (in pure AVON):** Multi-file `import`, `pub` visibility (`E087`–`E089`), pure-AVON core stdlib (`std.io`, `std.math`, `std.string`, `std.array`), `av.toml`, `--release`.
- **`v0.1.0` (in pure AVON):** `av test`, `av clean`, `docs/TUTORIAL.md`, full-stack integration tests, canonical self-hosted `D:\AVON\build\compiler\av.exe`.

---

## 4. Known Limitations

- Empty array literals (`[]`) are rejected (`E061`) until user-defined generics / usage-based inference land.
- `f64 -> u64` cast uses `cvttsd2si` (covers `[0, INT64_MAX]`).
- `str + str` is intentionally disallowed (`E027`) to guarantee zero hidden allocations; use explicit `str_concat(a, b)` or `std.string.concat`.
- `Box<T>` uses explicit `.free()` (no automatic RAII `Drop` or borrow-checker lifetimes yet — planned in `v0.2.0`).
- `std.fs`, `std.path`, `std.collections`, `av fmt`, and non-Windows targets are planned for `v0.2.0+`.

---

## 5. Next Recommended Task

Begin **`v0.2.0` — Full Ownership, Borrowing & Tooling** (borrow checker & lifetimes, arenas, `Rc<T>`, `unsafe` blocks, `std.fs`, `std.collections`, `av fmt`).
