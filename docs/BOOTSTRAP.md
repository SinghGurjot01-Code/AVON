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
| **Stage 1** | `bootstrap/assembly/*.asm` -> `build/bootstrap/av.exe` (`v0.0.1`–`v0.0.5` compact seed compiler `av1` + 22 minimal `__*` bootstrap intrinsics in `intrinsics.asm`) | Windows `kernel32.dll` only |
| **Stage 2** | **ACHIEVED (2026-12-24):** `bootstrap/stage2/av2.av` self-hosted compiler in pure AVON! `av1` -> `av2.exe`, `av2.exe` -> `av2_gen2.exe`, `av2_gen2.exe` -> `av2_gen3.exe` with verified fixpoint (`SHA256(av2_gen2) == SHA256(av2_gen3)`) and `113/113` passing tests! | Windows `kernel32.dll` only (zero Python/C/Rust/LLVM) |
| **Stage 3** | Full-featured compiler (`v0.0.6`–`v0.2.0`+) evolved directly in AVON (moving toward modular `compiler/` once `import` arrives in `v0.0.9`) | AVON only |
| **Stage 4** | Stage 3 compiles itself (`av3` -> `av4`) | AVON only |
| **Stage 5** | Reproducible fixpoint (`av4` -> `av5`, verifying `SHA256(av4) == SHA256(av5)`) | Zero foreign languages |

## 5. Stage 1.5 Minimal Bootstrap Intrinsics

To let `av2.av` allocate arenas, read/write `.av` and `.exe` files, parse CLI args, and emit x86-64/PE32+ bytes before `v0.0.6`–`v0.0.9` add arrays, structs, bitwise operators, and stdlib modules, `av1` and `av2` expose 22 minimal `__*` compiler intrinsics (zero CRT, `kernel32.dll` only):

- **Memory / Bytes / Strings:** `__mem_alloc`, `__mem_load_u8`, `__mem_store_u8`, `__mem_load_i64`, `__mem_store_i64`, `__mem_copy`, `__str_ptr`, `__str_len`
- **Bitwise:** `__bit_and`, `__bit_or`, `__bit_xor`, `__bit_shl`, `__bit_shr`
- **CLI / OS / I/O:** `__arg_count`, `__arg_len`, `__arg_copy`, `__file_read`, `__file_write`, `__file_delete`, `__print_buf`, `__run_exe`, `__exit`

Normal programs (like `hello.av`) never trigger the extended 13-import `.idata` table, so `hello.exe` stays **2,560 bytes** importing only `GetStdHandle`, `WriteFile`, and `ExitProcess`.

## 6. Reproducible Build Instructions

```powershell
# 1. Assemble Stage 1 compiler from x86-64 assembly
powershell -ExecutionPolicy Bypass -File D:\AVON\tools\build\build_bootstrap.ps1

# 2. Build Stage 2 self-hosted compiler & verify SHA-256 fixpoint (av1 -> av2 -> av2_gen2 -> av2_gen3)
powershell -ExecutionPolicy Bypass -File D:\AVON\tools\build\build_stage2.ps1

# 3. Run full 113-test suite on Stage 1 (av1) and Stage 2 (av2_gen2)
python D:\AVON\tools\test\run_tests.py
$env:AV_COMPILER = "D:\AVON\build\compiler\av2_gen2.exe"; python D:\AVON\tools\test\run_tests.py
```
