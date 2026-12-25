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
  <img alt="Version" src="https://img.shields.io/badge/version-0.0.8-0D0E12">
  <img alt="Stage" src="https://img.shields.io/badge/stage-2%20self--hosted-0D0E12">
  <img alt="Tests" src="https://img.shields.io/badge/tests-186%2F186%20passing-2EA043">
  <img alt="LLVM" src="https://img.shields.io/badge/LLVM-zero-111111">
  <img alt="License" src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue">
  <img alt="Target" src="https://img.shields.io/badge/target-Windows%20x86--64-0D0E12">
</p>

AVON is an independent, open-source, statically typed, ahead-of-time (AOT) native compiled programming language designed for clean syntax, minimal boilerplate, native performance, and eventual complete self-hosting with **zero LLVM** and **zero permanent dependency on any other programming language**.

- **Source extension:** `.av`
- **Compiler command:** `av`
- **Current milestone:** **`v0.0.8` (self-hosted Stage 2 `av2.av`)** — verified byte-for-byte fixpoint (`186/186` tests passing on `av2_gen2.exe`, `113/113` on `av1`)
- **Project root:** `D:\AVON`

## Quick Start (Self-Hosted `av2`)

```avon
fn main() {
    print("Hello, World!")
}
```

Compile and run using AVON's **self-hosted Stage 2 compiler** (`av2_gen2.exe`, written in pure AVON, zero LLVM, zero CRT):

```powershell
D:\AVON\build\compiler\av2_gen2.exe run D:\AVON\examples\hello_world\hello.av
# or build a standalone native .exe (2,560 bytes, kernel32.dll only):
D:\AVON\build\compiler\av2_gen2.exe build D:\AVON\examples\hello_world\hello.av -o D:\AVON\build\binaries\hello.exe
D:\AVON\build\binaries\hello.exe
```

Output:

```text
Hello, World!
```

See [examples/basics/data_structures.av](examples/basics/data_structures.av) for structs, enums, tuples, pattern matching, and `sret` aggregate returns (and [examples/basics/floats_strings_arrays.av](examples/basics/floats_strings_arrays.av) for bitwise ops, floats, strings, arrays & slices).

## Architectural Commitments

1. **No permanent dependency on another language** — Bootstrap progresses from Stage 0 (minimal x86-64 assembler) -> Stage 1 (`av.exe` written in Intel x86-64 assembly) -> Stage 2 (expanded compiler) -> Stage 3 (compiler rewritten in AVON) -> Stage 4/5 (reproducible self-hosting).
2. **No LLVM** — AVON owns its entire pipeline: Lexer, Parser, AST, Semantic Analysis, Type Checker, A-IR (AVON Intermediate Representation), Optimizer, x86-64 Machine-Code Generator, and PE32+ Native Executable Generator.
3. **True native executables** — Generated `.exe` binaries import only `kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`). There is no interpreter, VM, CRT dependency, or hidden transpilation.
4. **Honest incrementalism** — Only implemented and tested features are reported as working.

## Implemented vs. Planned (`v0.0.7`)

| Feature | Status |
| --- | --- |
| `.av` source recognition, `VirtualAlloc` arenas, multi-line diagnostics (`E001`–`E077`) | Implemented (`v0.0.1`–`v0.0.7`) |
| Variables (`let`/`mut`), primitives (`i8..i64`, `isize`, `u8..u64`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`), widening | Implemented (`v0.0.2`, `v0.0.6`) |
| Expressions, precedence, bitwise (`& \| ^ << >> ~`), casts (`as`), short-circuit `&&`/`||`, checked traps (`101`) | Implemented (`v0.0.3`, `v0.0.6`) |
| Control flow (`if`/`else if`/`else`, `while`, `loop`, `for ..` / `..=` / `for x in arr`, `break`, `continue`, shadowing) | Implemented (`v0.0.4`, `v0.0.6`) |
| Functions (Win64 `rcx..r9` + `xmm0..3` + stack + hidden `sret` aggregate return ABI, recursion, definite return) | Implemented (`v0.0.5`–`v0.0.7`) |
| String ops (`==`, `!=`, `.len`, `.byte_at`, `.slice`, `.starts_with`, `.ends_with`, `.contains`, explicit `str_concat`) | Implemented (`v0.0.6`) |
| Fixed arrays `[T; N]`, repeat `[v; N]`, slices `[T]`, `[T; N] -> [T]` coercion, mutation (`E064`), OOB traps (`101`) | Implemented (`v0.0.6`) |
| `struct`, `enum` (unit & payload, `::`), tuples (`nested.0.1`), exhaustive `match` stmt/expr, forward refs, cycle check (`E077`) | Implemented (`v0.0.7`) |
| Self-hosted Stage 2 compiler (`av2.av`), custom x86-64 codegen, 4-section PE32+ writer (`.bss`) | Implemented (fixpoint verified) |
| CLI: `av build`, `-o`, `--emit-tokens`, `--emit-ast`, `--emit-ir`, `av run`, `av check`, `--version`, `--help` | Implemented (`v0.0.1`–`v0.0.7`) |
| Heap allocator API, `Option<T>`/`Result<T, E>`, `import` modules, stdlib | Planned (`v0.0.8`–`v0.1.0`) |
| Hybrid memory management, full stdlib, Linux/macOS/Android targets, full foreign-tool independence | Planned (`v0.2.0`–`v1.0.0`) |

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
| `assets/` | Official AVON logo SVGs, badge icons, and hero banner ([assets/README.md](assets/README.md)) |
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
