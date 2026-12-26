<p align="center">
  <img src="assets/avon-banner.jpg" alt="AVON — A Modern Systems Programming Language" width="100%">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/avon-logo-light.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/avon-logo.svg">
    <img src="assets/avon-logo-auto.svg" alt="AVON logo" width="64">
  </picture>
</p>

<h1 align="center">AVON</h1>

<p align="center">
  <strong>Simple to write. Fast to run. Powerful when needed.</strong>
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-0.9.5-0D0E12">
  <img alt="Stage" src="https://img.shields.io/badge/stage-3%20modular%20self--hosted-0D0E12">
  <img alt="Tests" src="https://img.shields.io/badge/tests-264%2F264%20passing-2EA043">
  <img alt="LLVM" src="https://img.shields.io/badge/LLVM-zero-111111">
  <img alt="License" src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue">
  <img alt="Targets" src="https://img.shields.io/badge/targets-Win64%20%7C%20Linux%20x64%2FARM64%20%7C%20macOS%20ARM64%20%7C%20Android%20.so-0D0E12">
</p>

AVON is an independent, open-source, statically typed, ahead-of-time (AOT) native compiled programming language designed for clean syntax, minimal boilerplate, native performance, and eventual complete self-hosting with **zero LLVM** and **zero permanent dependency on any other programming language**.

- **Source extension:** `.av`
- **Compiler command:** `av`
- **Current milestone:** **`v0.9.5` — Custom Zero-LLVM ARM64 (`aarch64`) Backend: Linux ARM64 ELF64, Apple Silicon macOS Mach-O (Built-in SHA-256 CodeSig) & Android ARM64 `.so` Shared Libraries** (`264/264` tests passing on modular `build/compiler/av.exe`, `113/113` on `av1`, live 4-platform hardware CI)

## Quick Start (`v0.9.5` Modular Self-Hosted `av`)

```avon
fn main() {
    print("Hello, World!")
}
```

Compile, run, format, and scaffold projects using AVON's **self-hosted native compiler** (`av` on `PATH`, or `.\build\compiler\av.exe` when building from source — written in pure AVON, zero LLVM, zero CRT):

```powershell
av new my_app
av fmt --check .
av run examples/hello_world/hello.av

# or build a standalone native Windows .exe (2,560 bytes, kernel32.dll only):
av build examples/hello_world/hello.av -o hello.exe
.\hello.exe

# or cross-compile a standalone static Linux x86-64 ELF64 executable (zero libc, zero ld):
av build --target linux-x64 examples/hello_world/hello.av -o hello
```

Output:

```text
Hello, World!
```

See [docs/INSTALL.md](docs/INSTALL.md), [docs/TUTORIAL.md](docs/TUTORIAL.md), [docs/BORROWING.md](docs/BORROWING.md), [editors/vscode/README.md](editors/vscode/README.md), [examples/basics/generics_impl_env_time.av](examples/basics/generics_impl_env_time.av), and [examples/basics/borrowing_and_memory.av](examples/basics/borrowing_and_memory.av).

## Architectural Commitments

1. **No permanent dependency on another language** — Bootstrap progresses from Stage 0 (minimal x86-64 assembler) -> Stage 1 (`av.exe` written in Intel x86-64 assembly) -> Stage 2 (expanded compiler) -> Stage 3 (compiler rewritten in AVON) -> Stage 4/5 (reproducible self-hosting).
2. **No LLVM** — AVON owns its entire pipeline: Lexer, Parser, AST, Semantic Analysis, Type Checker, A-IR (AVON Intermediate Representation), Optimizer, x86-64 Machine-Code Generator, and PE32+ Native Executable Generator.
3. **True native executables** — Generated `.exe` binaries import only `kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`). There is no interpreter, VM, CRT dependency, or hidden transpilation.
4. **Honest incrementalism** — Only implemented and tested features are reported as working.

## Implemented vs. Planned (`v0.4.0`)

| Feature | Status |
| --- | --- |
| `.av` source recognition, `VirtualAlloc` arenas, multi-line diagnostics (`E001`–`E095`) | Implemented (`v0.0.1`–`v0.2.0`) |
| Variables (`let`/`mut`), primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`), widening | Implemented (`v0.0.2`, `v0.0.6`) |
| Expressions, precedence, bitwise (`& \| ^ << >> ~`), casts (`as`), short-circuit `&&`/`||`, checked traps (`101`) | Implemented (`v0.0.3`, `v0.0.6`) |
| Control flow (`if`/`else if`/`else`, `while`, `loop`, `for ..` / `..=` / `for x in arr\|vec`, `break`, `continue`, shadowing) | Implemented (`v0.0.4`, `v0.0.6`, `v0.2.0`) |
| Functions (Win64 `rcx..r9` + `xmm0..3` + stack + hidden `sret` aggregate return ABI, recursion, definite return) | Implemented (`v0.0.5`–`v0.0.7`) |
| String ops (`==`, `!=`, `.len`, `.byte_at`, `.slice`, `.starts_with`, `.ends_with`, `.contains`, explicit `str_concat`) | Implemented (`v0.0.6`) |
| Fixed arrays `[T; N]`, repeat `[v; N]`, slices `[T]`, `[T; N] -> [T]` coercion, mutation (`E064`), OOB traps (`101`) | Implemented (`v0.0.6`) |
| `struct`, `enum` (unit & payload, `::`), tuples (`nested.0.1`), exhaustive `match` stmt/expr, forward refs, cycle check (`E077`) | Implemented (`v0.0.7`) |
| `Option<T>`, `Result<T, E>`, `?` propagation, `Box<T>` (RAII auto-drop, OOM trap, `try_new`, `into_inner`, `as_ref`/`as_mut`), `panic`/`assert` | Implemented (`v0.0.8`, `v0.2.0`) |
| Borrowing & lifetimes (`&T`, `&mut T`, `*r`, `*r = v`, auto-deref, borrow checker & lifetime validation `E090`–`E095`) | Implemented (`v0.2.0`) |
| Owned generic `Vec<T>` (`Vector<T>`), multi-file `import`/`pub`, `std.io`/`math`/`string`/`array`/`fs`/`path`/`collections`/`env`/`time`, portable `std` | Implemented (`v0.0.9`–`v0.3.0`) |
| `impl` methods & associated functions (`self`, `&self`, `&mut self`, `Self`, auto-deref, borrow/move checking) | Implemented (`v0.3.0`) |
| User-defined generics (`struct Name<T>`, `enum Name<T>`, `fn f<T>`, `impl<T> Name<T>`, monomorphization, turbofish, inference) | Implemented (`v0.3.0`) |
| VS Code `.av` extension (`editors/vscode/`: TextMate grammar, language config, snippets) | Implemented (`v0.3.0`) |
| Modular Stage 3 self-hosted compiler (`compiler/*.av`, 11 modules), x86-64 codegen + `_chkstk`, PE32+ & static ELF64 writers | Implemented (`v0.4.0`, fixpoint verified) |
| CLI: `av build [--target windows-x64\|linux-x64] [--release]`, `av run`, `av check`, `av test`, `av fmt [--check]`, `av new`, `av clean`, `--version`, `--help` | Implemented (`v0.0.1`–`v0.4.0`) |
| Traits, `Arena`/`Rc<T>`/`unsafe`, networking/concurrency, ARM64/macOS/Android targets | Planned (`v0.5.0`–`v1.0.0`) |

## Build & Test

All commands run from the repository root using the scripts under `tools/`:

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler into build/bootstrap/av.exe
powershell -ExecutionPolicy Bypass -File .\tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 3 modular self-hosted fixpoint into build/compiler/av.exe
powershell -ExecutionPolicy Bypass -File .\tools\build\build_stage3.ps1

# 3. Run the full v0.4.0 automated test suite (232/232)
$env:AV_COMPILER = ".\build\compiler\av.exe"
python .\tools\test\run_tests.py
```

See [docs/BOOTSTRAP.md](docs/BOOTSTRAP.md) for the exact temporary role of `bootstrap/stage0/asm64.py` (used solely because no standalone assembler such as `nasm`/`fasm`/`ml64` is installed on the bootstrap host) and why `zig 0.16.0` is intentionally unused (it embeds LLVM).

## Repository Layout

| Directory | Purpose |
| --- | --- |
| `assets/` | Official AVON logo SVGs, badge icons, and hero banner ([assets/README.md](assets/README.md)) |
| `docs/` | Formal language specification, syntax, architecture, compiler, memory, bootstrap, cross-platform, versioning |
| `bootstrap/` | Stage 0 temporary x86-64 assembler (`stage0/`), Stage 1 compiler in x86-64 assembly (`assembly/`), Stage 1 handoff notes (`stage1/`) |
| `compiler/` | Modular Stage 3 self-hosted compiler in pure AVON (`types`, `lexer`, `ast`, `parser`, `semantic`, `ir`, `optimizer`, `codegen`, `linker`, `main.av`) |
| `runtime/` | Core runtime, memory, startup, and platform abstraction designs |
| `std/` | Planned standard library modules (`io`, `math`, `strings`, `collections`, `filesystem`, `networking`, `concurrency`) |
| `targets/` | Architecture and OS ABI specifications (`x86_64`, `arm64`, `windows`, `linux`, `macos`, `android`) |
| `tests/` | Automated unit, compiler, runtime, integration, and regression tests |
| `editors/` | Official VS Code extension for `.av` files ([editors/vscode/README.md](editors/vscode/README.md)) |
| `examples/` | Verified `.av` example programs (`hello_world/`, `basics/`) |
| `tools/` | Build, test, and utility scripts |
| `build/` | Generated executables, listings, and intermediate build artifacts |
| `projects/` | Space for user/ecosystem AVON projects |

## Documentation

- [Installation & Distribution](docs/INSTALL.md)
- [Getting Started Tutorial](docs/TUTORIAL.md)
- [Borrowing & Lifetimes](docs/BORROWING.md)
- [Language Specification](docs/LANGUAGE_SPEC.md)
- [Syntax Reference](docs/SYNTAX.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Compiler Design](docs/COMPILER_DESIGN.md)
- [Memory Model](docs/MEMORY_MODEL.md)
- [Bootstrap Strategy](docs/BOOTSTRAP.md)
- [Cross-Platform Strategy](docs/CROSS_PLATFORM.md)
- [Versioning Policy](docs/VERSIONING.md)
- [Roadmap](ROADMAP.md) | [Changelog](CHANGELOG.md) | [Contributing](CONTRIBUTING.md) | [Project Status](PROJECT_STATUS.md)

## License

Dual-licensed under **`MIT OR Apache-2.0`** at your option. See [LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), and [LICENSE-APACHE](LICENSE-APACHE).
