# AVON Bootstrap Strategy

## 1. Host Environment Audit (Verified 2026-12-24)

| Property | Observed Value |
| --- | --- |
| OS | Microsoft Windows 11 Home Single Language `10.0.26300` (64-bit) |
| CPU | AMD Ryzen 5 7235HS (`AMD64` / `x86_64`, 4C/8T) |
| Project Drive | `D:\` (156.43 GB free), root `D:\AVON` |
| System DLLs | `C:\Windows\System32\kernel32.dll` (`10.0.26100.10068`), `ntdll.dll` |
| Standalone Assemblers | **None installed** (`nasm`, `yasm`, `fasm`, `ml64`, `ml`, `gas`/`as`, `uasm`, `jwasm`, `poasm`, `goasm`) |
| Standalone Linkers | **None installed** (`link.exe`, `ld`, `lld`, `lld-link`, `polink`, `golink`) |
| C/C++/Rust/Go Compilers | **None installed** (`cl`, `gcc`, `g++`, `clang`, `rustc`, `cargo`, `go`) |
| Windows Kits / VS Build Tools | **Not installed** (VS18/VS22 directories empty) |
| Other Installed Tools | `zig 0.16.0` (contains LLVM/LLD — **deliberately unused**), `Python 3.14.4`, `Node.js v24.13.1`, `CMake 4.4.4`, `Git 2.54.0` |

## 2. Why Windows x86-64 PE32+ Is the Bootstrap Target

1. Native execution host — compiled binaries run immediately on this machine with zero emulation.
2. Stable, well-documented **Microsoft x64 ABI**:
   - Integer/pointer args: `RCX`, `RDX`, `R8`, `R9`, then stack (`[RSP+0x20]`, ...).
   - Return value: `RAX`.
   - Mandatory 32-byte shadow space reserved by caller before every `call`.
   - 16-byte stack alignment prior to `call` (`RSP % 16 == 8` at function entry).
   - Volatile: `RAX`, `RCX`, `RDX`, `R8–R11`. Non-volatile: `RBX`, `RBP`, `RDI`, `RSI`, `R12–R15`.
3. Minimal system interface: `kernel32.dll` alone provides everything needed for `av.exe` (`GetCommandLineA`, `GetStdHandle`, `CreateFileA`, `GetFileSize`, `ReadFile`, `WriteFile`, `CloseHandle`, `ExitProcess`) and everything needed for compiled `v0.0.1` executables (`GetStdHandle`, `WriteFile`, `ExitProcess`).
4. Simple executable format: PE32+ with 3 aligned sections (`.text`, `.rdata`, `.idata`) and zero external linker or CRT.

## 3. Addressing the Missing Assembler (Transparent Stage 0)

Per project rules, we did **not** install third-party dependencies automatically and we **refused** to use `zig 0.16.0` because it bundles LLVM/LLD.

Instead, the bootstrap is cleanly separated into:

- **Stage 0 (`bootstrap/stage0/asm64.py`):** A small, zero-dependency, self-contained **Intel-syntax x86-64 subset assembler and PE32+ image builder** written in Python 3.14 (stdlib only).
  - **Strict boundary:** `asm64.py` knows **nothing** about `.av` syntax, lexing, parsing, A-IR, or AVON semantics. It strictly encodes Intel x86-64 instructions (`mov`, `lea`, `add`, `sub`, `xor`, `and`, `or`, `cmp`, `test`, `inc`, `dec`, `shl`, `shr`, `push`, `pop`, `call`, `ret`, `jmp`, `jcc`, `movzx`, `movsx`, `rep movsb`, `int3`, etc.), directives (`%include`, `db`/`dw`/`dd`/`dq`, `resb`/`resq`, `equ`, `section`, `align`), and emits a PE32+ executable plus an auditable listing (`build/bootstrap/av_stage1.lst`).
  - **Temporary status:** `asm64.py` exists ONLY until either `nasm`/`fasm` is used as an assembly check or AVON's own assembler (Stage 2/3) replaces it.
- **Stage 1 (`bootstrap/assembly/*.asm`):** The **actual AVON `v0.0.1` compiler**, written 100% in Intel x86-64 assembly!
  - Assembling `bootstrap/assembly/av_stage1.asm` produces `D:\AVON\build\bootstrap\av.exe`.
  - When running `av.exe build hello.av`, **no Python, no Zig, no C, no LLVM, no external assembler, and no external linker executes**. `av.exe` reads `hello.av`, runs all compiler phases natively in x86-64 machine code, and writes a native PE32+ `hello.exe` directly.

## 4. Full Five-Stage Bootstrap Path

| Stage | Description | Host Dependency |
| --- | --- | --- |
| **Stage 0** | `bootstrap/stage0/asm64.py` — mechanical x86-64 assembler + PE32+ emitter | Temporary Python 3.14 (no LLVM) |
| **Stage 1** | `bootstrap/assembly/*.asm` -> `build/bootstrap/av.exe` (`v0.0.1`–`v0.0.5` compact seed compiler `av1`) | Windows `kernel32.dll` only |
| **Stage 2** | **Early self-hosting pivot right after `v0.0.5`:** compiler rewritten in AVON (`av2`), built by `av1`, then builds `v0.0.6`–`v0.1.0` | Windows `kernel32.dll` only |
| **Stage 3** | Full-featured compiler (`v0.2.0`+) developed in AVON under `compiler/` | AVON only |
| **Stage 4** | Stage 3 compiles itself (`av3` -> `av4`) | AVON only |
| **Stage 5** | Reproducible fixpoint (`av4` -> `av5`, verifying `SHA256(av4) == SHA256(av5)`) | Zero foreign languages |

## 5. Reproducible Build Instructions

```powershell
# Assemble Stage 1 compiler from x86-64 assembly
powershell -ExecutionPolicy Bypass -File D:\AVON\tools\build\build_bootstrap.ps1

# Verify deterministic build: rebuild and compare SHA-256 hashes (PE TimeDateStamp = 0)
```
