# AVON Type System Specification

**Status:** Implemented for `v0.3.0` in canonical self-hosted `build\compiler\av.exe` (all signed/unsigned/platform integers, `f32`/`f64`, `bool`, `char`, `str`, `void`, arrays `[T; N]`, slices `[T]`, structs, enums, tuples, `Option<T>`, `Result<T, E>`, `Box<T>`, `Vec<T>`/`Vector<T>`, `&T`, `&mut T`, `impl` methods & `Self`, and compile-time monomorphized user-defined generics `struct Name<T>`, `enum Name<T>`, `fn f<T>`, `impl<T> Name<T>`). Trait bounds are `v0.4.0+`.

---

## 1. Primitive Types

| Category | Types | Size (Windows x86-64) | Align | Notes |
| --- | --- | --- | --- | --- |
| Signed integers | `i8`, `i16`, `i32`, `i64` | 1, 2, 4, 8 bytes | = size | Two's complement |
| Unsigned integers | `u8`, `u16`, `u32`, `u64` | 1, 2, 4, 8 bytes | = size | Unsigned binary |
| Platform integers | `isize`, `usize` | 8 bytes (64-bit) | 8 | Distinct nominal width from `i64`/`u64` |
| Floating point | `f32`, `f64` | 4, 8 bytes | = size | IEEE-754 binary32 / binary64 (`[planned — Stage 2 / v0.0.6+]`) |
| Boolean | `bool` | 1 byte | 1 | Values `false` (`0`), `true` (`1`) |
| Character | `char` | 4 bytes | 4 | Unicode scalar value (`U+0000..U+D7FF`, `U+E000..U+10FFFF`) |
| String view | `str` | 16 bytes | 8 | Immutable UTF-8 fat pointer `{ ptr: ptr<u8>, len: usize }` (not NUL-terminated) |
| Void | `void` | 0 bytes | 1 | Canonical unit / no-value return type (replaces `()`) |

---

## 2. Literals & Default Typing

- **Integer literal** (e.g., `42`, `0xFF`, `0b1010`, `1_000`):
  - If constrained by an expected type (annotation, parameter, return, assignment target, or binary peer), checked against that type's exact range at compile time (`E024` out-of-range).
  - If unconstrained, defaults to `i32` when it fits in `[-2147483648, 2147483647]` (note: negative unary `-2147483648` handled as a literal edge case in `v0.0.3`), otherwise compile-time error asking for an explicit annotation (e.g., `: i64` or `: u64`) `[v0.0.2]`.
- **Float literal** (e.g., `3.14`): defaults to `f64`; constrained by `: f32` if annotated `[planned]`.
- **Boolean literal:** `true`, `false` -> `bool`.
- **Char literal:** `'a'`, `'\n'`, `'\0'` -> `char` (ASCII fast path in `v0.0.2`; full UTF-8 scalar decoding in `v0.0.6`).
- **String literal:** `"Hello"` -> `str` (static `.rdata` UTF-8 bytes + length).

---

## 3. Type Inference & Compatibility

- Local type inference inspects initializer expressions (`let x = 20` -> `i32`) and bidirectional expected types (`let b: u8 = 200` -> `u8`).
- Conflicting or ambiguous types emit a compile-time error (`E021`).
- **No implicit conversion** between `bool`, `char`, `str`, and numbers.

### 3.1 Safe Lossless Widening (Approved Rule)
Implicit widening is allowed **strictly** within the same signedness when no information can ever be lost:
- Signed: `i8 -> i16 -> i32 -> i64`
- Unsigned: `u8 -> u16 -> u32 -> u64`
- Floating point: `f32 -> f64` `[planned]`

All other conversions **require explicit `as`** (checked/documented):
- Signed <-> unsigned (e.g., `i32 as u32`)
- Narrowing (e.g., `i64 as i32`)
- Integer <-> float
- `isize` / `usize` <-> fixed-width integers (preserves future 32-bit portability)
- `char` <-> `u32` / `u8`

---

## 4. Integer Overflow Policy (Approved Rule)

- **Checked overflow by default in BOTH Debug and Release builds.**
  - Constant expressions that overflow fail at compile time.
  - Runtime arithmetic (`+`, `-`, `*`, division by zero `/ 0` or `% 0`, `INT_MIN / -1`) checks CPU overflow flags / divisor and traps cleanly with a diagnostic message on stderr and non-zero exit code (`E_RUNTIME` exit code `101`).
- Explicit opt-out intrinsics (`wrapping_add`, `saturating_add`, `checked_add`, etc.) are planned for `v0.0.3` / `std.math`.

---

## 5. Mutability, Scope & Shadowing

- `let name = expr` — immutable binding; reassignment produces `E020`.
- `mut name = expr` — mutable binding; reassignment allowed only with a compatible type.
- **Same-block re-declaration** of an existing name is a **compile-time error** (`E022`) to prevent beginner typos (e.g., writing `let score = 20` instead of `score = 20`).
- **Inner-scope shadowing** (declaring the same name inside a nested block, `if`, `while`, `for`) **is allowed** and hides the outer binding until the inner block ends, without mutating the outer variable.
- Reading an undeclared identifier produces `E023`.

---

## 6. Function Typing `[v0.0.5]`

- Explicit parameter types and explicit return type (`fn add(a: i32, b: i32) -> i32`).
- Omitting `-> T` defaults unambiguously to `-> void`.
- Every control-flow path in a non-`void` function must execute `return <expr>`.
- Arguments are type-checked at call sites using the same exact/widening rules as bindings.
- `main()` accepts `fn main()` (implicit `void`, exit code `0`) in `v0.0.1`–`v0.0.5`; `fn main() -> i32` planned later.

---

## 7. Compound Types `[planned — v0.0.6 / v0.0.7]`

- Fixed-size array: `[T; N]` (value/copy if `T` is `Copy`; bounds-checked indexing).
- Slice: `[T]` (borrowed fat pointer `{ ptr, len }`; bounds-checked).
- Tuple: `(A, B, ...)` (structural product type).
- Struct: nominal record (`struct User { name: str, age: i32 }`).
- Enum: nominal tagged union (`enum Status { Ok, Error(str) }`).
- `Option<T>`, `Result<T, E>`: generic tagged unions (`Some`/`None`, `Ok`/`Error`).
