# AVON Language Specification (`v2.0.0` — Stable Platform Specification)

**Status:** **Stable `v2.0.0` Platform Specification** — implemented and verified in the 21-module pure-AVON self-hosted compiler (`build/compiler/av.exe`, Linux x64 `av`, Linux ARM64 `av`, **7 native targets**, **24 pure-AVON stdlib modules**, and **425+ automated tests** across Stage 3 + Stage 1).
**Extension:** `.av` | **Encoding:** UTF-8 (LF `\n` and CRLF `\r\n`)
**Slogan:** *"Simple to write. Fast to run. Powerful when needed."*

---

## 1. v2.0.0 Stability, Compatibility & Permanent Design Rules

Starting with `v2.0.0`, AVON guarantees stability across the core language, type system, ownership/borrowing rules, error-handling semantics, and 24-module standard library:
- Valid `v1.x` and `v2.0.0` AVON programs remain supported across `v2.x` minor and patch releases.
- Future breaking syntax changes (if ever introduced) will be gated behind opt-in language editions.
- **Permanent design commitments:** zero LLVM, zero CRT/libc runtime dependency, zero mandatory runtime (`--freestanding`), checked integer overflow traps by default, reproducible self-hosting, **no `try`/`catch` exceptions**, **no class inheritance**, **no language-level `Any` or runtime reflection**, and **no tracing GC / JIT / built-in AI/ML frameworks**.

---

## 2. Lexical Structure

- **Source Files:** `.av`, UTF-8 encoded, LF or CRLF line endings.
- **Comments:** Line comments `// ...`, doc comments `/// ...` (extracted by `av doc`), and **nested block comments** `/* outer /* inner */ outer */` (`E014` if unclosed).
- **Statement Termination:** Semicolons are optional. Newlines terminate statements; `;` separates multiple statements on one line.
- **Active Keywords:** `fn`, `let`, `mut`, `if`, `else`, `while`, `loop`, `for`, `in`, `break`, `continue`, `return`, `struct`, `enum`, `match`, `trait`, `impl`, `const`, `type`, `unsafe`, `extern`, `pub`, `import`, `as`, `true`, `false`, `self`, `Self`, `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`.
- **String & Char Literals:**
  - Double-quoted UTF-8 strings `"..."` with escapes `\n`, `\r`, `\t`, `\\`, `\"`, `\'`, `\0`, `\xHH`, and `\u{...}` (1–6 hex digits UTF-8 encoded; surrogates/overflow rejected with `E003`; `E002` unterminated).
  - Raw strings `r"..."` (no escape processing; preserves raw bytes and newlines).
  - Multi-line strings `"""..."""` (full escape processing; normalizes `CRLF`/`CR` to `LF`).
  - Interpolated format strings `f"Hello {name}, x={x + 1}"` (`{{` / `}}` literal braces; `E105` unformattable type or unmatched brace).
  - Single-quoted Unicode scalar character literals `'A'`, `'\n'`, `'\x41'`, `'\u{0059}'`.
- **Compound Assignment (`v1.8.1+`):** `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=` (statement-level, non-chainable, desugared to `lhs = lhs <op> (rhs)` with full `E020`/borrow/bounds/overflow checks).
- **Numeric Literals:** Decimal (`42`, `1_000_000`), hex (`0xFF`), binary (`0b1010`), floating-point (`3.14`), optional type suffixes (`42u8`, `100i64`, `2.5f32`). Unsuffixed integers default to `i32` (with bidirectional inference); unsuffixed floats default to `f64`.

---

## 3. Bindings, Mutability & Scoping

- `let x = 10` declares an **immutable** binding (reassignment is a compile-time error `E020`).
- `mut y = 20` declares a **mutable** binding.
- `const MAX: i64 = 1024` declares a compile-time constant (top-level or local, `pub const` supported, `E104` non-constant initializer).
- `type Alias = TargetType` declares a type alias (`pub type` supported).
- **Scoping:** Same-block re-declaration is forbidden (`E022`); inner lexical-scope shadowing is permitted.

---

## 4. Type System

### 4.1 Primitive Types
| Category | Types | Representation |
| --- | --- | --- |
| Signed integers | `i8`, `i16`, `i32`, `i64` | Two's complement (1, 2, 4, 8 bytes) |
| Unsigned integers | `u8`, `u16`, `u32`, `u64` | Unsigned (1, 2, 4, 8 bytes) |
| Platform integers | `isize`, `usize` | Pointer-width (8 bytes on 64-bit targets; distinct nominal types) |
| Floating point | `f32`, `f64` | IEEE-754 binary32 / binary64 |
| Boolean | `bool` | `true` / `false` (no truthy/falsy coercions; `E041`) |
| Character | `char` | 4-byte Unicode scalar value |
| String slice | `str` | Fat pointer `{ ptr: *const u8, len: usize }`, UTF-8, O(1) `.len()`, embedded `\0` safe |
| Unit / void | `void` | Zero-sized type (default return type of `fn f()`) |

### 4.2 Implicit Conversions & Overflow
- **Implicit widening:** Strictly lossless same-signedness widening (`i8->i16->i32->i64`, `u8->u16->u32->u64`, `f32->f64`). All narrowing, signed/unsigned, int/float, and `isize`/`usize` conversions require explicit `as` (`E021`, `E028`).
- **Checked Integer Overflow:** Integer `+`, `-`, `*`, unary `-`, and `INT_MIN / -1` are **overflow-checked in both Debug and `--release` builds** and trap with process exit code `101` and a stderr diagnostic. Division/modulo by zero also traps (`101`).

### 4.3 Compound, Generic & Reference Types
- **Arrays & Slices:** Fixed arrays `[T; N]` (`[v; N]` repeat literal), slices `[T]` (`[T; N]` coerces to `[T]`), bounds-checked indexing (`101` trap on OOB), slicing `a[lo..hi]`.
- **Tuples:** `(T1, T2, ...)` with `.0`, `.1` field access.
- **Structs & Enums:** `struct Name { field: T }`, unit & payload `enum Name { A, B(T) }`, `impl Name { ... }` methods & associated functions (`self`, `&self`, `&mut self`, `Self`).
- **Generics & Traits:** Monomorphized `struct Name<T>`, `enum Name<T>`, `fn f<T>(...)`, `impl<T> Name<T>`, `trait Name { ... }` (with default methods), `impl Trait for Type`, and trait bounds `<T: A + B>` (`E100`–`E103`).
- **Function Pointers & Lambdas:** First-class `fn(A, B) -> R` function pointers and non-capturing lambdas `|x: i64| x * 2` (`E112` on capture attempt).
- **References & Raw Pointers:** Safe `&T` and `&mut T` references; raw `*const T` and `*mut T` pointers (dereference & `unsafe fn` calls require `unsafe { ... }` or `unsafe fn`; `E110`).

---

## 5. Control Flow & Pattern Matching

- `if cond { ... } else if cond2 { ... } else { ... }` (`cond` must be `bool`, `E041`).
- `while cond { ... }`, `loop { ... }`, `for i in a..b { ... }` (exclusive), `for i in a..=b { ... }` (inclusive, overflow-safe at `MAX`), `for x in arr_or_vec { ... }`, `break`, `continue` (`E040` outside loop).
- Exhaustive `match expr { Pattern => body, ... }` as both statement and expression (supports enum variants with payload bindings, integer/bool/char literals, `_` wildcard).

---

## 6. Memory Management, Ownership, Borrowing & `Drop`

- **Hybrid Model (Zero Tracing GC):** Stack allocation by default + explicit heap ownership via `Box<T>`, `Vec<T>`, `Arena`, and `Rc<T>`.
- **Move Semantics:** Owned heap types (`Box<T>`, `Vec<T>`, structs containing owned fields or implementing `Drop`) move on assignment/pass (`E080` use-after-move). Primitives and plain value structs copy.
- **Lexical Borrowing & Lifetimes (`E090`–`E095`):** Either multiple immutable `&T` borrows or a single exclusive `&mut T` borrow; no mutation while borrowed; no returning references to locals (dangling-reference prevention).
- **Deterministic RAII (`Drop`):** `impl Drop for T { fn drop(&mut self) { ... } }` runs deterministically in LIFO scope order with move-safe runtime drop flags (used by `Box<T>`, `Vec<T>`, `Arena`, `Rc<T>`, `TcpStream`, `TcpListener`, `UdpSocket`, `MutexGuard<T>`, `JoinHandle`).
- **Unsafe Escape Hatch:** `unsafe { ... }` (block & expression form) and `unsafe fn` explicitly isolate raw-pointer dereferences (`*p`, `*p = v`) and low-level intrinsics (`E110`, `E094`).

---

## 7. Error Handling

- **No Implicit `null` and No Hidden Exceptions.**
- **`Option<T>`:** `Some(v)` / `None` with `.is_some()`, `.is_none()`, `.unwrap()`.
- **`Result<T, E>`:** `Ok(v)` / `Error(e)` with `.is_ok()`, `.is_err()`, `.unwrap()`, and `?` early-return propagation.
- **Unrecoverable Traps:** `panic("msg")`, `assert(cond)`, integer overflow, division by zero, array/slice OOB, `unwrap()` on `None`/`Error`, and OOM exit cleanly with code `101` and a source-mapped stderr message (`runtime panic: <kind> at <file>:<line>:<col>` on hosted x86-64/ARM64; minimal trap in `--freestanding`).

---

## 8. Modules, Packages, Targets & Diagnostics

- **Modules & Lockfile:** `import std.math`, `import helpers`, `import dep_name` (resolved via `av.toml` `[dependencies]` / `[target.<triple>]` / `[profile.<name>]` with FIPS 180-4 SHA-256 pinned `av.lock`); `pub` controls visibility (`E087`–`E089`).
- **Targets & Freestanding (`--freestanding`):** `windows-x64`, `linux-x64`, `linux-arm64` (Pi GPIO/I2C/SPI/UART APIs CI-tested; physical hardware pending), `macos-arm64`, `android-arm64` (`.so`, `aarch64` glibc `dlopen`-verified; Android Bionic emulator/device pending), `thumbv7m-none-eabi` (ELF32/raw `.bin`, QEMU `lm3s6965evb`-verified; physical silicon pending), and `wasm32` (Wasm 1.0 MVP, live Node.js `v24` CI; no WASI, no `call_indirect`, bump allocator without `free`). Compile-time target constants: `TARGET_OS`, `TARGET_ARCH`, `TARGET_FREESTANDING`, `TARGET_PTR_BITS`, `TARGET_OS_ID`.
- **C ABI / FFI & Struct Layout:** `extern "C" "<library>" { ... }` (Win64 dynamic thunks, `E114` guard on static non-Windows targets) and `extern "C" fn` exports. **Struct memory layout:** AVON currently lays out every scalar struct field at an **8-byte slot stride** (`0, 8, 16, ...`). Structs composed of 64-bit scalars (`i64`, `u64`, `f64`, pointers) and nested 64-bit structs match Clang byte-for-byte (`tools/test/c_abi_parity.py`, 8/8 verified). Structs containing sub-64-bit fields (`i8`, `i16`, `i32`, `u8`, `u16`, `u32`, `f32`, `bool`) do **not** match packed C struct offsets until `#[repr(C)]` is implemented; pass 64-bit fields or explicit byte buffers across C FFI boundaries.
- **Diagnostics (`E001`–`E115`, `W001`–`W003`):** Structured compiler errors and warnings (`--deny-warnings`) with error code, file:line:col, source excerpt, caret highlight, and explanatory notes.
- **Match Guards & Or-Patterns:** `match` supports `|` or-patterns and `if` guards with sound exhaustiveness checking.
