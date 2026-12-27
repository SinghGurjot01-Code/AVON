# Project AVON — Status Report (`v1.5.0` — AVON Core & Freestanding)

**Date:** 2026-12-27
**Current Version:** **`v1.5.0` (canonical 18-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.5.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.5.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.5.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,966,080 B** | `47CE7A1C0A328F129A5DEB917A8A3B4776624142F51837D33EA730233BD38DE3` | Stage 3 modular compiler (unoptimized `av2` build, 18 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,234,432 B** | `3ADC023B387CDCDD516CDD2A9B85C26E63030C019FEA0416C39E92BAEA1F6D2C` | **-37.2% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,234,432 B** | `3ADC023B387CDCDD516CDD2A9B85C26E63030C019FEA0416C39E92BAEA1F6D2C` | **Canonical `v1.5.0` Windows self-hosted compiler** (PE32+ `CheckSum` verified via `imagehlp`) |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,238,240 B** | `357DFC1E42792C3C3F32EFA8ED53100C6107575A606DE5B4109976F606FF2B4E` | **Native Linux x86-64 host compiler (bit-for-bit identical to GitHub Release `bin/av`)** |

### Published `v1.5.0` Release Assets (Release Workflow [`52013989788`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52013989788) & 4-Platform CI [`52013984096`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52013984096))

| Asset | SHA-256 |
| --- | --- |
| `avon-v1.5.0-windows-x86_64-setup.exe` | `E85CEDAC953ACB69A88030EC9302519013BDC8F1E977417774C975D982B71094` |
| `avon-v1.5.0-windows-x86_64.zip` | `E49E14ACCC44C183021CE8EEE5B54C7339358A449FB9F4988CE7C5C55FE47E97` |
| `avon-v1.5.0-linux-x86_64.tar.gz` | `C5B80FA31F7CCEE0A628CF9C8A71577C47EFDE729EE78CD57DCE40E6C74FA5EA` |
| `bin/av.exe` *(bit-for-bit local == CI)* | `3ADC023B387CDCDD516CDD2A9B85C26E63030C019FEA0416C39E92BAEA1F6D2C` |
| `bin/av` *(bit-for-bit local == CI)* | `357DFC1E42792C3C3F32EFA8ED53100C6107575A606DE5B4109976F606FF2B4E` |

---

## 2. Completed in `v1.5.0`

- **Zero-OS `--freestanding` Compilation Mode:** Added `--freestanding` CLI flag and `av.toml` `freestanding = true` profile support emitting 3-section PE32+ images with zero `.idata`/DLL imports, static ELF64 x86-64 images with zero `syscall` (`0F 05`) instructions, and ARM64 ELF64/`.so` images with zero `svc #0` instructions and bare-metal `ud2`/`brk #1` traps.
- **Compile-Time Capability Diagnostics (`E115`):** Enforces AVON Core vs Hosted boundary at compile time (`print`, `Box`, `Vec`, `str_concat`, `f"..."`, `extern "C" "<lib>"`, and OS/heap intrinsics rejected with `E115` in `--freestanding` mode).
- **Compile-Time Target Constants:** Added `TARGET_OS`, `TARGET_ARCH`, `TARGET_FREESTANDING`, `TARGET_PTR_BITS`, and `TARGET_OS_ID` (constant-folded in both `const` decls and runtime expressions).
- **Freestanding Allocator Module (`std.alloc`, 18th stdlib module):** Pure-AVON `Allocator` trait, `BumpBuffer`, and O(1) intrusive-freelist `FixedPool` operating on caller-supplied stack/static buffers with zero OS/heap dependencies.
- **Documentation & Examples:** Added [docs/CORE_AND_FREESTANDING.md](docs/CORE_AND_FREESTANDING.md), [std/alloc/README.md](std/alloc/README.md), and [examples/basics/freestanding_alloc_demo.av](examples/basics/freestanding_alloc_demo.av).

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.5.0` (`build\compiler\av.exe`):** **`288/288 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`401/401 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,234,432 B`, `3,609 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.

---

## 4. Next Milestone

Proceed to **`v1.6.0` — AVON Pi** (mature Linux ARM64/Raspberry Pi profiles, cross-compilation workflows, and hardware-validated GPIO/SPI/I2C/UART libraries).
