# AVON v0.3.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, kernel32.dll only.

## Highlights
- **impl Methods & Associated Functions:** impl Type { pub fn new(...) -> Self; pub fn get(&self); pub fn inc(&mut self); pub fn into_val(self) } with auto-deref, borrow/mutability/move checking, and cross-module visibility.
- **User-Defined Generics:** struct Pair<A, B>, enum Either<L, R>, n id<T>, impl<T> Stack<T> via compile-time monomorphization, turbofish (::<T>), expected-type inference, and automatic generic function type-argument inference.
- **Standard Library Upgrades:** std.io (print_str, eprint, eprintln, ead_line), std.env (rgs, ar, current_dir), std.time (
ow_ms, sleep_ms, elapsed_ms), and std.collections (impl methods on IntMap/StrMap/IntSet/StrSet + generic Stack<T>).
- **VS Code Extension:** Official .av TextMate grammar, language config, and snippets bundled under editors/vscode/.
- **Borrowing, RAII & Toolchain:** Full v0.2.0 borrowing/lifetimes, RAII auto-drop, Box<T>, Vec<T>, v fmt, v new, v build --release, v run, v check, v test, v clean.

## Verified Checksums (SHA-256)
- `avon-v0.3.0-windows-x86_64.zip` (380444 bytes): `D7ADF6E9FC8E8ED93E097B5AC88E7FD2CED66421B9B74E87CFBC203E797CFFA9`
- `bin/av.exe` (983040 bytes): `BF530B8B00BF8980741F44EF09969DC399DE5AA27EBF5C58B469094BC713A4E3`
