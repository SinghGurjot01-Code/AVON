# AVON Embedded (`v1.7.0` — `thumbv7m-none-eabi`)

AVON compiles directly to **bare-metal ARM Cortex-M (ARMv7-M Thumb-2)** firmware with **zero LLVM, zero C/libc, zero external assembler/linker, and zero mandatory runtime**.

> **Validation Status:** `thumbv7m-none-eabi` / `lm3s6965evb` is **verified live under QEMU Cortex-M3 emulation** (`qemu-system-arm -M lm3s6965evb -nographic`) in CI. Physical microcontroller silicon flashing (STM32, RP2040, nRF52, ESP32) and pin-level hardware tests remain **pending on-device hardware testing**.

## Quick Start

```powershell
# Compile bare-metal ARMv7-M ELF32 firmware (automatically enables --freestanding)
av build --target thumbv7m-none-eabi examples/embedded/lm3s_hello.av -o build/lm3s_hello.elf

# Compile raw flat Flash binary (.bin) ready for flashing tools
av build --target thumbv7m-none-eabi examples/embedded/lm3s_hello.av -o build/lm3s_hello.bin
```

Run in QEMU (Linux/macOS/Windows with QEMU installed):

```bash
qemu-system-arm -M lm3s6965evb -nographic -kernel build/lm3s_hello.elf
```

Expected UART0 output:

```text
AVON v1.7.0 Cortex-M3 OK!
fib(10)=55
bump=42
ptr_bits=32
```

## Target Profile & Constants

| Constant | Value on `thumbv7m-none-eabi` |
| --- | --- |
| `TARGET_OS` | `"none"` |
| `TARGET_OS_ID` | `5` |
| `TARGET_ARCH` | `"thumbv7m"` |
| `TARGET_PTR_BITS` | `32` |
| `TARGET_FREESTANDING` | `true` (forced automatically) |

## Memory Map (Reference: `targets/cortex_m/lm3s6965evb.ld`)

- **FLASH (`RX`, `0x00000000`, 256 KB):**
  - `0x00000000..0x0000003F`: 16-entry Cortex-M vector table (initial `MSP = 0x20010000`, `Reset_Handler | 1`, fault vectors → `Default_Handler | 1`)
  - `0x00000040`: `Reset_Handler` (`bl main; wfi; b -2`), followed by `.text` and `.rodata`
- **SRAM (`RW`, `0x20000000`, 64 KB):** `.bss` and stack growing down from `0x20010000` (8-byte aligned AAPCS32)

## Built-In Hardware Primitives & `std.hal`

- Core intrinsics (allowed under `--freestanding`): `__mmio_read_u32`, `__mmio_write_u32`, `__mmio_read_u8`, `__mmio_write_u8`, `__cpu_halt`.
- `std.hal` exposes safe ergonomic wrappers plus `Lm3sUart0` (`0x4000C000`) and `SysTick` (`0xE000E010`), paired cleanly with `std.alloc` (`BumpBuffer`, `FixedPool`).
- Hosted OS/heap features (`print`, `Box::new`, `Vec::new`, `std.fs`, `std.net`, etc.) are rejected at compile time with `error[E115]`.

## Current Limitations (`v1.7.0`)

- **32-bit word lowering:** Integer values (`i32`, `u32`, `bool`, `char`, pointers, and `i64`/`u64` slots in the shared IR) use 32-bit words on Cortex-M3. Full 64-bit soft-pair arithmetic and hardware FPU (`fpv4-sp-d16`) are planned for future embedded milestones.
- **No external IRQ registration DSL yet:** Vector slots `2..15` default to a safe `wfi` halt loop (`Default_Handler`).
- **Emulated validation only:** Tested in QEMU `lm3s6965evb`; physical silicon flashing pending real board hardware.
