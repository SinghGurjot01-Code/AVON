# Project AVON — Status Report (`v1.6.0` — AVON Pi)

**Date:** 2026-12-27
**Current Version:** **`v1.6.0` (canonical 18-module Stage 3 self-hosted compiler `build\compiler\av.exe`, Linux x64 `av`, & Linux ARM64 `av_linux_arm64`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.6.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.6.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.6.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **2,010,112 B** | `6BA20537808B4A007CFBFC4900D57F0E68134FF295F92C6CB99F32F586D73E0B` | Stage 3 modular compiler (unoptimized `av2` build, 18 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,263,616 B** | `61232D7660D97F4B2E127212D72899DDFD78B831EBBAEC445F1230A8095DD75E` | **-37.1% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,263,616 B** | `61232D7660D97F4B2E127212D72899DDFD78B831EBBAEC445F1230A8095DD75E` | **Canonical `v1.6.0` Windows self-hosted compiler** |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,268,528 B** | `200797C2817F22BF42484D16037D7869AB5D29DAB6624DE79ECA54A98800FBD3` | **Native Linux x86-64 host compiler** |
| `build\compiler\av_linux_arm64` | `av.exe --target linux-arm64` | **1,645,168 B** | `4C0A5DB7141FAB9481079CA3D304F98D01072881CD93AFBA7CE6FCBAAC903305` | **Native Linux ARM64 host compiler** |

---

## 2. Completed in `v1.6.0`

- **Full Linux ARM64 Syscall Parity & Native Host Compiler:** `#14`–`#16` (`argc`/`argv`), `#18` (`fchmod 0755`), `#21` (`clone`+`execve`+`wait4`), `#26` (`openat(O_DIRECTORY=0x4000)`+`getdents64`), `#30` (`envp`), `#31` (`getcwd`), runtime `/proc/self/exe` `e_machine == 183` detection, native `av run`/`av test` on `linux-arm64`, and live Linux-ARM64-on-ARM64 fixpoint check on `ubuntu-24.04-arm` CI.
- **Raw fd & `ioctl` Intrinsics (`#54`–`#58`):** `__ioctl`, `__fd_open`, `__fd_read`, `__fd_write`, `__fd_close` on Linux x86-64 & Linux ARM64 (safe `-1` error on Windows, blocked with `E115` under `--freestanding`).
- **Project Templates (`av new --template app|iot|lib`):** Added `iot` (Raspberry Pi + freestanding + desktop `av.toml` profiles) and `lib` (`src/lib.av`) scaffolds.
- **Linux Device Modules (`std.gpio`, `std.i2c`, `std.spi`, `std.uart` — 22 total stdlib modules):** Pure-AVON `Result<T, str>` wrappers with `Drop` fd cleanup *(physical Raspberry Pi pin-level validation pending on-device hardware testing)*.

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.6.0` (`build\compiler\av.exe`):** **`292/292 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`405/405 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,263,616 B`, `4,593 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.

---

## 4. Next Milestone

Proceed to **`v1.7.0` — AVON Embedded** (bare-metal ARM Cortex-M code generation, linker scripts, startup vector table, static/pool memory helpers, HAL/BSP, QEMU validation).
