# AVON Memory Model (`v0.2.0`)

**Status:** Core ownership, borrowing, heap allocation (`Box<T>`, `Vec<T>`), and deterministic RAII scope-exit cleanup are **implemented & verified in `v0.2.0`** (`D:\AVON\build\compiler\av.exe`). Arenas, `Rc<T>`/`Arc<T>`, and `unsafe` blocks remain planned for `v0.3.0+`.

---

## 1. Philosophy

AVON uses a **hybrid memory-management model** with **no tracing garbage collector** and **no CRT dependency**:

1. **Stack allocation (default)** — Local primitives, fixed arrays `[T; N]`, structs, enums, tuples, `Option<T>`, and `Result<T, E>` live on the stack with deterministic LIFO reclamation and automatic Windows x86-64 `_chkstk` stack page probing (`>= 4 KiB` frames).
2. **Ownership & deterministic RAII cleanup (`v0.2.0`)** — Heap-owning values (`Box<T>`, `Vec<T>`, and structs/tuples owning them) have a single owner, are move-tracked at compile time (`E080`), and are freed deterministically via `VirtualFree` when leaving scope (on normal block exit, early `return`, `break`, or `continue`).
3. **Borrowing & lexical lifetimes (`v0.2.0`)** — `&T` (shared immutable) and `&mut T` (exclusive mutable, move-only) borrow values without transferring ownership. See [docs/BORROWING.md](BORROWING.md).
4. **Optional arena allocation (`[planned — v0.3.0+]`)** — Phase-scoped fast bump allocation.
5. **Optional reference counting (`[planned — v0.3.0+]`)** — Opt-in `Rc<T>` / `Arc<T>`.

---

## 2. Stack vs. Heap Allocation

| Data | Storage | Copy / Move | Cleanup |
| --- | --- | --- | --- |
| Primitives (`i8..u64`, `f32`, `f64`, `bool`, `char`), `str`, `[T]`, `&T` | Stack / Registers | `Copy` | Automatic stack pop |
| `[T; N]`, plain `struct`, `enum`, `tuple` | Stack (8-byte aligned upward layout) | `Copy` (unless containing owned field) | Automatic stack pop |
| `&mut T` | Stack / Register (8-byte ptr) | **Move** (enforces uniqueness) | Scope-exit borrow release |
| `Box<T>` | Heap (`VirtualAlloc`), 8-byte ptr on stack | **Move** (`E080`) | Deterministic scope-exit drop or `.free()` / `.into_inner()` |
| `Vec<T>` / `Vector<T>` | Heap buffer (`VirtualAlloc`), 24-byte `{ ptr, len, cap }` on stack | **Move** (`E080`) | Deterministic scope-exit drop or `.free()` |
| Struct/Tuple holding `Box<T>` or `Vec<T>` | Stack header + heap payload | **Move** (`E080`) | Recursive scope-exit drop of owned fields |

---

## 3. Ownership Transfer, Move Flags & Double-Free Prevention

- Moving an owned value (`let b2 = b1`, `b2 = b1`, passing to a function, `return b`, storing into a struct/tuple/Vec, calling `.free()` or `.into_inner()`) marks the source symbol moved at compile time (`E080` with `= note: value moved on line N`).
- At runtime, AVON **zeroes the moved-from pointer slot** (`IR_ZERO_SLOT`) and runs **null-guarded `VirtualFree`** (`IR_FREE_SLOT`) on scope exit. This guarantees:
  - **Zero double-free** even if `.free()` was called manually or a move occurred on one branch of an `if`.
  - **Zero use-after-free** via compile-time `E080` + borrow checking `E092`/`E093`.
  - **Zero memory leaks** across normal exits, early `return`, `break`, `continue`, and reassignment of `mut` owned bindings.

---

## 4. Allocation Failure Handling

- `Box::new(v)` and `Vec::push(v)` / `Vec::with_capacity(n)` check `VirtualAlloc` for `NULL`: on OOM they print `runtime panic: out of memory\n` to stderr and terminate with exit code `101`.
- `Box::try_new(v) -> Result<Box<T>, str>` provides explicit fallible allocation returning `Error("out of memory")` without panicking.

---

## 5. Planned Additions (`v0.3.0+`)

- `unsafe { ... }` blocks and raw `ptr<T>` / `ptr<mut T>` for low-level FFI and custom allocators.
- Explicit `Allocator` trait, `Arena`, `Rc<T>`, and `Arc<T>`.
- Owned mutable `String` type backed by `Vec<u8>`.
