# Changelog

All notable changes to Project AVON are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versioning follows [docs/VERSIONING.md](docs/VERSIONING.md).

## [2.5.0] — 2027-01-01 (Capturing Closures, `#[derive(Eq, Clone, Debug)]`, `include_bytes`/`include_str`, Win64 C-ABI Struct-by-Value & `av bench`)

### Added
- **Borrow-Checked Capturing Closures ([compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/ir/ir.av](compiler/ir/ir.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [compiler/codegen/codegen_thumb.av](compiler/codegen/codegen_thumb.av)):** Closures (`|x: T| ...`) can now capture outer scalars, `str`, structs, enums, and other closures by value via a 16-byte `{ fn_ptr, env_ptr }` fat function representation across x86-64, ARM64, and Thumb-2. Works seamlessly with higher-order functions, escaping closures returned from functions, `Option::map`/`Result::map`, and plain function pointers (`env_ptr == 0`, zero allocation). Compile-time safety rejects capturing stack references (`&T`/`&mut T`, `E112`), mutably borrowed variables (`E112`), `Drop` heap types (`E112`), and mutating captured variables (`E020`).
- **Zero-Cost `#[derive(Eq, Clone, Debug)]` ([compiler/parser/parser.av](compiler/parser/parser.av)):** Synthesizes `impl <Name> { pub fn eq(&self, other: &<Name>) -> bool; pub fn clone(&self) -> <Name>; pub fn debug_str(&self) -> str }` directly at parse time for structs (including nested structs and `#[repr(C)]` structs).
- **Compile-Time Asset Embedding (`include_bytes("path")` & `include_str("path")`, [compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/main.av](compiler/main.av)):** Embeds binary assets (images, shaders, 3D models, fonts, embedded NULs) and UTF-8 text into `.rdata` at compile time — works on all 7 targets including `--freestanding` and `wasm32`, with automatic `.av-cache/` SHA-256 invalidation when embedded asset files change.
- **Win64 C-ABI Struct-by-Value in `extern "C"` ([compiler/codegen/codegen.av](compiler/codegen/codegen.av), [examples/ffi/raylib_binding_demo.av](examples/ffi/raylib_binding_demo.av)):** `#[repr(C)]` structs of size 1/2/4/8 bytes pass in GPR (`rcx`/`rdx`/`r8`/`r9` or stack) and return in `rax`, while `>8B` structs (`12B`, `16B`, `20B`) pass by hidden pointer and return via `sret` — unlocking direct zero-wrapper C library bindings (Raylib, SDL3, Sokol, Vulkan, stb_image). Verified with a live Clang-compiled Win64 `.dll` round-trip test.
- **Built-In Benchmarking (`av bench [--runs N] [--debug] [--json] <file.av>`, [compiler/main.av](compiler/main.av)):** Compiles in `--release` (or `--debug`), runs 1 warmup + `N` timed iterations (default `9`), and outputs `min`, `q1`, `median`, `q3`, `iqr`, `max`, `mean`, and `samples_ms` in human-readable or RFC 8259 `--json` format.

## [2.4.0] — 2026-12-31 (O(1) Hash Tables, `.av-cache/`, `#[repr(C)]` 18/18, `#[cfg(...)]`, `Mmap`/`BufIO`, ARM64 `IR_TO_STR` & Agentic CLI/MCP)

> **Packaging note:** `avon-lang@2.4.0` is published on npm; VS Code Marketplace (`LaRoft.avon-lang`) remains held at `2.3.0` until after `v2.5.0`.

### Added
- **Conditional Compilation (`#[cfg(...)]`, [compiler/parser/parser.av](compiler/parser/parser.av)):** Target-aware `#[cfg(target_os = "...")]`, `target_arch = "..."`, `freestanding`, `unix`, `not(...)`, `all(...)`, `any(...)` across top-level `import`, `const`, `type`, `struct`, `enum`, `trait`, `impl`, `fn`, `extern "C"` blocks, stacked `#[cfg(...)]` + `#[repr(C)]`, and `impl` methods (verified across `windows-x64`, `linux-x64`, `linux-arm64`, `thumbv7m-none-eabi`, `wasm32`, plus `E005` negative test).
- **O(1) Hash Tables & `.av-cache/` Incremental Caching ([compiler/types/types.av](compiler/types/types.av), [compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/main.av](compiler/main.av)):** Replaced linear lookup scans with FNV-1a open-addressing hash tables and content-hashed `.av-cache/` caching (`--no-cache` to bypass). Solo 11,285-line (`20` modules, `461` fns) benchmark: cold `av build --release` `780.32 -> 636.08 ms` (`1.23x`), warm `av check` `19.57 ms`, warm `av build --release` `22.90 ms`.
- **True C ABI Struct Layout (`#[repr(C)]`):** Natural alignment, field offsets, padding, and tail rounding for sub-64-bit scalars (`i8`/`i16`/`i32`/`u8`/`u16`/`u32`/`f32`/`bool`) and nested structs (`c_abi_parity.py --strict-sub64`: `18/18` match, `0` diffs vs Clang 21.1.0).
- **High-Throughput I/O (`std.fs::Mmap`, `std.io::BufReader` / `BufWriter`):** OS virtual-memory mapping (`E115` on `--freestanding`/`thumbv7m`/`wasm32`) and 64 KiB buffered streaming (`BufWriter 64 KiB` `1,600.0 MB/s`, `__mem_copy` `7,672.6 MB/s`).
- **Agentic Tooling & MCP:** `av inspect --json` / `--unsafe`, `av guide <topic> --json`, `av test --json`, `av doctor --json`, diagnostic `"hint"` fields, native stdio JSON-RPC 2.0 `av mcp` server (6 tools), and [skills/avon/SKILL.md](skills/avon/SKILL.md).
- **4 KiB Stack-Probe Guard & `repr_c_structs` Diff-Fuzz Family** (`1,000/1,000` ok, `wasm_ok=847`, `0` mismatches/crashes).

### Fixed
- **AArch64 Parity & Encodings ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Implemented `IR_TO_STR` (`op == 52`) for `f"{...}"` on ARM64; fixed 4-byte copy tail, `__mem_copy` `subs #1`, stack-probe `b.lo +12`, and Linux ARM64 `__mmap_file` `struct stat` overlap.
- **Reproducible Fixpoints:** Passed `--no-cache` on all fixpoint builds (`build_stage3.ps1`, `ci.yml`, `release.yml`, `t_repro_av`).
- **Release Pipeline ([tools/build/package_release.ps1](tools/build/package_release.ps1), [.github/workflows/release.yml](.github/workflows/release.yml)):** Parameterized `-Version` and enabled automatic `--prerelease` for hyphenated tags.

## [2.3.0] — 2026-12-31 (Hardening, Self-TCO, Source-Mapped Panics & Agentic JSON)

### Added
- **Self-TCO & Bounded 1-Level Recursive Self-Inlining (`optimizer.av`) + Direct GPR ALU/`lea x3` (`codegen.av`):** `fib35` (`96.41 ms` Windows) beats `Zig ReleaseSafe` (`101.52 ms`, `0.95x`); `fib40` `1.60x -> 1.07x`; `arith50m` `1.89x -> 1.67x`.
- **Differential Fuzzing (`tools/test/diff_fuzz.py`) & `wasm32` `f32` Fix (`wasm_writer.av`):** 12 valid program families across `Debug == Release == Wasm32` (`2,000+` cases, `0` mismatches/crashes).
- **Source-Mapped Runtime Panics:** Hosted x86-64 & ARM64 emit `runtime panic: <kind> at <file>:<line>:<col>` (`--freestanding` stays minimal `ud2`/`brk #1`).
- **Canonical `compiler/types/constants.av` (22nd module) & Explicit Arena Bounds Guards.**
- **C ABI Parity Audit (`tools/test/c_abi_parity.py`), `std.crypto` OOM Guards & Hardened SHA-256 WAL `avon_store`.**
- **Agentic Workflow (`av check --json` / `av build --json` / `--format json` + [AGENTS.md](AGENTS.md)).**

### Verified Builds & Tests (`v2.3.0`)
- **Stage 3 (`av.exe`):** `319/319` (`432/432` combined), `1,638,912 B`, SHA-256 `F1517C8DA13B18D39DF1964E222045EA08D8874BD25B35B0A5562A2891E1F348`.
- **Linux x64 / ARM64 Fixpoints:** `3E32B06CA878B07F42BB9E6F269D69136EB99C292B657CC7314A47357EF4AFE9` / `2928BBC590DA4B90632F1986F9959EA63BD2C1E51CFC0DC93A8043CEF6BC0613`.

## [2.2.0] — 2026-12-28 (Loop-Invariant Code Motion, SysV Linux x64 XMM Regs, Tighter Frames & IQR Benchmarks)

### Added
- **Loop-Invariant Code Motion (`opt_licm`, [compiler/optimizer/optimizer.av](compiler/optimizer/optimizer.av)):** `--release` pass (idempotency flag in free state slot `1928`) hoisting pure loop-invariant float constants (`op == 13`), scalar copies (`op == 14`), casts (`op == 35`), and IEEE-754 float ops (`op == 17`, `+ - * /`) out of clean single-entry loops, guarded by `ltag` label-tagging and `ataken` address-taken checks. Hoists all 6 float constants plus `2.0 / (size as f64)` and `2.5 / (size as f64)` completely out of `mandel400`'s nested loops (zero `divsd` inside either loop).
- **Frame Tightening (`tighten_fn_frame`, [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Re-packs only stack-resident locals/temps in `--release`, shrinking `fib35` stack frames (`0xe0` → `0x90` on both x86-64 and ARM64) and `arith50m` (`0x120` → `0xd0`).
- **IQR Benchmark Reporting ([tools/scripts/run_benchmarks.py](tools/scripts/run_benchmarks.py)):** Emits `q1_ms`, `q3_ms`, and `iqr_ms` alongside `median_ms`/`min_ms`/`max_ms` for honest, noise-aware comparisons.
- **Node 24 GitHub Actions ([.github/workflows/ci.yml](.github/workflows/ci.yml), [.github/workflows/release.yml](.github/workflows/release.yml)):** Enabled `FORCE_JAVASCRIPT_ACTIONS_TO_NODE24: true`.

### Changed
- **SysV Linux x86-64 `xmm6–xmm13` Float Home Registers ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):** Enabled `xmm6–xmm13` on static Linux x86-64 ELF64 (`tos_x == 1`, zero libc, verified no runtime trampoline/stub clobbers `xmm6–xmm13`).
- **ARM64 `prev_d0_id` Skip-Store ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Skips redundant `fmov`/`str`/`ldr` spills for single-use float temps immediately consumed as `lt` of the next float `op == 17` (`mandel400` `248 → 243` insns, `arith50m` `154 → 152`, `collatz500k` `140 → 138`; `av_linux_arm64 --release` `421,148` valid insns via Capstone).
- **Register-Allocation Priority & `adj_tmp` Fix ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):** `adj_tmp` now skips only `op == 6` nops and zero-emission `imm_mode` constants (`op == 13`), while real locals/params (`id < lcnt`) receive `4×` priority weight — keeping loop bound `n` in `rdi`, `t1` (`i * 3`) in `r15` (zero `[rbp - 0xa0]` spill), `t2` in `rbx`, and `t3` in `rsi`.
- **Roadmap Sync ([ROADMAP.md](ROADMAP.md)):** Recorded `v2.1.0`/`v2.2.0` and adopted the full `v2.3.0` → `v3.0.0` strategic roadmap.
- **Synchronized Version Metadata to `2.2.0`:** Updated all 7 release metadata files (`compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, `tools/build/package_release.ps1`).

### Fixed
- Caught and fixed `opt_licm` state-slot collision (`1904` was `ptr_extern_lib`, moved to `1928`) and `fn_at` stride bug (`fid * 96` → `__bit_shl(fid, 7)`).

## [2.1.0] — 2026-12-28 (x86-64 `--release` Performance, `&mut` Reborrowing & Android 16 KB ELF64 Alignment)

### Fixed
- **`&mut` Parameter Reborrowing ([compiler/semantic/semantic.av](compiler/semantic/semantic.av)):** Added `maybe_move_call_arg()` across all 4 call-argument checking paths so `&mut T` parameters (such as recursive `qsort(arr: &mut Vec<i64>, ...)`) can be reborrowed cleanly across sequential calls while preserving `error[E092]` rejection for double-`&mut` aliasing in the same call (`two(r, r)`, `two(p, p)`).
- **Android ARM64 `.so` 16 KB Page Alignment & `DT_SONAME` ([compiler/linker/elf_arm64_writer.av](compiler/linker/elf_arm64_writer.av)):** Raised `PT_LOAD` segment alignment and section rounding from `4096` to `16384` (16 KB Android 15+/16+ requirement) and added `DT_SONAME = "libavon.so"` (tag `14`).
- **Register Allocator Ban Bug ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):** Fixed `analyze_fn_regs` checking `lm+8 != 0` (the type ID slot rather than a ban flag), which had been banning every local variable and parameter from home registers.
- **Duplicate Optimizer Invocation ([compiler/main.av](compiler/main.av)):** Removed redundant second `opt_run(s)` calls in `run_one_test` and `build`.

### Changed
- **x86-64 `--release` Codegen & Optimizer Upgrades ([compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/optimizer/optimizer.av](compiler/optimizer/optimizer.av)):**
  - Expanded integer home registers to `7` GPRs on Win64 (`r12–r15, rbx, rsi, rdi`) / `5` on SysV Linux (`r12–r15, rbx`) and added `xmm6–xmm13` float home registers on Win64 `--release` (including `op == 8` float local initialization).
  - Switched both int and XMM allocators to nested loop-depth weighting (`16^depth`), prioritized locals/params over short-lived adjacent temps, and boosted cross-call values.
  - Added conservative, sound `build_no_trap_flags` interval/induction-variable/guarded-subtraction range analysis (`--release` only) to omit `jo` **only** when overflow is mathematically impossible; unprovable arithmetic remains checked (`exit 101`).
  - Added `lea [rax+rax*2]` / `shl` strength reduction (on `NO_TRAP` ops only), direct GPR-reg/GPR-imm ALU, `emit_alu_rax_hr`, commutative operand swap, copy-coalescing (`skip_j`, extended to bitwise/shift ops), `op 17 -> ret` / `1-arg call` peepholes, sound dead temp-store skipping (`ns_is64` + alias guarded), and fused `cmp`/`ucomisd` + inverted `jcc`.
  - Expanded small-helper inlining thresholds in `opt_inline_leaf_fns` (`tot <= 64`, `nops <= 40`, `inl_cnt < 12`).
- **9-Workload Cross-Language Benchmark Suite ([examples/benchmarks/suite/](examples/benchmarks/suite/), [tools/scripts/run_benchmarks.py](tools/scripts/run_benchmarks.py), [docs/BENCHMARKS.md](docs/BENCHMARKS.md)):** Added `fib40`, `sieve1m`, `collatz500k`, `mandel400` (strict IEEE-754), and recursive `qsort50k` alongside `fib35`, `sieve100k`, `arith50m`, and `hello` across AVON, Zig, C, Java, Node.js, and Python.
  - On Ryzen 5 7235HS (Windows 11, exact output parity): `mandel400` **2.35×** faster (`177.57` → `75.49 ms`), `collatz500k` **1.71×** (`305.85` → `179.10 ms`), `arith50m` **1.62×** (`127.36` → `78.53 ms`), `fib40` **1.26×** (`1,445.03` → `1,150.13 ms`), `fib35` **1.18×** (`135.69` → `114.53 ms`), `qsort50k` **1.13×** (`28.12` → `24.96 ms`); median compile time `17.8 ms` (`--release`), `hello` binary `2,560 B`.
- **ARM64 `--release` Stage C Port ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av)):**
  - Extended Linux/macOS/Android ARM64 home registers to `8` GPRs (`x19–x26`, frame `cur = 80`) and `8` FP registers (`d8–d15`, frame `cur = 144`) on `--release`.
  - Reused `build_no_trap_flags` (`NO_TRAP` range proofs), adding `add rd, rn, rn, lsl #1` / `lsl` strength reduction, direct 3-operand reg-reg/reg-imm ALU, direct FP `fadd`/`fsub`/`fmul`/`fdiv`/`fcmp`, copy-coalescing (`skip_j`), `op 17 -> ret` / `1-arg call` peepholes, and fused `cmp`/`fcmp` + inverted `b.cc`.
  - Verified all `420,658` instructions in `av_linux_arm64 --release` (`1,751,888 B`, `-12.1%` vs `1,993,552 B`), plus `fib35`, `arith50m`, `mandel400`, `collatz500k`, `qsort50k`, `f32`, `macos-arm64`, and `android-arm64` via `capstone.CS_ARCH_ARM64` (runtime ARM64 benchmarks pending on `ubuntu-24.04-arm` CI).
- **Cross-Platform Target Matrix ([docs/CROSS_PLATFORM.md](docs/CROSS_PLATFORM.md)):** Updated stale `v0.7.0` / `v0.0.1` matrix to accurate `v2.1.0` status across all 7 targets.
- **Synchronized Version Metadata to `2.1.0`:** Updated `compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, and `tools/build/package_release.ps1`.

### Added
- **New `v210/*` Regression Tests ([tools/test/run_tests.py](tools/test/run_tests.py)):** `v210/mut_reborrow_and_negative`, `v210/android_16kb_align_and_soname`, and `v210/release_opt_parity_and_traps`.

## [2.0.0] — 2026-12-27 (AVON Platform — 3 Flagship Native Apps, Stable `v2.0.0` Spec, 24-Module Stdlib & Full Version Sync)

### Added
- **3 Real Flagship Pure-AVON Applications (`apps/`):**
  - **`apps/avon_store`** (`57,344 B` standalone `.exe`): persistent append-only WAL key-value storage engine (`set`/`get`/`del`/`keys`/`compact`/`stats` with JSON output and OS-backed SHA-256).
  - **`apps/avon_server`** (`89,600 B` standalone `.exe`): HTTP/1.1 + JSON backend service (`/health`, `/info`, `/echo`, `404` JSON errors, bounded `--requests`, `--self-test`).
  - **`apps/avon_desk`** (`51,712 B` standalone `.exe`): native file-integrity & workspace utility (`hash`, `scan`, `env`, `--self-test` with OS-backed SHA-256).
- **Platform Release Gate (`v200/*` tests in [tools/test/run_tests.py](tools/test/run_tests.py)):**
  - Tests all 3 flagship apps end-to-end, enforces version sync across 7 release metadata files, verifies `LANGUAGE_SPEC.md` & `STANDARD_LIBRARY.md` coverage, and runs an expanded 170-case deterministic fuzz pass (`seed=20001`, `0` crashes).

### Changed
- **Stable `v2.0.0` Documentation Sync:** Updated [docs/LANGUAGE_SPEC.md](docs/LANGUAGE_SPEC.md) (frozen `v2.0.0` spec covering all 7 targets, compound assign, nested comments, raw/multi-line strings, `\xHH`/`\u{...}`, `extern "C"`, `--freestanding`, and permanent design decisions), [docs/STANDARD_LIBRARY.md](docs/STANDARD_LIBRARY.md) (all **24** pure-AVON modules including `std.hal` and `std.json`), [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md), [ROADMAP.md](ROADMAP.md), and [README.md](README.md).
- **Synchronized Version Metadata to `2.0.0`:** Updated `compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, and `tools/build/package_release.ps1`.

### Verified Builds & Tests
- **Stage 3 (`av.exe`):** `312/312 passed, 0 failed` (`0` warnings under `--deny-warnings`), `1,418,240 B`, SHA-256 `7436198E1F56FACB00D13927C3DC7B9A1F446A9F1ADFE5854FCAEF7B6B6FB577` (`gen2 == gen3`).
- **Stage 1 (`av1`):** `113/113 passed, 0 failed` (**425/425 combined**).
- **Linux x86-64 (`av_linux_x64`):** `1,424,432 B`, SHA-256 `5D120CFF7ACF170F6E1B5040DBD8804C628ADB4003FE895863D83543CFE210B2`.
- **Linux ARM64 (`av_linux_arm64`):** `1,850,224 B`, SHA-256 `F262F5F1B1C3661F4C169074839079D82F0A27CCA5ED9E982122D83D8F9EA014`.

## [1.9.0] — 2026-12-27 (Ecosystem Stabilization — `av target list/info`, `av doctor`, SHA-256 `av.lock` Pinning, `std.json` & Compiler Fuzz Harness)

### Added
- **Toolchain Inspection Commands (`av target list`, `av target info <target>`, `av doctor`, [compiler/main.av](compiler/main.av)):**
  - `av target list` lists all 7 built-in native targets (format, ABI, pointer width, freestanding support, and honest verification status).
  - `av target info <target>` prints detailed target specs and exits `1` with `error[E001]` for unknown targets.
  - `av doctor` inspects compiler version, host OS/arch, cwd, built-in targets, stdlib resolution (`io`, `alloc`, `hal`, `json`), `av.toml`, and `av.lock`.
- **Reproducible SHA-256 Dependency Pinning in `av.lock` ([compiler/main.av](compiler/main.av)):**
  - Reuses the compiler's pure-AVON FIPS 180-4 SHA-256 (`macho_sha256` from `compiler/linker/macho_writer.av`) to record `sha256 = "<64-hex>"` for each path dependency's `src/lib.av` (or `av.toml` fallback) inside `av.lock`.
- **`std.json` (24th stdlib module, [std/json/json.av](std/json/json.av), [std/json/README.md](std/json/README.md)):**
  - Pure-AVON explicit JSON parser, arena-backed `JsonDoc` (with `Drop`), `enum JsonValue` (no language-level `Any` or runtime reflection), and `stringify()` serializer, registered in `av lsp` `std.` completions.
- **Deterministic Compiler Fuzz Harness ([tools/test/fuzz_compiler.py](tools/test/fuzz_compiler.py)):**
  - Seeded pure-Python fuzz runner feeding malformed escapes, nested comments, raw/multi-line strings, deeply nested expressions, compound assignments, and `--freestanding` checks into `av check`, verifying zero crashes/timeouts.
- **Toolchain & Ecosystem Guide ([docs/TOOLCHAIN.md](docs/TOOLCHAIN.md)):**
  - Documents `av target`, `av doctor`, `av.lock` SHA-256 pinning, `std.json`, fuzz testing, and future `AV Code` status.

### Changed
- **Synchronized Version Metadata to `1.9.0`:** Updated `compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, and `tools/build/package_release.ps1`.

### Verified Builds & Tests
- **Stage 3 (`av.exe`):** `308/308 passed, 0 failed` (`0` warnings under `--deny-warnings`), `1,418,240 B`, SHA-256 `B6770E457308E5F65499188B60BE703AF5D8E69EABCE814D947FB86569D6CC55` (`gen2 == gen3`).
- **Stage 1 (`av1`):** `113/113 passed, 0 failed` (**421/421 combined**).
- **Fuzz Harness (`fuzz_compiler.py --iters 60 --seed 19001`):** `80 cases: ok=2, clean_err=78, crashes=0`.
- **Linux x86-64 (`av_linux_x64`):** `1,424,432 B`, SHA-256 `2CBFD0449F7D8CFE72235303A4728CE38A2607D77EBCACEF3FAEEEF708B0D211`.
- **Linux ARM64 (`av_linux_arm64`):** `1,850,224 B`, SHA-256 `F8752D8061B346B7CB790AFB238B03903190122100D03A2BD730DBEA5A28DC50`.

## [1.8.1] — 2026-12-27 (Ergonomics & Basics Polish — Compound Assignment, Nested Block Comments, Raw/Multi-Line Strings & `\xHH`/`\u{...}` Escapes)

### Added
- **Compound Assignment Operators ([compiler/lexer/lexer.av](compiler/lexer/lexer.av), [compiler/parser/parser.av](compiler/parser/parser.av)):**
  - Added `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=` (tokens `71`–`80`) for `mut` variables, array/slice/vec indices, struct fields, and mutable references/pointers.
  - Desugared in the parser to `lhs = lhs <op> (rhs)` with full type inference, immutability (`E020`), borrow, bounds, and checked overflow traps across all 7 backends. *(Avoid side-effecting calls inside LHS index expressions.)*
- **Nested Block Comments ([compiler/lexer/lexer.av](compiler/lexer/lexer.av), [compiler/fmt/fmt.av](compiler/fmt/fmt.av)):**
  - Block comments now track nesting depth (`/* outer /* inner */ outer */`), reporting `error[E014]` when an outer comment is left unclosed.
- **Raw (`r"..."`) & Multi-Line (`"""..."""`) String Literals ([compiler/lexer/lexer.av](compiler/lexer/lexer.av), [compiler/fmt/fmt.av](compiler/fmt/fmt.av)):**
  - Raw strings preserve backslashes and newlines verbatim with zero escape processing.
  - Multi-line strings support full escape processing and normalize `CRLF`/`CR` line endings to `LF` for reproducible cross-platform output.
  - Updated shared formatter (`av fmt` & `av lsp`) to preserve raw/multi-line string contents and indentation verbatim and track nested block comment depth.
- **Hex & Unicode Escape Sequences ([compiler/lexer/lexer.av](compiler/lexer/lexer.av), [compiler/parser/parser.av](compiler/parser/parser.av)):**
  - Added `\xHH` (raw byte) and `\u{...}` (1–6 hex digits, UTF-8 encoded in strings / scalar codepoint in `char` literals, rejecting surrogates `0xD800`–`0xDFFF` and values `> 0x10FFFF` with `error[E003]`) across `"..."`, `"""..."""`, `f"..."`, and `'...'`.

### Changed
- **Expanded Token Buffer (`262,144` → `524,288` tokens, 32 MiB):** Doubled token arena in [bootstrap/stage2/av2.av](bootstrap/stage2/av2.av), [compiler/types/types.av](compiler/types/types.av), and [compiler/lexer/lexer.av](compiler/lexer/lexer.av).
- **Updated [ROADMAP.md](ROADMAP.md) & [docs/SYNTAX.md](docs/SYNTAX.md):** Synced `v1.6.1`–`v1.8.1` milestones and recorded permanent AVON design decisions (no `try`/`catch`, no class inheritance, no `Any`/runtime reflection).
- **Synchronized Version Metadata to `1.8.1`:** Updated `compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, and `tools/build/package_release.ps1`.

### Verified Builds & Tests
- **Stage 3 (`av.exe`):** `304/304 passed, 0 failed` (`0` warnings under `--deny-warnings`), `1,407,488 B`, SHA-256 `B4FAF9BFF58AABBC392324E4F5ACA6E2CCEAD251EB65666C3863C5A32FED7532` (`gen2 == gen3`).
- **Stage 1 (`av1`):** `113/113 passed, 0 failed` (**417/417 combined**).
- **Stage 2 (`av2.exe`):** `984,576 B`, SHA-256 `7C9AAF7BA5FCF2FD9C61FE763A7E2170CF0099CCF49508118F55ABE9F85C2149`.
- **Linux x86-64 (`av_linux_x64`):** `1,412,512 B`, SHA-256 `D96FCDF02A68C6B1A733B30A39B45E2371439EFA928F78FE0DE77CD2692A8456`.
- **Linux ARM64 (`av_linux_arm64`):** `1,838,304 B`, SHA-256 `526207E8A0E1D39670ADEE1C6616EA065A85FBC3B887BA9AAE4788C460F96E7F`.

## [1.8.0] — 2026-12-27 (AVON Mobile & Web — Pure-AVON WebAssembly `wasm32` Binary Emitter, Zero-Import `--freestanding` Wasm & Node.js Live CI)

### Added
- **Pure-AVON WebAssembly 1.0 MVP Backend (`wasm32`, `target_os == 6`, [compiler/linker/wasm_writer.av](compiler/linker/wasm_writer.av), [docs/WEBASSEMBLY.md](docs/WEBASSEMBLY.md)):**
  - Added 7th native target `--target wasm32` (`TARGET_OS = "wasm"`, `TARGET_OS_ID = 6`, `TARGET_ARCH = "wasm32"`, `TARGET_PTR_BITS = 32`), zero LLVM, zero Binaryen, zero external assembler or linker.
  - Directly emits valid `.wasm` binary modules (`\x00asm\x01\x00\x00\x00`) with native `i64`/`f64` operations, shadow stack `$sp` growing down from `0x20000`, bump heap `$hp` growing up from `0x20000` with `memory.grow`, `$ret1` global for pair returns, and `br_table` nested-block CFG dispatch for multi-block functions.
  - Exports `"memory"`, `"_start"`, and all non-method `pub fn` declarations; imports 6 `"avon.print_*"` host functions in hosted mode and emits **zero imports** under `--freestanding`.
  - Built-in pure-Wasm runtime helpers: `fn_alloc`, `fn_str_eq`, `fn_str_concat`, and `fn_vec_grow`. *(Note: `IR_CALL_INDIRECT` / `IR_FN_ADDR`, WASI fs/net syscalls, and freeing heap blocks are not yet implemented; `__mem_free` is a no-op on the bump heap.)*
- **WebAssembly Examples & Browser/Node.js Runner ([examples/web/wasm_demo.av](examples/web/wasm_demo.av), [examples/web/run_wasm.mjs](examples/web/run_wasm.mjs), [examples/web/index.html](examples/web/index.html)):**
  - Added live Node.js `v24` runner and minimal browser loader HTML page executing AVON `.wasm` modules directly via `WebAssembly.instantiate`.
- **Live WebAssembly CI Verification ([.github/workflows/ci.yml](.github/workflows/ci.yml)):**
  - Cross-compiles `examples/web/wasm_demo.av` to `wasm_demo.wasm` (`2,458 B`) and executes it live under `node examples/web/run_wasm.mjs` on `ubuntu-latest`, diffing exact output (`AVON v1.8.0 WebAssembly OK!`, `42`, `55`, `5050`, `39`, `wasm32`, `32`, `export fib(12)=144`).

### Changed
- **Expanded AST Arena (`131,072` → `262,144` nodes, 16 MiB):** Doubled AST node capacity in [bootstrap/stage2/av2.av](bootstrap/stage2/av2.av), [compiler/types/types.av](compiler/types/types.av), and [compiler/ast/ast.av](compiler/ast/ast.av) to accommodate the 21-module self-hosted compiler.
- **Synchronized Version Metadata to `1.8.0`:** Updated `compiler/main.av`, `compiler/lsp/lsp.av`, `dist/npm/package.json`, `editors/vscode/package.json`, `installer/avon_setup.iss`, `tools/scripts/install.ps1`, and `tools/build/package_release.ps1`.

### Verified Builds & Tests
- **Stage 3 (`av.exe`):** `300/300 passed, 0 failed` (`0` warnings under `--deny-warnings`), `1,387,008 B`, SHA-256 `519CFFBE5FFE3D61DA5639621BD9A6A51ED5C4936669E4A906094262137484FF` (`gen2 == gen3`).
- **Stage 1 (`av1`):** `113/113 passed, 0 failed` (**413/413 combined**).
- **Stage 2 (`av2.exe`):** `984,576 B`, SHA-256 `098ED6E1D66DB526D05ABAE41F3B731D4B1F71A8C7F625CD556ECC26A2A64F35`.
- **Linux x86-64 (`av_linux_x64`):** `1,391,872 B`, SHA-256 `E3F048EAC7ACEFD9EDFF41309E08397BBF30CE0AA89A7B50F4ED9372ED15F347`.
- **Linux ARM64 (`av_linux_arm64`):** `1,805,376 B`, SHA-256 `CCA5E79B1FF11A85F814125E108D6B10331F07128170C82EEC7C3F88EC25C0CD`.

## [1.7.0] — 2026-12-27 (AVON Embedded — Bare-Metal ARM Cortex-M3 `thumbv7m-none-eabi`, ELF32/Raw `.bin` Firmware & `std.hal`)

### Added
- **Bare-Metal ARM Cortex-M3 (ARMv7-M Thumb-2) Backend ([compiler/codegen/codegen_thumb.av](compiler/codegen/codegen_thumb.av), [compiler/linker/elf_arm_writer.av](compiler/linker/elf_arm_writer.av)):**
  - Added 6th native target `thumbv7m-none-eabi` (`target_os == 5`, automatically enables `--freestanding`), zero LLVM, zero C/libc, zero external assembler/linker.
  - Emits 16-bit Thumb and 32-bit Thumb-2 machine code (AAPCS32 32-bit word ABI, `r7` frame pointer, hardware `SDIV`/`UDIV`/`MLS`, `bkpt #0; b .` traps) directly into standard `ET_EXEC EM_ARM(40)` EABI5 ELF32 images or flat Flash `.bin` firmware images.
  - Built-in 16-entry Cortex-M vector table at `0x00000000` (initial `MSP = 0x20010000`, `Reset_Handler | 1` at `0x00000040`, fault vectors → `Default_Handler | 1`), matching reference memory map [targets/cortex_m/lm3s6965evb.ld](targets/cortex_m/lm3s6965evb.ld).
- **MMIO & Bare-Metal Core Intrinsics (`#59`–`#63`, [compiler/types/types.av](compiler/types/types.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [compiler/codegen/codegen_thumb.av](compiler/codegen/codegen_thumb.av)):**
  - Added `__mmio_read_u32`, `__mmio_write_u32`, `__mmio_read_u8`, `__mmio_write_u8`, and `__cpu_halt` as freestanding-safe AVON Core primitives across x86-64, ARM64, and Thumb-2 (`dsb sy` barrier on ARM64/Thumb-2, `wfi; b -2` halt loop on Cortex-M).
- **Compile-Time Embedded Target Constants ([compiler/semantic/semantic.av](compiler/semantic/semantic.av)):**
  - `thumbv7m-none-eabi` defines `TARGET_OS = "none"`, `TARGET_OS_ID = 5`, `TARGET_ARCH = "thumbv7m"`, `TARGET_PTR_BITS = 32`, and `TARGET_FREESTANDING = true`.
- **Standard Library Module `std.hal` (23rd module, [std/hal/hal.av](std/hal/hal.av), [examples/embedded/lm3s_hello.av](examples/embedded/lm3s_hello.av), [docs/EMBEDDED.md](docs/EMBEDDED.md)):**
  - Added pure-AVON MMIO helpers (`mmio_read_u32`, `mmio_write_u32`, `mmio_read_u8`, `mmio_write_u8`, `mmio_set_bits`, `mmio_clear_bits`, `cpu_halt`), `Lm3sUart0` (`0x4000C000`), and `SysTick` (`0xE000E010`), registered in `compiler/parser/parser.av` and `av lsp` completions.
- **Live QEMU Cortex-M3 CI Execution ([.github/workflows/ci.yml](.github/workflows/ci.yml)):**
  - Cross-compiles `examples/embedded/lm3s_hello.av` (`std.hal` + `std.alloc::BumpBuffer` + recursion `fib(10)`) to `lm3s_hello.elf` & `lm3s_hello.bin` and boots it live under `qemu-system-arm -M lm3s6965evb` in CI, diffing exact UART0 output. *(Physical microcontroller silicon flashing remains pending on-device hardware testing.)*

## [1.6.1] — 2026-12-27 (AVON Pi Patch — Verified Tri-Platform Self-Hosting Fixpoint on Windows x64, Linux x64 & Linux ARM64)

### Fixed
- **Linux ARM64 `#26 __dir_list` (`getdents64`) `SP`/`XZR` Encoding ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Replaced shifted-register `add` (where register `31` encodes `XZR`) with extended-register `add sp, uxtx` (`0x8B2163E1`, `0x8B2A63EA`) for the stack-allocated `getdents64` buffer.
- **ARM64 `IR_VEC_GROW` (`op == 49`) Pointer Indirection ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Fixed `op == 49` to load the `&vec` pointer with `a64_load_x` instead of `a64_lea_x`, fixing `Vec::push()` across all ARM64 targets (`linux-arm64`, `macos-arm64`, `android-arm64`).
- **ARM64 Logical-Immediate `eor #1` Bitmask (`N=1`, [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Fixed both `eor #1` sites (`op == 18` logical NOT and `op == 34` `str !=`) from `0xD2000000` (`N=0`, mask `0x100000001`) to `0xD2400000` (`N=1`, mask `0x1`), fixing `if !host_is_linux()` host OS detection in `av_linux_arm64`.
- **ARM64 Bounds Checks (`b.hi` → `b.hs`, [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):** Corrected unsigned `>=` checks (`0x54000002`) in `#15` (`__arg_len`), `#16` (`__arg_copy`), and `#30` (`__env_get`).

### Added
- **Tri-Platform GitHub Release Pipeline ([.github/workflows/release.yml](.github/workflows/release.yml)):** Added `build-linux-arm64` job on `ubuntu-24.04-arm` publishing `avon-v1.6.1-linux-arm64.tar.gz` alongside Windows x86-64 (`.exe` + `.zip`) and Linux x86-64 (`.tar.gz`), all with verified SHA-256 self-hosting fixpoints.

### Verified Builds & Tests
- **Stage 3 (`av.exe`):** `292/292 passed, 0 failed` (`0` warnings under `--deny-warnings`), `1,263,616 B`, SHA-256 `CA924C835BCDA7BE873F3B753DD01A601DD509ED7C20795E0FBF02063D786F8A`.
- **Stage 1 (`av1`):** `113/113 passed, 0 failed` (**405/405 combined**).
- **Linux x86-64 (`av_linux_x64`):** `1,268,528 B`, SHA-256 `CFAB37FEB8E8A60023A9043337AA009A17D955AB36B956338843E3E4DAC11EFF`.
- **Linux ARM64 (`av_linux_arm64`):** `1,645,168 B`, SHA-256 `3CBF9636305F2A30052FA250DA5E9D2A6C7CD2CB5D14605092BEDEF0D2EC570A`.
- **Live 4-Platform CI (`3ed9220`, run `52065459039`):** 4/4 green — Windows x64, Linux x64 (`gen2 == gen3`), macOS ARM64 (8 Mach-O), and Linux ARM64 (`linux_sys_parity`, `pi_device_smoke`, `android-arm64` `.so`, and live **Linux-ARM64-on-ARM64 fixpoint** `gen2 == gen3`). *(Physical Raspberry Pi pin-level hardware validation remains pending on-device hardware testing.)*

## [1.6.0] — 2026-12-27 (AVON Pi — Full Linux ARM64 Syscall Parity, Native `av_linux_arm64` Host Compiler, `av new --template` & Linux Device Modules)

### Added
- **Full Linux ARM64 Syscall Parity & Native `av_linux_arm64` Host Compiler ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [compiler/types/types.av](compiler/types/types.av), [compiler/main.av](compiler/main.av)):**
  - Implemented `#14` `__arg_count`, `#15` `__arg_len`, `#16` `__arg_copy`, `#21` `__run_exe` (`clone(SIGCHLD)` + `execve` + `wait4`), `#26` `__dir_list` (`openat(O_DIRECTORY=0x4000)` + `getdents64`), `#30` `__env_get`, `#31` `__cwd_get` (`getcwd`), and `#18` `fchmod(fd, 0755)` on Linux ARM64.
  - Added runtime host OS/arch detection (`host_detect_os()` checking `/proc/self/exe` ELF `e_machine == 183`) plus native `av run` / `av test` support on `linux-arm64`.
  - Cross-compiles `av_linux_arm64` (`1,645,168 B`, `EM_AARCH64`) with live **Linux-ARM64-on-ARM64 SHA-256 fixpoint** verification on `ubuntu-24.04-arm` CI.
- **Raw File Descriptor & `ioctl` Intrinsics (`#54`–`#58`, [compiler/types/types.av](compiler/types/types.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):**
  - Added `__ioctl`, `__fd_open`, `__fd_read`, `__fd_write`, and `__fd_close` on both Linux x86-64 and Linux ARM64 (returning `-1` cleanly on Windows and blocked with `E115` under `--freestanding`).
- **Project Templates (`av new <name> --template app|iot|lib`, [compiler/main.av](compiler/main.av)):**
  - Added `--template iot` generating multi-target Raspberry Pi (`[profile.pi]`), freestanding (`[profile.bare]`), and desktop (`[profile.desktop]`) `av.toml` profiles plus a `std.alloc` starter, and `--template lib` generating `src/lib.av`.
- **4 Linux Device-Interface Modules ([std/gpio/gpio.av](std/gpio/gpio.av), [std/i2c/i2c.av](std/i2c/i2c.av), [std/spi/spi.av](std/spi/spi.av), [std/uart/uart.av](std/uart/uart.av), [docs/AVON_PI.md](docs/AVON_PI.md), [examples/basics/pi_device_smoke.av](examples/basics/pi_device_smoke.av)):**
  - Added pure-AVON `std.gpio` (Linux GPIO v2 chardev ABI), `std.i2c` (`i2c-dev`), `std.spi` (`spidev`), and `std.uart` (`/dev/tty*`) — total **22 stdlib modules** — returning explicit `Result<T, str>` with deterministic `Drop` fd cleanup and wired into `av lsp` completions. *(Note: real syscall/ioctl plumbing verified in CI; physical Raspberry Pi pin-level validation pending on-device hardware testing.)*
- **Tests & Verified `v1.6.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **405/405 passed** (`292/292` Stage 3 + `113/113` Stage 1), adding `v160/av_new_templates_app_iot_lib`, `v160/arm64_host_compiler_cross_build`, `v160/pi_device_modules_and_freestanding_guard`, and `v160/fd_ioctl_windows_safe_errors`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,263,616 B`, SHA-256 `61232D7660D97F4B2E127212D72899DDFD78B831EBBAEC445F1230A8095DD75E` (`0` warnings under `--deny-warnings`).
  - Native Linux x64 host binary `av`: `1,268,528 B`, SHA-256 `200797C2817F22BF42484D16037D7869AB5D29DAB6624DE79ECA54A98800FBD3`.
  - Native Linux ARM64 host binary `av_linux_arm64`: `1,645,168 B`, SHA-256 `4C0A5DB7141FAB9481079CA3D304F98D01072881CD93AFBA7CE6FCBAAC903305`.

## [1.5.0] — 2026-12-27 (AVON Core & Freestanding — Zero-OS `--freestanding` Mode, `E115` Capability Diagnostics, Compile-Time Target Constants & `std.alloc`)

### Added
- **Zero-OS `--freestanding` Compilation Mode ([compiler/main.av](compiler/main.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [compiler/linker/pe_writer.av](compiler/linker/pe_writer.av), [compiler/linker/elf_writer.av](compiler/linker/elf_writer.av)):**
  - Added `--freestanding` CLI flag on `av build` and `av check`, plus `freestanding = true` in `av.toml` (`[package]`, `[profile.<name>]`, `[target.<triple>]`).
  - `windows-x64 --freestanding`: emits a 3-section PE32+ image (`.text`, `.rdata`, `.bss`) with **no `.idata` section**, `DataDirectory[IMPORT] == (0, 0)`, zero `kernel32.dll` references, valid `imagehlp` `CheckSum`, and bare-metal `ud2; jmp $` traps.
  - `linux-x64 --freestanding`: emits static `ET_EXEC EM_X86_64` with **no syscall dispatch table** and **zero `syscall` (`0F 05`) instructions**.
  - `linux-arm64` / `android-arm64` `--freestanding`: emits `EM_AARCH64` code with **zero `svc #0` instructions** and bare-metal `brk #1; b .` traps, verified live via `dlopen`/`dlsym` on `ubuntu-24.04-arm`.
- **Compile-Time Target Capability Diagnostics (`E115`, [compiler/semantic/semantic.av](compiler/semantic/semantic.av)):**
  - Enforces a strict compile-time boundary between AVON Core and Hosted OS/heap features under `--freestanding`, emitting `error[E115]` for `print(...)`, `Box::new`/`Box::try_new`/`Vec::new`, `str_concat`, `f"..."`, `extern "C" "<lib>"`, and OS/heap intrinsics while keeping checked arithmetic, bounds traps, `assert`, `panic`, raw pointers, and hardware atomics active.
- **Compile-Time Target Constants ([compiler/semantic/semantic.av](compiler/semantic/semantic.av)):**
  - Added constant-folded built-in constants `TARGET_OS`, `TARGET_ARCH`, `TARGET_FREESTANDING`, `TARGET_PTR_BITS`, and `TARGET_OS_ID` usable in both `const` declarations and runtime expressions.
- **Freestanding Allocator Module `std.alloc` ([std/alloc/alloc.av](std/alloc/alloc.av), 18th stdlib module, [docs/CORE_AND_FREESTANDING.md](docs/CORE_AND_FREESTANDING.md), [examples/basics/freestanding_alloc_demo.av](examples/basics/freestanding_alloc_demo.av)):**
  - Added `trait Allocator`, `BumpBuffer` (8-byte aligned linear bump allocator over caller-supplied memory), and `FixedPool` (O(1) intrusive-freelist fixed-block pool allocator with pointer-bounds/alignment validation) — 100% pure-AVON with zero OS/heap dependencies, wired into `av lsp` `std.` completions.
- **ARM64 Linux `newfstatat` Parity ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):**
  - Added Linux ARM64 `newfstatat` syscall stubs for `__file_attrs` (`#25`) and `__file_size` (`#27`), completing `std.fs` parity verified live on `ubuntu-24.04-arm`.
- **Tests & Verified `v1.5.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **401/401 passed** (`288/288` Stage 3 + `113/113` Stage 1), adding `v150/freestanding_zero_os_pe_elf_arm64`, `v150/freestanding_capability_diagnostics_E115`, `v150/std_alloc_bump_and_fixed_pool_runtime`, `v150/target_compile_time_constants`, and `v150/av_toml_freestanding_profile`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,234,432 B`, SHA-256 `3ADC023B387CDCDD516CDD2A9B85C26E63030C019FEA0416C39E92BAEA1F6D2C` (`0` warnings under `--deny-warnings`).
  - Native Linux x64 host binary `av`: `1,238,240 B`, SHA-256 `357DFC1E42792C3C3F32EFA8ED53100C6107575A606DE5B4109976F606FF2B4E`.

## [1.4.0] — 2026-12-27 (Cross-Platform Foundation — `extern "C"` FFI, `std.ffi`, Multi-Target `av.toml` Profiles, macOS `.app` / Linux `.deb` Packaging & ARM64 Stdlib Parity)

### Added
- **C ABI / FFI (`extern "C"`) & `std.ffi` ([compiler/lexer/lexer.av](compiler/lexer/lexer.av), [compiler/parser/parser.av](compiler/parser/parser.av), [compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av), [std/ffi/ffi.av](std/ffi/ffi.av)):**
  - Added `extern "C" "<library>" { [pub] fn name(...) -> T }` import blocks (automatically marked `unsafe`, dynamically resolved via Win64 `LoadLibraryA` + `GetProcAddress` tail-call thunks preserving `rcx..r9`, `xmm0..3`, and stack arguments) and `[pub] [unsafe] extern "C" fn ...` export syntax.
  - Added compile-time target capability guard `E114` when `extern "C" "<library>"` dynamic imports are used on non-Windows static targets.
  - Added pure-AVON 17th standard library module `std.ffi` (`cstr_len`, `cstr_to_str`, `str_to_cstr`) with exact byte-stride `__mem_load_u8`/`__mem_store_u8` operations, plus `av lsp` `std.ffi` completion.
- **Multi-Target `av.toml` Profiles (`[target.<triple>]`, `[profile.<name>]`, `--profile <name>`, [compiler/main.av](compiler/main.av)):**
  - `av build` and `av run` now read `[target.<triple>]` and `[profile.<name>]` sections (`target`, `release`, `deny_warnings`) from `av.toml`, with CLI flags (`--target`, `--release`, `--deny-warnings`) taking precedence.
- **macOS `.app` & Linux `.deb` Packaging (`av package --target <triple>`, [compiler/package/package.av](compiler/package/package.av)):**
  - Extended `av package` with `--target <windows-x64|linux-x64|linux-arm64|macos-arm64>` to generate native macOS `.app` application bundles (`Contents/MacOS/<name>` + `Contents/Info.plist`) and Debian `.deb` package directory trees (`DEBIAN/control` + `usr/bin/<name>`).
- **ARM64 Stdlib & Hardware Atomic Parity ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), [examples/basics/arm64_stdlib_smoke.av](examples/basics/arm64_stdlib_smoke.av), [.github/workflows/ci.yml](.github/workflows/ci.yml)):**
  - Implemented native AArch64 hardware atomics (`ldaxr`/`stlxr`/`ldar`/`stlr`/`clrex` for `AtomicI64`) across all ARM64 targets (`linux-arm64`, `macos-arm64`, `android-arm64`).
  - Implemented Linux ARM64 syscalls for `std.fs` (`__file_read`, `__file_write`, `__file_delete`, `__dir_create`, `__dir_remove`) and `std.time` (`__time_now_ms`, `__time_sleep_ms`), verified live on real `ubuntu-24.04-arm` hardware in CI.
- **Tests & Verified `v1.4.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **396/396 passed** (`283/283` Stage 3 + `113/113` Stage 1), adding `v140/extern_c_ffi_and_std_ffi`, `v140/multitarget_av_toml_profiles`, `v140/av_package_macos_app_and_linux_deb`, and `v140/arm64_stdlib_parity_build`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,222,144 B`, SHA-256 `63802B8CF281C92ED5DBE4417A0A406D38D38082AD00746C696990EB36EF12C7` (`0` warnings under `--deny-warnings`).
  - Native Linux x64 host binary `av`: `1,225,088 B`, SHA-256 `45DC19005ADF6C393C5A1B8533311E6B3A0113FF544428B820CC6A1C77058219`.

## [1.3.0] — 2026-12-27 (Language Maturity — Trait Diagnostics, Match Or-Patterns/Guards, Typed Error Helpers & Richer `av lsp`)

### Added
- **Shared Formatter Module (`compiler/fmt/fmt.av`, 18th Stage 3 compiler module):** Extracted `fmt_put`/`fmt_source` from `compiler/main.av` into `compiler/fmt/fmt.av` so `av fmt` and `av lsp` share a single source of truth.
- **Actionable Trait & Generic Constraint Diagnostics ([compiler/types/types.av](compiler/types/types.av), [compiler/semantic/semantic.av](compiler/semantic/semantic.av)):**
  - `E103` (unsatisfied generic trait bound) now prints `= note: type '<T>' does not implement trait '<Trait>'` and `= help: add 'impl <Trait> for <T> { ... }'`.
  - `E100` (missing required trait method) now prints `= note: missing method '<method>' required by trait '<Trait>' for type '<T>'`.
  - `E101` (trait method signature mismatch) now prints `= note: in trait method '<method>' (expected '<T>', found '<U>')`.
  - `E102` (unknown trait) now prints `= note: trait '<Trait>' is not defined or imported in this scope`.
- **Pattern-Matching Ergonomics ([compiler/parser/parser.av](compiler/parser/parser.av), [compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/ir/ir.av](compiler/ir/ir.av)):**
  - Added `|` or-patterns (`-1 | 0 | 1 =>`, `Color::Red | Color::Yellow =>`, rejecting bindings/`_` inside `|` with `E076`).
  - Added `if` match guards (`Some(x) if x > 10 =>`, `_ if n > 100 =>`) with boolean guard type checking (`E021`) and sound exhaustiveness (guarded arms do not satisfy exhaustiveness on their own).
- **Typed Error Helpers on `Option<T>` & `Result<T, E>` ([compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/ir/ir.av](compiler/ir/ir.av), [compiler/lsp/lsp.av](compiler/lsp/lsp.av)):**
  - `Option<T>`: `expect(msg: str) -> T`, `ok_or(err: E) -> Result<T, E>`, `unwrap_or_else(f: fn() -> T) -> T`, `map(f: fn(T) -> U) -> Option<U>`.
  - `Result<T, E>`: `expect(msg: str) -> T`, `unwrap_err() -> E`, `ok() -> Option<T>`, `unwrap_or_else(f: fn(E) -> T) -> T`, `map(f: fn(T) -> U) -> Result<U, E>`, `map_err(f: fn(E) -> F) -> Result<T, F>`.
  - Works identically across x86-64 and ARM64 backends and wired into `av lsp` dot-completions.
- **Richer `av lsp` & VS Code Extension ([compiler/lsp/lsp.av](compiler/lsp/lsp.av), [editors/vscode/extension.js](editors/vscode/extension.js)):**
  - Added `textDocument/references`, `textDocument/rename`, and `textDocument/formatting` in pure AVON `av lsp` (`1.3.0`) and registered all three providers in `LaRoft.avon-lang`.
- **Tests & Verified `v1.3.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **392/392 passed** (`279/279` Stage 3 + `113/113` Stage 1), adding `v130/trait_generic_diagnostics`, `v130/match_or_patterns_and_guards`, `v130/option_result_typed_helpers`, and `v130/lsp_references_rename_formatting`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,187,328 B`, SHA-256 `8B6077A6ECB02804E24FFF9AA6EE785599DC197383515920F9E3D85BAB08844A` (`0` warnings under `--deny-warnings`).
  - Native Linux x64 host binary `av`: `1,189,936 B`, SHA-256 `4C791347FEC56B48178F9B194283135B96406E5FCD254FBD1E78627641C97DFB`.

## [1.2.0] — 2026-12-27 (Compiler Excellence — Warnings, Safety-Preserving Optimizer, PE32+ CheckSum & ARM64 Register Allocation)

### Added
- **Compiler Warning System & Sharper Diagnostics ([compiler/types/types.av](compiler/types/types.av), [compiler/semantic/semantic.av](compiler/semantic/semantic.av), [compiler/lsp/lsp.av](compiler/lsp/lsp.av), [editors/vscode/extension.js](editors/vscode/extension.js)):**
  - Added non-fatal compiler warnings `W001` (unused local variable, suppressed for `_`-prefixed names and `Box`/`Vec`/drop-bearing RAII guards), `W002` (unnecessary `mut` on never-mutated/never-`&mut`-borrowed local), and `W003` (unreachable statement after `return`/`break`/`continue`/`panic`).
  - Added `--deny-warnings` CLI flag across `av build`, `av run`, and `av check` (exits non-zero if any warning is emitted; the 17-module self-hosted compiler itself passes `av check --deny-warnings compiler/main.av` with `0` warnings).
  - Upgraded `E021` type mismatch diagnostics with `note: expected '<T>', found '<U>'` and actionable scalar cast suggestions (`help: use an explicit 'as <T>' cast`).
  - Wired `av lsp` to emit LSP `severity: 2` (Warning) diagnostics and updated the VS Code extension (`LaRoft.avon-lang` `1.2.0`) to render yellow warning squiggles alongside red error squiggles.
- **Safety-Preserving A-IR Optimizer Passes ([compiler/optimizer/optimizer.av](compiler/optimizer/optimizer.av)):**
  - **Pass 0 (`--release`):** Small scalar leaf-function inlining (cloning callee IR with fresh temp/local/label IDs for pure scalar leaf functions with `<= 28` ops and zero calls/aggregates), keeping checked integer overflow traps intact inside inlined bodies.
  - **Pass 2b:** Straight-line scalar copy propagation across basic blocks (strictly guarded against `addr_taken`, read-before-overwrite aliasing, and clobbered sources).
  - **Pass 2c:** Direct-store fusion eliminating redundant temporary-to-local copies after pure producing instructions.
  - **Pass 2d:** Local dead-store elimination removing unread scalar stores overwritten within the same basic block.
  - **Measured Compiler Footprint Impact:** Self-hosted `av.exe` shrank **-21.6%** vs `v1.1.0` (`1,462,784 B -> 1,146,368 B`) and **-37.4%** vs unoptimized `av3_gen1.exe` (`1,829,888 B`); native Linux x64 host `av` shrank **-21.5%** (`1,466,592 B -> 1,151,616 B`).
- **PE32+ Header `CheckSum` & ARM64 Callee-Saved Register Caching ([compiler/linker/pe_writer.av](compiler/linker/pe_writer.av), [compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av)):**
  - Added `pe_compute_checksum` writing the standard PE32+ `OptionalHeader.CheckSum` (offset `216`, 16-bit one's-complement folded sum `+ pe_sz`), verified against Windows `imagehlp!CheckSumMappedFile` on both `av.exe` and generated executables.
  - Added AAPCS64 loop-weighted callee-saved register allocation (`x19`–`x22`) in the ARM64 backend using `analyze_fn_regs`, saving/restoring in `[x29 - 16 .. -40]` (`stur`/`ldur`) across `linux-arm64`, `macos-arm64`, and `android-arm64`.
- **Strategic Roadmap, Refreshed Docs & Opt-In VS Code Packaging ([ROADMAP.md](ROADMAP.md), [docs/TUTORIAL.md](docs/TUTORIAL.md), [docs/INSTALL.md](docs/INSTALL.md), [installer/avon_setup.iss](installer/avon_setup.iss), [tools/scripts/install.ps1](tools/scripts/install.ps1), [dist/npm/scripts/install.js](dist/npm/scripts/install.js)):**
  - Established the `v1.2.0`–`v2.0.0` strategic roadmap and target support matrix.
  - Replaced raw `.vscode/extensions/` folder copying with safe, opt-in VS Code CLI installation (`code --install-extension LaRoft.avon-lang`) that never overwrites existing installs and never requires VS Code.
- **Tests & Verified `v1.2.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **388/388 passed** (`275/275` Stage 3 + `113/113` Stage 1), adding `v120/warnings_W001_W002_W003_and_deny`, `v120/diag_type_mismatch_expected_found`, `v120/lsp_warning_severity_2`, `v120/opt_leaf_inline_and_diff_debug_release`, `v120/opt_copy_prop_store_fusion_dse_safety`, and `v120/pe_checksum_and_arm64_regalloc`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,146,368 B`, SHA-256 `9D0BAE1A347517F9170F3FB558EA339FC709DAA6BA6140B59332EED06A576889` (also verified via pure-AVON `tools/build/selfhost.av` in `3,078 ms`).
  - Native Linux x64 host binary `av`: `1,151,616 B`, SHA-256 `BB90D3DC20FC1488AD5D6C3FC5D528D13756FEC0D4D4814819EA31F3497AFF89`.

## [1.1.0] — 2026-12-26 (Developer App Packaging `av package --installer` & x86-64 Register Allocation / Immediate Fusion)

### Added
- **x86-64 Loop-Weighted Callee-Saved Register Allocation (`r12`–`r15`) & Direct Immediate Operands ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):**
  - Pre-scans each function to detect backward-branch loop spans (weighting loop accesses 16×), strictly banning pairs/aggregates/floats/`ADDR_OF`/base pointers, and allocates the top 4 hottest scalar locals to callee-saved `r12`–`r15` (preserved across Win64/SysV calls using reserved `[rbp-16..rbp-40]` save slots).
  - Detects single-def pure `op 13` `imm32`/`imm8` temps used solely as RHS of eligible `op 17` ops (`+`, `-`, signed `*`, `&`, `|`, `^`, `<<`, `>>`, comparisons), skipping their stack stores and encoding direct `imm8`/`imm32` x86-64 instructions while keeping **100% checked integer overflow traps enabled in Debug & `--release`**.
  - **Windows 11 benchmark speedup vs `v1.0.0`:** `arith(50M)` `448.1 ms -> 146.0 ms` (**3.07× faster**), `fib(35)` `172.8 ms -> 98.9 ms` (**1.75× faster** — now faster than Node.js V8), `sieve(100k)` `22.1 ms -> 12.8 ms` (**1.73× faster**).
- **Developer App Packaging (`av package [--installer]`, [compiler/package/package.av](compiler/package/package.av), 17th Stage 3 module):**
  - Parses `[package]` and `[installer]` (`publisher`, `url`, `app_id`, `icon`, `license`, `file_ext`, `add_to_path`) from `av.toml`, compiles a `--release` executable, stages a portable bundle with `install.ps1`/`install.sh` + optional `LICENSE`/`.ico`, writes a customized Inno Setup 6 `.iss` script, and invokes `ISCC.exe` automatically under `--installer` on Windows.
  - Added [examples/packager_demo/](examples/packager_demo/) and verified full end-to-end GUI installer build (`2,098,028 B`), silent install, execution (`Hello from packaged AVON app!`), and silent uninstall.
- **Tests & Verified `v1.1.0` Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **382/382 passed** (`269/269` Stage 3 + `113/113` Stage 1), adding `v110/regalloc_imm_and_overflow_safety` and `v110/av_package_and_iss_generation`.
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,462,784 B`, SHA-256 `D2171380AF1CFB3659261DE782D5BD7455AFBF9C95656F0BC0743168DC1F8AA0` (**-16.0%** smaller than unoptimized `av3_gen1.exe`).

## [1.0.0] — 2026-12-26 (Stable Language Release — Frozen v1.0 Spec, Windows GUI Setup Wizard & Cross-Language Benchmarks)

### Added
- **Frozen `v1.0.0` Language Specification & Stability Guarantee:** Updated [docs/LANGUAGE_SPEC.md](docs/LANGUAGE_SPEC.md), [docs/STANDARD_LIBRARY.md](docs/STANDARD_LIBRARY.md) (all 16 pure-AVON modules), [docs/INSTALL.md](docs/INSTALL.md), [editors/vscode/README.md](editors/vscode/README.md), and [README.md](README.md) to reflect the complete, verified `v1.0.0` language and toolchain.
- **Official Windows GUI Setup Wizard ([installer/avon_setup.iss](installer/avon_setup.iss)):** Modern Inno Setup 6 installer (`avon-v1.0.0-windows-x86_64-setup.exe`, per-user by default with no admin required, directory picker, `LICENSE` screen, PATH / `.av` File Explorer icon + double-click editor + `"Run with AVON"` context menu / VS Code `av lsp` extension checkboxes, Add/Remove Programs uninstaller), wired into [tools/build/package_release.ps1](tools/build/package_release.ps1) and [.github/workflows/release.yml](.github/workflows/release.yml) and verified via silent install/run/uninstall smoke testing.
- **Reproducible Cross-Language Benchmark Suite ([examples/benchmarks/suite/](examples/benchmarks/suite/), [tools/scripts/run_benchmarks.py](tools/scripts/run_benchmarks.py), [docs/BENCHMARKS.md](docs/BENCHMARKS.md)):** 4 identical workloads (`fib(35)`, `sieve(100k)`, `arith(50M)`, `hello` cold-start & binary size) with exact output verification across AVON `1.0.0`, C (`gcc -O2`/`-O0`), Rust (`rustc -O`), Go, Java 21, Node.js 24, and Python 3.
- **Release-Gate Tests (`v100/*`) & Verified `v1.0.0` Self-Hosting Fixpoint:**
  - Added `v100/all_16_stdlib_modules` (all 16 `std.*` modules imported together with `--release`), `v100/all_5_targets_matrix` (all 5 native targets verified deterministic & zero-LLVM), and `v100/v1_toolchain_and_installer_gate` (`380/380` total tests: `267/267` Stage 3 + `113/113` Stage 1).
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,453,568 B`, SHA-256 `32C67F3132CAAD7D428001F737587019E3B7F5E8DE2AD64F7DCEE95B63573E63`.

### Fixed
- **Optimizer `--release` Multi-Pass String-Pool Idempotency ([compiler/optimizer/optimizer.av](compiler/optimizer/optimizer.av)):** Guarded Pass 1 string-pool deduplication & `s2p` remapping with `if gget(s, 304) == 0` so running `opt_run(s)` twice under `--release` never double-remaps string pool IDs (caught by `v100/all_16_stdlib_modules`).

## [0.9.5] — 2026-12-26 (Custom Zero-LLVM ARM64 Backend: Linux ARM64, macOS Apple Silicon Mach-O & Android ARM64 `.so`)

### Added
- **Custom Pure-AVON AArch64 Machine-Code Backend ([compiler/codegen/codegen_arm64.av](compiler/codegen/codegen_arm64.av), 14th Stage 3 module):**
  - Full zero-LLVM, zero-external-assembler ARM64 (`aarch64`) instruction encoder & A-IR lowering (`op 1..54`), AAPCS64 calling convention (`x0..x7`, `d0..d7`, stack arguments, `x8` `sret`), checked integer overflow traps, IEEE-754 floating-point ops, closures/function pointers, runtime print/string/alloc/vec helpers, Linux (`svc #0`, `x8`) & macOS BSD (`svc #0x80`, `x16`) syscalls, and PC-relative `B26`/`BL26`/`B19`/`ADRP+ADD` relocation patching.
- **Linux ARM64 Static ELF64 & Android ARM64 `.so` Shared Library Writer ([compiler/linker/elf_arm64_writer.av](compiler/linker/elf_arm64_writer.av), 15th Stage 3 module):**
  - `--target linux-arm64`: Static zero-libc ELF64 (`ET_EXEC`, `EM_AARCH64 = 183`, 3 `PT_LOAD` segments), live-verified on `ubuntu-24.04-arm` hardware.
  - `--target android-arm64`: Position-independent ELF64 shared library `.so` (`ET_DYN`, `EM_AARCH64 = 183`, `.dynsym`/`.dynstr`/SysV `.hash`/`.dynamic` exporting all `pub fn` symbols for `dlopen`/`dlsym`/JNI), with example [examples/basics/android_lib.av](examples/basics/android_lib.av) live-verified via `ctypes.CDLL` on `ubuntu-24.04-arm`.
- **Apple Silicon macOS ARM64 Mach-O Writer & Pure-AVON FIPS 180-4 SHA-256 Ad-Hoc Code Signer ([compiler/linker/macho_writer.av](compiler/linker/macho_writer.av), 16th Stage 3 module):**
  - `--target macos-arm64`: Native 16 KiB-aligned Mach-O 64-bit (`MH_EXECUTE`, `CPU_TYPE_ARM64`, `__PAGEZERO`, `__TEXT`, `__DATA`, `__LINKEDIT`, `LC_LOAD_DYLINKER /usr/lib/dyld`, `LC_LOAD_DYLIB /usr/lib/libSystem.B.dylib`, `LC_BUILD_VERSION`, `LC_MAIN`) with built-in pure-AVON SHA-256 `LC_CODE_SIGNATURE` (`CS_SuperBlob` + `CS_CodeDirectory`, every 4096B page hash cryptographically verified against Python `hashlib.sha256` in `264/264` tests; live `macos-15` job wired in CI).
- **Multi-Architecture Hardware CI & Verified `v0.9.5` Fixpoint:**
  - Expanded `.github/workflows/ci.yml` with live hardware jobs on `windows-latest`, `ubuntu-latest`, `ubuntu-24.04-arm` (all 3 verified green: 8/8 Linux ARM64 parity binaries + live `ctypes.CDLL` `libandroid_lib.so` execution), and `macos-15` (wired for Apple Silicon live execution).
  - Expanded `tools/test/run_tests.py` to **264/264 passed** (`113/113` on `av1`).
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,453,568 B`, SHA-256 `A63C60D6A8A8B3E0CAC009DC466367074797141CE808DBD06AF1AA058CFDAD96`.

## [0.9.0] — 2026-12-26 (Practical Optimizer, `av.toml` Dependencies & `av.lock`, `av doc`, `av lsp` Completion & Pure-AVON Self-Hosting)

### Added
- **Practical A-IR & x86-64 Optimizer ([compiler/optimizer/optimizer.av](compiler/optimizer/optimizer.av), [compiler/codegen/codegen.av](compiler/codegen/codegen.av)):**
  - Added `addr_taken` pre-scan per function, straight-line constant propagation across locals/temps, bitwise (`& | ^ << >>`) and unary (`- ! ~`) constant folding, safe algebraic identity simplifications (`x + 0`, `x * 1`, `x * 0`, `x - x`, etc.), constant branch folding (`JZ`/`JNZ` -> `JMP`/NOP), unreachable post-terminator & jump-to-next elimination, and 2-sweep dead pure-temporary elimination (DCE) while preserving checked integer overflow traps.
  - Added compact x86-64 immediate encoding (`emit_mov_rax_imm`: 2B `xor eax, eax`, 5B `mov eax, imm32`, 7B `mov rax, sext(imm32)`) and safe adjacent-instruction `rax` register caching (`load_rax_c`), shrinking the self-hosted compiler binary by **11.7%** (`1,437,696 B` unoptimized `gen1` -> `1,269,248 B` optimized `gen2 == gen3`).
- **Project Dependencies (`av.toml` `[dependencies]` + `av.lock`):**
  - Added `[dependencies]` parsing (`name = { path = "..." }` and `name = "..."`) in [compiler/main.av](compiler/main.av), automatic deterministic `av.lock` generation, and dependency import resolution in [compiler/parser/parser.av](compiler/parser/parser.av).
  - Added multi-package example under [examples/workspace_demo/](examples/workspace_demo/).
- **Documentation Generator (`av doc`) & `av lsp` Code Completion:**
  - Added 13th Stage 3 module [compiler/doc/doc.av](compiler/doc/doc.av) extracting `pub` declarations and `///` doc comments into Markdown (`av doc [<file.av | dir>] [-o <out.md>]`).
  - Upgraded [compiler/lsp/lsp.av](compiler/lsp/lsp.av) and [editors/vscode/extension.js](editors/vscode/extension.js) (`v0.9.0`) with `textDocument/completion` (struct fields/methods after `.`, `std.*` modules after `import std.`, built-in methods on `str`/`Vec`/`Option`/`Result`, functions, types, locals, and keywords).
- **Zero-Foreign-Tool Self-Hosting Tooling & Benchmark:**
  - Upgraded `av test` with `--release` and recursive directory discovery (`av test [--release] <dir>`).
  - Added pure-AVON self-hosting verifier [tools/build/selfhost.av](tools/build/selfhost.av) (verifies 2-stage SHA-256 fixpoint natively in ~1.5s using `std.process`, `std.fs`, `std.crypto`, `std.time`, zero Python/PowerShell) and [examples/benchmarks/fib_bench.av](examples/benchmarks/fib_bench.av).
- **Tests & Verified `v0.9.0` 3-Generation Stage 3 Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **261/261 passed** (`113/113` on `av1`).
  - Windows fixpoint `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,269,248 B`, SHA-256 `9710C6E12144214F72661B74007B06F1493AF40EC82BB984C92F9E50BEB08E08`.

## [0.8.0] — 2026-12-26 (Native Linux x86-64 Host Compiler, Pure-AVON `av lsp` & Windows/npm Installer Fix)

### Added
- **Linux x86-64 Syscall Parity & Native Linux Host Compiler:**
  - Captured Linux kernel `argc`/`argv`/`envp` at `_start` (`compiler/codegen/codegen.av`), bumped ELF64 `.bss` minimum to 32 bytes (`compiler/linker/elf_writer.av`), and added native Linux x86-64 stubs (`tools/scripts/gen_v080_linux_stubs.py`) for `__arg_count` (`#14`), `__arg_len` (`#15`), `__arg_copy` (`#16`), `__run_exe` (`#21`, via `fork` + `execve("/bin/sh", ["-c", cmd], envp)` + `wait4`), `__dir_list` (`#26`, via `open` + `getdents64` + `close`), and `__env_get` (`#30`).
  - Set Linux `CreateFileA` trampoline output mode to `0755` (`0x1ED`) so ELF64 binaries emitted by `av build` / `av run` on Linux are immediately executable without `chmod +x`.
  - Switched compiler and `std.fs::list_dir` internal path separators to cross-platform `/` (`47`) and added runtime host-OS detection (`host_is_linux()` via `__cwd_get`) so `av` automatically targets `linux-x64` on Linux (`x86_64-linux-elf64`) and `windows-x64` on Windows (`x86_64-windows-pe32+`).
  - Added live **Linux-on-Linux self-hosting fixpoint** (`av_linux_gen2 == av_linux_gen3`), Linux syscall parity (`argc`/`argv`/`envp`/`getdents64`/`fork`+`execve`+`wait4`), all 14 Windows/Linux parity examples, and dual-platform release archives (`avon-v0.8.0-windows-x86_64.zip` + `avon-v0.8.0-linux-x86_64.tar.gz`) in [.github/workflows/ci.yml](.github/workflows/ci.yml) and [.github/workflows/release.yml](.github/workflows/release.yml).
- **Pure-AVON Language Server (`av lsp`) & Zero-Dependency VS Code Client:**
  - Added in-memory root source & silent LSP diagnostic capture hooks in [compiler/types/types.av](compiler/types/types.av) and [compiler/parser/parser.av](compiler/parser/parser.av).
  - Implemented [compiler/lsp/lsp.av](compiler/lsp/lsp.av) (12th Stage 3 compiler module) speaking `Content-Length`-framed JSON-RPC 2.0 over stdio: `initialize`, `initialized`, `shutdown`, `exit`, `textDocument/didOpen`, `didChange`, `didSave`, `didClose`, `textDocument/publishDiagnostics`, `textDocument/hover`, and `textDocument/definition`.
  - Wired `av lsp` into [compiler/main.av](compiler/main.av) and created [editors/vscode/extension.js](editors/vscode/extension.js) + updated [editors/vscode/package.json](editors/vscode/package.json) (`v0.8.0`, `avon.serverPath` setting, live red squiggles, hover signatures, and go-to-definition with zero external npm dependencies).
- **Permanent Windows/npm Installer Fix & Linux npm Support:**
  - Updated [tools/scripts/install.ps1](tools/scripts/install.ps1) and [dist/npm/scripts/install.js](dist/npm/scripts/install.js) to register `HKCU:\Software\Classes\AVON.SourceFile\shell\open\command` (VS Code `Code.exe` if detected, else `notepad.exe`) so double-clicking `.av` files opens cleanly without Windows wiping the `.av` File Explorer icon.
  - Updated [dist/npm/package.json](dist/npm/package.json), [dist/npm/bin/av.js](dist/npm/bin/av.js), and [dist/npm/scripts/install.js](dist/npm/scripts/install.js) to support both `win32-x64` and `linux-x64` and auto-install the bundled `editors/vscode` extension when VS Code is detected.
- **Tests & Verified `v0.8.0` 3-Generation Stage 3 Self-Hosting Fixpoint:**
  - Expanded `tools/test/run_tests.py` to **256/256 passed** (`113/113` on `av1`).
  - Windows fixpoint `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,313,792 B`, SHA-256 `7E8ED56DB87FCD063A5935CCD845A90A68CC489EE18183A4E2B231D1D2A1FEAA`.

## [0.7.0] — 2026-12-26 (Networking `std.net`/`std.http`, Concurrency `std.thread`/`std.sync` & Audited OS-Backed `std.crypto`)

### Added
- **Cross-Platform Atomics, Threading, Networking & Crypto Intrinsics (`#35..#53`, Windows PE32+ & Linux ELF64):**
  - Hardware atomics (`__atomic_cas`, `__atomic_load`, `__atomic_store`, `__atomic_fetch_add`) with zero OS imports.
  - Native OS threads (`__thread_spawn`, `__thread_join`): Windows `CreateThread`/`WaitForSingleObject`/`CloseHandle` and Linux `mmap` + `clone(CLONE_THREAD)` + `futex` + `munmap`.
  - Native TCP & UDP sockets (`#41..#50`): Windows Winsock2 (`ws2_32.dll` resolved via conditional `LoadLibraryA`/`GetProcAddress`, preserving compact 3-import and 24-import PE32+ binaries) and direct Linux syscalls (`socket`, `bind`, `listen`, `accept`, `connect`, `sendto`, `recvfrom`, `setsockopt`, `getsockname`, `close`).
  - Audited OS-backed cryptography (`#51..#53`): Windows CNG (`bcrypt.dll`: `BCryptGenRandom`, `BCryptHash` for SHA-256 & HMAC-SHA256) and Linux `getrandom(2)` + kernel `AF_ALG` crypto sockets (with documented FIPS 180-4 / RFC 2104 fallback when `AF_ALG` is unavailable).
  - Enabled `fn(...) -> ... as i64` casts in `semantic.av`, fixed lambda Pass 2 ordering for `&Struct` parameters, and fixed `lower_zero_moved` for `Some`/`Ok`/`Error` wrapping owned `Vec`/`Box`/`Drop` values in `ir.av`.
- **Pure-AVON Standard Library Modules:**
  - [std/sync/sync.av](std/sync/sync.av) (`import std.sync`): `AtomicI64`, `Mutex<T>` + RAII `MutexGuard<T>` (`Drop`), and thread-safe MPSC `Channel<T>` (`Sender<T>`, `Receiver<T>`, `channel<T>()`).
  - [std/concurrency/thread.av](std/concurrency/thread.av) (`import std.thread`): `spawn`, `spawn_arg`, `JoinHandle` (with `Drop` auto-join), `yield_now`, `sleep_ms`.
  - [std/networking/net.av](std/networking/net.av) (`import std.net`): `Ipv4Addr`, `SocketAddr`, `TcpStream`, `TcpListener`, `UdpSocket` (all with `Drop` RAII close).
  - [std/networking/http.av](std/networking/http.av) (`import std.http`): `HttpRequest`, `HttpResponse`, `parse_request`, `parse_response`, `http_get`, `http_post`, and `HttpServer` (`serve_one` taking `fn(&HttpRequest) -> HttpResponse`).
  - [std/crypto/crypto.av](std/crypto/crypto.av) (`import std.crypto`): `random_bytes`, `random_u64`, `sha256`, `sha256_bytes`, `sha256_hex`, `hmac_sha256`, `hmac_sha256_hex`, `hex_encode`, `constant_time_eq`, `constant_time_eq_str`.
- **Showcase, CI & Tests:**
  - Added [examples/basics/net_http_threads_crypto.av](examples/basics/net_http_threads_crypto.av) and wired it into live Windows + Ubuntu CI parity execution ([.github/workflows/ci.yml](.github/workflows/ci.yml)).
  - Expanded `tools/test/run_tests.py` to **253/253 passed** (`113/113` on `av1`).
- **Verified `v0.7.0` 3-generation Stage 3 modular self-hosting fixpoint:**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,231,360 B`, SHA-256 `D152114CFFEFDBB6C04204E759944099E0EB4004D561F2C32F79F3B57367E0D3`

## [0.6.5] — 2026-12-26 (User-Defined `Drop` RAII, Function Pointers & Lambdas, `unsafe { expr }`, Generic `Map<K, V>` & `Set<T>`)

### Added
- **User-Defined `Drop` RAII (`impl Drop for Type { fn drop(&mut self) }`):**
  - Built-in `Drop` trait automatically makes implementing types move-only (`E080` on use-after-move) and invokes `drop(&mut self)` in LIFO order on scope exit, early `return`, `break`, `continue`, and reassignment.
  - Per-local runtime drop flags prevent double-drop after moves or return-by-value; nested structs containing `Drop` fields drop cleanly.
  - Upgraded `Arena` and `Rc<T>` in [std/memory/memory.av](std/memory/memory.av) to implement `Drop` (automatic RAII cleanup with idempotent `.destroy()` / `.release()`).
- **Function Pointers (`fn(A, B) -> R`) & Non-Capturing Lambdas:**
  - First-class function pointer types `fn(P...) -> R` and `fn(P...)`, named functions as values, single-expression (`|x: i32| x + 1`), block (`|a: i32, b: i32| -> i32 { ... }`), and zero-arg (`|| 42`) non-capturing lambdas with `E112` rejecting outer local captures.
  - Native A-IR (`IR 53` `FN_ADDR`, `IR 54` `CALL_INDIRECT`) and Win64/Linux x86-64 indirect call codegen (`lea rax, [rip+fn]` / `call rax`).
- **`unsafe { expr }` Expression Form:**
  - Expressions like `let v = unsafe { *p }` evaluate inside a scoped unsafe boundary and restore safety enforcement (`E110`) immediately after.
- **Generic `Map<K: Hash + Eq, V>` & `Set<T: Hash + Eq>` ([std/collections/collections.av](std/collections/collections.av)):**
  - Added `pub trait Hash` and `pub trait Eq` with built-in impls for `i32`, `i64`, `u64`, `usize`, `bool`, `char`, and `str`, plus open-addressed generic `Map<K, V>` (`new`, `insert`, `get`, `contains`, `remove`, `len`, `is_empty`, automatic rehashing) and `Set<T>` (`new`, `insert`, `contains`, `remove`, `len`, `is_empty`).
  - Enabled cross-module trait impl method dispatch in `impl_fn_lookup` so user-defined `Hash + Eq` structs work seamlessly with `std.collections::Map` / `Set`.
- **Examples, CI, Roadmap & Tests:**
  - Added [examples/basics/drop_fnptr_map_set.av](examples/basics/drop_fnptr_map_set.av) and wired it into live Windows + Ubuntu CI parity execution ([.github/workflows/ci.yml](.github/workflows/ci.yml)).
  - Locked unified roadmap (`v0.6.5` -> `v0.7.0` -> `v0.8.0` -> `v0.9.0` -> `v1.0.0`) in [ROADMAP.md](ROADMAP.md).
  - Expanded `tools/test/run_tests.py` to **248/248 passed** (`113/113` on `av1`).
- **Verified `v0.6.5` 3-generation Stage 3 modular self-hosting fixpoint:**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,196,544 B`, SHA-256 `340D421F957C84B3BCCBF21FEA38B04BB8E81E270DA59CFF6692A57EF13A97D4`

## [0.6.0] — 2026-12-25 (`unsafe` & Raw Pointers, `std.memory` `Arena` & `Rc<T>`, `std.process` & `std.fs::read_dir`)

### Added
- **`unsafe` Blocks, `unsafe fn` & Raw Pointers (`*const T` / `*mut T`):**
  - Added `unsafe` keyword, `unsafe { ... }` blocks, `unsafe fn` / `unsafe` impl methods, and raw pointer types `*const T` and `*mut T` (8B Copy types, `*mut T` -> `*const T` coercion).
  - Enforced compile-time safety boundary **`E110`** (raw pointer dereference, raw pointer write, and `unsafe fn` calls require `unsafe`), plus `E094` rejecting writes through `*const T`.
  - Added explicit `as` casts between references, raw pointers, and integers (`&T as *const T`, `&mut T as *mut T`, `ptr as ptr`, `ptr as usize`, `0 as *mut T`), pointer equality (`==`/`!=`), `p.is_null()`, `p.add(n)`/`p.sub(n)`, `Box.into_raw() -> *mut T`, and intrinsic `#34` `__mem_free(ptr: i64)` (`VirtualFree` on Windows, `sys_munmap` trampoline on Linux ELF64).
- **Pure-AVON `std.memory` ([std/memory/memory.av](std/memory/memory.av)):**
  - `Arena` bump allocator (`Arena::new`, `alloc_bytes`, `alloc_i64`, `alloc_str`, `used`, `capacity`, `remaining`, `reset`, `destroy`).
  - Generic `Rc<T>` reference-counted smart pointer (`Rc::<T>::new`, `clone`, `strong_count`, `as_ptr`, `get`, `release`).
- **Pure-AVON `std.process` ([std/process/process.av](std/process/process.av)) & `std.fs::read_dir`:**
  - `run_command(cmd: str) -> Result<i64, str>` and `exit(code: i32)`.
  - Added `read_dir(path: str) -> Result<Vec<str>, str>` in [std/filesystem/fs.av](std/filesystem/fs.av).
- **Examples, VS Code Grammar, CI & Tests:**
  - Added [examples/basics/unsafe_memory_arena_rc.av](examples/basics/unsafe_memory_arena_rc.av) and wired it into live Windows + Ubuntu CI parity execution ([.github/workflows/ci.yml](.github/workflows/ci.yml)).
  - Added `unsafe` highlighting to [editors/vscode/syntaxes/avon.tmLanguage.json](editors/vscode/syntaxes/avon.tmLanguage.json) and expanded `tools/test/run_tests.py` to **243/243 passed** (`113/113` on `av1`).
- **Verified `v0.6.0` 3-generation Stage 3 modular self-hosting fixpoint:**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,133,568 B`, SHA-256 `3210D9D9AA449DD3264969A730E80DCEBC67F8B24A3C1BD948EE8A772930BB34`

## [0.5.1] — 2026-12-25 (Public GitHub & npm Launch, Global Windows Installer & `.av` Icons)

### Added
- **Windows `.av` File Explorer & App Icons:** Added multi-resolution (`16×16`–`256×256`) [assets/avon-file.ico](assets/avon-file.ico) (document-page icon with AVON emblem) and [assets/avon.ico](assets/avon.ico).
- **Per-User Global Windows Installer & Uninstaller:** Added [tools/scripts/install.ps1](tools/scripts/install.ps1) and [tools/scripts/uninstall.ps1](tools/scripts/uninstall.ps1) (bundled into portable release ZIPs via `package_release.ps1`) to install AVON into `%LOCALAPPDATA%\Programs\AVON` (`C:` drive, no admin required), configure User `PATH`, register the `.av` Windows File Explorer icon + "Run with AVON" context menu, and install the VS Code extension.
- **VS Code `.av` Language Icons:** Added light/dark SVGs and extension icon in [editors/vscode/icons/](editors/vscode/package.json).
- **Public npm Package (`avon-lang@0.5.1`):** Upgraded [dist/npm/scripts/install.js](dist/npm/scripts/install.js) to verify SHA-256 from public GitHub Releases and automatically register the `.av` File Explorer icon on Windows.
- **Verified `v0.5.1` Stage 3 fixpoint:** `1,114,624 B`, SHA-256 `6F5E0885E1001E41DE2A14317B68C512B7B1C70D722D690A9822E9BE1D5B0CF7` (`238/238` tests passing).

## [0.5.0] — 2026-12-25 (`trait` & Generic Trait Bounds, `const`, `type` Aliases & `f"..."` String Interpolation)

### Added
- **Traits, Default Methods & Generic Bounds (`compiler/*.av`):**
  - `[pub] trait Name { fn req(&self) -> T; fn def(&self) -> T { ... } }` supporting required signatures and default method implementations.
  - `impl Trait for Type { ... }` for structs, enums, AND primitive types (`i32`, `str`, etc.), plus conditional generic `impl<T: Trait> Trait for Struct<T> { ... }`.
  - Generic trait bounds (`<T: Trait>`, multi-bound `<T: A + B>`) verified at monomorphization with diagnostics `E100` (missing required method), `E101` (signature mismatch), `E102` (unknown trait), and `E103` (unsatisfied trait bound).
- **Compile-Time Constants (`const`):**
  - Top-level `[pub] const NAME: Type = expr` and block-scoped local `const NAME: Type = expr` evaluated at compile time (arithmetic, bitwise, logical, comparisons, unary ops, `as` casts, cross-module `pub const`) with cycle/non-const detection (`E104`), `E089` visibility, and `E020` immutability.
- **Type Aliases (`type`):**
  - `[pub] type Name = TargetType` transparently resolved across primitives, tuples, structs, enums, and generic types (`Result`, `Option`, etc.) with cycle detection (`E104`) and `E089` visibility.
- **Interpolated Strings (`f"..."`) & Native `to_str` Runtime:**
  - `f"Hello, {name}! x={a + b}, ok={flag}, pi={3.14}, {{escaped}}"` supporting `str`, all integers (`i8..i64`, `u8..u64`, `isize`, `usize`), `f32`/`f64`, `bool`, `char`, and nested expressions (`E105` on unformattable types / syntax errors).
  - Native x86-64 `rt_i64_to_str`, `rt_u64_to_str`, `rt_f64_to_str`, and `rt_char_to_str` stubs (assembled via `bootstrap/stage0/asm64.py`, working identically on Windows PE32+ and Linux ELF64).
  - Added `int_to_str`, `uint_to_str`, `float_to_str`, and `bool_to_str` to [std/strings/string.av](std/strings/string.av).
- **Examples, VS Code Grammar, CI & Tests:**
  - Added [examples/basics/traits_consts_fstrings.av](examples/basics/traits_consts_fstrings.av), updated [editors/vscode/syntaxes/avon.tmLanguage.json](editors/vscode/syntaxes/avon.tmLanguage.json), expanded `tools/test/run_tests.py` to **238/238 passed** (`113/113` on `av1`), and added `traits_consts_fstrings` to live Windows/Ubuntu CI parity execution.
- **Verified `v0.5.0` 3-generation Stage 3 modular self-hosting fixpoint:**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,114,624 B`, SHA-256 `0350D40F95FAE015CB04794AC05241DB6A80265B4842206C5A77E8F617811254`

## [0.4.1] — 2026-12-25 (Linux x86-64 ELF64 Hardening & GitHub Actions Windows + Live Ubuntu CI)

### Fixed
- **Linux ELF64 `.bss` `PT_LOAD` Alignment ([compiler/linker/elf_writer.av](compiler/linker/elf_writer.av)):** Set `PT_LOAD 2` (`.bss`, `p_filesz = 0`) `p_offset = 0` so `(p_offset % 4096) == (p_vaddr % 4096)` holds unconditionally across all 3 `PT_LOAD` segments; tightened `parse_elf64` validator in `tools/test/run_tests.py`.
- **Linux `_start` 16-Byte Stack Alignment ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):** Emit `sub rsp, 32` (`4883EC20`) for Linux ELF64 entry (where the Linux kernel enters with `RSP % 16 == 0`) while keeping `sub rsp, 40` (`4883EC28`) for Windows PE32+.
- **Linux `std.fs` `stat` Trampoline ([compiler/codegen/codegen.av](compiler/codegen/codegen.av)):** Added Linux `sys_stat` (syscall `#4`) trampoline at dispatch slot `128` (`GetFileAttributesA`), enabling native `std.fs::exists`, `is_dir`, `is_file`, `metadata`, and `append_file` on Linux x86-64.

### Added
- **GitHub Actions CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)):** Automated `windows-latest` job (Stage 1 `113/113`, Stage 3 3-gen SHA-256 fixpoint, Stage 3 `232/232`, zero local-path check, cross-compilation of 11 Linux ELF64 binaries + Windows stdout baselines) chained into an `ubuntu-latest` job that verifies ELF64 headers (`file`/`readelf`) and executes all 11 AVON Linux binaries natively on the Linux kernel with exact Windows/Linux output parity.
- **GitHub Actions Release Workflow ([.github/workflows/release.yml](.github/workflows/release.yml)):** Automated verified Windows x86-64 portable ZIP + `SHA256SUMS.txt` GitHub Release publishing on `v*` tags.
- **Verified `v0.4.1` 3-generation Stage 3 modular self-hosting fixpoint:**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `1,000,448 B`, SHA-256 `1613A298329DBF5A904D1664C7E71110FD6067F4CE10614E47F7E81BC00BE2EF`

## [0.4.0] — 2026-12-25 (Modular Stage 3 Self-Hosted Compiler `compiler/*.av` & Native Linux x86-64 Static ELF64 Backend)

### Added
- **Modular Stage 3 Self-Hosted Compiler (`compiler/`):**
  - Split the monolithic Stage 2 compiler into an 11-module acyclic pure-AVON DAG under `compiler/`: [types.av](compiler/types/types.av), [lexer.av](compiler/lexer/lexer.av), [ast.av](compiler/ast/ast.av), [parser.av](compiler/parser/parser.av), [semantic.av](compiler/semantic/semantic.av), [ir.av](compiler/ir/ir.av), [optimizer.av](compiler/optimizer/optimizer.av), [codegen.av](compiler/codegen/codegen.av), [pe_writer.av](compiler/linker/pe_writer.av), [elf_writer.av](compiler/linker/elf_writer.av), and [main.av](compiler/main.av).
  - Added root-relative `import` fallback in `parse_module_decls` so multi-directory AVON projects cleanly share modules without circular imports.
  - Added [tools/build/build_stage3.ps1](tools/build/build_stage3.ps1) implementing the full reproducible `av1 -> av2 -> av3_gen1 -> av3_gen2 == av3_gen3` Stage 3 self-hosting chain.
- **Native Linux x86-64 Static ELF64 Backend (`--target linux-x64`):**
  - Added [compiler/linker/elf_writer.av](compiler/linker/elf_writer.av) emitting standalone static 64-bit ELF64 executables (`ET_EXEC`, `EM_X86_64`, `e_entry = 0x401000`, 3 page-aligned `PT_LOAD` segments, 5 section headers `.text`/`.rdata`/`.bss`/`.shstrtab`, zero libc, zero `ld`, zero LLVM).
  - Added 16 verified x86-64 Linux `syscall` trampolines (`emit_linux_trampolines`, assembled via `bootstrap/stage0/asm64.py`) dispatched through a 24-qword Linux Syscall Dispatch Table in `.rdata`: `write`, `read`, `exit_group`, `mmap`/`munmap` (powering `Box<T>`/`Vec<T>` RAII), `open`/`close`/`unlink`/`fstat`/`mkdir`/`rmdir`, `getcwd`, `clock_gettime`, and `nanosleep`.
  - CLI `--target windows-x64|linux-x64` support with extensionless default Linux output and `av run` non-host guard (`E001`).
- **Tests & Packaging:** Added `parse_elf64` binary validator and `v040/*` tests in `tools/test/run_tests.py` (**232/232 passed** on modular Stage 3 `build/compiler/av.exe`, **113/113 passed** on `av1`), bumped `package_release.ps1` / `dist/npm` / `editors/vscode` / WinGet `0.4.0` manifests.
- **Verified `v0.4.0` 3-generation Stage 3 modular self-hosting fixpoint (`tools/build/build_stage3.ps1`):**
  - `av3_gen1.exe` == `av3_gen2.exe` == `av3_gen3.exe` == `build/compiler/av.exe`: `999,424 B`, SHA-256 `4C91A8E06EE3E3A49B1F3A17DB21F9B581FFDCCE53133E56F2358877E1A6D890`

## [0.3.0] — 2026-12-25 (`impl` Methods, User-Defined Generics, `std.env`/`std.time`/`read_line` & VS Code Extension)

### Added
- **`impl` Methods & Associated Functions (`bootstrap/stage2/av2.av`):**
  - `impl Type { [pub] fn ... }` for both structs and enums with `Self` resolution in types, struct literals (`Self { ... }`), and associated calls (`Self::helper(...)`).
  - Full receiver modes: associated functions (`Type::new(...)`), immutable borrow (`&self`, including temporary rvalue receivers), mutable borrow (`&mut self`), and consuming by-value (`self`), with auto-deref, cross-module `pub` visibility (`E089`), borrow/mutability/aliasing checks (`E090`–`E095`), and standalone `::` call statements.
- **User-Defined Generics via Compile-Time Monomorphization (`bootstrap/stage2/av2.av`):**
  - Generic `struct Name<T, ...>`, `enum Name<T, ...>`, `fn name<T, ...>`, and `impl<T, ...> Name<T, ...>` instantiated on demand with name mangling and deduplication.
  - Turbofish syntax (`id::<str>("hi")`, `Pair::<i32, str> { ... }`, `Stack::<i32>::new()`, `Either::<i32, str>::Left(42)`), expected-type inference (`Pair { ... }`, `Stack::new()`, `Either::Right(...)`), generic `match` patterns, automatic type-argument inference on generic function calls (including user-defined generic struct/enum parameters), and full RAII/move checking across monomorphized types.
- **OS Intrinsics (`29..33`) & Standard Library Upgrades:**
  - Native Win64 stubs assembled via `bootstrap/stage0/asm64.py` for `__stdin_read_line`, `__env_get`, `__cwd_get`, `__time_now_ms`, and `__time_sleep_ms` (4 new `kernel32.dll` imports: `GetEnvironmentVariableA`, `GetCurrentDirectoryA`, `GetTickCount64`, `Sleep`; compact 3-import `2,560 B` PE32+ preserved for normal binaries).
  - [std/io/io.av](std/io/io.av): added `print_str`, `eprint`, `eprintln`, and `read_line() -> Result<str, str>`.
  - [std/env/env.av](std/env/env.av) (`import std.env`): `args() -> Vec<str>`, `var(name: str) -> Option<str>`, `current_dir() -> Result<str, str>`.
  - [std/time/time.av](std/time/time.av) (`import std.time`): `now_ms() -> i64`, `sleep_ms(ms: i64)`, `elapsed_ms(start_ms: i64) -> i64`.
  - [std/collections/collections.av](std/collections/collections.av): added idiomatic `impl` methods on `IntMap`, `StrMap`, `IntSet`, `StrSet` (preserving all `v0.2.0` free functions) plus generic `Stack<T>` (`new`, `push`, `pop`, `peek`, `len`, `is_empty`).
- **VS Code Extension ([editors/vscode/](editors/vscode/README.md)):**
  - Complete `.av` language extension (`package.json`, `language-configuration.json`, `syntaxes/avon.tmLanguage.json`, `snippets/avon.json`, `README.md`), bundled in portable releases.
- **RAII Fixes:** `lower_zero_moved` now walks field-access chains (`self.val`) and runs after `IR 26` (`CALL`), and `return` of owned aggregates copies to a temporary before zeroing local slots so `RET_SRET` never copies a null pointer.
- **Examples, Packaging & Tests:** Added [examples/basics/generics_impl_env_time.av](examples/basics/generics_impl_env_time.av), WinGet `0.3.0` manifests, npm `0.3.0` bump, and expanded `tools/test/run_tests.py` to **229 tests** (`229/229 passed` on `build/compiler/av.exe`, `113/113 passed` on `av1`).
- **Verified `v0.3.0` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av1` (`build/bootstrap/av.exe`): `55,296 B`, SHA-256 `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6`
  - `av2.exe` (by `av1`): `982,528 B`, SHA-256 `9C6CBF2946D6574B1E81E4A98364C995DBA4077988A1AB180C8B5D21AE515543`
  - `av2_gen2.exe` == `av2_gen3.exe` == `build/compiler/av.exe`: `983,040 B`, SHA-256 `BF530B8B00BF8980741F44EF09969DC399DE5AA27EBF5C58B469094BC713A4E3`

## [0.2.0] — 2026-12-25 (Borrowing & Lifetimes, Box RAII, Generic `Vec<T>`, `std.fs`/`std.path`/`std.collections`, `av fmt`, `av new` & Distribution Prep)

### Added
- **Borrowing & Lifetimes (`bootstrap/stage2/av2.av`, [docs/BORROWING.md](docs/BORROWING.md)):**
  - Immutable (`&T`, `Copy`) and exclusive mutable (`&mut T`, move-only) references, `&mut T -> &T` implicit reborrow coercion, `*r` / `*r = v`, and auto-deref on struct fields, tuple indices, arrays, slices, `Box<T>`, and `Vec<T>`.
  - Compile-time lexical borrow checker & lifetime validator (`E090`–`E095`): rejects `&mut` of `let` (`E090`), conflicting borrows including across arguments of a single call (`E091`), mutating/moving while borrowed (`E092`), dangling references on `return` and outer-scope assignment (`E093`), invalid deref/rvalue borrow (`E094`), and moving out of `*r` (`E095`), with automatic scope-exit borrow release.
- **Memory Management Improvements ([docs/MEMORY_MODEL.md](docs/MEMORY_MODEL.md)):**
  - Deterministic scope-exit RAII auto-drop (null-guarded `VirtualFree` + zero-on-move) for `Box<T>`, `Vec<T>`, and structs/tuples owning them across normal block exit, early `return`, `break`, `continue`, and reassignment.
  - Runtime OOM trap (`runtime panic: out of memory`, exit `101`), fallible `Box::try_new(v) -> Result<Box<T>, str>`, `b.into_inner() -> T`, `b.as_ref() -> &T`, and `b.as_mut() -> &mut T`.
- **Owned Generic `Vec<T>` (`Vector<T>` alias):**
  - Built-in 24-byte `{ ptr, len, cap }` growable heap array with `Vec::new()`, `Vec::with_capacity(n)`, `.push(v)`, `.pop() -> Option<T>`, `.get(i) -> Option<T>`, `.set(i, v)`, `v[i]`, `v[i] = v`, `.len()`, `.capacity()`, `.is_empty()`, `.clear()`, `.as_slice() -> [T]`, `.free()`, `for x in v`, and shared runtime `rt_vec_grow`.
- **Standard Library (`std.fs`, `std.path`, `std.collections`):**
  - [std/filesystem/fs.av](std/filesystem/fs.av) (`import std.fs`): `FileMetadata`, `exists`, `is_file`, `is_dir`, `file_size`, `metadata`, `read_file`, `write_file`, `append_file`, `remove_file`, `create_dir`, `remove_dir`, `list_dir -> Result<Vec<str>, str>`.
  - [std/path/path.av](std/path/path.av) (`import std.path`): `join`, `file_name`, `parent`, `extension`, `has_ext`.
  - [std/collections/collections.av](std/collections/collections.av) (`import std.collections`): 100% memory-safe open-addressed `IntMap`, `StrMap`, `IntSet`, `StrSet` built on `Vec<T>`, `&`/`&mut`, and `Option<T>`.
  - Portable `std` discovery relative to `av.exe` (`<exe_dir>\std`, `..\std`, `..\..\std`, fallback `std`).
- **Native `av fmt` & `av new` CLI:**
  - `av fmt [--check] [<file.av | dir>]`: lex-validated, comment- and string-preserving canonical 4-space formatter with recursive directory walk and idempotency.
  - `av new <project-name>`: scaffolds `<name>/av.toml` and `<name>/src/main.av`.
- **Distribution Preparation ([docs/INSTALL.md](docs/INSTALL.md)):**
  - [tools/build/package_release.ps1](tools/build/package_release.ps1) generating portable `avon-v0.2.0-windows-x86_64.zip` + `SHA256SUMS.txt` + release notes.
  - npm `avon-lang` package scaffold ([dist/npm/](dist/npm/package.json)) with SHA-256 verification and platform check; WinGet 1.6 manifests for `LaRoft.AVON` ([dist/winget/](dist/winget/manifests/l/LaRoft/AVON/0.2.0/LaRoft.AVON.yaml)).
- **Examples & Tests:** Added [examples/basics/borrowing_and_memory.av](examples/basics/borrowing_and_memory.av) and [examples/basics/fs_and_collections.av](examples/basics/fs_and_collections.av); expanded `tools/test/run_tests.py` to **212 tests** on `build\compiler\av.exe` (`212/212 passed`) while keeping `113/113 passed` on `av1`.
- **Verified `v0.2.0` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av1` (`build/bootstrap/av.exe`): `55,296 B`, SHA-256 `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6`
  - `av2.exe` (by `av1`): `849,920 B`, SHA-256 `5550A80E57943026ACC3A0C9748206C657C1B594231F971B37A9C2E606C493B1`
  - `av2_gen2.exe` == `av2_gen3.exe` == `build/compiler/av.exe`: `849,920 B`, SHA-256 `9572C77A3F815434A108BA2BC9C09C7E9B1855B0EA19C080C66126CDE63E90C7`

## [0.1.0] — 2026-12-25 (First Usable Language — Canonical Self-Hosted `av.exe`, `av test`, `av clean` & Tutorial)

### Added
- **CLI subcommands (`bootstrap/stage2/av2.av`):**
  - `av test [<file1.av> ...]` — compiles and executes `.av` test files (or the `av.toml` `[package]` entry when no files are passed), printing `[PASS]` / `[FAIL]` per file, a pass/fail summary, and exiting non-zero on any failure.
  - `av clean` — removes generated build outputs (`av_run_tmp.exe`, `av_test_tmp.exe`, and the `av.toml` package binary if present).
  - Updated `--version` (`avon 0.1.0 (x86_64-windows-pe32+, stage2-self-hosted)`) and `--help`.
- **Canonical self-hosted compiler (`tools/build/build_stage2.ps1`):** Copies the verified self-hosting fixpoint `av2_gen2.exe` to `build\compiler\av.exe` (keeping the Stage 1 assembly seed untouched at `build\bootstrap\av.exe`).
- **Getting-started tutorial:** Added [docs/TUTORIAL.md](docs/TUTORIAL.md) covering installation/build, variables, control flow, functions, floats/strings/arrays, structs/enums/tuples/`match`, `Option`/`Result`/`?`/`Box`, modules & core stdlib, and `av.toml` + `av test`/`av clean`.
- **Full-stack integration & CLI tests:** Expanded `tools/test/run_tests.py` to **191 tests** (`v010/cli_test_and_clean`, `v010/full_language_integration`) on `build\compiler\av.exe` (`191/191 passed`) while keeping `113/113 passed` on `av1`.
- **Verified `v0.1.0` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av2.exe` (by `av1`): `698,368 B`, SHA-256 `3027770C15EC604C8731977B2467B0FEC90225636516B432CA2DEDBDDCA460B7`
  - `av2_gen2.exe` (by `av2.exe`): `698,880 B`, SHA-256 `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399`
  - `av2_gen3.exe` (by `av2_gen2.exe`): `698,880 B`, SHA-256 `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399`
  - Canonical `build\compiler\av.exe`: `698,880 B`, SHA-256 `3EF017004FD5AD426385106D025EC4D7A2CE7CF4F98D294B1CC99483E0894399`

## [0.0.9] — 2026-12-25 (Modules `import`, `pub` Visibility, Pure-AVON Core Stdlib, `av.toml` & `--release`)

### Added
- **Multi-file module system (`bootstrap/stage2/av2.av`):**
  - `import std.<mod>` and relative `import foo` / `import a.b` module loading into a 4 MiB multi-module source arena with per-module source excerpts in diagnostics.
  - `pub` visibility modifier on top-level `fn`, `struct`, and `enum` declarations (private by default); private helpers with the same name in different modules coexist cleanly.
  - DAG cycle detection (`E088`), missing-module error (`E087`), and private-access error (`E089`).
- **Pure-AVON Core Standard Library (`std\`):**
  - [std/io/io.av](std/io/io.av) (`import std.io`): `println`, `print_i64`, `print_f64`, `print_bool`.
  - [std/math/math.av](std/math/math.av) (`import std.math`): `abs_i32`/`abs_i64`/`abs_f64`, `min_*`/`max_*`, `clamp_*`, `pow_i64`, `gcd`, Newton-Raphson `sqrt_f64`.
  - [std/strings/string.av](std/strings/string.av) (`import std.string`): `is_empty`, `concat`, `concat3`, `eq`, `count_byte`, `index_of_byte`.
  - [std/array/array.av](std/array/array.av) (`import std.array`): `sum_i32`/`sum_i64`/`sum_f64`, `arr_min_i32`, `arr_max_i32`, `contains_i32`, `find_i32`.
- **Minimal `av.toml` project support & `--release`:** `av build`, `av run`, `av check` read `[package]` (`name`, `entry`) from `./av.toml` when no `.av` file is specified; `--release` runs an extra A-IR optimization pass while keeping checked integer overflow ON.
- Added multi-file project showcase [examples/project_demo/](examples/project_demo/av.toml) and expanded `tools/test/run_tests.py` to **189 tests** on `v0.0.9` (`av2_gen2.exe`) while keeping `113/113` passing on `av1`.
- **Verified `v0.0.9` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av2.exe` (by `av1`): `692,736 B`, SHA-256 `69D37BBE12135CB4B61FC83D5A5124333C0511126E02CF8FD0C78B3B8B5E1BE4`
  - `av2_gen2.exe` (by `av2.exe`): `693,248 B`, SHA-256 `2663B5536C4D83044AA0608189990BF0AF9EA9C0035A4C9FA561CDD4B295E811`
  - `av2_gen3.exe` (by `av2_gen2.exe`): `693,248 B`, SHA-256 `2663B5536C4D83044AA0608189990BF0AF9EA9C0035A4C9FA561CDD4B295E811`

## [0.0.8] — 2026-12-25 (Memory & Errors Foundation: `Option<T>`, `Result<T, E>`, `?`, `Box<T>`, Move Tracking & `panic`/`assert` — Built in Pure AVON)

### Added
- **Built-in generic error & optionality types (`bootstrap/stage2/av2.av`):**
  - `Option<T>` (`Some(v)`, `None`, `.is_some()`, `.is_none()`, `.unwrap()`, `.unwrap_or(def)`, exhaustive `match` with `Some(v)` / `None`).
  - `Result<T, E>` (`Ok(v)`, `Error(e)`, `.is_ok()`, `.is_err()`, `.unwrap()`, `.unwrap_or(def)`, exhaustive `match` with `Ok(v)` / `Error(e)`).
  - Nested generic `>>` token splitting (`Option<Box<i32>>`, `Result<Option<i32>, str>`).
- **Error propagation operator (`?`):** Early-returns `None` or `Error(e)` via Win64 `sret` when enclosing function returns compatible `Option<...>` / `Result<..., E>` (`E082` on mismatch or non-`Option`/`Result`).
- **Owned heap allocation & move-semantics foundation (`Box<T>`):**
  - `Box::new(v)` allocates via Win32 `VirtualAlloc`, `.get()` reads without moving, `.set(v)` mutates (requires `mut`, else `E064`), `.free()` releases via Win32 `VirtualFree` (added as 14th on-demand import in extended 1024B `.idata`; compact 3-import PE32+ untouched for normal programs).
  - Compile-time **use-after-move tracking (`E080`)** with `= note: value moved on line N` across `let`, assignment, function calls, `return`, constructors, and `.free()`, plus liveness restoration on `mut` reassignment.
- **`panic(msg)` and `assert(cond[, msg])`:** Runtime traps printing `runtime panic: <msg>\n` to stderr and exiting `101`; `panic` contributes to definite-return analysis.
- **Bulletproof Windows x86-64 stack page probing (`_chkstk`):** Added inline 23-byte stack probe loop when `frame_size >= 4096` + `SizeOfStackReserve = 4 MiB` / `SizeOfStackCommit = 256 KiB` in both `av1` (`codegen_x64.asm`, `pe_writer.asm`) and `av2` (`av2.av`).
- **Diagnostics:** Added `E080` (use of moved value), `E081` (unconstrained `None`/`Ok`/`Error`), and `E082` (invalid `?` propagation).
- Added [examples/basics/memory_and_errors.av](examples/basics/memory_and_errors.av) and expanded `tools/test/run_tests.py` to **186 tests** on `v0.0.8` (`av2_gen2.exe`) while keeping `113/113` passing on `av1`.
- **Verified `v0.0.8` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av1` (`build/bootstrap/av.exe`): `53,760 B`, SHA-256 `8321C7CD8BCB2B6223C0D84E310BC379D94BC15BCF46C0D66878AA5B58DCAC46`
  - `av2.exe` (by `av1`): `662,016 B`, SHA-256 `A0D6DC765652F84FFA03D3B8305635C3FF0348AD8E8B3F9B73A89BEF1D7FF6C3`
  - `av2_gen2.exe` (by `av2.exe`): `662,528 B`, SHA-256 `D7BAE949A6033E203062C12B87219FDE7084D26CF5F4CAC6FDA5F00BA9FD42C7`
  - `av2_gen3.exe` (by `av2_gen2.exe`): `662,528 B`, SHA-256 `D7BAE949A6033E203062C12B87219FDE7084D26CF5F4CAC6FDA5F00BA9FD42C7`

## [0.0.7] — 2026-12-25 (Data Structures: `struct`, `enum`, Tuples, Pattern Matching & `sret` ABI — Built in Pure AVON)

### Added
- **Unified aggregate memory layout (`bootstrap/stage2/av2.av`):** `struct`, `enum`, `tuple`, and `[T; N]` share a single 8-byte-aligned upward stack layout (`ty_size` / `ty_is_agg`), enabling nested structs, arrays of structs, structs containing arrays/`str`/`f64`/enums/tuples, and slice views over aggregates (`[Item]`).
- **Structs:** `struct Name { field: Type, ... }`, struct literals `Name { field: expr }`, forward references across structs/enums/functions, dot field access (`o.inner.label`), nested & indexed field mutation (`o.arr[1] = 88`, `pts[1].x = 99`) with root mutability checking (`E064`), and value-copy semantics.
- **Enums:** `enum Name { Unit, Tuple(T0, T1) }`, `::` variant construction (`Shape::Circle(2.0)`, `Color::Green`), unit-only enum equality (`==`/`!=`, rejected on payload enums via `E027`).
- **Tuples:** Structural product types `(A, B, ...)`, tuple literals & bidirectional type annotations, numeric index access & nested chaining (`nested.0.1` via dot-aware lexer), and mutable element assignment (`t.0 = 42`).
- **Pattern matching (`match`):** Both statement and expression forms (`match s { ... }`), supporting `_` wildcard, `bool`, integer (including negative), `char`, `str`, and `Enum::Variant(b0, b1)` payload bindings (including `_` inside variant patterns). Enforces exhaustiveness (`E076`) and contributes to definite-return analysis (`node_always_returns`).
- **Win64 hidden `sret` aggregate return ABI:** Functions returning any `struct`, `enum`, `tuple`, or `[T; N]` receive a hidden `sret` pointer in `rcx` (shifting user params by `+1` across `rdx/r8/r9`/`xmm1..3`/stack slots), supporting recursion and chained access (`make_mixed(...).x`).
- **Diagnostics:** Added `E070` (duplicate struct/enum/field/variant or name conflict), `E071` (unknown/non-struct/non-enum type), `E072` (unknown field/variant), `E073` (missing/duplicate struct literal field), `E074` (wrong variant argc/match binding count), `E075` (tuple index OOB / field access on non-struct), `E076` (non-exhaustive/invalid `match`), and `E077` (infinite-size recursive struct/enum cycle detection).
- Added [examples/basics/data_structures.av](examples/basics/data_structures.av) (compact 3-import PE32+ showcase) and expanded `tools/test/run_tests.py` to **167 tests** on `v0.0.7` (`av2_gen2.exe`) while keeping `113/113` passing on `av1` (`v0.0.5`).
- **Verified `v0.0.7` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av2.exe` (built by `av1`): `586,240 B`, SHA-256 `CC82A0D5F55CA8FDBFE2D1668B6CBF9A617908D6B55F28DACC1F27F22C236233`
  - `av2_gen2.exe` (built by `av2.exe`): `586,240 B`, SHA-256 `C9096002C94708047F3ADC670AADFF33C5B3B3A02FEE0F54D85201814437BB78`
  - `av2_gen3.exe` (built by `av2_gen2.exe`): `586,240 B`, SHA-256 `C9096002C94708047F3ADC670AADFF33C5B3B3A02FEE0F54D85201814437BB78`

### Fixed
- **Nested tuple index lexing (`nested.0.1`):** Prevented `lex_all` from scanning `0.1` as a float literal immediately after `TOK_DOT` (`49`), supporting arbitrary chaining (`a.0.1.2`).
- **In-place array field mutation (`o.arr[1] = 88`):** Updated `lower_lval_addr` to take the real field address of fixed-array struct fields instead of writing into a temporary copy.

## [0.0.6] — 2026-12-25 (Bitwise Operators, `f32`/`f64` SSE2, String Ops, Arrays & Slices — Built in Pure AVON)

### Added
- **First release implemented directly inside self-hosted AVON (`bootstrap/stage2/av2.av`):** Kept strictly in `v0.0.5` + the 22 bootstrap intrinsics so both `av1` and `av2` bootstrap cleanly to the exact same byte-for-byte fixpoint.
- **Bitwise operators:** First-class `&`, `|`, `^`, `<<`, `>>` (signed `sar` / unsigned `shr`), and unary `~` with full operator precedence (`||` < `&&` < `== !=` < `< <= > >=` < `|` < `^` < `&` < `<< >>` < `+ -` < `* / %`) and exact narrow sign/zero extension.
- **IEEE-754 floating-point (`f32` & `f64`):**
  - Pure-integer decimal→IEEE-754 `f64` parser (`parse_f64_bits`, verified `ulp_diff = 0`).
  - SSE2 arithmetic (`+`, `-`, `*`, `/`), unary `-` (sign-bit flip), IEEE-754 NaN-safe comparisons (`ucomisd`/`ucomiss`), implicit `f32 -> f64` widening, explicit `int <-> float` & `f32 <-> f64` casts (including high-bit `u64` > `INT64_MAX` → float).
  - Full Win64 float ABI (`xmm0..xmm3` for params 0..3, stack slots for `>= 4`, `xmm0` return) and zero-CRT `rt_print_f64` (`NaN`, `inf`, `-inf`, decimal trimming).
- **String operations (zero-alloc views + explicit allocation):**
  - Zero-alloc `==`, `!=`, `.len()`, bounds-checked `.byte_at(i)`, bounds-checked `.slice(start, end)`, `.starts_with()`, `.ends_with()`, and `.contains()`.
  - Explicit allocating `str_concat(a, b) -> str` (pulls in `VirtualAlloc` on demand; `str + str` remains forbidden via `E027` so there are no hidden allocations).
- **Fixed-size arrays `[T; N]` and slices `[T]`:**
  - Array literals `[a, b, c]`, repeat literals `[v; N]`, explicit `[T; N]` / `[T]` type annotations, value-copy semantics on `let`/`=` and array params, bounds-checked indexing `a[i]` and mutation `a[i] = v` (`mut` enforced via `E064`), `.len()`, bounds-checked `.slice(start, end)`, implicit `[T; N] -> [T]` coercion, and `for x in arr` / `for x in sl` (with `break`/`continue`).
  - Supports scalar, float, and 16-byte `{ ptr, len }` (`str` / slice) element types with contiguous upward stack layout (`[rbp - off + k * stride]`).
  - Live unsigned hardware bounds checks jumping to `rt_trap_oob` (`"runtime panic: index out of bounds\n"`, exit `101`).
- **Diagnostics:** Added `E060` (invalid array length/repeat count), `E061` (empty array literal), `E062` (invalid index/slice/`for ... in`), `E063` (unknown method), `E064` (mutating immutable array element), and `E028` rejecting `bool`/`char <-> float` casts.
- Added [examples/basics/floats_strings_arrays.av](examples/basics/floats_strings_arrays.av) and expanded `tools/test/run_tests.py` to **139 tests** on `v0.0.6` (`av2_gen2.exe`) while keeping `113/113` passing on `av1` (`v0.0.5`).
- **Verified `v0.0.6` byte-for-byte self-hosting fixpoint (`tools/build/build_stage2.ps1`):**
  - `av2.exe` (built by `av1`): `438,784 B`, SHA-256 `3EA7D08007759981D7EB941B74E771E8F7225EC06036D8E8795374ECFBDA04BF`
  - `av2_gen2.exe` (built by `av2.exe`): `438,784 B`, SHA-256 `F4CAAC5A556DC12EEC65CE8F0E1306EB9904405DD7E30F6E9A3494B7B1C3008C`
  - `av2_gen3.exe` (built by `av2_gen2.exe`): `438,784 B`, SHA-256 `F4CAAC5A556DC12EEC65CE8F0E1306EB9904405DD7E30F6E9A3494B7B1C3008C`

## [0.0.5-stage2] — 2026-12-24 (Early Self-Hosting Fixpoint Achieved: `av2.av`)

### Added
- **Stage 1.5 minimal bootstrap intrinsics (`bootstrap/assembly/intrinsics.asm`):** Added 22 Win32/memory/bitwise/IO intrinsics (`__mem_alloc`, `__mem_load_u8`, `__mem_store_u8`, `__mem_load_i64`, `__mem_store_i64`, `__mem_copy`, `__str_ptr`, `__str_len`, `__bit_and`, `__bit_or`, `__bit_xor`, `__bit_shl`, `__bit_shr`, `__arg_count`, `__arg_len`, `__arg_copy`, `__file_read`, `__file_write`, `__file_delete`, `__print_buf`, `__run_exe`, `__exit`) as relocatable PIC assembly templates assembled by `asm64.py`.
- **On-demand extended `.idata` (`pe_writer.asm`):** Normal executables keep the compact 3-import `.idata` (`hello.exe` stays `2,560 B`); programs using OS intrinsics emit a 13-import `kernel32.dll` `.idata` (zero CRT, zero LLVM) and properly page-align `.bss` (`SizeOfImage` / `SizeOfUninitializedData`).
- **Self-hosted Stage 2 compiler (`bootstrap/stage2/av2.av`):** Complete AVON compiler written purely in AVON itself (CLI `build`/`run`/`check`/`--version`/`--help`, lexer, precedence-climbing parser, AST, semantic & type checker, multi-function A-IR, optimizer with string dedup + safe constant folding, Win64 `RBP`-framed x86-64 machine-code generator, 4-section PE32+ writer, multi-line source-excerpt diagnostics, and all 22 intrinsics).
- Added reproducible Stage 2 bootstrap script `tools/build/build_stage2.ps1` and end-to-end intrinsic test `tests/runtime/intrinsics_smoke.av`.
- Added `AV_COMPILER` override support to `tools/test/run_tests.py` + `stage2/intrinsics_smoke_all_22` test (`113/113` passing on **both** `av1` and self-hosted `av2_gen2.exe`).
- **Verified byte-for-byte self-hosting fixpoint:**
  - `av2.exe` (built by `av1`): `312,832 B`, SHA-256 `D2B05C87AC81AF7BA18B70A3263A1580A5504295B8832A5DDD6369547CAEAE8C`
  - `av2_gen2.exe` (built by `av2.exe`): `312,832 B`, SHA-256 `7509C763B903C4F6503DED4852A765023FE3C7E6BC30C1A2CB1219C51C397FA2`
  - `av2_gen3.exe` (built by `av2_gen2.exe`): `312,832 B`, SHA-256 `7509C763B903C4F6503DED4852A765023FE3C7E6BC30C1A2CB1219C51C397FA2`

### Fixed
- **String literal values no longer carry a trailing `\n`:** `IR_STORE_STR` now stores `pool_meta.raw_len` (without `\n`) so `__str_len("hello") == 5` and file paths passed to Win32 APIs are clean; `IR_PRINT_LOCAL` / `IR_PRINT_TMP` emit the trailing `\n` via a 1-byte `[rbp - 4]` stack scratch while `IR_CALL_PRINT` keeps using `pool_meta.pool_len` (`hello.exe` stays `2,560 B`).
- Bumped Stage 1 arena caps (`IR_CAP = 262,144`, `FIXUP_CAP = 131,072`, `LABEL_CAP = 65,536`, `CODE_BUF_CAP = 4 MiB`) so `av1` compiles `av2.av` with wide headroom.

## [0.0.5] — 2026-12-24 (Functions, Win64 ABI, Strings in Calls/Returns, `av check` & `av run`)

### Added
- Multi-function compilation pipeline across all Stage 1 assembly modules (`bootstrap/assembly/`):
  - Top-level declarations with parameters (`(a: i32, b: i32)`), optional `-> RetTy` (defaults to `void`), multi-line parameter and argument lists, forward references, recursion, and mutual recursion.
  - Per-function isolated lexical scope stacks and local numbering; immutable parameters; `E050` (dup fn), `E051` (wrong argc / >16 params), `E052` (value return in `void`), `E053` (bare return in non-`void`), `E054` (missing return via `node_always_returns`), `E055` (`void` call used as value), `E026` (`void` parameter), `E011` (`main` signature must be `fn main()` returning `void`).
  - A-IR (`ir.asm`): emits `IR_FN_BEGIN`, `IR_PARAM`, `IR_CALL` (re-entrant arg lowering with contiguous `ir_arg_buf` slices), `IR_RET_VAL`, `IR_RET`, `IR_FN_END`, plus `AST_LIT_STR` in expression position for `str` arguments and returns.
  - Direct Win64 `RBP`-framed codegen (`codegen_x64.asm`): `push rbp; mov rbp, rsp; sub rsp, frame_size`, `_start` stub storing `g_h_stdout` once in `.bss`, incoming/outgoing register args (`rcx`, `rdx`, `r8`, `r9`) and stack args (`>= 4` at `[rbp+0x30+...]` / `[rsp+0x20+...]`), internal `str` ABI passing `{ ptr, len }` pointer and returning `(rax, rdx)`, 16-byte `TY_STR` temp/param sizing, and `disp8`/`disp32` `[rbp - d]` addressing.
  - PE32+ emitter (`pe_writer.asm`): upgraded to 4 sections (`.text`, `.rdata`, `.idata`, `.bss` zero-initialized `g_h_stdout` with 0 raw bytes on disk, `SizeOfHeaders = 0x400`).
  - `optimizer.asm`: clears constant-folding knowledge across `IR_FN_BEGIN`, `IR_CALL`, and `IR_PARAM`.
  - CLI (`main.asm`): implemented `av check <file.av>` (type/semantic check without emitting an exe) and `av run <file.av>` (compiles to `build\binaries\av_run_tmp.exe`, executes via `CreateProcessA` inheriting stdio, propagates exit code including trap `101`, and deletes the temp exe).
  - Updated `--emit-ast` (`parser.asm`) and `--emit-ir` (`ir.asm`) to print calls, returns, function names, and params.
- Added [examples/basics/functions.av](examples/basics/functions.av) and expanded `tools/test/run_tests.py` from 92 to **112 passing tests** (including 16-arg function, `str` literal return & stack args 5/6, `disp32` large frame with 8 args, `av check` & `av run` including trap `101` cleanup, and `E050`–`E055` / `E011` / `E020` / `E021` / `E022` / `E026` negative tests).
- Marks completion of the Stage 1 Intel x86-64 assembly seed compiler (`av1`), ready to pivot to Stage 2 self-hosting (`av2` written in AVON).

### Changed
- `tests/compiler/non_main_fn.av` (helper function + `fn main()`) is now valid AVON code in `v0.0.5` and moved to a positive test; `E011` remains covered by `tests/compiler/dup_main.av` plus bad `main` signature tests.
- `hello.exe` grew from `2,048 B` to `2,560 B` due to the 4-section PE32+ header (`SizeOfHeaders = 0x400`) and `.bss` section descriptor.

### Fixed
- Enabled newlines inside parameter lists (`parse_program`) and call argument lists (`parse_call_expr_rest`).
- Fixed `emit_ir` printing `opt_fold_count` with `print_u64_out` instead of `print_out_cstr`.
- Replaced 32-bit `lea` instructions in `ir.asm`, `semantic.asm`, and `codegen_x64.asm` with 64-bit registers for `asm64.py` compatibility.
- Removed duplicate `seq_mov_rax_rdx` label in `codegen_x64.asm`.

### Known Limitations
- Stage 1 (`av1`) caps functions at 16 parameters; no floating-point (`f32`/`f64`), strings ops/concat, arrays, slices, structs, enums, `Option`/`Result`, or `import` modules yet (planned in Stage 2 `v0.0.6`–`v0.1.0` in AVON itself).
- `fn main()` must take 0 parameters and return `void`.

## [0.0.4] — 2026-12-24 (Control Flow, Ranges & Scoped Shadowing)

### Added
- Extended `lexer.asm`, `parser.asm`, `semantic.asm`, and `ir.asm` with `if` / `else if` / `else` (strictly `bool` conditions, `E041`), `while`, `loop`, `for i in a..b` and `a..=b` (inclusive loops check equality before increment so `0u8..=255u8` executes 256 iterations with zero overflow), `break` / `continue` (`E040` outside loop), nested loops, and standalone `{ ... }` blocks.
- Added lexical scope stack (`ptr_scope_buf`, `scope_depth`) allowing inner-scope shadowing while preserving `E022` for same-block redeclaration.
- Added `examples/basics/control_flow.av` and expanded `tools/test/run_tests.py` from 81 to 92 passing tests.

### Fixed
- Added 1-byte lookahead in `lexer.asm` so integer literals before `..` / `..=` do not trigger `E025`.
- Preserved non-volatile `rdi` across `sym_add` in `semantic.asm` so loop variable scoping never leaks outside `for`.

## [0.0.3] — 2026-12-24 (Expressions, Casts, Constant Folding & Checked Overflow)

### Added
- Applied dual **`MIT OR Apache-2.0`** open-source licensing (`LICENSE`, `LICENSE-MIT`, verbatim official `LICENSE-APACHE`), updated `CONTRIBUTING.md`, `README.md`, and `SECURITY.md`, and initialized local git history (`main`, tagged `v0.0.2` and `v0.0.3`).
- Extended `bootstrap/assembly/lexer.asm` with `+`, `*`, `/`, `%`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, and `as`.
- Replaced `parse_atom` in `parser.asm` with a full precedence-climbing expression parser (`||` < `&&` < comparisons < `+-` < `*/%` < postfix `as` < unary `-`/`!` < primary & `(expr)`), preserving direct `-INT` folding for `INT64_MIN`.
- Extended `semantic.asm` with recursive expression type checking, bidirectional literal propagation across binary ops, lossless same-signedness widening, `E027` (invalid operand / no truthy ints / no unsigned negation / no `str` cmp yet), and `E028` (invalid `as` cast).
- Extended A-IR (`ir.asm`) with virtual temporaries (`IR_LOAD_CONST`, `IR_LOAD_LOCAL`, `IR_STORE_TMP`, `IR_PRINT_TMP`, `IR_BINOP`, `IR_UNOP`, `IR_CAST`, `IR_MOV_TMP`) and short-circuit control-flow labels (`IR_LABEL`, `IR_JMP`, `IR_JZ`, `IR_JNZ`).
- Added Pass 2 safe straight-line constant folding to `optimizer.asm` (skips overflow and division-by-zero so runtime traps handle them and dead short-circuit branches never fail compilation).
- Extended `codegen_x64.asm` with exact-width checked x86-64 arithmetic (`i8..i64`, `isize`, `u8..u64`, `usize`) for `+`, `-`, `*`, `/`, `%`, and unary `-`, including divide-by-zero and `INT_MIN / -1` guards jumping to 16-byte-aligned zero-CRT trap stubs (`stderr` diagnostic + exit code `101`).
- Added `examples/basics/expressions.av` and expanded `tools/test/run_tests.py` from 53 to 81 passing tests (fixing exact `error[E0xx]:` header matching in negative test helpers).

### Fixed
- Fixed `make_bin_node` stack offset in `parser.asm` (`[rsp + 0x70]`) so `AST_BINARY` diagnostics report the exact operator column.
- Fixed trap stub stack alignment (`sub rsp, 0x30`, preserving `RSP % 16 == 0` when entered via `jcc`/`jmp`).

### Known Limitations
- Control flow statements (`if`, `else`, `while`, `for`, `break`, `continue`) arrive in `v0.0.4`.
- User-defined functions, parameters, returns, recursion, and inner-scope shadowing arrive in `v0.0.5` (final Stage 1 assembly seed before pivoting to self-hosted AVON).
- String equality/concatenation, arrays, and `f32`/`f64` arrive in Stage 2 (`v0.0.6`).

## [0.0.2] — 2026-12-24 (Variables & Primitive Types)

### Added
- Finalized `v0.1.0` specification suite under `docs/`:
  - Added `TYPE_SYSTEM.md`, `ERROR_HANDLING.md`, `STANDARD_LIBRARY.md`, `MODULES.md`, `BUILD_SYSTEM.md`.
  - Updated `LANGUAGE_SPEC.md`, `SYNTAX.md`, `ROADMAP.md`, `BOOTSTRAP.md`, and `README.md` with approved decisions: early self-hosting pivot after `v0.0.5`, checked integer overflow in BOTH Debug & Release, bidirectional literal inference + strictly lossless same-signedness widening, `void`, `import`, `Ok`/`Error`, singular `std.string`/`std.array`/`std.path`/`std.sync`, slogan *"Simple to write. Fast to run. Powerful when needed."*
- Added `std/array/`, `std/path/`, and `std/sync/` architectural READMEs.
- Upgraded Stage 1 compiler (`av.exe`) memory from fixed `.bss` buffers to lazy demand-paged Win32 `VirtualAlloc` arenas (`kernel32.dll` only).
- Upgraded diagnostics to multi-line source excerpts (`--> file:L:C`, line gutter, `^`, `= note:`) while preserving `error[E0xx]: <msg> at line L, col C` on line 1.
- Added `bootstrap/assembly/types.asm` and extended `lexer.asm`, `parser.asm`, `semantic.asm`, `ir.asm`, `optimizer.asm`, `codegen_x64.asm`, `pe_writer.asm`, `main.asm`:
  - `let` (immutable) and `mut` (mutable) declarations with optional `: <type>` annotation and reassignment.
  - Primitive types: `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `bool`, `char`, `str`, `void`.
  - Literals: decimal/hex (`0x`)/binary (`0b`) integers with `_` separators and unary `-`, `true`/`false`, char literals with escapes, strings.
  - Bidirectional integer literal range checking (`E024`), default `i32`, lossless same-signedness widening (`i8->i64`, `u8->u64`), `E020`–`E026` diagnostics.
  - Dynamic aligned stack frames (`disp8` and `disp32` encodings) and on-demand zero-CRT inline print helpers (`rt_print_u64`, `rt_print_i64`, `rt_print_bool`, `rt_print_char`).
  - String-pool deduplication extended across both `print("...")` and `str` locals.
- Added `examples/basics/variables_and_types.av` and expanded `tools/test/run_tests.py` to 53 automated tests.

### Changed
- `tests/lexer/digit_not_yet.av` (`print(123)`) now compiles and runs as a positive `v0.0.2` test (digits are implemented).
- `tests/parser/non_string_arg.av` updated to `print(let)` to keep testing parser `E008` (since `print(foo)` now validly checks undeclared variables with `E023`).
- `make_neg_test` in `tools/test/run_tests.py` now uses unique output filenames per test to prevent cascading false failures.

### Known Limitations
- Arithmetic/comparison/logical operators arrive in `v0.0.3`.
- Control flow (`if`, `else`, `while`, `for`, `break`, `continue`) arrives in `v0.0.4`.
- User-defined functions, params, returns, recursion, and inner-scope shadowing arrive in `v0.0.5` (end of Stage 1 assembly seed before pivoting to AVON self-hosting).
- Floating-point (`f32`/`f64`) returns honest `E025` (scheduled for Stage 2 / `v0.0.6`).

## [0.0.1] — 2026-12-24 (First Light)

### Added
- Established single project root repository layout under `the repository root`.
- Wrote formal specification suite under `docs/`:
  - `LANGUAGE_SPEC.md`, `SYNTAX.md`, `ARCHITECTURE.md`, `COMPILER_DESIGN.md`, `MEMORY_MODEL.md`, `BOOTSTRAP.md`, `CROSS_PLATFORM.md`, `VERSIONING.md`.
- Added governance and open-source scaffolding (`README.md`, `LICENSE` evaluation/pending notice, `CONTRIBUTING.md`, `ROADMAP.md`, `SECURITY.md`, `.github/` templates, `.gitignore`).
- Added architectural contracts and initial specs across `compiler/`, `runtime/`, `std/`, `targets/`, `build/`, and `projects/`.
- Implemented temporary Stage 0 x86-64 Intel-syntax assembler & PE32+ emitter (`bootstrap/stage0/asm64.py`) with zero LLVM and zero third-party dependencies, to assemble Stage 1 because no standalone assembler (`nasm`/`fasm`/`ml64`) is installed on the host.
- Implemented Stage 1 AVON compiler (`bootstrap/assembly/`) in modular Intel x86-64 assembly producing native Windows x86-64 PE32+ `av.exe` importing only `kernel32.dll`:
  - CLI (`build`, `-o`, `--emit-tokens`, `--emit-ast`, `--emit-ir`, `--version`, `--help`)
  - `.av` extension validation and Win32 file I/O
  - Lexer (`fn`, identifiers, string literals with escapes `\n`, `\r`, `\t`, `\\`, `\"`, `\0`, punctuation, `//` and `/* */` comments, line/column tracking)
  - Recursive-descent parser & AST builder (`fn main() { print("...")* }`)
  - Semantic checker (validates `main`, rejects duplicate `main`, validates built-in `print` call and literal argument)
  - A-IR generator (`IR_FN_BEGIN`, `IR_CONST_STR`, `IR_CALL_PRINT`, `IR_RET`, `IR_FN_END`)
  - A-IR optimizer (deduplicates identical string literals in the constant pool)
  - x86-64 machine-code generator (direct opcode emission, RIP-relative fixups, Win64 ABI 32-byte shadow space & 16-byte stack alignment)
  - PE32+ native executable writer (`.text`, `.rdata`, `.idata` with `kernel32.dll` imports `GetStdHandle`, `WriteFile`, `ExitProcess`)
  - Structured error diagnostics (`error[E0xx]: ... at line L, col C`)
- Added `examples/hello_world/hello.av` and additional example programs under `examples/basics/`.
- Added build script (`tools/build/build_bootstrap.ps1`) and automated test suite (`tools/test/run_tests.py`).

### Known Limitations
- Only `fn main()` (zero parameters, no explicit return type) and `print("string literal")` statements are compiled in `v0.0.1`.
- Target is Windows x86-64 PE32+ only.
- Static fixed-size arena buffers inside Stage 1 compiler (sufficient for `v0.0.1` programs; dynamic Win32 `VirtualAlloc` growth planned for `v0.0.2`).
- Stage 0 host assembler currently runs on Python 3.14.4 as a documented temporary stand-in for `nasm`/`fasm`/`ml64`; `av.exe` itself and all compiled `.av` executables have zero Python or LLVM dependency.
