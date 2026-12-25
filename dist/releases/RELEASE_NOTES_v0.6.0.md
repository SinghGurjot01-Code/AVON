# AVON v0.6.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **`unsafe` Blocks, `unsafe fn` & Raw Pointers (`*const T` / `*mut T`):** Explicit unsafe boundaries (`E110`), raw pointer `as` casts, `is_null()`, `add(n)`/`sub(n)`, `Box.into_raw()`, and cross-platform `__mem_free` (`VirtualFree` / Linux `sys_munmap`).
- **Pure-AVON `std.memory` & `std.process`:** `Arena` bump allocator (`new`, `alloc_bytes`, `alloc_i64`, `alloc_str`, `reset`, `destroy`), generic `Rc<T>` reference-counted smart pointer (`new`, `clone`, `strong_count`, `as_ptr`, `get`, `release`), `std.process` (`run_command`, `exit`), and `std.fs::read_dir`.
- **Traits, Generics, `const`, `type` Aliases & `f"..."` Strings:** Full `trait` / `impl Trait for Type` / `<T: A + B>` bounds, compile-time `const`, `type` aliases, and native `f"..."` interpolation.
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `avon-v0.6.0-windows-x86_64.zip` (498793 bytes): `68C00B3DCB6BFD02B79E5830865C49C940EF17B7F209BC40F838914D22F47340`
- `bin/av.exe` (1133568 bytes): `3210D9D9AA449DD3264969A730E80DCEBC67F8B24A3C1BD948EE8A772930BB34`
