# AVON Pi (`v1.6.0` — Linux ARM64 Host Compiler & Device Interfaces)

AVON Pi builds directly on AVON's single frontend, single type system, and zero-LLVM custom ARM64 (`aarch64`) backend.

---

## 1. Native Linux ARM64 Host Compiler & Syscall Parity

`av` now auto-detects `linux-arm64` at runtime via `/proc/self/exe` ELF `e_machine` (`183 = EM_AARCH64`) and ships full Linux ARM64 syscall parity:

| Intrinsic | Linux ARM64 Syscall | Purpose |
| --- | --- | --- |
| `__arg_count` / `__arg_len` / `__arg_copy` | `[sp]` saved at `[bss+8]` | CLI arguments |
| `__env_get` | `envp` table | Environment variables |
| `__cwd_get` | `getcwd` (`17`) | Working directory |
| `__dir_list` | `openat` (`O_DIRECTORY=0x4000`) + `getdents64` (`61`) | Directory listing |
| `__run_exe` | `clone(SIGCHLD)` (`220`) + `execve` (`221`) + `wait4` (`260`) | Subprocess execution |
| `__file_write` | `openat` (`0755`) + `fchmod` (`52`) | Directly executable ELF64 output |
| `__ioctl` | `ioctl` (`29`) | Linux device ioctls |
| `__fd_open` / `__fd_read` / `__fd_write` / `__fd_close` | `openat` (`56`), `read` (`63`), `write` (`64`), `close` (`57`) | Raw file descriptor I/O |

Verified live on `ubuntu-24.04-arm` CI with a **Linux-ARM64-on-ARM64 SHA-256 self-hosting fixpoint** (`av_linux_arm64_gen1 -> gen2 -> gen3`, `SHA256(gen2) == SHA256(gen3)`).

---

## 2. Project Templates (`av new --template`)

```powershell
av new my_app                    # default desktop/CLI app
av new sensor_node --template iot # Raspberry Pi + freestanding + desktop av.toml profiles
av new my_lib --template lib      # library scaffold (src/lib.av)
```

---

## 3. Linux Device-Interface Modules (`std.gpio`, `std.i2c`, `std.spi`, `std.uart`)

All four modules are pure AVON, zero-libc, return explicit `Result<T, str>`, and close file descriptors deterministically via `Drop`:

| Module | Device Path | Key APIs |
| --- | --- | --- |
| `std.gpio` | `/dev/gpiochip*` | `GpioChip::open`, `num_lines`, `request_output`, `request_input`, `GpioLine::set_value`, `get_value` (Linux GPIO v2 chardev ABI) |
| `std.i2c` | `/dev/i2c-*` | `I2cBus::open`, `set_addr`, `write_bytes`, `read_bytes`, `write_byte`, `read_byte` |
| `std.spi` | `/dev/spidev*` | `SpiDevice::open`, `configure`, `write_bytes`, `read_bytes` |
| `std.uart` | `/dev/tty*` | `UartPort::open`, `write_str`, `write_bytes`, `read_bytes` |

> **Hardware Validation Status:** All syscall/ioctl plumbing and error paths are verified live on `ubuntu-24.04-arm` CI via `examples/basics/pi_device_smoke.av`. Physical Raspberry Pi pin-level electrical validation (LED/sensor/UART loopback) remains pending until tested on a physical board.
