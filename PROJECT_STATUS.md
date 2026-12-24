# Project AVON — Status Report (Stage 2 Self-Hosted `av2` Fixpoint Verified!)

**Date:** 2026-12-24
**Current Version:** **`v0.0.5` + Stage 2 Self-Hosted Compiler (`av2.av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local repository on `main` (remote GitHub repo not yet created)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` (`av1`) | `asm64.py` | **53,248 B** | `282CF43DF359A401FD7196050F8EA4B529F57E335B648EB4E228B158D6B8C860` | Stage 1 Intel x86-64 asm seed + 22 minimal intrinsics |
| `D:\AVON\build\compiler\av2.exe` | `av1` | **312,832 B** | `D2B05C87AC81AF7BA18B70A3263A1580A5504295B8832A5DDD6369547CAEAE8C` | Pure AVON (`bootstrap/stage2/av2.av`) |
| `D:\AVON\build\compiler\av2_gen2.exe` | `av2.exe` | **312,832 B** | `7509C763B903C4F6503DED4852A765023FE3C7E6BC30C1A2CB1219C51C397FA2` | **Self-hosted** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `D:\AVON\build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **312,832 B** | `7509C763B903C4F6503DED4852A765023FE3C7E6BC30C1A2CB1219C51C397FA2` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `D:\AVON\build\binaries\hello.exe` | `av1` / `av2_gen2` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Stage 1 (`av1`):** **`113/113 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`)
- **Stage 2 self-hosted (`av2_gen2.exe`):** **`113/113 passed, 0 failed`** (`$env:AV_COMPILER="D:\AVON\build\compiler\av2_gen2.exe"; python D:\AVON\tools\test\run_tests.py`)
- Covers: PE32+ headers, deterministic rebuild / self-host fixpoint, CLI (`build`/`run`/`check`/`--version`/`--help`), `v0.0.1`–`v0.0.5` features, all 15 checked hardware overflow/div-zero traps (exit `101`), `str` literal ABI without trailing `\n`, 16-arg multi-line functions, `disp32` large frames, all `E001`–`E055` diagnostics, and all 22 bootstrap intrinsics (`tests/runtime/intrinsics_smoke.av`).

---

## 3. Completed Milestones

- **`v0.0.1`–`v0.0.5`:** Complete native compiled language core with variables, primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `bool`, `char`, `str`, `void`), expressions, precedence, casts (`as`), checked overflow traps, `if`/`else`/`while`/`loop`/`for ..` & `..=`/`break`/`continue`, inner-scope shadowing, functions, recursion, mutual recursion, Win64 `RBP`-framed ABI, 4-section PE32+ writer, `av check`, `av run`.
- **Stage 1.5 Intrinsics:** Minimal 22-intrinsic Win32/memory/bitwise/IO substrate (`intrinsics.asm`) with on-demand 13-import `kernel32.dll` `.idata`.
- **Stage 2 Self-Hosting (`av2.av`):** Compiler rewritten completely in AVON (`bootstrap/stage2/av2.av`), passing all `113/113` tests and achieving a verified byte-for-byte fixpoint (`av2_gen2.exe == av2_gen3.exe`).

---

## 4. Next Recommended Task

All new language development from here onward happens directly in **AVON (`bootstrap/stage2/av2.av`)**, evolving toward **`v0.0.6` — Strings, Arrays, Slices, Bounds Checks & `f32`/`f64` (SSE2)** (plus promoting bitwise ops `& | ^ << >>` into real language operators).
