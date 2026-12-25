# AVON Language Specification

**Status:** `v0.2.0` implemented & verified in canonical self-hosted `D:\AVON\build\compiler\av.exe` (`212/212` tests); post-`v0.2.0` items (`[v0.3.0+]` / `[planned]`) clearly marked.
**Extension:** `.av` | **Encoding:** UTF-8 (LF `\n` and CRLF `\r\n` both accepted)
**Slogan:** *"Simple to write. Fast to run. Powerful when needed."*

> Every rule carries a status tag: **`[v0.0.1]`** (implemented and tested by the Stage 1 compiler) or **`[planned]`** (specified for future milestones; NOT yet accepted by `av.exe`).

---

## 1. Design Goals & Principles

- **Simple surface, native core:** Clean, readable syntax with minimal boilerplate that compiles ahead-of-time to native machine code.
- **Static typing with local inference:** Catch type errors at compile time without requiring redundant annotations.
- **No hidden runtime overhead:** Zero mandatory GC, VM, or exception unwinding machinery.
- **Explicit low-level escape hatches:** Memory-unsafe operations live strictly inside `unsafe { ... }` blocks `[planned]`.
- **Single unambiguous rule:** Where two syntaxes could collide, AVON selects one canonical form.

---

## 2. Lexical Structure

### 2.1 Source Encoding & Line Endings `[v0.0.1]`
- Source files use the `.av` extension and UTF-8 encoding.
- Both LF (`\n`) and CRLF (`\r\n`) are valid line endings and normalize to a single logical newline for diagnostics and statement termination.
- Whitespace (`' '`, `'\t'`, `'\r'`, `'\n'`) separates tokens.

### 2.2 Comments `[v0.0.1]`
- Single-line comments: `// ...` until end of line or EOF.
- Block comments: `/* ... */` (non-nesting in `v0.0.1`; nesting `/* /* */ */` `[planned]` for `v0.1.0`).

### 2.3 Keywords
- **`[v0.0.1]` active:** `fn`
- **`[v0.0.2]` planned next:** `let`, `mut`, `true`, `false`, `i8`, `i16`, `i32`, `i64`, `u8`, `u16`, `u32`, `u64`, `isize`, `usize`, `bool`, `char`, `str`, `void`
- **`[planned]` reserved:** `if`, `else`, `for`, `in`, `while`, `loop`, `break`, `continue`, `return`, `struct`, `enum`, `match`, `as`, `unsafe`, `pub`, `import`, `const`, `type`, `trait`, `impl`, `ref`, `ptr`, `self`, `Self`, `extern`, `f32`, `f64`, `where`

### 2.4 Built-in Functions
- **`[v0.0.1]`:** `print(value: str)` — writes the UTF-8 bytes of `value` followed by a single newline (`\n`) to standard output (Windows `STD_OUTPUT_HANDLE`). Note: `print` is reserved as a compiler intrinsic in `v0.0.1` and will move to the `std.io` prelude in `v0.3.0` while preserving identical semantics. Raw output without a trailing newline will be `std.io.write(...)` `[planned]`.

### 2.5 Identifiers `[v0.0.1]`
```text
ident := [A-Za-z_][A-Za-z0-9_]*
```
Case-sensitive. Unicode identifiers are not supported in `v0.0.1` (and remain out of scope until post-`v1.0` review to prevent homoglyph spoofing).

### 2.6 String Literals `[v0.0.1]`
- Delimited by double quotes `"..."`.
- Raw multiline strings (`"""..."""` or `r"..."`) are `[planned]`.
- Supported escape sequences `[v0.0.1]`:
  - `\n` -> LF (`0x0A`)
  - `\r` -> CR (`0x0D`)
  - `\t` -> HT (`0x09`)
  - `\\` -> backslash (`0x5C`)
  - `\"` -> double quote (`0x22`)
  - `\0` -> NUL (`0x00`)
- Unrecognized escape sequences produce diagnostic `E003`.
- Unterminated string literals (reaching unescaped raw newline or EOF) produce diagnostic `E002`.

### 2.7 Delimiters & Punctuation `[v0.0.1]`
- Active: `(`, `)`, `{`, `}`, `;`
- `[planned]`: `,`, `:`, `->`, `..`, `..=`, `.`, `[`, `]`, `<`, `>`, `+`, `-`, `*`, `/`, `%`, `=`, `==`, `!=`, `<=`, `>=`, `&&`, `||`, `!`, `&`, `|`, `^`, `~`, `<<`, `>>`, `?`

---

## 3. Program Structure & Entry Point

### 3.1 Top-Level Items
- **`[v0.0.1]`:** A compilation unit consists of one or more `fn` declarations; in `v0.0.1`, exactly one `fn main()` declaration with zero parameters and no return type annotation is accepted.
- **`[planned]`:** Modules (`import`), `struct`, `enum`, `const`, `type`, and arbitrary user-defined functions.

### 3.2 `main()` Semantics
- **`[v0.0.1]`:**
  - Signature must be `fn main() { ... }`.
  - Executes statements sequentially from top to bottom.
  - Exits cleanly with OS process exit code `0`.
  - Duplicate `main` declarations produce `E011`.
  - Missing `main` declaration produces `E010`.
- **`[planned]`:** `fn main() -> i32` and `fn main() -> Result<(), E>` will be permitted once return types and `Result` land.

### 3.3 Statement Termination `[v0.0.1]`
No semicolons are required. Statements are separated by newlines or optional `;`. Multiple statements on a single line separated by `;` (e.g., `print("a"); print("b")`) are allowed; two statements on the same line without `;` produce a syntax error (`E007`).

---

## 4. Resolved Design Decisions (Resolving Proposed-Syntax Ambiguities)

| Topic | Decision | Rationale |
| --- | --- | --- |
| Immutable vs. mutable binding | Standalone `let x = 1` (immutable) and `mut y = 2` (mutable). Do NOT write `let mut`. | Matches prompt examples, reduces keyword clutter, makes mutability visually distinct in column 0. |
| `print()` newline | `print(x)` appends `\n`. Non-newline output uses `std.io.write(x)` `[planned]`. | Matches `print("Hello, World!")`, `print("Adult")`, and `for i in 0..10 { print(i) }`. |
| Semicolons | Optional; newlines terminate simple statements. Inside `()`, `[]`, `{}`, newlines continue expressions when unbalanced. | Clean zero-boilerplate feel while remaining unambiguous for an LL(1)/recursive-descent parser. |
| String representation | Immutable UTF-8 fat pointer `{ ptr: ptr<u8>, len: u64 }` (64-bit targets). Not NUL-terminated. | O(1) length, embedded `\0` safe, sliceable with zero copy. Explicit C-string conversion at FFI boundaries. |
| Range operator | `a..b` is half-open `[a, b)`; `a..=b` is inclusive `[a, b]`. | Matches zero-indexed loop expectation (`for i in 0..10` prints `0` through `9`). |
| Numeric literal defaults | Unsuffixed integers default to `i32` if fitting in `i32` (bi-directionally inferred from expected type). Unsuffixed floats default to `f64`. | Matches `fn add(a: i32, b: i32)` ergonomics and IEEE-754 precision default. |
| Implicit conversions | Bidirectional literal inference + **strictly lossless same-signedness widening** (`i8->i16->i32->i64`, `u8->u16->u32->u64`, `f32->f64`). Narrowing, signed<->unsigned, int<->float, and `isize`/`usize` require explicit `as`. | Prevents silent truncation/sign bugs while keeping clean arithmetic ergonomics. |
| Integer overflow | **Checked trap in BOTH Debug and Release builds by default** (exit code `101` with stderr diagnostic). Explicit `wrapping_*`, `saturating_*`, `checked_*` opt-outs planned. | Never silently wraps or corrupts in release builds. |
| Unit / void type | Canonical keyword `void` (replaces `()`). | Clearer for beginners; single unambiguous representation. |
| Import keyword | `import std.io` (replaces reserved `use`/`mod`). | Consistent, readable module syntax. |
| `Result` constructors | `Ok(value)` and `Error(value)`. | Clearer error naming than abbreviated `Err`. |
| Shadowing | Same-block re-declaration forbidden (`E022`); inner lexical-scope shadowing allowed. | Catches beginner typos while keeping scoped shadowing ergonomic. |
| Nullability | **No implicit `null`.** Absence is represented via `Option<T>` (`Some(v)` / `None`). Raw `ptr<T>` may be null only inside `unsafe` code. | Eliminates null-dereference bugs in safe AVON. |
| Error handling | Explicit `Result<T, E>` return values with propagation operator `?` `[planned]`. No hidden exceptions. | Keeps control flow visible and binary size/runtime minimal. |
| Struct fields | Fields separated by `,` or newline; trailing comma permitted. | Clean formatting in both single-line and multi-line declarations. |

---

## 5. Type System `[planned — v0.0.2 to v0.1.0]`

### 5.1 Primitive Scalar Types
| Category | Types | Size / Representation |
| --- | --- | --- |
| Signed integers | `i8`, `i16`, `i32`, `i64` | 1, 2, 4, 8 bytes, two's complement |
| Unsigned integers | `u8`, `u16`, `u32`, `u64` | 1, 2, 4, 8 bytes |
| Platform integers | `isize`, `usize` | 8 bytes on x86-64 (distinct nominal width; explicit `as` to/from fixed widths) |
| Floating point | `f32`, `f64` | IEEE-754 binary32 / binary64 (`[planned — Stage 2]`) |
| Boolean | `bool` | 1 byte (`0` = `false`, `1` = `true`) |
| Character | `char` | 4 bytes, Unicode scalar value (`U+0000`..`U+D7FF`, `U+E000`..`U+10FFFF`) |
| Void | `void` | Zero-sized type (canonical no-value / implicit return type of `fn f()`) |
| String view | `str` | Fat pointer `{ ptr: ptr<u8>, len: usize }`, valid UTF-8 (immutable, non-allocating) |

### 5.2 Compound & Special Types `[planned]`
- Fixed-size arrays: `[T; N]`
- Borrowed slices: `[T]` (fat pointer `{ ptr, len }`)
- Records: `struct Name { field: Type, ... }`
- Tagged unions: `enum Name { Variant, Tuple(T), Record { x: T } }`
- Raw pointers (for `unsafe` / FFI): `ptr<T>`, `ptr<mut T>`
- Borrows (safe references): `ref T`, `ref mut T` (or `&T` / `&mut T` — finalized before `v0.2.0`; canonical proposal is `ref T` / `ref mut T` to keep syntax distinct from bitwise `&` and Rust)
- Core algebraic types: `Option<T>`, `Result<T, E>`

### 5.3 Type Compatibility Rules `[planned]`
- Types are **nominally** typed for `struct` and `enum`, **structurally** typed for tuples, arrays, slices, and function signatures.
- No implicit subtyping between distinct numeric types.
- Local type inference resolves unconstrained `let` / `mut` bindings from initializer expressions and expected call/return types; ambiguous types produce a compile-time error.

See [TYPE_SYSTEM.md](TYPE_SYSTEM.md), [ERROR_HANDLING.md](ERROR_HANDLING.md), [MODULES.md](MODULES.md), [STANDARD_LIBRARY.md](STANDARD_LIBRARY.md), and [BUILD_SYSTEM.md](BUILD_SYSTEM.md) for the complete approved `v0.1.0` rules.

---

## 6. Diagnostics Contract (`v0.0.1` + `v0.0.2+`)

`v0.0.1` emits single-line `error[E0xx]: <msg> at line <L>, col <C>`.
Starting in `v0.0.2`, diagnostics keep the `error[E0xx]:` header and add source excerpts (`--> file:L:C`, line gutter, `^^^^`, and optional `= note:`).

### `v0.0.1` Error Codes

| Code | Meaning |
| --- | --- |
| `E001` | Invalid command-line arguments or missing/invalid `.av` input extension |
| `E002` | Unterminated string literal |
| `E003` | Invalid escape sequence in string literal |
| `E004` | Unexpected character in source file |
| `E005` | Expected `fn` declaration at top level |
| `E006` | Expected identifier or expected delimiter (`(`, `)`, `{`, `}`) |
| `E007` | Unexpected token / invalid statement (or missing newline/`;` between statements) |
| `E008` | Expected string literal argument in `print(...)` (`v0.0.1` restriction) |
| `E009` | Unable to read input file or write output executable |
| `E010` | Missing `fn main()` entry point |
| `E011` | Duplicate `fn main()` declaration or unsupported function name in `v0.0.1` |
| `E012` | Unknown function/built-in call (only `print` exists in `v0.0.1`) |
| `E013` | Internal compiler buffer capacity exceeded (source, tokens, AST, string pool, IR, or code buffer) |
| `E014` | Unterminated block comment `/* ...` |

Exit code is `0` on success and non-zero (`1`) on any error.
