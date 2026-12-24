# Changelog

All notable changes to Project AVON are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versioning follows [docs/VERSIONING.md](docs/VERSIONING.md).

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
- Established single project root repository layout under `D:\AVON`.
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
