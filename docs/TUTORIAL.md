# AVON Tutorial — Getting Started (`v2.2.0`)

**Simple to write. Fast to run. Powerful when needed.**

AVON compiles directly to standalone native executables with **zero LLVM** and **zero CRT/libc** using its own 21-module self-hosted compiler (`av` / `av.exe`), supporting Windows x86-64, Linux x86-64, and Linux ARM64 hosts plus **7 built-in native targets** (`windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `android-arm64`, `thumbv7m-none-eabi`, and `wasm32`).

See [docs/INSTALL.md](INSTALL.md) or [avon.laroft.site/download](https://avon.laroft.site/download) to install `av` first.

---

## 1. Hello World

Create `hello.av`:

```avon
fn main() {
    print("Hello, World!")
}
```

Run it immediately or build a standalone release executable:

```powershell
av run hello.av
av build hello.av -o hello.exe --release
.\hello.exe
```

On Linux:

```bash
av run hello.av
av build hello.av -o hello --release
./hello
```

---

## 2. Variables, Types & Checked Arithmetic

- `let` declares an immutable binding; `mut` declares a mutable binding.
- `const` declares a compile-time constant; `type` declares a type alias.
- Primitives: `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `f32`, `f64`, `bool`, `char`, `str`, `void`.
- Lossless same-signedness widening (`i8 -> i64`, `u8 -> u64`, `f32 -> f64`) is implicit; all other conversions use explicit `as`.
- Integer overflow and division by zero trap cleanly with exit code `101` in **both Debug and `--release` builds**.

```avon
const BONUS: i32 = 50
type Score = i32

fn main() {
    let name = "AVON"
    mut score: Score = 100
    score += BONUS
    let ratio: f64 = 3.14
    let mask = (0xFF & 0x0F) << 4
    let win_path = r"C:\avon\examples"
    let note = """multi-line
  preserved"""
    let hi = "\x41\u{0056}\u{004F}\u{004E}"
    print(name)
    print(score)
    print(ratio)
    print(mask)
    print(win_path)
    print(note)
    print(hi)
}
```

---

## 3. Control Flow & Functions

Conditions must be strictly `bool` (no truthy/falsy conversions). Loops support `while`, `loop`, `for i in a..b` (exclusive), `for i in a..=b` (inclusive, overflow-safe at `MAX`), and `for x in arr`.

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

## 4. Strings, `f"..."` Interpolation, Arrays & Slices

- `str` is a zero-allocation UTF-8 `{ ptr, len }` view supporting `==`, `!=`, `.len()`, `.byte_at(i)`, `.slice(start, end)`, `.starts_with()`, `.ends_with()`, `.contains()`.
- Interpolated format strings `f"Hello {name}, score={score}"` format strings, integers, floats, booleans, and chars cleanly (`{{` / `}}` for literal braces).
- Explicit concatenation uses `str_concat(a, b)` (never hidden behind `+`).
- Fixed arrays `[T; N]` and repeat literals `[0; 4]` coerce implicitly to slices `[T]`, with hardware bounds checks trapping to exit `101`.

```avon
fn main() {
    let nums = [10, 20, 30]
    for n in nums {
        print(f"item = {n}")
    }
}
```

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

## 6. Error Handling (`Option`, `Result`, `?`) & Owned Heap (`Box<T>`, `Vec<T>`)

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

`Box::new(val)` and `Vec::<T>::new()` allocate on the heap with single ownership, compile-time move tracking (`E080`), and deterministic RAII cleanup on scope exit. Use `Box::try_new(val)` for fallible allocation returning `Result<Box<T>, str>`.

---

## 7. Borrowing (`&T`, `&mut T`), `Drop` & `unsafe`

- Shared immutable borrows (`&T`) and exclusive mutable borrows (`&mut T`) are checked at compile time (`E090`–`E095`) to prevent aliasing bugs and dangling references.
- Implement `impl Drop for MyType { fn drop(&mut self) { ... } }` for deterministic scope-exit cleanup.
- Raw pointers (`*const T`, `*mut T`) and low-level dereferences require explicit `unsafe { ... }` blocks or `unsafe fn` (`E110`).

See [examples/basics/borrowing_and_memory.av](../examples/basics/borrowing_and_memory.av) and [examples/basics/drop_fnptr_map_set.av](../examples/basics/drop_fnptr_map_set.av).

---

## 8. `impl` Methods, Generics & Traits

Define methods with `impl`, parameterize types/functions with `<T, ...>`, and constrain generics with `trait` bounds (`<T: Describable>`):

```avon
import std.io
import std.collections

trait Describable {
    fn describe(&self) -> str
}

struct Pair<A, B> {
    first: A,
    second: B,
}

impl<A, B> Pair<A, B> {
    pub fn new(a: A, b: B) -> Self {
        return Self { first: a, second: b }
    }
}

fn main() {
    let p = Pair::<str, i32>::new("AVON", 110)
    println(f"{p.first} {p.second}")

    mut st = Stack::<i32>::new()
    st.push(100)
    print(st.pop().unwrap())
}
```

See [examples/basics/traits_consts_fstrings.av](../examples/basics/traits_consts_fstrings.av) and [examples/basics/generics_impl_env_time.av](../examples/basics/generics_impl_env_time.av).

---

## 9. Projects (`av.toml`), Standard Library & CLI Workflow

Scaffold a new project:

```powershell
av new my_app
av new my_iot --template iot
av new my_lib --template lib
cd my_app
av run
```

Projects use `av.toml` (with `[target.<triple>]`, `[profile.<name>]`, optional `[dependencies]`, and SHA-256 pinned `av.lock`) and can import any of the **24 pure-AVON standard library modules** (`std.io`, `std.math`, `std.string`, `std.array`, `std.collections`, `std.fs`, `std.path`, `std.env`, `std.time`, `std.memory`, `std.process`, `std.net`, `std.http`, `std.thread`, `std.sync`, `std.crypto`, `std.ffi`, `std.alloc`, `std.gpio`, `std.i2c`, `std.spi`, `std.uart`, `std.hal`, `std.json`) or local modules (`import helpers` with `pub` exports):

```powershell
av doctor               # Inspect compiler, host, stdlib resolution, av.toml, av.lock
av target list          # List all 7 built-in native targets
av target info wasm32   # Show ABI, format, freestanding & verification status
av check                # Type-check without emitting a binary
av run                  # Build and execute
av build --release      # Optimized native binary
av test                 # Discover and run tests
av fmt .                # Format .av source files
av doc src -o DOCS.md   # Generate Markdown API docs from /// comments
av clean                # Remove build artifacts
```

Parse JSON cleanly using `std.json` (explicit `enum JsonValue`, no `Any`/reflection):

```avon
import std.json

fn main() {
    let doc = parse("{\"lang\":\"AVON\",\"ver\":2}").unwrap()
    print(doc.stringify())
}
```

Cross-compile natively without an external linker:

```powershell
av build src/main.av --target linux-x64 --release
av build src/main.av --target linux-arm64 --release
av build src/main.av --target macos-arm64 --release
av build src/lib.av  --target android-arm64 --release
av build examples/embedded/lm3s_hello.av --target thumbv7m-none-eabi -o firmware.elf
av build examples/web/wasm_demo.av --target wasm32 -o demo.wasm
```

See the 3 flagship apps under `apps/` (`avon_store`, `avon_server`, `avon_desk`) for complete real-world examples.

---

## 10. App Packaging & VS Code Extension

Bundle your project into a distributable release directory (and on Windows, optionally compile a standalone Inno Setup GUI installer):

```powershell
av package
av package --installer
```

See [examples/packager_demo/](../examples/packager_demo/) for a complete `[installer]` manifest example.

For Visual Studio Code (one-click `▶` Run/Build, live `av lsp` diagnostics, hover, go-to-definition, completion, snippets, and `.av` file icons), install the official Marketplace extension:

```powershell
code --install-extension LaRoft.avon-lang
```
