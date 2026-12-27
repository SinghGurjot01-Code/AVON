# AVON Web — WebAssembly (`v1.8.0` — `wasm32`)

AVON compiles directly to standard **WebAssembly 1.0 MVP (`.wasm`)** binaries with **zero LLVM, zero Binaryen, zero Emscripten, and zero external toolchain**.

## Quick Start

```powershell
# Hosted wasm32 (minimal avon.print_* host imports)
av build --target wasm32 examples/web/wasm_demo.av -o build/wasm_demo.wasm
node examples/web/run_wasm.mjs build/wasm_demo.wasm

# Freestanding pure compute module (ZERO imports — runs with WebAssembly.instantiate(bytes))
av build --target wasm32 --freestanding my_lib.av -o build/my_lib.wasm
```

## Target Constants

| Constant | Value on `wasm32` |
| --- | --- |
| `TARGET_OS` | `"wasm"` |
| `TARGET_OS_ID` | `6` |
| `TARGET_ARCH` | `"wasm32"` |
| `TARGET_PTR_BITS` | `32` |
| `TARGET_FREESTANDING` | `true` with `--freestanding`, else `false` |

## Architecture (`compiler/linker/wasm_writer.av`)

- **Native `i64` & `f64` execution** with 32-bit linear memory (`memory 0`, min 4 pages = 256 KB, automatic `memory.grow`).
- **Memory layout:** `0x0000..0x00FF` reserved null guard; `0x0100..` `.rodata` string literals; shadow stack `$sp` growing downward from `0x20000`; bump heap `$hp` growing upward from `0x20000`.
- **Control flow:** Multi-block functions are lowered to Wasm 1.0 structured `loop` + nested `block` + `br_table` dispatch (single-block functions emit straight-line Wasm with zero dispatcher overhead).
- **Exports:** `"memory"`, `"_start"` (calls `main()`), and every non-method `pub fn` by exact name (callable from JS using `BigInt` for `i64`).
- **Imports:** Zero imports in `--freestanding` mode; minimal 6-function `"avon"` host import table (`print_str`, `print_i64`, `print_u64`, `print_bool`, `print_char`, `print_f64`) in hosted mode.

## Current Limitations (`v1.8.0`)

- Indirect function-pointer calls (`IR_CALL_INDIRECT` / `IR_FN_ADDR`) and WASI filesystem/networking syscalls are not yet wired into `wasm_writer.av`.
- Heap allocations use a bump allocator (`__mem_free` is a safe no-op).
- Verified live in **Node.js** (both locally on Windows and in Ubuntu CI). Browser demo provided at `examples/web/index.html`.
