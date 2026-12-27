# Project AVON — Status Report (`v2.0.0` — AVON Platform)

**Date:** 2026-12-27
**Current Version:** **`v2.0.0` (canonical 21-module Stage 3 self-hosted compiler: 7 native targets, 24 stdlib modules, 3 flagship apps)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v2.0.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v2.0.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v2.0.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `7C9AAF7BA5FCF2FD9C61FE763A7E2170CF0099CCF49508118F55ABE9F85C2149` | Stage 2 single-file seed (`524,288` tokens, `262,144` AST nodes) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **2,279,936 B** | `67597E8D9B04D550AD2BB2BE9C19F2B91BB9C364158C78D7A008611318D2D6A3` | Stage 3 modular compiler (unoptimized `av2` build, 21 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,418,240 B** | `7436198E1F56FACB00D13927C3DC7B9A1F446A9F1ADFE5854FCAEF7B6B6FB577` | **-37.8% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,418,240 B** | `7436198E1F56FACB00D13927C3DC7B9A1F446A9F1ADFE5854FCAEF7B6B6FB577` | **Canonical `v2.0.0` Windows self-hosted compiler** |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,424,432 B** | `5D120CFF7ACF170F6E1B5040DBD8804C628ADB4003FE895863D83543CFE210B2` | **Native Linux x86-64 host compiler** |
| `build\compiler\av_linux_arm64` | `av.exe --target linux-arm64` | **1,850,224 B** | `F262F5F1B1C3661F4C169074839079D82F0A27CCA5ED9E982122D83D8F9EA014` | **Native Linux ARM64 host compiler** |

---

## 2. Completed in `v2.0.0` — AVON Platform

- **3 Flagship Applications (`apps/`):** `avon_store` (`57,344 B`, WAL KV store), `avon_server` (`89,600 B`, HTTP/1.1 + JSON service), and `avon_desk` (`51,712 B`, file-integrity & workspace utility), all built & tested end-to-end.
- **Stable `v2.0.0` Spec & Stdlib Docs:** Refreshed `docs/LANGUAGE_SPEC.md` and `docs/STANDARD_LIBRARY.md` (all 24 modules & 7 targets) and synced version metadata to `2.0.0` across all 7 compiler/packaging files.
- **Release Gate & Fuzz Pass:** `v200/*` tests pass including `fuzz_compiler.py --iters 150 --seed 20001` (`0` crashes).

## 2a. Completed in `v1.9.0` — Ecosystem Stabilization

- **Toolchain CLI (`av target list`, `av target info <t>`, `av doctor`):** Built-in inspection across all 7 native targets, host OS/arch, stdlib sentinel resolution, `av.toml`, and `av.lock`.
- **Reproducible `av.lock` SHA-256 Pinning:** Pure-AVON FIPS 180-4 SHA-256 content hashes recorded per path dependency (`src/lib.av` or `av.toml`).
- **`std.json` (24th stdlib module):** Explicit `enum JsonValue` + arena-backed `JsonDoc` (with `Drop`), parser, query helpers, and `stringify()`.
- **Fuzz Harness & Docs:** `tools/test/fuzz_compiler.py` (`80 cases, 0 crashes`) and `docs/TOOLCHAIN.md`.

## 2a. Completed in `v1.8.1` — Ergonomics & Basics Polish

- **Compound Assignment (`+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`):** Tokens `71`–`80`, parser desugaring across `mut` variables, array/slice/vec indices, struct fields, and deref pointers with full `E020`/borrow/bounds/overflow checks.
- **Nested Block Comments (`/* /* */ */`):** Depth-counted in both lexer (`E014` if unclosed) and shared formatter (`av fmt` / `av lsp`).
- **Raw (`r"..."`) & Multi-Line (`"""..."""`) Strings:** Verbatim raw strings, CRLF→LF normalized multi-line strings, and formatter preservation of whitespace/indentation.
- **Hex & Unicode Escapes (`\xHH`, `\u{...}`):** 1–4 byte UTF-8 encoding in strings, scalar codepoints in `char` literals, `f"..."` support, surrogate/range validation (`E003`).
- **Token Buffer Expansion:** Doubled from `262,144` (16 MiB) to `524,288` tokens (32 MiB) in `bootstrap/stage2/av2.av`, `compiler/types/types.av`, and `compiler/lexer/lexer.av`.

## 2a. Completed in `v1.8.0` — WebAssembly (`wasm32`)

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

- **Canonical modular Stage 3 `v2.0.0` (`build\compiler\av.exe`):** **`312/312 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`425/425 passed, 0 failed`**
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.
- **Live WebAssembly (`wasm32`) Execution (`node examples/web/run_wasm.mjs`):** Passed locally on Node.js `v24.13.1` and wired into `ubuntu-latest` CI.

---

## 4. Next Milestone (Post-`v2.0.0`)

Independent validation (physical Raspberry Pi / Cortex-M silicon testing, external repos & long-running fuzzing), `wasm32` WASI/indirect-calls/block-freeing, website/docs/npm `2.0.0` rollout, and optional `AV Code` (Code - OSS based) preview.
