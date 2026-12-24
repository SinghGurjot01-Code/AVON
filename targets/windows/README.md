# targets/windows

**Status:** Active (`v0.0.1` PE32+ executable writer implemented in [../../bootstrap/assembly/pe_writer.asm](../../bootstrap/assembly/pe_writer.asm)).

- Format: PE32+ (`IMAGE_FILE_MACHINE_AMD64 = 0x8664`, `IMAGE_SUBSYSTEM_WINDOWS_CUI = 3`)
- Default ImageBase: `0x0000000140000000`
- Imports (`v0.0.1` emitted binaries): `kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`)
- ABI: Microsoft x64 (32-byte shadow space, 16-byte stack alignment prior to `call`)
- Future: DLL generation, COFF object emission, ARM64 PE32+.
