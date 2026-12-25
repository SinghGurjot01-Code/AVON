# AVON System Architecture

AVON is structured as a layered, architecture-independent compiler toolchain with **no LLVM** and **no mandatory runtime VM**.

```text
                        SOURCE CODE (.av)
                               |
                               v
                      +-----------------+
                      |      LEXER      |  UTF-8 bytes -> Token stream (line, col)
                      +-----------------+
                               |
                               v
                      +-----------------+
                      |      PARSER     |  Tokens -> Abstract Syntax Tree (AST)
                      +-----------------+
                               |
                               v
                      +-----------------+
                      |    SEMANTIC     |  Entry point, symbols, scopes, safety
                      |  & TYPE CHECKER |  [v0.0.1: main + print rules]
                      +-----------------+
                               |
                               v
                      +-----------------+
                      |      A-IR       |  Target-independent AVON IR
                      +-----------------+
                               |
                               v
                      +-----------------+
                      |    OPTIMIZER    |  [v0.0.1: string-pool deduplication]
                      +-----------------+
                               |
                               v
                      +-----------------+
                      |  CODE GENERATOR |  Target instruction selection & encoding
                      |    (x86-64)     |  [v0.0.1: direct Win64 x86-64 opcodes]
                      +-----------------+
                               |
                               v
                      +-----------------+
                      | OBJECT / BINARY |  [v0.0.1: direct PE32+ image emitter]
                      |  EMITTER/LINKER |  [planned: COFF/ELF/Mach-O + av linker]
                      +-----------------+
                               |
                               v
                       NATIVE EXECUTABLE (.exe)
```

## 1. Subsystem Isolation

| Layer | Responsibility | Target-Specific? | `v0.0.1` Implementation |
| --- | --- | --- | --- |
| Front-end (`lexer`, `parser`, `ast`) | Turn `.av` text into validated syntax trees with precise source spans | No | `bootstrap/assembly/lexer.asm`, `parser.asm` |
| Middle-end (`semantic`, `types`, `ir`, `optimizer`) | Validate semantics/types, emit target-neutral A-IR, optimize A-IR | No | `bootstrap/assembly/semantic.asm`, `ir.asm`, `optimizer.asm` |
| Back-end (`codegen`, `linker`, `targets/*`) | Lower A-IR to machine code, register allocation, emit native object/executable | Yes | `bootstrap/assembly/codegen_x64.asm`, `pe_writer.asm` |
| Platform/Runtime (`runtime/*`) | Startup entry stub, OS I/O, allocators, panic handler | Yes | Inline minimal Win64 stub (no separate runtime DLL or CRT) |
| CLI & Driver | Parse flags, orchestrate stages, emit diagnostics & optional dumps | Minimal (file/console I/O) | `bootstrap/assembly/main.asm`, `win32.asm`, `diag.asm` |

## 2. Why Direct Executable Emission in `v0.0.1`?

Because no external assembler (`nasm`/`fasm`/`ml64`) or linker (`link.exe`/`ld`) is installed on the initial Windows host — and because AVON refuses to depend on LLVM/Zig/MSVC — the Stage 1 compiler emits a complete, spec-compliant **PE32+ executable directly from memory** importing only `kernel32.dll`. This proves true end-to-end ownership of code generation and binary formatting on day one.

When multi-file compilation arrives (`v0.1.0`), `codegen` will emit relocatable object files (COFF on Windows, ELF on Linux, Mach-O on macOS) and pass them to AVON's native linker (`compiler/linker/`).

## 3. Repository Mapping

- `bootstrap/stage0/` — Temporary minimal host assembler (`asm64.py`) translating Intel x86-64 `.asm` -> `av.exe`. Contains zero `.av` logic.
- `bootstrap/assembly/` — **Actual working Stage 1 AVON compiler** written in Intel x86-64 assembly.
- `compiler/` — Interface specifications and future Stage 3 self-hosted AVON compiler modules.
- `runtime/`, `std/`, `targets/` — Layered runtime, stdlib, and platform ABI specs/implementations.
- `tests/` — Automated verification per pipeline layer.
- `build/` — All generated artifacts (never scattered outside `the repository root`).

## 4. Non-Negotiable Constraints

1. Zero LLVM (neither directly nor transitively through tools like `zig` or `clang`).
2. Zero external runtime or VM in compiled `.av` executables.
3. Zero hidden transpilation to C, Python, JavaScript, or Rust.
4. Deterministic builds: compiling the same `.av` input with the same `av.exe` produces byte-identical `.exe` output (PE `TimeDateStamp` is fixed to `0`).
