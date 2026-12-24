# compiler/codegen (Planned Stage 3 Native Backend)

**Status:** Contract defined; working `v0.0.1` x86-64 machine-code generator lives in [../../bootstrap/assembly/codegen_x64.asm](../../bootstrap/assembly/codegen_x64.asm).

## Rules
- **No LLVM.** All instruction selection, register allocation, and binary machine-code encoding are owned by AVON.
- `v0.0.1` emits raw x86-64 opcodes adhering to the Microsoft x64 ABI (32-byte shadow space, 16-byte stack alignment, RIP-relative addressing).
- Future backends: linear-scan/graph-coloring register allocator, SSE2 scalar FP, ARM64 (AArch64) encoding.
