# runtime/startup

**Status:** Planned (`v0.1.0+`).

In `v0.0.1`, the entry stub is emitted inline by [../../bootstrap/assembly/codegen_x64.asm](../../bootstrap/assembly/codegen_x64.asm) (stack alignment, optional `STD_OUTPUT_HANDLE` load, body, `ExitProcess(0)`).

Planned contents: OS-specific `_start` stubs collecting CLI args & environment variables before calling AVON's `main()`.
