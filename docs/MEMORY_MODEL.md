# AVON Memory Model

**Status:** Design specification (`v0.2.0` target). In `v0.0.1`, emitted programs use only stack space and read-only `.rdata` string constants, with zero dynamic allocation.

---

## 1. Philosophy

AVON uses a **hybrid memory-management model** with **no mandatory tracing garbage collector**:

1. **Stack allocation (default)** — Local primitives, fixed arrays, and small structs live on the stack with deterministic LIFO reclamation.
2. **Ownership & borrowing** — Heap-owning values have a single owner and drop deterministically when leaving scope. References borrow without transferring ownership.
3. **Explicit heap allocation** — Dynamic buffers and long-lived values opt into explicit allocator APIs (`Box<T>`, `Vec<T>`, `Allocator`).
4. **Optional arena allocation** — Phase-scoped workloads (parsers, compilers, game frames) allocate rapidly from an `Arena` and release in O(1).
5. **Optional reference counting** — Shared graphs opt into `Rc<T>` (single-threaded) or `Arc<T>` (atomic thread-safe).

---

## 2. Safety Guarantees (Safe vs. `unsafe`)

Safe AVON (the default) forbids:
- Dereferencing null or dangling pointers.
- Use-after-free and double-free.
- Uninitialized reads.
- Unchecked out-of-bounds slice/array indexing.
- Data races across threads.

Explicit `unsafe { ... }` blocks unlock:
- Raw pointer dereference (`ptr<T>`, `ptr<mut T>`).
- Calling foreign C/OS ABI functions (`extern`).
- Manual allocator implementations and memory reinterpretation.
- Inline target assembly (post-`v1.0` evaluation).

---

## 3. Ownership & Borrowing Rules `[planned — v0.2.0]`

1. Each owning value has exactly one owner variable at a time.
2. Assignment of non-`Copy` types **moves** ownership; reading a moved binding is a compile-time error.
3. Scalar primitives (`i8..u64`, `f32`, `f64`, `bool`, `char`), immutable `str` views, and small opted-in structs implement `Copy`.
4. At any program point, a value may have either:
   - Any number of immutable borrows (`ref T`), **OR**
   - Exactly one mutable borrow (`ref mut T`).
5. A borrow cannot outlive its owner (compile-time lexical/region lifetime verification).

---

## 4. Planned Allocator Trait

All heap-backed stdlib collections accept or default to an explicit allocator interface so embedded, kernel, and high-performance programs can substitute arenas, pools, or custom OS allocators without hidden global state.

```avon
// Illustrative planned interface (not compiled in v0.0.1)
// trait Allocator {
//     fn alloc(self: ref mut Self, size: usize, align: usize) -> Result<ptr<u8>, AllocError>
//     fn free(self: ref mut Self, p: ptr<u8>, size: usize, align: usize)
// }
```

---

## 5. String Representation

- Immutable string literals (`str`) live in read-only executable segments (`.rdata` on Windows PE32+, `.rodata` on ELF) with static lifetime and zero runtime allocation.
- Owned dynamic strings (`String`, planned `v0.3.0`) store `{ ptr, len, cap }` backed by an allocator and release deterministically on drop.
