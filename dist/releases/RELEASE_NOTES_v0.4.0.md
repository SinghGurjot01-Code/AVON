# AVON v0.4.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, kernel32.dll only.

## Highlights
- **Modular Stage 3 Self-Hosted Compiler (compiler/*.av):** Compiler split into 11 clean pure-AVON modules (	ypes, lexer, st, parser, semantic, ir, optimizer, codegen, linker/pe_writer, linker/elf_writer, main) with verified 3-generation SHA-256 self-hosting fixpoint.
- **Native Linux x86-64 Static ELF64 Backend (--target linux-x64):** Cross-compile .av programs directly to standalone static Linux x86-64 ELF64 executables (ET_EXEC, EM_X86_64, direct Linux syscall trampolines — zero libc, zero ld, zero LLVM).
- **impl Methods & User-Defined Generics:** impl Type, Self, struct Name<T>, enum Name<T>, n f<T>, impl<T> Name<T>, turbofish, inference, and full RAII/borrow checking.
- **Standard Library & Tooling:** std.io (ead_line, eprintln), std.env, std.time, std.fs, std.path, std.collections (impl methods + Stack<T>), std.math, std.string, std.array, v fmt, v new, v test, and bundled VS Code extension (editors/vscode/).

## Verified Checksums (SHA-256)
- `avon-v0.4.0-windows-x86_64.zip` (386567 bytes): `DCE53AD0F6763EA2B7212DB80E5D0A12DD0FD83C8E3D18977837079A75E197EE`
- `bin/av.exe` (999424 bytes): `4C91A8E06EE3E3A49B1F3A17DB21F9B581FFDCCE53133E56F2358877E1A6D890`
