# Project AVON — Status Report (`v2.3.0` — Hardening, TCO, Source-Mapped Panics & Agentic JSON)

**Date:** 2026-12-31
**Current Version:** **`v2.3.0` (canonical 22-module Stage 3 self-hosted compiler: 7 native targets, 24 stdlib modules, 3 reference apps)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** `v2.3.0` on `main` (`v2.1.0` frozen at `d6f0d5e`, `v2.2.0` frozen at `c9713a8`)
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v2.3.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `7C9AAF7BA5FCF2FD9C61FE763A7E2170CF0099CCF49508118F55ABE9F85C2149` | Stage 2 single-file seed (`524,288` tokens, `262,144` AST nodes) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **2,623,488 B** | `571DA36A785FA665A74B6B761D5E223166DBBF78819BFF7897609E8746C79B9B` | Stage 3 modular compiler (unoptimized `av2` build, 22 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,638,912 B** | `F1517C8DA13B18D39DF1964E222045EA08D8874BD25B35B0A5562A2891E1F348` | **`gen2 == gen3` exact SHA-256 fixpoint** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,638,912 B** | `F1517C8DA13B18D39DF1964E222045EA08D8874BD25B35B0A5562A2891E1F348` | **Canonical `v2.3.0` Windows self-hosted compiler** |
| `bin/av` (linux-x64) | CI Release `52916350092` | **743,974 B** (tar.gz) | `3E32B06CA878B07F42BB9E6F269D69136EB99C292B657CC7314A47357EF4AFE9` | **Verified Linux-on-Linux fixpoint** |
| `bin/av` (linux-arm64) | CI Release `52916350092` | **797,468 B** (tar.gz) | `2928BBC590DA4B90632F1986F9959EA63BD2C1E51CFC0DC93A8043CEF6BC0613` | **Verified Linux-ARM64-on-ARM64 fixpoint** |

---

## 2. Completed in `v2.3.0` — Hardening, TCO, Source-Mapped Panics & Agentic JSON

- **Self-TCO & Bounded 1-Level Recursive Self-Inlining (`optimizer.av`, slots `1936`/`1944`) + Direct GPR ALU/`lea x3` (`codegen.av`):** `fib35` (`96.41 ms`) now beats `Zig ReleaseSafe` (`101.52 ms`, `0.95×`); `fib40` dropped from `1.60×` → `1.07×`; `arith50m` dropped from `1.89×` → `1.67×`.
- **Differential Fuzzing (`tools/test/diff_fuzz.py`) & `wasm32` `f32` Fix (`wasm_writer.av`):** 12 valid program families across `Debug == Release == Wasm32` caught and fixed native `wasm32` `f32` IEEE-754 ops/casts/neg (`2,000+` cases, `0` mismatches/crashes).
- **Source-Mapped Runtime Panics (`types.av`, `ir.av`, `optimizer.av`, `codegen.av`, `codegen_arm64.av`):** Hosted x86-64 & ARM64 emit `runtime panic: <kind> at <file>:<line>:<col>` (preserving location through inlining/TCO); `--freestanding` remains minimal (`ud2`/`brk #1`).
- **Canonical `compiler/types/constants.av` (22nd module) & Explicit Arena Bounds Guards** (100% Stage 2 `av2.exe` compatible).
- **C ABI Parity Audit (`tools/test/c_abi_parity.py` vs Clang 21.1.0), `std.crypto` OOM Guards & Hardened WAL `avon_store`:** `8/8` 64-bit struct offsets match Clang byte-for-byte (sub-64-bit 8-byte slots documented honestly until `#[repr(C)]`); `avon_store` upgraded with per-record SHA-256 checksums, escaping, `verify`, `recover`, staged `compact`, `prefix`, and `--self-test`.
- **AI-Agent Workflow (`av check --json` / `av build --json` / `--format json` + `AGENTS.md`):** Zero-stderr RFC 8259 JSON diagnostics for coding agents and CI pipelines.

## 2a. Completed in `v2.2.0` — Loop-Invariant Code Motion, SysV Linux x64 XMM, Tighter Frames & IQR Benchmarks

- **`opt_licm` (`optimizer.av`, slot `1928`):** Hoists pure loop-invariant float constants, scalar copies, casts, and IEEE-754 float ops (`+ - * /`) out of clean single-entry loops (`mandel400`: all 6 constants + `2.0/size` + `2.5/size` hoisted above both loops). Caught and fixed `1904` (`ptr_extern_lib`) collision and `fn_at` stride bug (`fid * 96` → `__bit_shl(fid, 7)`).
- **SysV Linux x64 `xmm6–xmm13` (`codegen.av`)** & **ARM64 `prev_d0_id` skip-store (`codegen_arm64.av`)**.
- **`adj_tmp` `imm_mode` skip + `4×` local priority (`codegen.av`)** — killed `arith50m`'s `[rbp - 0xa0]` spill while keeping `n` in `rdi`, `t1` in `r15`, `t2` in `rbx`, `t3` in `rsi`.
- **`tighten_fn_frame`** — shrank `fib35` (`0xe0 → 0x90`) and `arith50m` (`0x120 → 0xd0`).
- **IQR Benchmark Reporting (`run_benchmarks.py`)** & **Node 24 GH Actions (`ci.yml`, `release.yml`)**; `ROADMAP.md` synced to `v2.3.0` → `v3.0.0`.

## 2a. Completed in `v2.1.0` — x86-64 & ARM64 Release Perf, `&mut` Reborrow & Android 16 KB `.so`

- **`&mut` Parameter Reborrowing (`semantic.av`):** Sequential/recursive reborrows work cleanly (`qsort50k.av`) while double-`&mut` aliasing in the same call stays rejected with `error[E092]`.
- **Android ARM64 `.so` 16 KB Alignment & `DT_SONAME` (`elf_arm64_writer.av`):** Raised `PT_LOAD` alignment and rounding to `16384` bytes and added `DT_SONAME = "libavon.so"`.
- **x86-64 Stage C (`codegen.av`, `optimizer.av`, `main.av`):** Fixed `lm+8 != 0` local-banning bug, expanded to `7` GPR (`r12–r15, rbx, rsi, rdi` on Win64; `5` on SysV Linux) + `xmm6–xmm13` float regs (Win64 `--release`), loop-depth weighting (`16^depth`), conservative `build_no_trap_flags`, `lea`/`shl` strength reduction, copy-coalescing, fused `cmp`/`ucomisd`+`jcc`. Up to **2.35×** faster (`mandel400`: `177.57` → `75.49 ms`).
- **ARM64 Stage C (`codegen_arm64.av`):** Ported `x19–x26` + `d8–d15`, reused `build_no_trap_flags`, `add rd, rn, rn, lsl #1`/`lsl`, direct 3-op ALU/FP, copy-coalescing, fused `cmp`/`fcmp`+`b.cc`; Capstone AArch64-verified (`420,658` insns).
- **9-Workload Benchmark Suite & `v210/*` Tests:** Committed under `examples/benchmarks/suite/` + `tools/scripts/run_benchmarks.py` + `docs/BENCHMARKS.md` + 3 new regression tests.

## 2a. Completed in `v2.0.0` — AVON Platform

- **3 Reference Applications (`apps/`):** `avon_store` (WAL KV store), `avon_server` (lightweight HTTP/1.1 + JSON demo server), and `avon_desk` (lightweight file-integrity & workspace demo utility), all built & tested end-to-end.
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

- **Canonical modular Stage 3 `v2.3.0` (`build\compiler\av.exe`):** **`319/319 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`432/432 passed, 0 failed`**
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.
- **Differential Fuzzing (`tools/test/diff_fuzz.py --wasm`):** `2,300+` valid programs (`Debug == Release == Wasm32`), `0` mismatches, `0` crashes.
- **C ABI Parity (`tools/test/c_abi_parity.py`):** `8/8` 64-bit & nested struct offsets exact vs Clang 21.1.0.

---

## 4. Next Milestone (`v2.4.0`)

`#[repr(C)]` sub-64-bit struct packing (`c_abi_parity.py --strict-sub64` 18/18 vs Clang), `#[cfg(...)]` conditional compilation, capturing closures with borrow checking, lightweight `@derive(Eq, Clone, Debug)`, and next-gen compiler scaling / agentic tooling upgrades.
