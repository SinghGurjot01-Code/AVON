# Project AVON — Status Report (`v0.0.6` Verified Self-Hosted Fixpoint!)

**Date:** 2026-12-25
**Current Version:** **`v0.0.6` (self-hosted Stage 2 compiler `av2.av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **private**, branch `main`)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` (`av1`) | `asm64.py` | **53,248 B** | `282CF43DF359A401FD7196050F8EA4B529F57E335B648EB4E228B158D6B8C860` | Stage 1 Intel x86-64 asm seed (`v0.0.5`) + 22 minimal intrinsics |
| `D:\AVON\build\compiler\av2.exe` | `av1` | **438,784 B** | `3EA7D08007759981D7EB941B74E771E8F7225EC06036D8E8795374ECFBDA04BF` | Pure AVON (`bootstrap/stage2/av2.av`, `v0.0.6`) |
| `D:\AVON\build\compiler\av2_gen2.exe` | `av2.exe` | **438,784 B** | `F4CAAC5A556DC12EEC65CE8F0E1306EB9904405DD7E30F6E9A3494B7B1C3008C` | **Self-hosted `v0.0.6`** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `D:\AVON\build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **438,784 B** | `F4CAAC5A556DC12EEC65CE8F0E1306EB9904405DD7E30F6E9A3494B7B1C3008C` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `D:\AVON\build\binaries\hello.exe` | `av1` / `av2_gen2` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Stage 2 self-hosted `v0.0.6` (`av2_gen2.exe`):** **`139/139 passed, 0 failed`** (`$env:AV_COMPILER="D:\AVON\build\compiler\av2_gen2.exe"; python D:\AVON\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`av1`):** **`113/113 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`)
- Covers: PE32+ headers, deterministic rebuild / self-host fixpoint, CLI (`build`/`run`/`check`/`--version`/`--help`), `v0.0.1`–`v0.0.6` features, bitwise ops/precedence, `f32`/`f64` SSE2 + Win64 `xmm0..3`/stack ABI + NaN/inf + `rt_print_f64`, zero-alloc string ops + explicit `str_concat`, fixed arrays `[T; N]`, slices `[T]`, mutable slice write-through, `str`/`f64` arrays, `for x in arr`, all 15 overflow/div-zero traps + 9 OOB traps (exit `101`), all `E001`–`E064` diagnostics, and all 22 bootstrap intrinsics.

---

## 3. Completed Milestones

- **`v0.0.1`–`v0.0.5`:** Complete native compiled language core with variables, primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), expressions, precedence, casts (`as`), checked overflow traps, `if`/`else`/`while`/`loop`/`for ..` & `..=`/`break`/`continue`, inner-scope shadowing, functions, recursion, mutual recursion, Win64 `RBP`-framed ABI, 4-section PE32+ writer, `av check`, `av run`.
- **Stage 1.5 Intrinsics:** Minimal 22-intrinsic Win32/memory/bitwise/IO substrate (`intrinsics.asm`) with on-demand 13-import `kernel32.dll` `.idata`.
- **Stage 2 Self-Hosting (`av2.av`):** Compiler rewritten completely in AVON (`bootstrap/stage2/av2.av`).
- **`v0.0.6` (in pure AVON):** First-class bitwise ops (`& | ^ << >> ~`), IEEE-754 `f32`/`f64` (SSE2, Win64 `xmm0..3` ABI, NaN-safe comparisons, `rt_print_f64`), string ops (`==`, `!=`, `.len`, `.byte_at`, `.slice`, `.starts_with`, `.ends_with`, `.contains`, explicit `str_concat`), fixed arrays `[T; N]`, slices `[T]`, `[T; N] -> [T]` coercion, `for x in arr`/`sl`, mutation (`E064`), and live bounds-check traps (`101`).

---

## 4. Known Limitations

- Empty array literals (`[]`) are rejected (`E061`) until type inference from usage / generics land.
- `f64 -> u64` cast uses `cvttsd2si` (covers `[0, INT64_MAX]`).
- `str + str` is intentionally disallowed (`E027`) to guarantee zero hidden allocations; use explicit `str_concat(a, b)`.
- No `struct`, `enum`, tuples, `Option<T>`/`Result<T, E>`, or `import` modules yet (planned in `v0.0.7`–`v0.0.9`).

---

## 5. Next Recommended Task

Implement **`v0.0.7` — Data Structures (`struct`, `enum`, tuples, field access, basic pattern matching)** directly in pure AVON (`bootstrap/stage2/av2.av`).
