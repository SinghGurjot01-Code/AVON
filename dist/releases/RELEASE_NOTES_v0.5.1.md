# AVON v0.5.1 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **Traits, Default Methods & Generic Bounds:** `[pub] trait Name { fn ... }`, `impl Trait for Type` (structs, enums & primitives), generic `impl<T: Trait> Trait for Struct<T>`, and `<T: A + B>` compile-time bound checking (`E100`–`E103`).
- **`const` & `type` Aliases:** Top-level `[pub] const` + local `const` compile-time evaluation (`E104`), and `[pub] type Name = Target` aliases with cycle detection.
- **`f"..."` Interpolated Strings & Native `to_str` Runtime:** `f"Hello, {name}! x={a + b}"` with `{{}}` escapes, native x86-64 `i64`/`u64`/`f64`/`char` formatters, and `std.string` (`int_to_str`, `uint_to_str`, `float_to_str`, `bool_to_str`).
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `avon-v0.5.1-windows-x86_64.zip` (489415 bytes): `08D02E0B2D6D0E56CCE929C77BA536F584331FDFC08D94450142CFF1F8E7FA8A`
- `bin/av.exe` (1114624 bytes): `6F5E0885E1001E41DE2A14317B68C512B7B1C70D722D690A9822E9BE1D5B0CF7`
