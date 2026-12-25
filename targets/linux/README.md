# targets/linux

**Status:** **Implemented (`v0.4.0` — Linux x86-64 static ELF64)**; ARM64 (`linux-arm64`) planned for `v0.7.0`.

## Usage

```powershell
av build --target linux-x64 examples/hello_world/hello.av -o hello
```

## Architecture (`compiler/linker/elf_writer.av` + `compiler/codegen/codegen.av`)

- Emits standalone static **64-bit ELF64 executables** (`ET_EXEC`, `EM_X86_64`, `e_entry = 0x401000`) with **zero libc**, **zero dynamic linker**, **zero `ld`**, and **zero LLVM**.
- 3 page-aligned `PT_LOAD` program headers (`PF_R|PF_X` `.text`, `PF_R` `.rdata` + 24-qword Linux Syscall Dispatch Table, `PF_R|PF_W` `.bss`) plus full Section Header Table (`.text`, `.rdata`, `.bss`, `.shstrtab`).
- Direct Linux x86-64 `syscall` trampolines (`write`, `read`, `exit_group`, `mmap`, `munmap`, `open`, `close`, `unlink`, `stat`, `fstat`, `mkdir`, `rmdir`, `getcwd`, `clock_gettime`, `nanosleep`) backing `print`, `Box<T>`/`Vec<T>` RAII, `std.io`, `std.time`, `std.fs`, and `std.collections`.
- Verified via GitHub Actions CI ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)): cross-compiled on `windows-latest` and executed natively on `ubuntu-latest` with exact Windows/Linux output parity.
