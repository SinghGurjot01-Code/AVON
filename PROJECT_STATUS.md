# Project AVON — Status Report (`v1.8.0` — WebAssembly `wasm32`)

**Date:** 2026-12-27
**Current Version:** **`v1.8.0` (canonical 21-module Stage 3 self-hosted compiler: x86-64 + ARM64 + ARMv7-M Thumb-2 Cortex-M3 + WebAssembly `wasm32`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.8.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.8.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.8.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `098ED6E1D66DB526D05ABAE41F3B731D4B1F71A8C7F625CD556ECC26A2A64F35` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`, `262,144` AST nodes) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **2,226,688 B** | `DE022C22E1CD340E1AB5F51D384413ED26F2B847FB30117E4D9B7B1E7D5FF0DB` | Stage 3 modular compiler (unoptimized `av2` build, 21 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,387,008 B** | `519CFFBE5FFE3D61DA5639621BD9A6A51ED5C4936669E4A906094262137484FF` | **-37.7% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,387,008 B** | `519CFFBE5FFE3D61DA5639621BD9A6A51ED5C4936669E4A906094262137484FF` | **Canonical `v1.8.0` Windows self-hosted compiler** |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,391,872 B** | `E3F048EAC7ACEFD9EDFF41309E08397BBF30CE0AA89A7B50F4ED9372ED15F347` | **Native Linux x86-64 host compiler** |
| `build\compiler\av_linux_arm64` | `av.exe --target linux-arm64` | **1,805,376 B** | `CCA5E79B1FF11A85F814125E108D6B10331F07128170C82EEC7C3F88EC25C0CD` | **Native Linux ARM64 host compiler** |

---

## 2. Completed in `v1.8.0` — WebAssembly (`wasm32`)

- **Pure-AVON WebAssembly 1.0 MVP Backend (`wasm32`, `target_os == 6`):** Custom zero-LLVM, zero-Binaryen `.wasm` binary writer (`compiler/linker/wasm_writer.av`) supporting native `i64`/`f64`, shadow stack, `memory.grow` bump heap, `br_table` multi-block CFG dispatch, `pub fn` exports, `"avon.print_*"` imports in hosted mode, and **zero imports** under `--freestanding`.
- **Examples, Browser Page & Documentation:** `examples/web/wasm_demo.av`, `examples/web/run_wasm.mjs`, `examples/web/index.html`, and `docs/WEBASSEMBLY.md` *(verified live in Node.js v24 locally and in Ubuntu CI; `IR_CALL_INDIRECT` / `IR_FN_ADDR`, WASI fs/net, and block freeing remain pending future work)*.
- **AST Arena Expansion:** Doubled AST arena from `131,072` (8 MiB) to `262,144` nodes (16 MiB) in `bootstrap/stage2/av2.av`, `compiler/types/types.av`, and `compiler/ast/ast.av`.

## 2a. Completed in `v1.7.0` — AVON Embedded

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

- **Canonical modular Stage 3 `v1.8.0` (`build\compiler\av.exe`):** **`300/300 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`413/413 passed, 0 failed`**
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.
- **Live WebAssembly (`wasm32`) Execution (`node examples/web/run_wasm.mjs`):** Passed locally on Node.js `v24.13.1` and wired into `ubuntu-latest` CI.

---

## 4. Next Milestone

Proceed to **`v1.9.0` — Ecosystem Stabilization** (package manager / dependency integrity, reproducible toolchain & installer polish, docs sync, security/fuzzing & benchmark refresh, preparing for `v2.0.0`).
