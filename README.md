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
  <a href="https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.0.0"><img alt="Release v1.0.0" src="https://img.shields.io/badge/release-v1.0.0-0D0E12?style=flat-square"></a>
  <a href="https://github.com/SinghGurjot01-Code/AVON/actions/workflows/ci.yml"><img alt="CI Status" src="https://github.com/SinghGurjot01-Code/AVON/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Self-Hosted" src="https://img.shields.io/badge/compiler-100%25%20self--hosted%20in%20AVON-2EA043?style=flat-square">
  <img alt="Tests" src="https://img.shields.io/badge/tests-380%2F380%20passing-2EA043?style=flat-square">
  <img alt="LLVM" src="https://img.shields.io/badge/LLVM-zero-111111?style=flat-square">
  <img alt="Targets" src="https://img.shields.io/badge/targets-Win64%20%7C%20Linux%20x64%2FARM64%20%7C%20macOS%20ARM64%20%7C%20Android%20.so-0D0E12?style=flat-square">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue?style=flat-square"></a>
</p>

---

## Why AVON?

Most new languages wrap LLVM, transpile to C/JavaScript, or require a heavy runtime. **AVON owns its entire stack** from lexer to machine-code emitter and executable writer — written in **16 pure-AVON modules** that compile themselves to a verified byte-for-byte SHA-256 fixpoint on both Windows and Linux.

- **Clean, readable syntax:** No semicolons required, `let`/`mut` bindings, type inference, `f"..."` interpolation, `struct`/`enum`/exhaustive `match`, traits, generics, `Option<T>`/`Result<T, E>`/`?`, lexical borrowing, and deterministic RAII `Drop`.
- **Zero LLVM & zero CRT/libc:** Custom x86-64 and ARM64 (`aarch64`) machine-code generators + native PE32+, ELF64, ELF64 `.so`, and Apple Silicon Mach-O writers (with built-in pure-AVON FIPS 180-4 SHA-256 ad-hoc `LC_CODE_SIGNATURE`).
- **Tiny, instant native binaries:** `2,560 bytes` for Hello World on Windows (`kernel32.dll` only), `8,752 bytes` static zero-libc ELF64 on Linux, compiling in ~16 ms.
- **Safety by default:** Static typing, bounds checking, move tracking, lexical borrow checking, and **checked integer overflow traps in both Debug and `--release` builds** — with explicit `unsafe { ... }` and raw pointers when systems control is needed.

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
Download **`avon-v1.0.0-windows-x86_64-setup.exe`** from [GitHub Releases](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.0.0):
- Installs `av.exe`, 16-module `std/`, docs, and examples (per-user by default, no admin required)
- Adds `av` to `PATH`, registers `.av` File Explorer icon + double-click editor + `"Run with AVON"` context menu
- Auto-installs the official **VS Code extension** (`av lsp` live diagnostics, hover, go-to-definition & code completion)

### Portable ZIP / Linux / WinGet / npm
```powershell
# Windows Package Manager
winget install LaRoft.AVON

# npm (Windows x64 & Linux x64 — SHA-256 verified)
npm install -g avon-lang
```

```bash
# Linux x86-64 static zero-libc tarball
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v1.0.0/avon-v1.0.0-linux-x86_64.tar.gz
mkdir -p ~/.local/avon && tar -xzf avon-v1.0.0-linux-x86_64.tar.gz -C ~/.local/avon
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

## 5 Native Targets (Live-Verified Across 4 Real Hardware OS Runners)

Every `av` compiler binary cross-compiles natively to all 5 targets with zero external assemblers, linkers, or SDKs:

| Target Flag | Format & ABI | Runtime Dependencies | CI Hardware Verification |
| --- | --- | --- | --- |
| `--target windows-x64` | PE32+ `.exe` (Win64 ABI) | `kernel32.dll` only (zero CRT) | Live on `windows-latest` (`380/380` tests + fixpoint) |
| `--target linux-x64` | Static ELF64 (SysV ABI) | **Zero** (direct Linux `syscall`) | Live on `ubuntu-latest` (14 examples + Linux-on-Linux fixpoint) |
| `--target linux-arm64` | Static AArch64 ELF64 (AAPCS64) | **Zero** (direct `svc #0`) | Live on `ubuntu-24.04-arm` (8/8 parity binaries) |
| `--target macos-arm64` | Apple Silicon Mach-O + built-in SHA-256 `LC_CODE_SIGNATURE` | `/usr/lib/libSystem.B.dylib` (`dyld`, zero external `codesign`) | Live on `macos-15` Apple Silicon (8/8 parity binaries) |
| `--target android-arm64` | PIC AArch64 ELF64 `.so` (`ET_DYN`, `.dynsym`/SysV `.hash`) | **Zero** (`dlopen`/`dlsym`/JNI ready) | Live on `ubuntu-24.04-arm` (`ctypes.CDLL` export calls) |

---

## Honest Benchmarks

Full reproducible suite (`python tools/scripts/run_benchmarks.py`) with exact output verification across languages — see [docs/BENCHMARKS.md](docs/BENCHMARKS.md) for methodology, compiler versions, and honest engineering analysis.

### Windows 11 x86-64 (Local Measurement)

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.0.0 (`--release`)** | **172.8** | **22.1** | **448.1** | **14.3** | **2,560 B** | **16.2** |
| Java 21 (HotSpot JIT) | 121.6 | 93.0 | 99.2 | 67.6 | N/A (VM/JIT) | 501.9 |
| Node.js v24 (V8 JIT) | 151.1 | 59.1 | 279.3 | 55.5 | N/A (VM/JIT) | N/A |
| Python 3.14 (CPython) | 1,353.2 | 74.2 | 9,803.5 | 40.9 | N/A (VM/JIT) | N/A |

### Linux x86-64 (`ubuntu-latest` CI run [`51909886080`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/51909886080) — AVON vs C, Rust, Go, Java, Node.js, Python)

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.0.0 (`--release`)** | **62.5** | **1.5** | **144.8** | **0.1** | **8,752 B** | **1.0** |
| C (`gcc -O2`) | 13.2 | 0.8 | 28.6 | 0.4 | 15,952 B | 25.5 |
| C (`gcc -O0`) | 63.1 | 1.3 | 102.8 | 0.4 | 15,952 B | 23.8 |
| Rust (`rustc -O`) | 24.0 | 0.9 | 13.7 | 0.5 | 4,492,320 B | 47.4 |
| Go (`go build`) | 36.8 | 1.4 | 29.4 | 0.9 | 2,401,790 B | 95.6 |
| Java (HotSpot JIT) | 51.3 | 21.0 | 55.8 | 19.2 | N/A (VM/JIT) | 331.9 |
| Node.js (V8 JIT) | 91.6 | 21.6 | 249.7 | 19.8 | N/A (VM/JIT) | N/A |
| Python (CPython) | 662.2 | 16.6 | 4,450.6 | 8.4 | N/A (VM/JIT) | N/A |

> **Transparency note:** Wall-clock medians include VM startup for Java/Node/Python (which dominates `sieve(100k)`). AVON `v1.0.0` shines on binary size (`2.5 KB` Win / `8.7 KB` static Linux — **274x smaller** than Go, **513x smaller** than Rust), cold start (`0.1 ms`), compile speed (`1.0 ms` — **25.5x faster** than `gcc -O2`, **47.4x** than `rustc -O`), and beating `gcc -O0` on `fib(35)` and Python/Node across the board. On tight arithmetic loops (`arith(50M)`), AVON is honestly **4.9–10.6x slower** than Go, `gcc -O2`, and `rustc -O` because AVON keeps **checked integer overflow traps enabled in `--release`** and currently uses stack-slot locals rather than full SSA register allocation. See [docs/BENCHMARKS.md](docs/BENCHMARKS.md) for full versions and methodology.

---

## Language, Standard Library & Toolchain (`v1.0.0`)

### Core Language Features
- **Types:** `i8..i64`, `u8..u64`, `isize`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`, arrays `[T; N]`, slices `[T]`, tuples, `struct`, payload `enum`, `Option<T>`, `Result<T, E>`, `Box<T>`, `Vec<T>`, `&T`/`&mut T`, `*const T`/`*mut T`, `fn(A) -> B`.
- **Abstractions:** `impl` methods & associated functions, monomorphized generics (`struct`/`enum`/`fn`/`impl<T>`), `trait` with default methods & multi-trait bounds `<T: A + B>`, `const`, `type` aliases, `f"..."` string interpolation, non-capturing lambdas `|x: T| ...`.
- **Safety & Memory:** Lexical borrow checker & lifetime validation (`E090`–`E095`), move tracking (`E080`), deterministic RAII `Drop` with move-safe runtime drop flags, explicit `unsafe { ... }` & `unsafe fn` (`E110`), checked overflow & bounds traps (`101`).

### 16 Pure-AVON Standard Library Modules (`std/`)
`std.io` · `std.math` · `std.string` · `std.array` · `std.collections` (`Map<K,V>`, `Set<T>`, `Stack<T>`) · `std.fs` · `std.path` · `std.env` · `std.time` · `std.memory` (`Arena`, `Rc<T>`) · `std.process` · `std.net` (`TcpListener`, `TcpStream`, `UdpSocket`) · `std.http` (`http_get`, `http_post`, `HttpServer`) · `std.thread` (`spawn`, `JoinHandle`) · `std.sync` (`AtomicI64`, `Mutex<T>`, `Channel<T>`) · `std.crypto` (OS-backed CNG / `getrandom`+`AF_ALG` SHA-256, HMAC, CSPRNG).

### Developer Toolchain (`av`)
| Command | Description |
| --- | --- |
| `av build [<file.av>] [--target ...] [--release] [-o <out>]` | Compile to native executable or `.so` |
| `av run [<file.av>]` | Compile & execute immediately |
| `av check [<file.av>]` | Type-check & borrow-check without emitting binary |
| `av test [--release] [<file.av \| dir>]` | Recursive native test runner |
| `av fmt [--check] [<file.av \| dir>]` | Canonical source formatter |
| `av doc [<file.av \| dir>] [-o <out.md>]` | Extract `pub` APIs & `///` doc comments into Markdown |
| `av new <name>` | Scaffold project with `av.toml` + `src/main.av` |
| `av lsp` | Pure-AVON JSON-RPC 2.0 Language Server (diagnostics, hover, definition, completion) |
| `av clean` | Remove temporary build artifacts |

---

## Compiler Architecture (16 Pure-AVON Modules, Zero LLVM)

```text
.av source ─► Lexer ─► Parser ─► AST ─► Semantic + Type + Borrow Checker ─► A-IR
                                                                              │
Native Binary ◄─ PE32+ / ELF64 / Mach-O + SHA-256 CodeSig ◄─ x86-64 / ARM64 ◄─┴─ 4-Pass Optimizer
```

- **Verified Self-Hosting Fixpoint:** `av1` (x86-64 asm seed) → `av2` (Stage 2 AVON) → `av3_gen1` → `av3_gen2 == av3_gen3` (**identical SHA-256** on both Windows `1,453,568 B` and Linux `1,458,928 B`), plus pure-AVON verifier `tools/build/selfhost.av`.

---

## Documentation

- [Installation Guide](docs/INSTALL.md) · [Getting Started Tutorial](docs/TUTORIAL.md) · [Honest Benchmarks](docs/BENCHMARKS.md)
- [Frozen v1.0.0 Language Specification](docs/LANGUAGE_SPEC.md) · [Standard Library (16 Modules)](docs/STANDARD_LIBRARY.md) · [Borrowing & Lifetimes](docs/BORROWING.md)
- [Architecture](docs/ARCHITECTURE.md) · [Compiler Design](docs/COMPILER_DESIGN.md) · [Memory Model](docs/MEMORY_MODEL.md) · [Bootstrap Strategy](docs/BOOTSTRAP.md)
- [Cross-Platform Strategy](docs/CROSS_PLATFORM.md) · [Versioning Policy](docs/VERSIONING.md) · [VS Code Extension](editors/vscode/README.md)
- [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Project Status](PROJECT_STATUS.md)

## License

Dual-licensed under **`MIT OR Apache-2.0`** at your option. See [LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), and [LICENSE-APACHE](LICENSE-APACHE).
