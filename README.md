<p align="center">
  <img src="assets/avon-banner.jpg" alt="AVON — A Modern Systems Programming Language" width="100%">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/avon-logo-light.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/avon-logo.svg">
    <img src="assets/avon-logo-auto.svg" alt="AVON logo" width="68">
  </picture>
</p>

<h1 align="center">AVON</h1>

<p align="center">
  <strong>Simple to write. Fast to run. Powerful when needed.</strong><br>
  <em>An independent, open-source, statically typed, self-hosted native compiled programming language by LaRoft — zero LLVM, zero CRT/libc, zero external assembler or linker.</em>
</p>

<p align="center">
  <a href="https://avon.laroft.site/"><img alt="Website avon.laroft.site" src="https://img.shields.io/badge/website-avon.laroft.site-d4fb2f?style=flat-square&labelColor=0D0E12"></a>
  <a href="https://marketplace.visualstudio.com/items?itemName=LaRoft.avon-lang"><img alt="VS Code Extension" src="https://img.shields.io/badge/VS%20Code-LaRoft.avon--lang-007ACC?style=flat-square"></a>
  <a href="https://github.com/SinghGurjot01-Code/AVON/releases/tag/v2.2.0"><img alt="Release v2.2.0" src="https://img.shields.io/badge/release-v2.2.0-d4fb2f?style=flat-square&labelColor=0D0E12"></a>
  <a href="https://github.com/SinghGurjot01-Code/AVON/actions/workflows/ci.yml"><img alt="CI Status" src="https://github.com/SinghGurjot01-Code/AVON/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Self-Hosted" src="https://img.shields.io/badge/compiler-100%25%20self--hosted%20in%20AVON-2EA043?style=flat-square">
  <img alt="Tests" src="https://img.shields.io/badge/tests-428%2F428%20passing-2EA043?style=flat-square">
  <img alt="LLVM" src="https://img.shields.io/badge/LLVM-zero-111111?style=flat-square">
  <img alt="Targets" src="https://img.shields.io/badge/targets-Win64%20%7C%20Linux%20x64%2FARM64%20%7C%20macOS%20ARM64%20%7C%20Android%20.so%20%7C%20Cortex--M3%20%7C%20wasm32-0D0E12?style=flat-square">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue?style=flat-square"></a>
</p>

<p align="center">
  <a href="https://avon.laroft.site/"><strong>Website</strong></a> ·
  <a href="https://avon.laroft.site/download">Download</a> ·
  <a href="https://avon.laroft.site/docs">Docs</a> ·
  <a href="https://avon.laroft.site/benchmarks">Benchmarks</a> ·
  <a href="https://avon.laroft.site/examples">Examples</a> ·
  <a href="https://avon.laroft.site/editor">VS Code Extension</a>
</p>

---

## Why AVON?

Most new languages wrap LLVM, transpile to C/JavaScript, or require a heavy runtime. **AVON owns its entire stack** from lexer to machine-code emitter and executable writer — written in **21 pure-AVON modules** that compile themselves to a verified byte-for-byte SHA-256 fixpoint on Windows x64, Linux x64, and Linux ARM64.

- **Clean, readable syntax:** No semicolons required, `let`/`mut` bindings, type inference, `f"..."` interpolation, `struct`/`enum`/exhaustive `match`, traits, generics, `Option<T>`/`Result<T, E>`/`?`, lexical borrowing, and deterministic RAII `Drop`.
- **Zero LLVM & zero CRT/libc:** Custom x86-64, ARM64 (`aarch64`), ARMv7-M Thumb-2 (Cortex-M3), and WebAssembly (`wasm32`) emitters + native PE32+, ELF64, ELF64 `.so`, ELF32/raw `.bin`, `.wasm`, and Apple Silicon Mach-O writers (with built-in pure-AVON FIPS 180-4 SHA-256 ad-hoc `LC_CODE_SIGNATURE`).
- **Tiny, instant native binaries:** `2,560 bytes` for Hello World on Windows (`kernel32.dll` only), `8,752 bytes` static zero-libc ELF64 on Linux, compiling in ~17.8 ms (`--release`).
- **Safety by default:** Static typing, bounds checking, move tracking, lexical borrow checking (including `&mut` parameter reborrowing with `E092` double-borrow rejection), and **checked integer overflow traps in both Debug and `--release` builds** (only omitted in `--release` when mathematically proven impossible by conservative range proofs) — with explicit `unsafe { ... }` and raw pointers when systems control is needed.

---

## Quick Taste

```avon
import std.math

trait Describe {
    fn describe(&self) -> str
}

struct Point {
    x: i64,
    y: i64,
}

impl Describe for Point {
    fn describe(&self) -> str {
        return f"Point({self.x}, {self.y})"
    }
}

fn divide(a: i64, b: i64) -> Result<i64, str> {
    if b == 0 { return Error("division by zero") }
    return Ok(a / b)
}

fn main() {
    let p = Point { x: 3, y: 4 }
    let g = gcd(48, 18)
    let q = divide(42, 6).unwrap()
    print(f"{p.describe()} | gcd={g} | q={q}")
}
```

---

## Installation

### Windows (Recommended — Official GUI Setup Wizard)
Download **`avon-v2.2.0-windows-x86_64-setup.exe`** from [GitHub Releases](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v2.2.0):
- Installs `av.exe`, 24-module `std/` (including `std.json`, freestanding `std.alloc`, `std.ffi`, `std.hal`, and Linux/Pi `std.gpio`/`i2c`/`spi`/`uart`), docs, and examples (per-user by default, no admin required)
- Adds `av` to `PATH`, registers `.av` File Explorer icon + double-click editor + `"Run with AVON"` context menu
- Optional opt-in checkbox to install the official **VS Code extension** (`LaRoft.avon-lang`) via the VS Code CLI (never overwrites existing installs and never requires VS Code)

### Portable ZIP / Linux / WinGet / npm
```powershell
# Windows Package Manager
winget install LaRoft.AVON

# npm (Windows x64 & Linux x64 — SHA-256 verified)
npm install -g avon-lang
```

```bash
# Linux x86-64 static zero-libc tarball
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v2.2.0/avon-v2.2.0-linux-x86_64.tar.gz
mkdir -p ~/.local/avon && tar -xzf avon-v2.2.0-linux-x86_64.tar.gz -C ~/.local/avon
export PATH="$HOME/.local/avon/bin:$PATH"
```

```powershell
# Verify & run your first program
av --version
av new my_app
cd my_app
av run
```

See [docs/INSTALL.md](docs/INSTALL.md) for checksum verification and building from source.

---

## 7 Native Targets (Live-Verified Across 4 Real Hardware OS Runners + QEMU + Node.js)

Every `av` compiler binary cross-compiles natively to all 7 targets with zero external assemblers, linkers, or SDKs:

| Target Flag | Format & ABI | Runtime Dependencies | CI Hardware Verification |
| --- | --- | --- | --- |
| `--target windows-x64` | PE32+ `.exe` (Win64 ABI) | `kernel32.dll` only (zero CRT) | Live on Windows (`315/315` Stage 3 + `113/113` Stage 1 + fixpoint, `7` GPR + `xmm6–xmm13` release regs) |
| `--target linux-x64` | Static ELF64 (SysV ABI) | **Zero** (direct Linux `syscall`) | Live on `ubuntu-latest` (Linux-on-Linux fixpoint; `5` GPR + `xmm6–xmm13` float regs, LICM, range proofs) |
| `--target linux-arm64` | Static AArch64 ELF64 (AAPCS64) | **Zero** (direct `svc #0`) | Live on `ubuntu-24.04-arm` (ARM64 fixpoint; `x19–x26` + `d8–d15` + `prev_d0_id` + `NO_TRAP`) |
| `--target macos-arm64` | Apple Silicon Mach-O + built-in SHA-256 `LC_CODE_SIGNATURE` | `/usr/lib/libSystem.B.dylib` (`dyld`, zero external `codesign`) | Live on `macos-15` Apple Silicon (`8/8` parity binaries; ARM64 Stage C + `prev_d0_id` included) |
| `--target android-arm64` | PIC AArch64 ELF64 `.so` (`ET_DYN`, **16 KB `PT_LOAD`**, `DT_SONAME="libavon.so"`) | **Zero** (`dlopen`/`dlsym`/JNI ready) | ELF verified (`16 KB` + `DT_SONAME`) & `ctypes.CDLL` on `ubuntu-24.04-arm` (Bionic emulator pending) |
| `--target thumbv7m-none-eabi` | Bare-metal Cortex-M3 ELF32 / raw Flash `.bin` (`--freestanding`) | **Zero** (built-in 16-entry vector table + MMIO) | Live in `qemu-system-arm -M lm3s6965evb` (silicon pending) |
| `--target wasm32` | WebAssembly 1.0 MVP `.wasm` (hosted or zero-import `--freestanding`) | **Zero** under `--freestanding` (6 `"avon.print_*"` imports when hosted) | Live in Node.js `v24` on `ubuntu-latest` (MVP: no WASI, no `call_indirect`, bump heap without `free`) |

---

## Honest Benchmarks

Full reproducible suite (`python tools/scripts/run_benchmarks.py`) with exact output verification across languages — see [docs/BENCHMARKS.md](docs/BENCHMARKS.md) for methodology, compiler versions, and honest engineering analysis.

### Windows 11 x86-64 (Same-Session `v2.2.0` IQR 9-Workload Suite — Ryzen 5 7235HS, strict IEEE-754)

| Workload | **`v2.2.0` `av_rel` med [Q1–Q3]** | `zig_safe` | vs `zig_safe` | `zig_fast` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | **15.12 ms** [14.62–15.43] | 15.63 | **0.97×** | 19.06 | 19.29 | 106.30 | 76.27 | 58.03 |
| `collatz500k` | **179.67 ms** [176.36–181.78] | 167.06 | **1.08×** | 100.89 | 101.86 | 246.98 | 1,328.81 | 16,128.40 |
| `sieve100k` | **19.66 ms** [18.70–20.34] | 16.76 | **1.17×** | 15.14 | 17.55 | 122.46 | 80.32 | 63.45 |
| `sieve1m` | **32.70 ms** [32.15–33.27] | 27.42 | **1.19×** | 23.42 | 26.60 | 127.62 | 87.65 | 145.53 |
| `qsort50k` | **26.00 ms** [25.57–29.75] | 20.11 | **1.29×** | 22.05 | 22.39 | 141.92 | 102.81 | 199.34 |
| `mandel400` | **77.47 ms** [76.31–77.75] | 59.09 | **1.31×** | 59.50 | 62.02 | 156.36 | 123.74 | 2,392.33 |
| `fib35` | **117.73 ms** [115.90–121.04] | 75.43 | 1.56× | 54.87 | 59.10 | 153.05 | 232.33 | 2,225.24 |
| `fib40` | **1,159.43 ms** [1,147.78–1,168.85] | 722.81 | 1.60× | 431.66 | 473.11 | 648.73 | 1,760.09 | — |
| `arith50m` | **80.34 ms** [79.72–81.22] | 42.52 | 1.89× | 45.42 | 41.00 | 158.36 | 131.20 | 9,923.36 |

- **`hello` standalone binary size:** **`2,560 B`** (`c_o2` `189,952 B`, `zig_fast` `805,888 B`, `zig_safe` `879,104 B` — **343× smaller** than `zig_safe`).
- **Self-compile (`av build compiler/main.av --release`):** `2,785.6 ms` (`1,468,928 B`).

> **Transparency note:** In `v2.2.0`, AVON keeps **checked overflow & bounds traps ON by default** (omitting `jo` in `--release` only when mathematically proven impossible), adds loop-invariant code motion (`opt_licm`), SysV Linux x64 `xmm6–xmm13`, ARM64 `prev_d0_id` skip-store, `tighten_fn_frame`, and `4×` local register priority. **6 of 9 workloads are within `0.97×–1.31×` of `Zig ReleaseSafe`** with zero LLVM. Remaining gaps (`fib35/40`, `arith50m`) are primary `v2.3.0` targets. See [docs/BENCHMARKS.md](docs/BENCHMARKS.md).

---

## Language, Standard Library & Toolchain (`v2.2.0`)

### Core Language Features
- **Types:** `i8..i64`, `u8..u64`, `isize`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`, arrays `[T; N]`, slices `[T]`, tuples, `struct`, payload `enum`, `Option<T>`, `Result<T, E>`, `Box<T>`, `Vec<T>`, `&T`/`&mut T`, `*const T`/`*mut T`, `fn(A) -> B`.
- **Abstractions:** `impl` methods & associated functions, monomorphized generics (`struct`/`enum`/`fn`/`impl<T>`), `trait` with default methods & multi-trait bounds `<T: A + B>`, `const`, `type` aliases, `f"..."` string interpolation, non-capturing lambdas `|x: T| ...`.
- **Safety & Memory:** Lexical borrow checker & lifetime validation (`E090`–`E095`), move tracking (`E080`), deterministic RAII `Drop` with move-safe runtime drop flags, explicit `unsafe { ... }` & `unsafe fn` (`E110`), checked overflow & bounds traps (`101`).

### Reference Applications (`apps/`)
- **`apps/avon_store`** — hardened persistent WAL key-value store (per-record truncated SHA-256 checksums, `\t`/`\n`/`\r`/`\\` escaping, `set`/`get`/`del`/`keys`/`prefix`/`verify`/`recover`/staged `compact`/`stats`/`--self-test`)
- **`apps/avon_server`** — lightweight HTTP/1.1 + JSON reference server (`/health`, `/info`, `/echo`, `--self-test`)
- **`apps/avon_desk`** — lightweight file-integrity & workspace reference utility (`hash`, `scan`, `env`, `--self-test`)

### 24 Pure-AVON Standard Library Modules (`std/`)
`std.io` · `std.math` · `std.string` · `std.array` · `std.collections` (`Map<K,V>`, `Set<T>`, `Stack<T>`) · `std.fs` · `std.path` · `std.env` · `std.time` · `std.memory` (`Arena`, `Rc<T>`) · `std.process` · `std.net` (`TcpListener`, `TcpStream`, `UdpSocket`) · `std.http` (`http_get`, `http_post`, `HttpServer`) · `std.thread` (`spawn`, `JoinHandle`) · `std.sync` (`AtomicI64`, `Mutex<T>`, `Channel<T>`) · `std.crypto` (OS-backed CNG / `getrandom`+`AF_ALG` SHA-256, HMAC, CSPRNG) · `std.ffi` · `std.alloc` (`BumpBuffer`, `FixedPool`) · `std.gpio` · `std.i2c` · `std.spi` · `std.uart` · `std.hal` (`Lm3sUart0`, `SysTick`, MMIO) · `std.json` (`JsonValue`, `JsonDoc`).

### Developer Toolchain (`av`)
| Command | Description |
| --- | --- |
| `av build [<file.av>] [--target ...] [--release] [-o <out>]` | Compile to native executable or `.so` |
| `av run [<file.av>]` | Compile & execute immediately |
| `av check [<file.av>]` | Type-check & borrow-check without emitting binary |
| `av test [--release] [<file.av \| dir>]` | Recursive native test runner |
| `av fmt [--check] [<file.av \| dir>]` | Canonical source formatter |
| `av doc [<file.av \| dir>] [-o <out.md>]` | Extract `pub` APIs & `///` doc comments into Markdown |
| `av package [--installer] [--version <v>] [-o <dir>]` | Build `--release` bundle, `install.ps1`/`install.sh`, Inno Setup `.iss` & GUI `.exe` wizard |
| `av new <name> [--template app\|iot\|lib]` | Scaffold project with `av.toml` + `src/main.av` (or `src/lib.av`) |
| `av target list \| info <target>` | List & inspect all 7 built-in native targets |
| `av doctor` | Inspect compiler, host, stdlib, `av.toml`, and `av.lock` |
| `av lsp` | Pure-AVON JSON-RPC 2.0 Language Server (diagnostics, hover, definition, completion) |
| `av clean` | Remove temporary build artifacts |

---

## Compiler Architecture (21 Pure-AVON Modules, Zero LLVM)

```text
.av source ─► Lexer ─► Parser ─► AST ─► Semantic + Type + Borrow Checker ─► A-IR
                                                                              │
Native Binary ◄─ PE32+ / ELF64 / ELF32 / Mach-O / Wasm ◄─ x86-64 / ARM64 / Thumb-2 ◄─┴─ Optimizer + RegAlloc
```

- **Verified Self-Hosting Fixpoint:** `av1` (x86-64 asm seed) → `av2` (Stage 2 AVON) → `av3_gen1` → `av3_gen2 == av3_gen3` (**identical SHA-256** on Windows `1,510,912 B`, `E861F996...2DC40476`; `av_linux_arm64 --release` `1,751,888 B`, `-12.1%` vs `1,993,552 B`, Capstone-verified).

---

## Documentation

- [Installation Guide](docs/INSTALL.md) · [Getting Started Tutorial](docs/TUTORIAL.md) · [Honest Benchmarks](docs/BENCHMARKS.md)
- [v2.0.0 Language Specification](docs/LANGUAGE_SPEC.md) · [Standard Library (24 Modules)](docs/STANDARD_LIBRARY.md) · [Borrowing & Lifetimes](docs/BORROWING.md)
- [Toolchain & Ecosystem](docs/TOOLCHAIN.md) · [WebAssembly (`wasm32`)](docs/WEBASSEMBLY.md) · [Embedded (Cortex-M3)](docs/EMBEDDED.md) · [AVON Pi](docs/AVON_PI.md) · [Core & Freestanding](docs/CORE_AND_FREESTANDING.md)
- [Architecture](docs/ARCHITECTURE.md) · [Compiler Design](docs/COMPILER_DESIGN.md) · [Memory Model](docs/MEMORY_MODEL.md) · [Bootstrap Strategy](docs/BOOTSTRAP.md)
- [Cross-Platform Strategy](docs/CROSS_PLATFORM.md) · [Versioning Policy](docs/VERSIONING.md) · [VS Code Extension](editors/vscode/README.md)
- [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Project Status](PROJECT_STATUS.md)

## License

Dual-licensed under **`MIT OR Apache-2.0`** at your option. See [LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), and [LICENSE-APACHE](LICENSE-APACHE).
