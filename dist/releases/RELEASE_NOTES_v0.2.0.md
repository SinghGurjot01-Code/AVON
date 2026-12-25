# AVON v0.2.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, kernel32.dll only.

## Highlights
- **Borrowing & Lifetimes:** &T, &mut T, *r, *r = v, auto-deref, lexical borrow checker & lifetime validation (E090–E095).
- **Memory Management:** Deterministic scope-exit RAII auto-drop, Box<T> OOM trap, Box::try_new, .into_inner(), .as_ref(), .as_mut().
- **Owned Generic Vec<T> (Vector<T>):** Automatic heap growth, push/pop/get/set/index/s_slice/or x in v, RAII drop.
- **Standard Library:** Native std.fs, std.path, std.collections (IntMap, StrMap, IntSet, StrSet), plus std.io, std.math, std.string, std.array.
- **Developer Toolchain:** Native v fmt [--check], v new <project>, portable std discovery, v build [--release], v run, v check, v test, v clean.

## Verified Checksums (SHA-256)
- `avon-v0.2.0-windows-x86_64.zip` (331265 bytes): `0661D9518709CD4110425860B322600595246ADE3932DBCC27DB6A054C8D91D7`
- `bin/av.exe` (849920 bytes): `9572C77A3F815434A108BA2BC9C09C7E9B1855B0EA19C080C66126CDE63E90C7`
