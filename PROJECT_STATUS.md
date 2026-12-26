# Project AVON — Status Report (`v0.9.5` — Cross-Platform ARM64 Native Backend: Linux ARM64, macOS Apple Silicon & Android `.so`)

**Date:** 2026-12-26
**Current Version:** **`v0.9.5` (canonical modular Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,644,032 B** | `DE56001FFFA61C04E12A05CDF435CE7FBD25CB1DEC8C8137B8DE4CB1D9E31C66` | Stage 3 modular compiler (unoptimized `av2` build, 16 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,453,568 B** | `A63C60D6A8A8B3E0CAC009DC466367074797141CE808DBD06AF1AA058CFDAD96` | **Exact SHA-256 fixpoint (`gen2 == gen3`) with x86-64 + ARM64 backends!** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,453,568 B** | `A63C60D6A8A8B3E0CAC009DC466367074797141CE808DBD06AF1AA058CFDAD96` | **Canonical `v0.9.5` Windows self-hosted compiler** (5 targets: `windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `android-arm64`) |
| `av` (Linux x64 ELF64 host) | `av.exe --target linux-x64` | **1,458,416 B** | `186D5DB1DE44A9E39620F1F7A48D62CE1DBF8184C5C05D06E85FEE0DE6FE6289` | **Native Linux x86-64 host compiler** (Linux-on-Linux fixpoint + pure-AVON `selfhost.av` verified in CI) |

---

## 2. Test Totals & Benchmarks

- **Canonical modular Stage 3 `v0.9.5` (`build\compiler\av.exe`):** **`264/264 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Targets Verified Live on Real Hardware CI:** Windows x86-64 (`windows-latest`), Linux x86-64 (`ubuntu-latest`), Linux ARM64 & Android ARM64 `.so` (`ubuntu-24.04-arm` — all 8 ARM64 binaries byte-for-byte parity + live `ctypes.CDLL` `dlopen`/`dlsym`); macOS Apple Silicon Mach-O (`--target macos-arm64`) headers & every 4096B SHA-256 `CS_CodeDirectory` page hash verified in `264/264` tests (`macos-15` live job wired in CI)

---

## 3. Next Recommended Task

Proceed to **`v1.0.0` — Stable Language Release** (frozen v1.0 spec, official Windows GUI Setup Wizard, audited stdlib/runtime, published npm + WinGet + VS Code Marketplace).
