# Project AVON — Status Report (`v0.7.0` — Networking `std.net`/`std.http`, Concurrency `std.thread`/`std.sync` & Audited OS `std.crypto`)

**Date:** 2026-12-26
**Current Version:** **`v0.7.0` (canonical modular Stage 3 self-hosted compiler `build\compiler\av.exe`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,231,360 B** | `D152114CFFEFDBB6C04204E759944099E0EB4004D561F2C32F79F3B57367E0D3` | Stage 3 modular compiler (`compiler/main.av` + 10 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,231,360 B** | `D152114CFFEFDBB6C04204E759944099E0EB4004D561F2C32F79F3B57367E0D3` | **Exact SHA-256 fixpoint (`gen1 == gen2 == gen3`)!** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,231,360 B** | `D152114CFFEFDBB6C04204E759944099E0EB4004D561F2C32F79F3B57367E0D3` | **Canonical `v0.7.0` modular self-hosted compiler** (zero LLVM, zero CRT) |
| `hello.exe` (Windows x64) | `av.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`kernel32.dll` only) |
| `hello` (Linux x64 ELF64) | `av.exe --target linux-x64` | **8,752 B** | Deterministic | Static `ET_EXEC` `EM_X86_64`, 3 `PT_LOAD`, direct Linux syscalls, zero libc |

---

## 2. Test Totals

- **Canonical modular Stage 3 `v0.7.0` (`build\compiler\av.exe`):** **`253/253 passed, 0 failed`** (`$env:AV_COMPILER=".\build\compiler\av.exe"; python .\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`** (`python .\tools\test\run_tests.py`)

---

## 3. Completed Milestones (`v0.0.1` – `v0.4.0`)

- **`v0.0.1`–`v0.3.0`:** Full native language core, borrowing & lifetimes, RAII `Box<T>`/`Vec<T>`, `impl` methods, user-defined generics & monomorphization, `std.io`/`env`/`time`/`fs`/`path`/`collections`/`math`/`string`/`array`, `av fmt`/`new`/`test`/`clean`, VS Code `.av` extension, portable ZIP/npm/WinGet prep.
- **`v0.4.0` (in pure AVON):**
  - Modular Stage 3 self-hosted compiler split across 11 pure-AVON modules under `compiler/` (`types`, `lexer`, `ast`, `parser`, `semantic`, `ir`, `optimizer`, `codegen`, `linker/pe_writer`, `linker/elf_writer`, `main.av`) with verified 3-generation SHA-256 fixpoint (`tools/build/build_stage3.ps1`).
  - Native Linux x86-64 static ELF64 backend (`av build --target linux-x64`) emitting standalone `ET_EXEC` `EM_X86_64` binaries with direct Linux `syscall` trampolines (zero libc, zero `ld`, zero LLVM).

- **`v0.5.0` (in pure AVON):** `trait` / `impl Trait for Type` (structs, enums & primitives), default methods, generic `<T: A + B>` trait bounds (`E100`–`E103`), top-level & local `const` (`E104`), `type` aliases, `f"..."` string interpolation + native x86-64 `to_str` runtime (`E105`), `std.string` formatters, and live Windows + Ubuntu CI parity.
- **`v0.5.1`:** Public GitHub & npm (`avon-lang`) launch, per-user Windows global installer/uninstaller (`tools/scripts/install.ps1`, `uninstall.ps1`), multi-resolution `.av` File Explorer icon (`assets/avon-file.ico`) + app icon (`assets/avon.ico`), and VS Code `.av` language icons (`editors/vscode/icons/`).
- **`v0.6.0` (in pure AVON):** `unsafe` blocks, `unsafe fn`, raw pointers `*const T`/`*mut T` (`E110`), `Box.into_raw()`, `__mem_free`, pure-AVON `std.memory` (`Arena`, `Rc<T>`), `std.process`, `std.fs::read_dir`, and live Windows + Ubuntu CI parity.
- **`v0.6.5` (in pure AVON):** User-defined `Drop` RAII (`impl Drop for T` with move-safe runtime drop flags, automatic `Arena`/`Rc<T>` cleanup), function pointers (`fn(A) -> B`) & non-capturing lambdas (`|x: T| ...`, `E112`), `unsafe { expr }` expression form, generic `Map<K: Hash + Eq, V>` & `Set<T: Hash + Eq>` in `std.collections`, and live Windows + Ubuntu CI parity.
- **`v0.7.0` (in pure AVON):** Hardware atomics (`AtomicI64`), `Mutex<T>`/`MutexGuard<T>` RAII, MPSC `Channel<T>` (`std.sync`), OS threads (`std.thread`), native TCP/UDP sockets (`std.net`), HTTP/1.1 client/server (`std.http`), audited OS-backed `std.crypto` (Windows CNG / Linux `getrandom`+`AF_ALG`), and live Windows + Ubuntu CI parity.

---

## 4. Known Limitations

- Linux x86-64 static ELF64 binaries are **live-verified on real Ubuntu Linux (`ubuntu-latest`) in GitHub Actions CI** (all 14 core examples match Windows PE32+ stdout byte-for-byte, plus native `std.fs` syscall smoke test).
- Native Linux `av` host compiler + `av lsp` + ARM64/macOS/Android (`v0.8.0`), and zero-foreign-tool self-hosting + practical optimizer (`v0.9.0`) are next on the unified roadmap.

---

## 5. Next Recommended Task

Begin **`v0.8.0` — Cross-Platform Toolchain & `av lsp` (Pass A: Linux syscall parity + native Linux x86-64 `av` compiler fixpoint + pure-AVON `av lsp`)**.
