# runtime/core

**Status:** Planned (`v0.1.0+`).

In `v0.0.1`, emitted executables require **no separate runtime library** — console I/O and process exit are lowered directly to `kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`).

Planned contents: panic handler, integer-overflow trap handler, slice bounds-check trap, minimal `str`/slice helpers.
