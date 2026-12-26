# Project AVON — Status Report (`v1.1.0` — Developer App Packaging & Register-Allocated Native Codegen)

**Date:** 2026-12-26
**Current Version:** **`v1.1.0` (canonical 17-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.1.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.1.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,741,312 B** | `2135C68399A45D24720FDFA9B72B64BEDB769A745A71DA0C60B81B500D3A2062` | Stage 3 modular compiler (unoptimized `av2` build, 17 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,462,784 B** | `D2171380AF1CFB3659261DE782D5BD7455AFBF9C95656F0BC0743168DC1F8AA0` | **-16.0% smaller via optimizer + `r12`–`r15` regalloc + imm fusion (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,462,784 B** | `D2171380AF1CFB3659261DE782D5BD7455AFBF9C95656F0BC0743168DC1F8AA0` | **Canonical `v1.1.0` Windows self-hosted compiler** (bit-for-bit identical to GitHub Release `bin/av.exe`) |
| `av` (Linux x64 ELF64 host) | `av.exe --target linux-x64` | **1,466,592 B** | `6193BC9B396333F1AA757CD77DC632D3F4246535FC7B6B087E192DDC7AFCC0D7` | **Native Linux x86-64 host compiler** (bit-for-bit identical to GitHub Release `bin/av`) |

### Published `v1.1.0` Release Assets (`51912898021`)

| Asset | Size | SHA-256 |
| --- | --- | --- |
| `avon-v1.1.0-windows-x86_64-setup.exe` | **2,500,513 B** | `7539577279B35A572AC0CBBEFAA1156E5AA0ECC9991751DE02C98DA3F75BD6DA` |
| `avon-v1.1.0-windows-x86_64.zip` | **666,354 B** | `C30BF4CE4A8B3C4FAE17ED8BF9197953DF24BE86C9E28E58D1B4E4D020C7772B` |
| `avon-v1.1.0-linux-x86_64.tar.gz` | **594,199 B** | `18D20C843CDE81CBCA8EC896753EF3F1FA03B60F8380C4FD0CDFD50982B0C4D5` |
| `bin/av.exe` (inside Windows ZIP) | **1,462,784 B** | `D2171380AF1CFB3659261DE782D5BD7455AFBF9C95656F0BC0743168DC1F8AA0` |
| `bin/av` (inside Linux tar.gz) | **1,466,592 B** | `6193BC9B396333F1AA757CD77DC632D3F4246535FC7B6B087E192DDC7AFCC0D7` |
| `SHA256SUMS.txt` | **451 B** | Published alongside release assets |

---

## 2. Test Totals & Verification

- **Canonical modular Stage 3 `v1.1.0` (`build\compiler\av.exe`):** **`269/269 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`382/382 passed, 0 failed`**
- **Developer App Packager (`av package --installer`):** Verified end-to-end on [examples/packager_demo/](examples/packager_demo/) — compiled `hello_app.exe` (`2,560 B`), generated `.iss`, built standalone GUI installer (`2,098,028 B`), silently installed, ran (`Hello from packaged AVON app!`), and silently uninstalled.
- **Live 4-Platform Hardware CI (`51912105675` — ALL 4 GREEN):** `windows-latest`, `ubuntu-latest`, `ubuntu-24.04-arm` (Linux ARM64 + live `ctypes.CDLL` Android `.so`), `macos-15` (Apple Silicon Mach-O + built-in SHA-256 `LC_CODE_SIGNATURE`).
- **Benchmarks ([docs/BENCHMARKS.md](docs/BENCHMARKS.md)):** Windows 11 `arith(50M)` `448.1 -> 146.0 ms` (**3.07×**), `fib(35)` `172.8 -> 98.9 ms` (**1.75×**), `sieve(100k)` `22.1 -> 12.8 ms` (**1.73×**); Linux `sieve(100k)` `1.2 ms` (beats Go `1.6 ms`), `hello` compile `0.8 ms`.

---

## 3. Next Milestone

Proceed to **`v1.2.0` — Deeper Optimizer & Ecosystem Growth** (leaf-function inlining, loop-bounds check hoisting, ARM64 `x19`–`x28` register caching, macOS `.app` & Linux `.deb` packager targets).
