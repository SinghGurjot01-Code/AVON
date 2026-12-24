# Bootstrap Stage 1 Notes

Stage 1 is the **working `v0.0.1` AVON compiler**, written in modular Intel x86-64 assembly inside [../assembly/](../assembly/) and assembled into `D:\AVON\build\bootstrap\av.exe` by Stage 0 ([../stage0/asm64.py](../stage0/asm64.py)).

## Verified Pipeline in Stage 1 (`av.exe`)

1. CLI argument parsing & `.av` extension validation (`main.asm`)
2. Win32 console/file I/O via `kernel32.dll` only (`win32.asm`)
3. Structured diagnostics (`diag.asm`)
4. Lexer (`lexer.asm`)
5. Recursive-descent Parser & AST builder (`parser.asm`)
6. Semantic Checker (`semantic.asm`)
7. A-IR Emitter (`ir.asm`)
8. Optimizer — string-pool deduplication (`optimizer.asm`)
9. x86-64 Machine-Code Generator (`codegen_x64.asm`)
10. PE32+ Native Executable Writer (`pe_writer.asm`)

When running `av.exe build hello.av`, zero Python, zero C, zero Zig, and zero LLVM execute.
