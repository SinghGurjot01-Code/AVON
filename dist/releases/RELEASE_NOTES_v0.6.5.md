# AVON v0.6.5 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **User-Defined `Drop` RAII:** `impl Drop for Type { fn drop(&mut self) }` with move-safe runtime drop flags, LIFO scope-exit / early-return / break / reassignment cleanup, and automatic `Arena` & `Rc<T>` RAII in `std.memory`.
- **Function Pointers & Non-Capturing Lambdas:** First-class `fn(A, B) -> R` types, named functions as values, single-expression / block / zero-arg non-capturing lambdas (`|x: i32| x + 1`, `|| 42`, `E112`), and native indirect calls (`IR 53`/`54`).
- **`unsafe { expr }` & Generic `Map<K, V>` / `Set<T>`:** Scoped `unsafe { expr }` expression form, plus `pub trait Hash` & `pub trait Eq` and open-addressed generic `Map<K: Hash + Eq, V>` / `Set<T: Hash + Eq>` in `std.collections`.
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `avon-v0.6.5-windows-x86_64.zip` (521981 bytes): `547F82F4CFADCD06E4B7F26CF1A42238A96100B55757848E6DAE6DBF209AA7A6`
- `bin/av.exe` (1196544 bytes): `340D421F957C84B3BCCBF21FEA38B04BB8E81E270DA59CFF6692A57EF13A97D4`
