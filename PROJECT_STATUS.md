# Project AVON — Status Report (`v1.2.0` — Compiler Excellence)

**Date:** 2026-12-27
**Current Version:** **`v1.2.0` (canonical 17-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.2.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.2.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.2.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,829,888 B** | `4386A586FE0F17E99CDEF7C4B4272C2775669554B5DF0154F5369C2EE2B92035` | Stage 3 modular compiler (unoptimized `av2` build, 17 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,146,368 B** | `9D0BAE1A347517F9170F3FB558EA339FC709DAA6BA6140B59332EED06A576889` | **-21.6% smaller vs `v1.1.0`, -37.4% vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,146,368 B** | `9D0BAE1A347517F9170F3FB558EA339FC709DAA6BA6140B59332EED06A576889` | **Canonical `v1.2.0` Windows self-hosted compiler** (valid PE32+ `CheckSum` verified via `imagehlp`) |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,151,616 B** | `BB90D3DC20FC1488AD5D6C3FC5D528D13756FEC0D4D4814819EA31F3497AFF89` | **Native Linux x86-64 host compiler (-21.5% vs `v1.1.0`, bit-for-bit identical to GitHub Release `bin/av`)** |

### Published `v1.2.0` Release Assets (Release Workflow [`52007662799`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52007662799) & 4-Platform CI [`52007658584`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52007658584))

| Asset | Size | SHA-256 |
| --- | --- | --- |
| `avon-v1.2.0-windows-x86_64-setup.exe` | **2,498,672 B** | `28A96816AD749E22C30808FAE5FB682B159B6C18300F4EAD02C040DCDF4D3DC4` |
| `avon-v1.2.0-windows-x86_64.zip` | **608,739 B** | `4E6DE93FCED21F3F24F4914DC9CA6B0392E9CC00E04D29F76AAA758A0AB4D47A` |
| `avon-v1.2.0-linux-x86_64.tar.gz` | **540,089 B** | `9F17D4F750C9B27C77F2AD91919781527197FD1777011BB6D29A910FAFF8C303` |
| `bin/av.exe` (inside Windows ZIP) | **1,146,368 B** | `9D0BAE1A347517F9170F3FB558EA339FC709DAA6BA6140B59332EED06A576889` |
| `bin/av` (inside Linux tar.gz) | **1,151,616 B** | `BB90D3DC20FC1488AD5D6C3FC5D528D13756FEC0D4D4814819EA31F3497AFF89` |
| `SHA256SUMS.txt` | **451 B** | Published alongside release assets |

---

## 2. Completed in `v1.2.0` (Stages 1–5)

- **Stage 1 (Docs & Packaging Hygiene):** Approved `v1.2.0`–`v2.0.0` strategic roadmap in [ROADMAP.md](ROADMAP.md), refreshed [docs/TUTORIAL.md](docs/TUTORIAL.md) & [docs/INSTALL.md](docs/INSTALL.md), updated `avon-lang` npm homepage to `https://avon.laroft.site/`, and made VS Code extension installation opt-in via official CLI (`LaRoft.avon-lang`).
- **Stage 2 (Warnings & Diagnostics):** Implemented `W001`/`W002`/`W003` warnings, `--deny-warnings` gate (`0` warnings on self-compile), `E021` expected/found type notes with cast hints, and `av lsp` `severity: 2` warning squiggles in VS Code.
- **Stage 3 (Safety-Preserving Optimizer):** Implemented Pass 0 small scalar leaf-function inlining (`--release`), Pass 2b straight-line scalar copy propagation, Pass 2c direct-store fusion, and Pass 2d local dead-store elimination — cutting compiler binary size by **-21.6%** while preserving checked overflow & bounds traps.
- **Stage 4 (PE32+ CheckSum & ARM64 Regalloc):** Implemented standard PE32+ `OptionalHeader.CheckSum` (verified via Windows `imagehlp!CheckSumMappedFile`) and ARM64 callee-saved register caching (`x19`–`x22`) across `linux-arm64`, `macos-arm64`, and `android-arm64`.
- **Stage 5 (Release Readiness):** Synchronized `1.2.0` metadata across compiler, npm (`avon-lang`), Inno Setup (`avon_setup.iss`), `install.ps1`, `package_release.ps1`, and VS Code extension (`LaRoft.avon-lang`), verified local Windows ZIP & Setup Wizard packaging, and recorded fresh Windows 11 benchmarks ([docs/BENCHMARKS.md](docs/BENCHMARKS.md)).

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.2.0` (`build\compiler\av.exe`):** **`275/275 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`388/388 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,146,368 B`, `3,078 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.
- **Windows 11 Benchmarks (`run_benchmarks.py --runs 5 --hello-runs 15`, same-run):** AVON `1.2.0` (`--release`) `fib(35)=138.8 ms`, `sieve(100k)=17.4 ms`, `arith(50M)=123.0 ms`, `hello=15.6 ms` (`2,560 B`, compile `15.6 ms`) — beat same-run Java 21 HotSpot (`148.2 / 109.6 / 144.1 ms`), Node.js v24 V8 (`217.9 / 75.4 / 128.0 ms`), and Python 3.14 (`2,209.7 / 77.0 / 14,433.8 ms`) on all 4 workloads with checked overflow traps enabled.

---

## 4. Live CI & Distribution Status

- **Live 4-Platform Hardware CI (`52007658584` — ALL 4 GREEN):** `windows-latest`, `ubuntu-latest` (Linux-on-Linux fixpoint + 14 parity examples + benchmarks), `ubuntu-24.04-arm` (live ARM64 execution with `x19`–`x22` regalloc + `ctypes.CDLL` Android `.so`), `macos-15` (Apple Silicon Mach-O execution with `x19`–`x22` regalloc + built-in SHA-256 `LC_CODE_SIGNATURE`).
- **GitHub Release:** Live at [`v1.2.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.2.0) (workflow `52007662799`).
- **WinGet (`LaRoft.AVON` `1.2.0`):** Manifest synced under `dist/winget/manifests/l/LaRoft/AVON/1.2.0/` with verified release ZIP SHA-256.
- **npm (`avon-lang@1.2.0`) & VS Code Marketplace (`LaRoft.avon-lang@1.2.0`):** Ready in `dist/npm/` and `editors/vscode/` (awaiting local `npm login` / Marketplace upload).

---

## 5. Next Milestone

Proceed to **`v1.3.0` — Language Maturity** (trait & generic constraint diagnostics, pattern-matching & closure ergonomics, typed error helpers, richer `av lsp` features).
