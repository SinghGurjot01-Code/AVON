# AVON v0.4.1 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, kernel32.dll only.

## Highlights
- **Modular Stage 3 Self-Hosted Compiler (compiler/*.av):** Compiler split into 11 clean pure-AVON modules (	ypes, lexer, st, parser, semantic, ir, optimizer, codegen, linker/pe_writer, linker/elf_writer, main) with verified 3-generation SHA-256 self-hosting fixpoint.
- **Native Linux x86-64 Static ELF64 Backend (--target linux-x64):** Cross-compile .av programs directly to standalone static Linux x86-64 ELF64 executables (ET_EXEC, EM_X86_64, direct Linux syscall trampolines — zero libc, zero ld, zero LLVM).
- **impl Methods & User-Defined Generics:** impl Type, Self, struct Name<T>, enum Name<T>, n f<T>, impl<T> Name<T>, turbofish, inference, and full RAII/borrow checking.
- **Standard Library & Tooling:** std.io (ead_line, eprintln), std.env, std.time, std.fs, std.path, std.collections (impl methods + Stack<T>), std.math, std.string, std.array, v fmt, v new, v test, and bundled VS Code extension (editors/vscode/).

## Verified Checksums (SHA-256)
- `avon-v0.4.1-windows-x86_64.zip` (386671 bytes): `79BB4989D4EC60B975B0C215AAF9CD7908BCB0444C50B5CB4DAFA8A5035E8A38`
- `bin/av.exe` (1000448 bytes): `1613A298329DBF5A904D1664C7E71110FD6067F4CE10614E47F7E81BC00BE2EF`
