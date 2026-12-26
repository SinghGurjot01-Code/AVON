# Project AVON — Status Report (`v1.0.0` — Stable Language Release)

**Date:** 2026-12-26
**Current Version:** **`v1.0.0` (canonical 16-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,644,032 B** | `3944E1242B1456363381A8C8D56B5D8EB519B49057ED99B3A2CE79C6F4D6B786` | Stage 3 modular compiler (unoptimized `av2` build, 16 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,453,568 B** | `32C67F3132CAAD7D428001F737587019E3B7F5E8DE2AD64F7DCEE95B63573E63` | **Exact `v1.0.0` SHA-256 fixpoint (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,453,568 B** | `32C67F3132CAAD7D428001F737587019E3B7F5E8DE2AD64F7DCEE95B63573E63` | **Canonical `v1.0.0` Windows self-hosted compiler** (5 targets) |
| `av` (Linux x64 ELF64 host) | `av.exe --target linux-x64` | **1,458,928 B** | `F8D2918470E8FA8171186B404610CC1ECAA7DC04FBA9C84218DAE3C41EE5E743` | **Native Linux x86-64 host compiler** (Linux-on-Linux fixpoint verified in CI `51909886080`) |

---

## 2. Test Totals & Verification

- **Canonical modular Stage 3 `v1.0.0` (`build\compiler\av.exe`):** **`267/267 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`380/380 passed, 0 failed`**
- **Windows GUI Setup Wizard (`avon-v1.0.0-windows-x86_64-setup.exe`):** Built via Inno Setup 6, silent install + `av run hello.av` + silent uninstall verified locally; published on [GitHub Release `v1.0.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.0.0) (workflow `51910190901`).
- **Published `v1.0.0` Release SHA-256 Checksums:**
  - `avon-v1.0.0-windows-x86_64-setup.exe`: `446978F4D5D685891EA93E99FCE892CBB1BB9EC23BB31272C605D4DDFD0ED4FE`
  - `avon-v1.0.0-windows-x86_64.zip`: `B32D6834873AE29D053A0274D62F9C2C6727197745C97BBC94C1DC020F2C93C4`
  - `bin/av.exe`: `32C67F3132CAAD7D428001F737587019E3B7F5E8DE2AD64F7DCEE95B63573E63` (bit-for-bit identical between local Windows 11 and GitHub `windows-latest`!)
  - `avon-v1.0.0-linux-x86_64.tar.gz`: `82A55D86D163940FDED2F51B375675C94A4DB76AFBDA4D6F81C8F31D1FA902E1`
  - `bin/av`: `F8D2918470E8FA8171186B404610CC1ECAA7DC04FBA9C84218DAE3C41EE5E743`
- **Live 4-Platform Hardware CI (`51909886080` — ALL 4 GREEN):** Windows x86-64 (`windows-latest`), Linux x86-64 (`ubuntu-latest`), Linux ARM64 & Android ARM64 `.so` (`ubuntu-24.04-arm`), macOS Apple Silicon ARM64 Mach-O with built-in SHA-256 `LC_CODE_SIGNATURE` (`macos-15`).
- **Honest Cross-Language Benchmarks:** Recorded in [docs/BENCHMARKS.md](docs/BENCHMARKS.md) (Windows 11 x86-64 local + Ubuntu x86-64 CI).

---

## 3. Next Milestone

Proceed to **`v1.1.0` — Developer App Packaging & Custom Installers** (`av package --installer` for developer-built AVON apps) and post-1.0 register-allocation / inlining optimizations.
