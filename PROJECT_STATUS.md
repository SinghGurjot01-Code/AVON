# Project AVON — Status Report (`v0.2.0` — Borrowing, RAII, `Vec<T>`, `std.fs`/`collections`, `av fmt` & Distribution!)

**Date:** 2026-12-25
**Current Version:** **`v0.2.0` (canonical self-hosted compiler `D:\AVON\build\compiler\av.exe`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **private**, branch `main`)
**Project Root:** `D:\AVON` (zero files outside `D:\AVON`)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `D:\AVON\build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `7AEB1ECD893773FB8FF2E757ED93FEE3E1C24F0B13BDFCE0A72A5CDEC6F65E3B3` | Stage 1 Intel x86-64 asm seed (`v0.0.5`) + 27 intrinsics + 20 imports + `_chkstk` |
| `D:\AVON\build\compiler\av2.exe` | `av1` | **849,920 B** | `076EEDE0387C16733DC3D4377D19D4491E5F05C4E8FEC940A043E58A25371EB1` | Pure AVON (`bootstrap/stage2/av2.av`, `v0.2.0`) |
| `D:\AVON\build\compiler\av2_gen2.exe` | `av2.exe` | **849,920 B** | `91112F5B365D4507B6446CEC0A98A3FB477C6506E22899FFC4C8951128D96482` | **Self-hosted `v0.2.0`** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `D:\AVON\build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **849,920 B** | `91112F5B365D4507B6446CEC0A98A3FB477C6506E22899FFC4C8951128D96482` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `D:\AVON\build\compiler\av.exe` | `build_stage2.ps1` | **849,920 B** | `91112F5B365D4507B6446CEC0A98A3FB477C6506E22899FFC4C8951128D96482` | **Canonical `v0.2.0` self-hosted compiler** (verified copy of `av2_gen2.exe`) |
| `D:\AVON\build\binaries\hello.exe` | `av1` / `av.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Canonical self-hosted `v0.2.0` (`D:\AVON\build\compiler\av.exe`):** **`212/212 passed, 0 failed`** (`$env:AV_COMPILER="D:\AVON\build\compiler\av.exe"; python D:\AVON\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`D:\AVON\build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`** (`python D:\AVON\tools\test\run_tests.py`)
- Covers: PE32+ headers, self-host SHA-256 fixpoint, CLI (`build`/`run`/`check`/`test`/`fmt`/`new`/`clean`/`--release`/`--version`/`--help`), `av.toml`, `v0.0.1`–`v0.2.0` features, borrowing & lifetimes (`E090`–`E095`), `Box<T>` RAII/`try_new`/`into_inner`/`as_ref`/`as_mut`, generic `Vec<T>` (`Vector<T>`), `std.fs`, `std.path`, `std.collections`, `std.io`/`math`/`string`/`array`, portable ZIP `std` discovery, and all bootstrap intrinsics.

---

## 3. Completed Milestones (`v0.0.1` – `v0.2.0`)

- **`v0.0.1`–`v0.1.0`:** Complete native compiled language core, self-hosted Stage 2 compiler (`av2.av`), bitwise, floats (SSE2), strings, arrays/slices, structs/enums/tuples/`match`/Win64 `sret`, `Option<T>`/`Result<T, E>`/`?`/`Box<T>`/move tracking, multi-file `import`/`pub`, `std.io`/`math`/`string`/`array`, `av.toml`, `--release`, `av test`, `av clean`, `docs/TUTORIAL.md`.
- **`v0.2.0` (in pure AVON):**
  - Borrowing & lifetimes (`&T`, `&mut T`, `*r`, `*r = v`, auto-deref, lexical borrow checker `E090`–`E095`, scope-exit borrow release, call-argument aliasing checks, dangling reference prevention).
  - Memory management improvements: deterministic RAII scope-exit auto-drop (null-guarded `VirtualFree` + zero-on-move), `Box<T>` OOM trap, `Box::try_new`, `.into_inner()`, `.as_ref()`, `.as_mut()`.
  - Built-in owned generic `Vec<T>` (`Vector<T>` alias) with automatic heap growth, `push`/`pop`/`get`/`set`/`index`/`as_slice`/`for x in v`, and recursive drop for owned structs.
  - Pure-AVON `std.fs`, `std.path`, and memory-safe `std.collections` (`IntMap`, `StrMap`, `IntSet`, `StrSet`), plus portable `std` discovery.
  - Native `av fmt [--check]`, `av new <project>`, portable release packager (`tools/build/package_release.ps1`), npm `avon-lang` scaffold, and WinGet `LaRoft.AVON` manifests.

---

## 4. Known Limitations

- User-defined generic structs/traits (`Map<K, V>`, `Set<T>`) are planned for `v0.3.0`; `v0.2.0` ships built-in generic `Vec<T>` plus concrete memory-safe `IntMap`/`StrMap`/`IntSet`/`StrSet` in `std.collections`.
- Arenas, `Rc<T>`/`Arc<T>`, `unsafe` blocks, and non-Windows targets are planned for `v0.3.0`–`v0.7.0`.
- Empty array literals (`[]`) remain rejected (`E061`); use `Vec::new()` for empty dynamic collections.

---

## 5. Next Recommended Task

Begin **`v0.3.0` — User-Defined Generics, Traits, Arenas/`Rc<T>` & Expanded Backend** (monomorphized generics, `Map<K, V>`/`Set<T>`, `Arena`/`Rc<T>`, SSA A-IR passes, `std.time`, `std.process`).
