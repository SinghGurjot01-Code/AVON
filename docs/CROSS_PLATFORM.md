# AVON Cross-Platform Strategy

AVON targets a single source language and common standard-library API across operating systems and CPU architectures, while keeping platform-specific code isolated under `targets/` and `runtime/platform/`.

## Target Matrix

| Target Triple | CPU Arch | Binary Format | Library Format | Status |
| --- | --- | --- | --- | --- |
| `x86_64-windows-pe32+` | x86-64 | PE32+ (`.exe`) | DLL (planned) | **Active (`v0.0.1` EXE)** |
| `arm64-windows-pe32+` | ARM64 | PE32+ (`.exe`) | DLL | Planned (`v0.7.0`) |
| `x86_64-linux-elf64` | x86-64 | ELF64 | `.so` | Planned (`v0.7.0`) |
| `arm64-linux-elf64` | ARM64 | ELF64 | `.so` | Planned (`v0.7.0`) |
| `arm64-macos-macho` | ARM64 | Mach-O 64 | `.dylib` | Planned (`v0.7.0`) |
| `x86_64-macos-macho` | x86-64 | Mach-O 64 | `.dylib` | Planned (`v0.7.0`) |
| `arm64-android-elf64` | ARM64 | `.so` (NDK/APK) | `.so` | Planned (`v0.7.0`) |
| `wasm32-wasi` | WebAssembly | `.wasm` | — | Future |
| `riscv64-linux-elf64` | RISC-V 64 | ELF64 | `.so` | Future |

## Isolation Boundaries

1. **Front-end & A-IR:** 100% target-independent.
2. **Codegen (`targets/x86_64`, `targets/arm64`):** Instruction selection, register allocation, and binary encoding per ISA.
3. **Object & Executable Emitters (`targets/windows`, `targets/linux`, `targets/macos`, `targets/android`):** ABI calling conventions, syscall/DLL import tables, PE32+ / ELF64 / Mach-O writers.
4. **Platform Runtime (`runtime/platform/`):** Console I/O, filesystem, sockets, threads, clocks, and entropy behind uniform internal interfaces.

## Calling Convention Summary

- **Windows x86-64:** `RCX`, `RDX`, `R8`, `R9` + 32-byte shadow space; imports via PE IAT (`kernel32.dll`).
- **Linux / macOS x86-64 (System V AMD64):** `RDI`, `RSI`, `RDX`, `RCX`, `R8`, `R9`, no shadow space, 128-byte red zone; Linux syscalls (`syscall` instruction) or libc dynamic linking.
- **ARM64 (AAPCS64):** `X0–X7`, frame pointer `X29`, link register `X30`, 16-byte SP alignment.

## Discipline

Per project rules, **only `x86_64-windows-pe32+` is built and claimed in `v0.0.1`**. Cross-platform targets will be added sequentially once automated execution tests exist for each target (native hardware, CI runner, or emulator).
