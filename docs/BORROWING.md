# AVON Borrowing & Lifetimes Specification (`v0.2.0`)

**Status:** Implemented & verified in canonical self-hosted `D:\AVON\build\compiler\av.exe` (`v0.2.0`).

AVON's borrowing system provides compile-time memory safety without a tracing garbage collector, tailored cleanly to AVON's static type system.

---

## 1. Reference Types

| Syntax | Kind | Semantics |
| --- | --- | --- |
| `&T` | Immutable reference | `Copy` — any number of simultaneous shared readers allowed; referent cannot be mutated |
| `&mut T` | Mutable reference | **Move-only** — guarantees exclusive write access; cannot be silently aliased |

- **Implicit reborrow downgrade:** `&mut T` coerces safely to `&T` where `&T` is expected. `&T` never coerces to `&mut T`.
- **Runtime representation:** 8-byte native pointer (`x86-64` register/stack slot) with zero runtime overhead.

---

## 2. Creating & Using References

```av
struct Counter { val: i32 }

fn read_val(c: &Counter) -> i32 {
    return c.val           // auto-deref on fields, tuples, arrays, slices, Vec, Box
}

fn add_val(c: &mut Counter, delta: i32) {
    c.val = c.val + delta  // auto-deref mutation through &mut
}

fn inc(x: &mut i32) {
    *x = *x + 1            // explicit dereference read & write
}

fn main() {
    mut n: i32 = 10
    {
        let r1: &i32 = &n
        let r2: &i32 = &n
        print(*r1 + *r2)   // 20
    }                      // r1 and r2 leave scope -> borrows released!
    inc(&mut n)
    print(n)               // 11
}
```

- **Explicit reborrow:** When forwarding a `&mut T` parameter to another `&mut T` function while keeping it usable afterward, write `&mut *r`.

---

## 3. Compile-Time Borrow & Lifetime Rules (`E090`–`E095`)

1. **`E090` — Immutable binding cannot be borrowed mutably:** `&mut x` requires `x` to be declared with `mut` (or derived from a `&mut` reference).
2. **`E091` — Aliasing conflict:**
   - You cannot create `&mut x` while `x` has any active `&x` or `&mut x` borrow.
   - You cannot create `&x` while `x` has an active `&mut x` borrow.
   - Checked across both local bindings and arguments of a single function call (e.g. `f(&mut x, &x)` is rejected with `E091`).
3. **`E092` — Mutation or move while borrowed:** You cannot assign to, mutate fields/elements of, or move a variable while any borrow of it is active.
4. **`E093` — Dangling reference (lifetime escape):**
   - Returning a reference to a local variable (`return &local`) is rejected at compile time.
   - Assigning a reference to an inner-scope variable into an outer-scope reference (`outer_ref = &inner`) is rejected.
   - Returning a reference derived from a function reference parameter (`fn id(r: &i32) -> &i32 { return r }`) is allowed.
5. **`E094` — Invalid dereference or rvalue borrow:** Dereferencing a non-reference, assigning through `&T` (`*r = v`), or borrowing a temporary rvalue (`&(1 + 2)`) is rejected.
6. **`E095` — Cannot move out of borrowed reference:** Moving a move-only type (`Box<T>`, `Vec<T>`, owned structs) out of `*r` is rejected.
