# AVON v0.2.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, kernel32.dll only.

## Highlights
- **Borrowing & Lifetimes:** &T, &mut T, *r, *r = v, auto-deref, lexical borrow checker & lifetime validation (E090–E095).
- **Memory Management:** Deterministic scope-exit RAII auto-drop, Box<T> OOM trap, Box::try_new, .into_inner(), .as_ref(), .as_mut().
- **Owned Generic Vec<T> (Vector<T>):** Automatic heap growth, push/pop/get/set/index/s_slice/or x in v, RAII drop.
- **Standard Library:** Native std.fs, std.path, std.collections (IntMap, StrMap, IntSet, StrSet), plus std.io, std.math, std.string, std.array.
- **Developer Toolchain:** Native v fmt [--check], v new <project>, portable std discovery, v build [--release], v run, v check, v test, v clean.

## Verified Checksums (SHA-256)
- `avon-v0.2.0-windows-x86_64.zip` (331343 bytes): `F9368346D0A07A78CAAAE7F9D4805DB429862EACB82694672167E1D89D52AE6D`
- `bin/av.exe` (849920 bytes): `91112F5B365D4507B6446CEC0A98A3FB477C6506E22899FFC4C8951128D96482`
