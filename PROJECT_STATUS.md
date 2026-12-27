# Project AVON — Status Report (`v1.7.0` — AVON Embedded)

**Date:** 2026-12-27
**Current Version:** **`v1.7.0` (canonical 20-module Stage 3 self-hosted compiler: x86-64 + ARM64 + ARMv7-M Thumb-2 Cortex-M3)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.7.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.7.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.7.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **2,100,224 B** | `384AF627A8431D9F04B1F596012AA46E208574992178A55D4D97157C75C4EB4B` | Stage 3 modular compiler (unoptimized `av2` build, 20 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,320,448 B** | `4FF26780A648905C4D2D5B39E4FE29ADD37290D29A89BD87472D4D7D4010D47B` | **-37.1% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,320,448 B** | `4FF26780A648905C4D2D5B39E4FE29ADD37290D29A89BD87472D4D7D4010D47B` | **Canonical `v1.7.0` Windows self-hosted compiler** |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,326,192 B** | `053F895BA67B9F8CE58C4343E8C6ECDA05D1E9A9F778C612C3812851E33D7C2C` | **Native Linux x86-64 host compiler** |
| `build\compiler\av_linux_arm64` | `av.exe --target linux-arm64` | **1,715,120 B** | `4FE590BEC6DF3D47D58872EEB0F69A76BC3CF7AE9BC6E8BFA0FF21C238EA6DAE` | **Native Linux ARM64 host compiler** |

---

## 2. Completed in `v1.7.0` — AVON Embedded

- **Bare-Metal ARM Cortex-M3 (`thumbv7m-none-eabi`, `target_os == 5`):** Custom zero-LLVM Thumb-2 machine-code generator (`compiler/codegen/codegen_thumb.av`) + ELF32 (`EM_ARM=40`, EABI5) & flat Flash `.bin` writer (`compiler/linker/elf_arm_writer.av`) with built-in 16-entry Cortex-M vector table.
- **MMIO & Halt Core Intrinsics (`#59`–`#63`):** `__mmio_read_u32`, `__mmio_write_u32`, `__mmio_read_u8`, `__mmio_write_u8`, `__cpu_halt` across x86-64, ARM64, and Thumb-2 (`--freestanding` safe).
- **`std.hal` (23rd stdlib module) & `examples/embedded/lm3s_hello.av`:** MMIO helpers, `Lm3sUart0`, `SysTick`, reference linker map `targets/cortex_m/lm3s6965evb.ld`, and `docs/EMBEDDED.md` *(verified in QEMU `lm3s6965evb` emulation; physical silicon flashing pending hardware testing)*.

## 2b. Completed in `v1.6.0` / `v1.6.1`

- **Verified ARM64 Fixes (`v1.6.1`):** Fixed `#26` `getdents64` `SP`/`XZR` (`add sp, uxtx`), `op == 49` (`IR_VEC_GROW` `a64_load_x` vs `a64_lea_x` enabling `Vec::push()` on all ARM64 targets), `eor #1` `N=1` bitmask (`0xD2400000`), and `b.hi` → `b.hs` bounds checks in `#15`/`#16`/`#30`.
- **Tri-Platform Release (`v1.6.1`):** Publishes `windows-x86_64`, `linux-x86_64`, and `linux-arm64` with live-verified SHA-256 self-hosting fixpoints.

- **Full Linux ARM64 Syscall Parity & Native Host Compiler:** `#14`–`#16` (`argc`/`argv`), `#18` (`fchmod 0755`), `#21` (`clone`+`execve`+`wait4`), `#26` (`openat(O_DIRECTORY=0x4000)`+`getdents64`), `#30` (`envp`), `#31` (`getcwd`), runtime `/proc/self/exe` `e_machine == 183` detection, native `av run`/`av test` on `linux-arm64`, and live Linux-ARM64-on-ARM64 fixpoint check on `ubuntu-24.04-arm` CI.
- **Raw fd & `ioctl` Intrinsics (`#54`–`#58`):** `__ioctl`, `__fd_open`, `__fd_read`, `__fd_write`, `__fd_close` on Linux x86-64 & Linux ARM64 (safe `-1` error on Windows, blocked with `E115` under `--freestanding`).
- **Project Templates (`av new --template app|iot|lib`):** Added `iot` (Raspberry Pi + freestanding + desktop `av.toml` profiles) and `lib` (`src/lib.av`) scaffolds.
- **Linux Device Modules (`std.gpio`, `std.i2c`, `std.spi`, `std.uart` — 22 total stdlib modules):** Pure-AVON `Result<T, str>` wrappers with `Drop` fd cleanup *(physical Raspberry Pi pin-level validation pending on-device hardware testing)*.

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.7.0` (`build\compiler\av.exe`):** **`296/296 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`409/409 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,263,616 B`, `4,593 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.

---

## 4. Next Milestone

Proceed to **`v1.8.0` — AVON Mobile & Web** (WebAssembly `wasm32` zero-LLVM binary emitter with live Node.js/browser execution, plus mobile packaging refinements).
