# AVON

> **Simple to write. Fast to run. Powerful when needed.**

AVON is an independent, open-source, statically typed, ahead-of-time (AOT) native compiled programming language designed for clean syntax, minimal boilerplate, native performance, and eventual complete self-hosting with **zero LLVM** and **zero permanent dependency on any other programming language**.

- **Source extension:** `.av`
- **Compiler command:** `av`
- **Current milestone:** `v0.0.1` — First Light (Windows x86-64 PE32+ native Hello World)
- **Project root:** `D:\AVON`

## Hello World (`v0.0.1`)

```avon
fn main() {
    print("Hello, World!")
}
```

Compile and run using AVON's native Stage 1 compiler (`av.exe`, written in x86-64 assembly):

```powershell
D:\AVON\build\bootstrap\av.exe build D:\AVON\examples\hello_world\hello.av -o D:\AVON\build\binaries\hello.exe
D:\AVON\build\binaries\hello.exe
```

Output:

```text
Hello, World!
```

## Architectural Commitments

1. **No permanent dependency on another language** — Bootstrap progresses from Stage 0 (minimal x86-64 assembler) -> Stage 1 (`av.exe` written in Intel x86-64 assembly) -> Stage 2 (expanded compiler) -> Stage 3 (compiler rewritten in AVON) -> Stage 4/5 (reproducible self-hosting).
2. **No LLVM** — AVON owns its entire pipeline: Lexer, Parser, AST, Semantic Analysis, Type Checker, A-IR (AVON Intermediate Representation), Optimizer, x86-64 Machine-Code Generator, and PE32+ Native Executable Generator.
3. **True native executables** — Generated `.exe` binaries import only `kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`). There is no interpreter, VM, CRT dependency, or hidden transpilation.
4. **Honest incrementalism** — Only implemented and tested features are reported as working.

## Implemented vs. Planned (`v0.0.1`)

| Feature | Status |
| --- | --- |
| `.av` source recognition & validation | Implemented (`v0.0.1`) |
| Lexer (keywords, identifiers, strings with escapes, punctuation, comments, line/col) | Implemented (`v0.0.1`) |
| Parser & AST (`fn main() { ... }`, `print("...")` statements) | Implemented (`v0.0.1`) |
| Semantic analysis (entry point check, duplicate `main`, built-in validation) | Implemented (`v0.0.1`) |
| A-IR lowering & string-pool deduplication optimization pass | Implemented (`v0.0.1`) |
| Custom x86-64 machine-code generator (no LLVM, no external assembler) | Implemented (`v0.0.1`) |
| Custom PE32+ native executable writer (no external linker) | Implemented (`v0.0.1`) |
| Diagnostics (`error[E0xx]: ... at line L, col C`) | Implemented (`v0.0.1`) |
| CLI: `av build`, `-o`, `--emit-tokens`, `--emit-ast`, `--emit-ir`, `--version`, `--help` | Implemented (`v0.0.1`) |
| Variables, primitives, arithmetic, control flow, user functions, structs | Planned (`v0.0.2`–`v0.1.0`) |
| Hybrid memory management, stdlib, Linux/macOS/Android targets, self-hosting | Planned (`v0.2.0`–`v1.0.0`) |

## Build & Test

All commands run from `D:\AVON` using the scripts under `tools\`:

```powershell
# 1. Assemble Stage 1 x86-64 compiler into D:\AVON\build\bootstrap\av.exe
powershell -ExecutionPolicy Bypass -File D:\AVON\tools\build\build_bootstrap.ps1

# 2. Run the automated test suite (assembler, lexer, parser, IR, compiler, integration, regression)
python D:\AVON\tools\test\run_tests.py
```

See [docs/BOOTSTRAP.md](docs/BOOTSTRAP.md) for the exact temporary role of `bootstrap/stage0/asm64.py` (used solely because no standalone assembler such as `nasm`/`fasm`/`ml64` is installed on the bootstrap host) and why `zig 0.16.0` is intentionally unused (it embeds LLVM).

## Repository Layout

| Directory | Purpose |
| --- | --- |
| `docs/` | Formal language specification, syntax, architecture, compiler, memory, bootstrap, cross-platform, versioning |
| `bootstrap/` | Stage 0 temporary x86-64 assembler (`stage0/`), Stage 1 compiler in x86-64 assembly (`assembly/`), Stage 1 handoff notes (`stage1/`) |
| `compiler/` | Design contracts & future Stage 3 self-hosted compiler modules (`lexer` through `linker`) |
| `runtime/` | Core runtime, memory, startup, and platform abstraction designs |
| `std/` | Planned standard library modules (`io`, `math`, `strings`, `collections`, `filesystem`, `networking`, `concurrency`) |
| `targets/` | Architecture and OS ABI specifications (`x86_64`, `arm64`, `windows`, `linux`, `macos`, `android`) |
| `tests/` | Automated unit, compiler, runtime, integration, and regression tests |
| `examples/` | Verified `.av` example programs (`hello_world/`, `basics/`) |
| `tools/` | Build, test, and utility scripts |
| `build/` | Generated executables, listings, and intermediate build artifacts |
| `projects/` | Space for user/ecosystem AVON projects |

## Documentation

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
