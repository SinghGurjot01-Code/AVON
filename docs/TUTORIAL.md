# AVON v0.1.0 Tutorial — Getting Started

**Simple to write. Fast to run. Powerful when needed.**

AVON compiles directly to standalone native Windows x86-64 PE32+ executables (`kernel32.dll` only, zero LLVM, zero CRT) using its own self-hosted compiler (`build\compiler\av.exe`).

---

## 1. Hello World

```avon
fn main() {
    print("Hello, World!")
}
```

Run it immediately or build a standalone `.exe`:

```powershell
build\compiler\av.exe run examples\hello_world\hello.av
build\compiler\av.exe build examples\hello_world\hello.av -o hello.exe
.\hello.exe
```

---

## 2. Variables, Types & Checked Arithmetic

- `let` declares an immutable binding; `mut` declares a mutable binding.
- Primitives: `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`.
- Lossless same-signedness widening (`i8 -> i64`, `u8 -> u64`, `f32 -> f64`) is implicit; all other conversions use explicit `as`.
- Integer overflow and division by zero trap cleanly with exit code `101` in both default and `--release` builds.

```avon
fn main() {
    let name = "AVON"
    mut score: i32 = 100
    score = score + 50
    let ratio: f64 = 3.14
    let mask = (0xFF & 0x0F) << 4
    print(name)
    print(score)
    print(ratio)
    print(mask)
}
```

---

## 3. Control Flow & Functions

Conditions must be strictly `bool`. Loops support `while`, `loop`, `for i in a..b` (exclusive), `for i in a..=b` (inclusive, overflow-safe at `MAX`), and `for x in arr`.

```avon
fn fib(n: i32) -> i32 {
    if n <= 1 { return n }
    return fib(n - 1) + fib(n - 2)
}

fn main() {
    for i in 0..6 {
        print(fib(i))
    }
}
```

---

## 4. Strings, Arrays & Slices

- `str` is a zero-allocation `{ ptr, len }` view supporting `==`, `!=`, `.len()`, `.byte_at(i)`, `.slice(start, end)`, `.starts_with()`, `.ends_with()`, `.contains()`.
- Concatenation is explicit via `str_concat(a, b)` (never hidden behind `+`).
- Fixed arrays `[T; N]` and repeat literals `[0; 4]` coerce implicitly to slices `[T]`, with hardware bounds checks trapping to exit `101`.

---

## 5. Structs, Enums, Tuples & Pattern Matching

```avon
struct Point { x: i32, y: i32 }

enum Shape {
    Empty,
    Circle(f64),
    Rect(i32, i32),
}

fn area(s: Shape) -> f64 {
    return match s {
        Shape::Empty => 0.0,
        Shape::Circle(r) => 3.14159 * r * r,
        Shape::Rect(w, h) => (w * h) as f64,
    }
}
```

---

## 6. Error Handling (`Option`, `Result`, `?`) & Owned Heap (`Box<T>`)

```avon
fn divide(a: f64, b: f64) -> Result<f64, str> {
    if b == 0.0 { return Error("cannot divide by zero") }
    return Ok(a / b)
}

fn scaled_div(a: f64, b: f64) -> Result<f64, str> {
    let q = divide(a, b)?
    return Ok(q * 10.0)
}
```

`Box::new(val)` allocates on the heap via `VirtualAlloc`, supports `.get()`, `.set(v)` (on `mut`), and `.free()` (`VirtualFree`). Moving or freeing a `Box<T>` makes subsequent reads a compile-time `E080` error.

---

## 7. Modules, Standard Library & `av.toml`

Create `av.toml`:

```toml
[package]
name = "my_app"
version = "0.1.0"
entry = "src/main.av"
```

Import pure-AVON standard library modules (`std.io`, `std.math`, `std.string`, `std.array`) or local files (`import helpers`), marking exported declarations with `pub`.

```powershell
av check
av run
av build --release
av test
av clean
```

---

## 10. `impl` Methods & User-Defined Generics (`v0.3.0`)

Define associated functions and methods on any `struct` or `enum` with `impl`, and parameterize types and functions with `<T, ...>`:

```avon
import std.io
import std.env
import std.time
import std.collections

struct Pair<A, B> {
    first: A,
    second: B,
}

impl<A, B> Pair<A, B> {
    pub fn new(a: A, b: B) -> Self {
        return Self { first: a, second: b }
    }
}

fn identity<T>(x: T) -> T {
    return x
}

fn main() {
    let p = Pair::<str, i32>::new("AVON", 30)
    println(identity(p.first))

    mut st = Stack::<i32>::new()
    st.push(100)
    print(st.pop().unwrap())

    let cwd = current_dir().unwrap()
    let t0 = now_ms()
    sleep_ms(10)
    print(elapsed_ms(t0) >= 0)
}
```

See [examples/basics/generics_impl_env_time.av](../examples/basics/generics_impl_env_time.av) and [editors/vscode/README.md](../editors/vscode/README.md) for VS Code syntax highlighting and snippets.
