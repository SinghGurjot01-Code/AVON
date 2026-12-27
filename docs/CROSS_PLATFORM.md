# AVON Cross-Platform Strategy

AVON targets a single source language and common standard-library API across operating systems and CPU architectures, while keeping platform-specific code isolated under `targets/` and `runtime/platform/`.

## Target Matrix

| Target | CPU Arch | Binary Format | Freestanding | Status (`v2.1.0`) |
| --- | --- | --- | --- | --- |
| `windows-x64` | x86-64 | PE32+ (`.exe`) | Yes (0 imports) | **Supported** (native host + `windows-latest` CI) |
| `linux-x64` | x86-64 | Static ELF64 | Yes (0 syscalls) | **Supported** (native host + `ubuntu-latest` CI) |
| `linux-arm64` | ARM64 | Static ELF64 | Yes (0 `svc #0`) | **Supported** (native host + Pi API; physical pins pending) |
| `macos-arm64` | ARM64 | Mach-O 64 + CodeSig | No | **Supported** (subset, `macos-15` CI) |
| `android-arm64` | ARM64 | PIC ELF64 (`.so`, **16 KB aligned**, `DT_SONAME`) | Yes (0 `svc #0`) | **Supported** (library, `aarch64` CI; Bionic emulator test pending) |
| `thumbv7m-none-eabi` | ARM Cortex-M3 | ELF32 / raw `.bin` | Always | **Supported** (QEMU `lm3s6965evb` CI; physical silicon pending) |
| `wasm32` | WebAssembly | Wasm 1.0 MVP (`.wasm`) | Yes (0 imports) | **Supported** (MVP, live Node.js `v24` CI) |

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

Every target marked **Supported** runs automated CI tests on real runners or emulators (`windows-latest`, `ubuntu-latest`, `ubuntu-24.04-arm`, `macos-15`, QEMU `lm3s6965evb`, Node.js `v24`). Hardware-specific or Bionic runtime claims remain explicitly labeled pending until tested on real hardware/emulators.
