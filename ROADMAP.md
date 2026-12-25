# AVON Roadmap

Versions are engineering milestones governed by passable acceptance criteria, not artificial calendar deadlines. A version is released only when all of its acceptance criteria pass.

| Version | Milestone | Status | Key Acceptance Criteria |
| --- | --- | --- | --- |
| **v0.0.1** | First Light — Native Hello World | **Completed** | Assembly Stage 1 compiler `av.exe`; `.av` recognition; lexer, parser, AST, semantic check, A-IR, optimizer (string dedup), x86-64 machine-code generator, PE32+ executable writer; `fn main() { print("Hello, World!") }` compiles to native `.exe` and prints `Hello, World!`; automated test suite passes. |
| **v0.0.2** | Variables & Primitive Types | **Completed** | `VirtualAlloc` compiler arenas, multi-line source-excerpt diagnostics, `let`/`mut`, integer/bool/char/str literals, `i8..i64`, `u8..u64`, `isize`, `usize`, `bool`, `char`, `str`, `void`, bidirectional literal inference, lossless same-signedness widening, same-block redecl check, stack locals, printing primitive values (`53/53` tests passing). |
| **v0.0.3** | Arithmetic & Expressions | **Completed** | `+ - * / %`, comparisons, `&& || !` short-circuiting, precedence, explicit casts (`as`), **checked overflow in Debug & Release** (exit `101`), constant folding A-IR pass (`81/81` tests passing). |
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
| **v0.5.0** | Traits, Networking & Concurrency | **Next** | Trait/interface bounds, `Arena`/`Rc<T>`/`unsafe`, `std.net`, `std.http`, `std.thread`, `std.sync`, audited OS-backed `std.crypto`. |
| **v0.7.0** | Cross-Platform Toolchain | Planned | Linux x86-64 (ELF), ARM64, macOS Mach-O, Android ARM64 `.so`, LSP server. |
| **v0.9.0** | Full Fixpoint Self-Hosting | Planned | Verified reproducible fixpoint (`SHA256(av_n) == SHA256(av_{n+1})`) with zero foreign bootstrap tools. |
| **v1.0.0** | Stable Language Release | Planned | Frozen v1 language specification, backward-compatibility guarantee, platform CI matrix, audited stdlib & runtime. |

## Bootstrap Stage Alignment

- **Stage 0 (Current):** Minimal temporary Intel x86-64 assembler (`bootstrap/stage0/asm64.py`) — replaces absent `nasm`/`fasm`/`ml64` on the Windows host. Contains zero `.av` logic.
- **Stage 1 (Current -> `v0.0.5`):** Compact `av1` seed compiler in Intel x86-64 assembly (`bootstrap/assembly/`). Produces native Windows x86-64 PE32+ executables directly.
- **Stage 2 (Pivot after `v0.0.5`):** Rewrite compiler in AVON itself (`av2`), compile with `av1`, then build `v0.0.6`–`v0.1.0` directly in AVON.
- **Stage 3/4/5:** Full feature compiler self-compiles cleanly with verified reproducible SHA-256 fixpoint.
