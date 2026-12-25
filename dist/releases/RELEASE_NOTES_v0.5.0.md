# AVON v0.5.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **Traits, Default Methods & Generic Bounds:** `[pub] trait Name { fn ... }`, `impl Trait for Type` (structs, enums & primitives), generic `impl<T: Trait> Trait for Struct<T>`, and `<T: A + B>` compile-time bound checking (`E100`–`E103`).
- **`const` & `type` Aliases:** Top-level `[pub] const` + local `const` compile-time evaluation (`E104`), and `[pub] type Name = Target` aliases with cycle detection.
- **`f"..."` Interpolated Strings & Native `to_str` Runtime:** `f"Hello, {name}! x={a + b}"` with `{{}}` escapes, native x86-64 `i64`/`u64`/`f64`/`char` formatters, and `std.string` (`int_to_str`, `uint_to_str`, `float_to_str`, `bool_to_str`).
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `avon-v0.5.0-windows-x86_64.zip` (424188 bytes): `20C25DFA2A9D107F482022EB21401AA23DC42E80203906340C533AC556CA01F7`
- `bin/av.exe` (1114624 bytes): `0350D40F95FAE015CB04794AC05241DB6A80265B4842206C5A77E8F617811254`
