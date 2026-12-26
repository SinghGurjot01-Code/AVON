# Project AVON — Status Report (`v1.3.0` — Language Maturity)

**Date:** 2026-12-27
**Current Version:** **`v1.3.0` (canonical 18-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.3.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.3.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.3.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,893,888 B** | `2A207279060F36DC3CBBC756E7C58F3DE27E67EB7E1053258AA9577A7B600BAD` | Stage 3 modular compiler (unoptimized `av2` build, 18 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,187,328 B** | `8B6077A6ECB02804E24FFF9AA6EE785599DC197383515920F9E3D85BAB08844A` | **-37.3% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,187,328 B** | `8B6077A6ECB02804E24FFF9AA6EE785599DC197383515920F9E3D85BAB08844A` | **Canonical `v1.3.0` Windows self-hosted compiler** (PE32+ `CheckSum` verified via `imagehlp`) |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,189,936 B** | `4C791347FEC56B48178F9B194283135B96406E5FCD254FBD1E78627641C97DFB` | **Native Linux x86-64 host compiler (bit-for-bit identical to GitHub Release `bin/av`)** |

### Published `v1.3.0` Release Assets (Release Workflow [`52010377468`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52010377468) & 4-Platform CI [`52010373058`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52010373058))

| Asset | SHA-256 |
| --- | --- |
| `avon-v1.3.0-windows-x86_64-setup.exe` | `C01DFC366263CB7C2C2B4E4B8D12918B968E8A58341EBBC68A4E6A8B9BF8B252` |
| `avon-v1.3.0-windows-x86_64.zip` | `E547FF67A0E262671FA5337795C89132AD9BAAA55A4621932608325403CEC4C3` |
| `avon-v1.3.0-linux-x86_64.tar.gz` | `8607337E895D0FFE91B181EBE35AD1C88CF85F75307E54059DEF67D82CA0D7D9` |
| `bin/av.exe` *(bit-for-bit local == CI)* | `8B6077A6ECB02804E24FFF9AA6EE785599DC197383515920F9E3D85BAB08844A` |
| `bin/av` *(bit-for-bit local == CI)* | `4C791347FEC56B48178F9B194283135B96406E5FCD254FBD1E78627641C97DFB` |

---

## 2. Completed in `v1.3.0`

- **Shared Formatter Module (`compiler/fmt/fmt.av`, 18th Stage 3 module):** Shared by `av fmt` and `av lsp` `textDocument/formatting`.
- **Actionable Trait & Generic Diagnostics:** `E100`–`E103` now emit concrete type, trait, and method `note:`/`help:` diagnostics.
- **Pattern-Matching Ergonomics:** Added `|` or-patterns (`-1 | 0 | 1 =>`, `Color::Red | Color::Yellow =>`) and `if` match guards (`Some(x) if x > 10 =>`) with sound exhaustiveness.
- **Typed Error Helpers:** Added `expect`, `ok_or`, `unwrap_or_else`, `map` on `Option<T>` and `expect`, `unwrap_err`, `ok`, `unwrap_or_else`, `map`, `map_err` on `Result<T, E>` across x86-64 and ARM64.
- **Richer `av lsp` & VS Code Extension:** Added `textDocument/references`, `textDocument/rename`, and `textDocument/formatting` in `av lsp` and `LaRoft.avon-lang` (`1.3.0`).

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.3.0` (`build\compiler\av.exe`):** **`279/279 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`392/392 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,187,328 B`, `3,234 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.

---

## 4. Next Milestone

Proceed to **`v1.4.0` — Cross-Platform Foundation** (`extern "C"` FFI, multi-target `av.toml` profiles, macOS `.app` & Linux `.deb` packaging in `av package`, expanded ARM64 stdlib parity).
