# AVON Roadmap

**Official Website:** https://avon.laroft.site/  
**CLI:** `av` | **npm:** `avon-lang` | **WinGet:** `LaRoft.AVON` | **VS Code:** `LaRoft.avon-lang`

Versions are engineering milestones governed by passable acceptance criteria, not artificial calendar deadlines. A version is released only when all of its acceptance criteria pass.

---

## Completed Milestones (`v0.0.1` – `v1.1.0`)

| Version | Milestone | Status | Key Acceptance Criteria |
| --- | --- | --- | --- |
| **v0.0.1** | First Light — Native Hello World | **Completed** | Assembly Stage 1 compiler `av.exe`; `.av` recognition; lexer, parser, AST, semantic check, A-IR, optimizer (string dedup), x86-64 machine-code generator, PE32+ executable writer; `fn main() { print("Hello, World!") }` compiles to native `.exe` and prints `Hello, World!`; automated test suite passes. |
| **v0.0.2** | Variables & Primitive Types | **Completed** | `VirtualAlloc` compiler arenas, multi-line source-excerpt diagnostics, `let`/`mut`, integer/bool/char/str literals, `i8..i64`, `u8..u64`, `isize`, `usize`, `bool`, `char`, `str`, `void`, bidirectional literal inference, lossless same-signedness widening, same-block redecl check, stack locals, printing primitive values (`53/53` tests passing). |
| **v0.0.3** | Arithmetic & Expressions | **Completed** | `+ - * / %`, comparisons, `&& \|\| !` short-circuiting, precedence, explicit casts (`as`), **checked overflow in Debug & Release** (exit `101`), constant folding A-IR pass (`81/81` tests passing). |
| **v0.0.4** | Conditions & Loops | **Completed** | `if` / `else if` / `else` (`bool` condition required), `while`, `loop`, `for i in a..b` & `a..=b` (overflow-safe at `MAX`), `break`, `continue`, nested loops, inner-scope shadowing (`92/92` tests passing). |
| **v0.0.5** | Functions, Scopes & Seed Complete | **Completed** | User-defined `fn` with params & return types, recursion & mutual recursion, lexical scoping & inner shadowing, Win64 `RBP`-framed ABI (register + stack args, `str` `{ ptr, len }` ABI), 4-section PE32+ with `.bss`, `av run` and `av check` (`112/112` tests passing). **Stage 1 assembly seed (`av1`) complete.** |
| **Stage 2 Pivot** | Early Self-Hosting (`av2`) | **Completed** | Rewrote the `v0.0.5` compiler in pure AVON (`bootstrap/stage2/av2.av`); verified `av1 -> av2 -> av2_gen2 -> av2_gen3` byte-for-byte SHA-256 fixpoint (`312,832 B`, `113/113` tests passing on both `av1` and `av2_gen2.exe`). |
| **v0.0.6** | Bitwise, Floats, Strings, Arrays & Slices | **Completed** (in AVON) | Bitwise (`& \| ^ << >> ~`), IEEE-754 `f32`/`f64` (SSE2, Win64 `xmm0..3` ABI, NaN-safe cmp, `rt_print_f64`), zero-alloc string ops + explicit `str_concat`, `[T; N]`/`[T]` arrays & slices, `for x in arr`, bounds-check trap `101` (`139/139` tests, SHA-256 fixpoint `438,784 B`). |
| **v0.0.7** | Data Structures | **Completed** (in AVON) | `struct`, `enum`, tuples, field access/mutation, exhaustive `match` stmt & expr, Win64 `sret` ABI, forward refs, cycle detection `E077` (`167/167` tests, SHA-256 fixpoint `586,240 B`). |
| **v0.0.8** | Memory & Errors Foundation | **Completed** (in AVON) | `Option<T>`, `Result<T, E>`, `?` propagation, `Box<T>` (`VirtualAlloc`/`VirtualFree`), compile-time move tracking (`E080`), `panic`/`assert`, Windows `_chkstk` stack probe (`186/186` tests, SHA-256 fixpoint `662,528 B`). |
| **v0.0.9** | Modules & Core Stdlib | **Completed** (in AVON) | `import`, multi-file DAG, `pub` visibility (`E087`–`E089`), pure-AVON `std.io`/`std.math`/`std.string`/`std.array`, `av.toml`, `--release` (`189/189` tests, SHA-256 fixpoint `693,248 B`). |
| **v0.1.0** | First Usable Language (Lean & Solid) | **Completed** (in AVON) | Integrated `v0.0.2`–`v0.0.9`, stable Windows x86-64 builds, `av build`/`run`/`check`/`test`/`clean`, `--release`, `av.toml`, `docs/TUTORIAL.md`, canonical self-hosted `build/compiler/av.exe` (`191/191` tests, SHA-256 fixpoint `698,880 B`). |
| **v0.2.0** | Borrowing, RAII Memory, Stdlib & Tooling | **Completed** (in AVON) | `&T`/`&mut T` borrow checker & lifetimes (`E090`–`E095`), `Box<T>` RAII + OOM + `try_new`, generic `Vec<T>` (`Vector<T>`), `std.fs`/`std.path`/`std.collections`, `av fmt [--check]`, `av new`, portable ZIP + npm (`avon-lang`) + WinGet (`LaRoft.AVON`) (`212/212` tests, SHA-256 fixpoint `849,920 B`). |
| **v0.3.0** | `impl` Methods, Generics, `std.env`/`std.time` & VS Code | **Completed** (in AVON) | `impl` methods & associated functions (`self`/`&self`/`&mut self`/`Self`), user-defined generics (`struct`/`enum`/`fn`/`impl<T>`) via monomorphization, `std.io` (`read_line`/`eprintln`), `std.env`, `std.time`, `std.collections` `impl` + `Stack<T>`, VS Code `.av` extension (`229/229` tests, SHA-256 fixpoint `983,040 B`). |
| **v0.4.0** | Modular Self-Hosted Compiler & Linux ELF64 Target | **Completed** (in AVON) | 11-module pure-AVON Stage 3 compiler (`compiler/*.av`), root-relative imports, `build_stage3.ps1` 3-generation SHA-256 fixpoint (`999,424 B`), `--target linux-x64` native static ELF64 emitter with direct Linux `syscall` trampolines (`232/232` tests). |
| **v0.5.0** | Traits, `const`, `type` Aliases & `f"..."` Interpolation | **Completed** (in AVON) | `trait` / `impl Trait for Type` (structs/enums/primitives), default methods, `<T: A + B>` generic bounds (`E100`–`E103`), `const` (`E104`), `type` aliases, `f"..."` interpolated strings + native `to_str` runtime (`E105`), `std.string` formatters, live Windows + Ubuntu CI (`238/238` tests, SHA-256 fixpoint `1,114,624 B`). |
| **v0.6.0** | `unsafe`, Raw Pointers, `Arena`/`Rc<T>` & `std.process` | **Completed** (in AVON) | `unsafe { ... }`, `unsafe fn`, `*const T`/`*mut T` (`E110`), `Box.into_raw`, `__mem_free`, pure-AVON `std.memory` (`Arena`, `Rc<T>`), `std.process`, `std.fs::read_dir`, live Windows + Ubuntu CI (`243/243` tests, SHA-256 fixpoint `1,133,568 B`). |
| **v0.6.5** | Language Maturity (`Drop`, `fn` Pointers, Generic `Map`/`Set`) | **Completed** (in AVON) | User-defined `Drop` (`impl Drop for T { fn drop(&mut self) }` with move-safe runtime drop flags, automatic `Arena`/`Rc<T>` RAII), function pointers (`fn(A) -> B`) & non-capturing lambdas (`\|x: T\| ...`, `E112`), `unsafe { expr }` expression form, generic `Map<K: Hash + Eq, V>` & `Set<T: Hash + Eq>` in `std.collections`, live Windows + Ubuntu CI (`248/248` tests, SHA-256 fixpoint `1,196,544 B`). |
| **v0.7.0** | Networking, Concurrency & Audited OS Crypto | **Completed** (in AVON) | `std.net` (TCP/UDP sockets with `Drop`), `std.http` (HTTP/1.1 client/server with `fn` pointer handlers), `std.thread` (`spawn`/`spawn_arg`/`JoinHandle` with `Drop`), `std.sync` (`AtomicI64`, `Mutex<T>`/`MutexGuard<T>` RAII, MPSC `Channel<T>`), audited OS-backed `std.crypto` (Windows CNG / Linux `getrandom`+`AF_ALG`), live Windows + Ubuntu CI (`253/253` tests, SHA-256 fixpoint `1,231,360 B`). |
| **v0.8.0** | Native Linux Host Compiler & Pure-AVON `av lsp` (Pass A) | **Completed** (in AVON) | Linux syscall parity (`_start` `argc`/`argv`/`envp`, `getdents64`, `fork`/`execve`/`wait4`, `0755` executable output, cross-platform `/` paths, runtime host-OS auto-detection), native Linux x86-64 `av` host compiler with verified Ubuntu Linux-on-Linux SHA-256 fixpoint, dual Windows + Linux release & npm packaging, pure-AVON `av lsp` (live diagnostics, hover, go-to-definition wired into VS Code), permanent Windows `.av` `shell\open\command` installer fix (`256/256` tests, SHA-256 fixpoint `1,313,792 B`). |
| **v0.9.0** | Optimizer, Packages (`av.lock`), `av doc`, `av lsp` Completion & Pure-AVON Self-Hosting | **Completed** (in AVON) | 4-pass A-IR optimizer (constant propagation, bitwise/unary folding, algebraic identities, constant branch folding, unreachable/DCE) + compact x86-64 immediates & `rax` caching (-11.7% compiler binary size), `av.toml` `[dependencies]` + `av.lock`, `av doc` Markdown generator (`compiler/doc/doc.av`), `av lsp` `textDocument/completion` wired into VS Code, recursive `av test [--release] <dir>` & pure-AVON `tools/build/selfhost.av` (`261/261` tests, SHA-256 fixpoint `1,269,248 B`). |
| **v0.9.5** | Cross-Platform Backends (ARM64, macOS Mach-O, Android `.so`) | **Completed** (in AVON) | Custom zero-LLVM ARM64 (`aarch64`) machine-code backend (`compiler/codegen/codegen_arm64.av`), Linux ARM64 static ELF64 (`--target linux-arm64`), Apple Silicon macOS ARM64 Mach-O with built-in pure-AVON FIPS 180-4 SHA-256 ad-hoc `LC_CODE_SIGNATURE` (`--target macos-arm64`), Android ARM64 PIC `.so` shared library (`--target android-arm64`), live 4-platform hardware CI (`windows-latest`, `ubuntu-latest`, `ubuntu-24.04-arm`, `macos-15`) (`264/264` tests, SHA-256 fixpoint `1,453,568 B`). |
| **v1.0.0** | Stable Language Release | **Completed** (in AVON) | Frozen `v1.0.0` language specification & compatibility guarantee, 16-module pure-AVON self-hosted compiler (`380/380` tests: `267` Stage 3 + `113` Stage 1), `--release` optimizer Pass 1 idempotency fix, 5 native targets verified live across 4 OS hardware runners, official Windows GUI Setup Wizard (`installer/avon_setup.iss`), reproducible multi-language benchmark suite (`docs/BENCHMARKS.md`), dual-platform GitHub Release + WinGet `1.0.0` + npm `1.0.0`. |
| **v1.1.0** | Developer App Packaging & Register-Allocated Native Codegen | **Completed** (in AVON) | 17th compiler module `compiler/package/package.av` (`av package [--installer]` reading `[installer]` from `av.toml`, portable bundle + `install.ps1`/`install.sh` + customized Inno Setup 6 `.iss` -> GUI `.exe` wizard, `examples/packager_demo/`), x86-64 loop-weighted callee-saved register allocation (`r12`–`r15`) + direct `imm8`/`imm32` ALU/shift/mul/cmp fusion skipping single-use `op 13` temps (**3.07× faster** Windows `arith(50M)`, **1.75×** `fib(35)`, **1.73×** `sieve(100k)` while keeping checked overflow traps enabled), official VS Code Marketplace extension (`LaRoft.avon-lang`) (`382/382` tests, SHA-256 fixpoint `1,462,784 B`). |

---

## Strategic Roadmap (`v1.2.0` – `v2.0.0`)

AVON remains **one language, one frontend, and one type system** scaling from embedded microcontrollers to desktop and server systems — with ownership by default, explicit `unsafe` boundaries, zero LLVM, zero mandatory runtime, and no built-in AI/ML framework.

| Version | Milestone | Status | Scope & Acceptance Focus |
| --- | --- | --- | --- |
| **v1.2.0** | **Compiler Excellence** | **Completed** | Staged docs & opt-in VS Code packaging (Stage 1); `W001`–`W003` warnings, `--deny-warnings`, `E021` type notes & `av lsp` warning severity (Stage 2); safety-preserving A-IR optimizer passes — leaf-function inlining (`--release`), scalar copy propagation, direct-store fusion & local DSE — shrinking `av.exe` by **-21.6%** (`1,462,784 B -> 1,146,368 B`) while keeping checked overflow/bounds traps enabled (Stage 3); PE32+ `OptionalHeader.CheckSum` (`imagehlp`-verified) & ARM64 `x19`–`x22` register caching (Stage 4); live 4-platform CI + GitHub Release (`388/388` tests). |
| **v1.3.0** | **Language Maturity** | **Completed** | Actionable trait & generic bound diagnostics (`E100`–`E103` notes/help), `match` `|` or-patterns & `if` guards with sound exhaustiveness, `Option<T>`/`Result<T, E>` typed error helpers (`expect`, `ok_or`, `ok`, `unwrap_err`, `unwrap_or_else`, `map`, `map_err`), shared `compiler/fmt/fmt.av` (18th module), `av lsp` `references`/`rename`/`formatting` wired into VS Code (`392/392` tests, SHA-256 fixpoint `1,187,328 B`). |
| **v1.4.0** | **Cross-Platform Foundation** | **Completed** | C ABI / FFI (`extern "C" "<library>"` Win64 dynamic tail-call thunks + `extern "C" fn` exports + `E114` target capability guard) & pure-AVON `std.ffi`, multi-target `av.toml` `[target.<triple>]` / `[profile.<name>]` / `--profile`, `av package --target` macOS `.app` & Linux `.deb` packaging, and ARM64 hardware atomics (`ldaxr`/`stlxr`) + Linux ARM64 `std.fs`/`std.time` parity tested live on `ubuntu-24.04-arm` (`396/396` tests, SHA-256 fixpoint `1,222,144 B`). |
| **v1.5.0** | **AVON Core & Freestanding** | **Next** | Core/std/platform separation, `--freestanding` no-runtime compilation mode, explicit allocator interfaces (stack/static/arena/pool), and compile-time target capability diagnostics. |
| **v1.6.0** | **AVON Pi** | **Planned** | Mature Linux ARM64/ARM32 Raspberry Pi profiles, cross-compilation workflows, and hardware-validated GPIO, SPI, I2C, and UART libraries. |
| **v1.7.0** | **AVON Embedded** | **Planned** | Bare-metal ARM Cortex-M code generation, linker scripts, startup/interrupt integration, static/pool memory helpers, HAL/BSP, firmware generation — validated on real MCU hardware before declaring support. |
| **v1.8.0** | **AVON Mobile & Web** | **Planned** | Android NDK/APK integration workflows, iOS target & Xcode/SDK framework packaging (macOS-hosted), and WebAssembly (`wasm32`) backend + JS interop (only claimed once live execution tests pass). |
| **v1.9.0** | **Ecosystem Stabilization** | **Planned** | Toolchain/target component management (`av target add/list`, `av doctor`), reproducible dependency pinning, security & fuzz testing, complete reference docs, and `AV Code` (Code - OSS based) engineering prep. |
| **v2.0.0** | **AVON Platform** | **Planned** | Coherent, documented, validated native platform across all verified targets, reproducible builds, and optional `AV Code` preview (only if quality gates pass). |
| **Post-v2.0** | **Independent Validation & Flagship Apps** | **Planned** | Third-party/independent compiler testing, hardware & fuzz validation, and 3–5 maintained flagship AVON applications (`AVON Server`, `AVON Store`, `AVON Desk`, `AVON IoT`, plus the AVON CLI/toolchain itself). |

---

## Current Target Support Classification (`v1.4.0`)

| Target | Classification | Verification Status |
| --- | --- | --- |
| `windows-x64` (PE32+) | **Supported** | Native host compiler, verified fixpoint (`gen2 == gen3`), PE32+ `CheckSum` verified via `imagehlp`, `extern "C"` Win64 FFI, full `396/396` test suite & `windows-latest` CI. |
| `linux-x64` (static ELF64) | **Supported** | Native host compiler, verified Linux-on-Linux fixpoint, full syscall parity & `ubuntu-latest` CI. |
| `linux-arm64` (static ELF64) | **Supported (subset)** | Cross-compiled by `av`, executed natively on `ubuntu-24.04-arm` CI (core language + `AtomicI64` + `std.fs`/`std.time`). |
| `macos-arm64` (Mach-O + CodeSig) | **Supported (subset)** | Cross-compiled by `av` with built-in SHA-256 ad-hoc `LC_CODE_SIGNATURE`, executed natively on `macos-15` CI. |
| `android-arm64` (PIC `.so`) | **Supported (library)** | Cross-compiled by `av`, live-loaded via `dlopen`/`dlsym` (`ctypes.CDLL`) on `aarch64` CI. |
| `windows-arm64`, `linux-arm32`, Cortex-M, `wasm32`, `ios-arm64` | **Planned** | Not implemented yet; requires dedicated backend and hardware/runtime verification. |
| AI/ML frameworks, tracing GC, JIT, LLVM | **Not Supported** | Explicitly out of scope by design. |

---

## Bootstrap Stage Alignment

- **Stage 0:** Minimal temporary Intel x86-64 assembler (`bootstrap/stage0/asm64.py`) — contains zero `.av` logic.
- **Stage 1:** Compact `av1` seed compiler in Intel x86-64 assembly (`bootstrap/assembly/`), preserved and regression-tested (`113/113`).
- **Stage 2:** Single-file AVON seed (`bootstrap/stage2/av2.av`); all `compiler/**/*.av` files stay 100% Stage 2 compatible.
- **Stage 3/4/5:** 18-module pure-AVON compiler (`compiler/**/*.av`) with verified byte-for-byte Windows and Linux SHA-256 fixpoints.
