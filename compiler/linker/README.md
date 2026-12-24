# compiler/linker (Planned Stage 3 Native Linker)

**Status:** Contract defined; working `v0.0.1` direct PE32+ executable writer lives in [../../bootstrap/assembly/pe_writer.asm](../../bootstrap/assembly/pe_writer.asm).

## Scope
- `v0.0.1`: Emits complete standalone Windows x86-64 PE32+ executables directly (`.text`, `.rdata`, `.idata` importing `kernel32.dll` — no external linker invoked).
- Planned (`v0.1.0`+): Emit relocatable COFF/ELF/Mach-O object files and link multiple AVON units + import libraries without requiring external `link.exe` or `lld`.
