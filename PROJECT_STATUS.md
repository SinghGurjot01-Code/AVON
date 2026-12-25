# Project AVON — Status Report (`v0.3.0` — `impl` Methods, User-Defined Generics, `std.env`/`std.time`/`read_line` & VS Code Extension!)

**Date:** 2026-12-25
**Current Version:** **`v0.3.0` (canonical self-hosted compiler `build\compiler\av.exe`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **private**, branch `main`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`) + 27 intrinsics + 20 imports + `_chkstk` |
| `build\compiler\av2.exe` | `av1` | **982,528 B** | `9C6CBF2946D6574B1E81E4A98364C995DBA4077988A1AB180C8B5D21AE515543` | Pure AVON (`bootstrap/stage2/av2.av`, `v0.3.0`) |
| `build\compiler\av2_gen2.exe` | `av2.exe` | **983,040 B** | `BF530B8B00BF8980741F44EF09969DC399DE5AA27EBF5C58B469094BC713A4E3` | **Self-hosted `v0.3.0`** (`kernel32.dll` only, zero LLVM, zero CRT) |
| `build\compiler\av2_gen3.exe` | `av2_gen2.exe` | **983,040 B** | `BF530B8B00BF8980741F44EF09969DC399DE5AA27EBF5C58B469094BC713A4E3` | **Exact SHA-256 fixpoint with `av2_gen2.exe`!** |
| `build\compiler\av.exe` | `build_stage2.ps1` | **983,040 B** | `BF530B8B00BF8980741F44EF09969DC399DE5AA27EBF5C58B469094BC713A4E3` | **Canonical `v0.3.0` self-hosted compiler** (verified copy of `av2_gen2.exe`) |
| `build\binaries\hello.exe` | `av1` / `av.exe` | **2,560 B** | `D6AC7C5A20B31D3F8FF54A2DF8FCFD6C84D656D7D9BFA118F1386536373142F7` | Compact 3-import PE32+ (`GetStdHandle`, `WriteFile`, `ExitProcess`) |

---

## 2. Test Totals

- **Canonical self-hosted `v0.3.0` (`build\compiler\av.exe`):** **`229/229 passed, 0 failed`** (`$env:AV_COMPILER=".\build\compiler\av.exe"; python .\tools\test\run_tests.py`)
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`** (`python .\tools\test\run_tests.py`)
- Covers: PE32+ headers, self-host SHA-256 fixpoint, CLI (`build`/`run`/`check`/`test`/`fmt`/`new`/`clean`/`--release`/`--version`/`--help`), `av.toml`, `v0.0.1`–`v0.3.0` features, `impl` methods & associated functions, user-defined generics & monomorphization, borrowing & lifetimes (`E090`–`E095`), `Box<T>` & `Vec<T>` RAII, `std.io`/`env`/`time`/`fs`/`path`/`collections`/`math`/`string`/`array`, and all bootstrap intrinsics.

---

## 3. Completed Milestones (`v0.0.1` – `v0.3.0`)

- **`v0.0.1`–`v0.2.0`:** Complete native compiled language core, self-hosted Stage 2 compiler (`av2.av`), borrowing & lifetimes (`E090`–`E095`), deterministic RAII, `Box<T>`, generic `Vec<T>`, multi-file `import`/`pub`, `std.io`/`math`/`string`/`array`/`fs`/`path`/`collections`, `av fmt`, `av new`, `av test`, `av clean`, portable release packaging, npm & WinGet prep.
- **`v0.3.0` (in pure AVON):**
  - `impl` methods & associated functions (`self`, `&self`, `&mut self`, `Self`, auto-deref, cross-module `pub`, borrow/move checking).
  - User-defined generics (`struct Name<T>`, `enum Name<T>`, `fn name<T>`, `impl<T> Name<T>`) via compile-time token-range monomorphization, turbofish (`::<T>`), expected-type inference, and automatic generic function type-argument inference.
  - Native Win64 OS intrinsics `29..33` (`__stdin_read_line`, `__env_get`, `__cwd_get`, `__time_now_ms`, `__time_sleep_ms`) and 4 new `kernel32.dll` imports.
  - Upgraded `std.io` (`print_str`, `eprint`, `eprintln`, `read_line`), new `std.env` (`args`, `var`, `current_dir`) and `std.time` (`now_ms`, `sleep_ms`, `elapsed_ms`), and upgraded `std.collections` (`impl` methods on `IntMap`/`StrMap`/`IntSet`/`StrSet` + generic `Stack<T>`).
  - Official VS Code extension under `editors/vscode/` (TextMate grammar, language config, snippets) bundled in the portable release ZIP.

---

## 4. Known Limitations

- Trait/interface bounds (`T: Hash + Eq`) are planned for a future milestone; generic `Stack<T>` is implemented in `std.collections`, while hash-based `IntMap`/`StrMap`/`IntSet`/`StrSet` remain concrete with `impl` methods.
- Modular self-hosted compiler split (`compiler/*.av`) and Linux x86-64 ELF64 target are scheduled next for `v0.4.0`.
- Empty array literals (`[]`) remain rejected (`E061`); use `Vec::new()` for empty dynamic collections.

---

## 5. Next Recommended Task

Begin **`v0.4.0` (Pass 2) — Modular Self-Hosted Compiler (`compiler/*.av`) & Linux x86-64 ELF64 Target** (splitting `av2.av` into clean multi-file AVON compiler modules using `import`/`struct`/`impl` + adding `--target linux-x64` native ELF64 emitter).
