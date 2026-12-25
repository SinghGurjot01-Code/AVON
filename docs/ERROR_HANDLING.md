# AVON Error Handling Specification

**Status:** Implemented in `v0.0.8`–`v0.1.0` (`Option<T>`, `Result<T, E>`, `?` propagation, `panic`, `assert`, checked arithmetic traps, and bounds-check traps all verified in `D:\AVON\build\compiler\av.exe`).

---

## 1. Two Distinct Categories

AVON strictly separates **recoverable errors** from **unrecoverable runtime traps**:

| Category | Mechanism | Example |
| --- | --- | --- |
| **Recoverable failure** | Explicit return value (`Result<T, E>` or `Option<T>`) | Missing file, parse error, divide-by-zero API |
| **Runtime trap (panic)** | Print diagnostic to stderr & terminate process with exit code `101` | Checked integer overflow, `/ 0`, out-of-bounds index, explicit `panic()` |

There are **no hidden exceptions** and **no stack-unwinding runtime tables**.

---

## 2. Canonical Constructors (Approved Naming)

- **`Option<T>`:** `Some(value)` and `None`.
- **`Result<T, E>`:** `Ok(value)` and `Error(error_value)`.

```av
// Target syntax (planned — NOT yet compiled by v0.0.1 or v0.0.2)
fn divide(a: f64, b: f64) -> Result<f64, str> {
    if b == 0.0 {
        return Error("Cannot divide by zero")
    }
    return Ok(a / b)
}
```

---

## 3. Error Propagation `[planned]`

- Explicit `match` on `Result<T, E>` / `Option<T>`.
- Optional propagation operator `?` returning early with `Error(e)` / `None` when the enclosing function has a compatible return type.

---

## 4. Compiler Diagnostics Format (`v0.0.2+`)

All compile-time errors preserve the stable `error[E0xx]:` header and upgrade to multi-line source excerpts:

```text
error[E020]: cannot assign to immutable variable 'age'
  --> main.av:4:5
  4 |     age = 25
    |     ^^^
  = note: declared with 'let' on line 2 (use 'mut' to allow reassignment)
```

Error code ranges:
- `E001`–`E014`: CLI, lexer, parser, `v0.0.1` semantic/IO errors (stable)
- `E020`–`E039`: Variables, mutability, scopes, type checking, conversions, overflow (`v0.0.2`–`v0.0.3`)
- `E040`–`E059`: Control flow & functions (`v0.0.4`–`v0.0.5`)
- `E060`–`E079`: Strings, arrays, structs, enums (`v0.0.6`–`v0.0.7`)
- `E080`–`E099`: Ownership, borrowing, `unsafe`, modules (`v0.0.8`–`v0.0.9`)
