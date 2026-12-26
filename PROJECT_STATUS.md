# Project AVON — Status Report (`v0.8.0` — Native Linux x86-64 Host Compiler, Pure-AVON `av lsp` & Installer Fix)

**Date:** 2026-12-26
**Current Version:** **`v0.8.0` (canonical modular Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,313,792 B** | `7E8ED56DB87FCD063A5935CCD845A90A68CC489EE18183A4E2B231D1D2A1FEAA` | Stage 3 modular compiler (`compiler/main.av` + 11 modules incl. `lsp`) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,313,792 B** | `7E8ED56DB87FCD063A5935CCD845A90A68CC489EE18183A4E2B231D1D2A1FEAA` | **Exact SHA-256 fixpoint (`gen1 == gen2 == gen3`)!** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,313,792 B** | `7E8ED56DB87FCD063A5935CCD845A90A68CC489EE18183A4E2B231D1D2A1FEAA` | **Canonical `v0.8.0` Windows self-hosted compiler** (zero LLVM, zero CRT) |
| `av` (Linux x64 ELF64 host) | `av.exe --target linux-x64` | **1,318,032 B** | `D8969F9426E70EE0AAF6C520E44A4D172682343EF22DC3462C480DFCB089A7C4` | **Native Linux x86-64 host compiler** (Linux-on-Linux fixpoint verified in Ubuntu CI, zero libc) |
| `hello.exe` (Windows x64) | `av.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`kernel32.dll` only) |
| `hello` (Linux x64 ELF64) | `av.exe --target linux-x64` | **8,768 B** | Deterministic | Static `ET_EXEC` `EM_X86_64`, 3 `PT_LOAD`, direct Linux syscalls, zero libc |

---

## 2. Test Totals

- **Canonical modular Stage 3 `v0.8.0` (`build\compiler\av.exe`):** **`256/256 passed, 0 failed`** (`$env:AV_COMPILER=".\build\compiler\av.exe"; python .\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`** (`python .\tools\test\run_tests.py`)

---

## 3. Completed Milestones (`v0.0.1` – `v0.8.0`)

- **`v0.0.1`–`v0.4.0`:** Full native language core, borrowing & lifetimes, RAII `Box<T>`/`Vec<T>`, `impl` methods, user-defined generics & monomorphization, core stdlib, modular 11-module Stage 3 compiler, and static zero-libc Linux ELF64 backend.
- **`v0.5.0`–`v0.7.0`:** Traits & generic bounds, `const`, `type` aliases, `f"..."` interpolation, `unsafe` & raw pointers, `std.memory` (`Arena`, `Rc<T>`), `std.process`, user-defined `Drop` RAII, function pointers & non-capturing lambdas, generic `Map<K, V>` & `Set<T>`, native `std.net`, `std.http`, `std.thread`, `std.sync`, and audited OS-backed `std.crypto`.
- **`v0.8.0` (Pass A — in pure AVON):**
  - Full Linux syscall parity (`_start` `argc`/`argv`/`envp`, `getdents64`, `fork`/`execve`/`wait4`, `0755` executable output, cross-platform `/` paths & runtime host-OS auto-detection).
  - Native Linux x86-64 `av` host compiler with verified Ubuntu Linux-on-Linux SHA-256 fixpoint and dual Windows + Linux GitHub Release archives & npm (`avon-lang`) support.
  - Pure-AVON Language Server (`compiler/lsp/lsp.av`, `av lsp`) providing live diagnostics, hover signatures, and go-to-definition wired into `editors/vscode/extension.js` (zero external npm dependencies).
  - Permanent Windows/npm installer fix registering `AVON.SourceFile\shell\open\command` (VS Code / Notepad fallback) so double-clicking `.av` files preserves the AVON File Explorer icon.

---

## 4. Known Limitations

- Windows x86-64 PE32+ and Linux x86-64 ELF64 (both host compiler and generated binaries) are live-verified on real Windows and Ubuntu runners in GitHub Actions CI.
- ARM64 backend, macOS Mach-O, and Android ARM64 `.so` (`v0.8.5` Pass B), plus zero-foreign-tool self-hosting & practical optimizer (`v0.9.0`) remain next on the roadmap.

---

## 5. Next Recommended Task

Proceed to **`v0.8.5` (Pass B: ARM64 / macOS Mach-O / Android `.so`)** or **`v0.9.0` (Zero-Foreign-Tool Self-Hosting, Optimizer & Package Tooling)**.
