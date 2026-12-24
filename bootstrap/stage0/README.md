# Bootstrap Stage 0 — Temporary x86-64 Assembler

`asm64.py` is a small, zero-dependency Intel-syntax x86-64 subset assembler and
Windows PE32+ executable builder hosted on Python 3.14 (standard library only).

## Why It Exists

An audit of the bootstrap host (2026-12-24) confirmed:
- No standalone assembler (`nasm`, `yasm`, `fasm`, `ml64`, `as`) is installed.
- No standalone linker (`link.exe`, `ld`, `lld`, `lld-link`) is installed.
- `zig 0.16.0` is installed but **deliberately unused** because it embeds LLVM.

Rather than installing unrequested external dependencies or touching LLVM,
`asm64.py` acts strictly as a mechanical stand-in for `nasm` + `link` so Stage 1
(`bootstrap/assembly/*.asm`) can be written in genuine Intel x86-64 assembly and
assembled into `D:\AVON\build\bootstrap\av.exe`.

## Strict Boundary

- `asm64.py` has **zero knowledge** of AVON syntax, `.av` files, lexing,
  parsing, A-IR, or AVON code generation.
- It is **never invoked** when running `av.exe build <file.av>`.
- It emits an auditable hex/opcode listing (`build/bootstrap/av_stage1.lst`).
- It will be retired once Stage 2 produces an AVON-authored x86-64 assembler.

## Usage

```powershell
python D:\AVON\bootstrap\stage0\asm64.py `
  D:\AVON\bootstrap\assembly\av_stage1.asm `
  -o D:\AVON\build\bootstrap\av.exe `
  --lst D:\AVON\build\bootstrap\av_stage1.lst
```
