# AVON Standard Library (`v2.0.0` — 24 Pure-AVON Modules)

All 24 standard-library modules are implemented in pure AVON under `std/` with zero CRT/libc dependencies, cross-platform Windows & Linux syscall parity, and verified zero-symbol-collision interoperability. Core freestanding modules (`std.alloc`, `std.hal`, `std.math`, `std.array`) work in `--freestanding` mode with zero OS dependencies.

| Module | Source | Key APIs |
| --- | --- | --- |
| `std.io` | `std/io/io.av` | `println`, `print_str`, `eprint`, `eprintln`, `read_line` |
| `std.math` | `std/math/math.av` | `abs`, `min`, `max`, `clamp`, `pow_i64`, `gcd`, `sqrt_f64` |
| `std.string` | `std/strings/string.av` | `is_empty`, `concat`, `concat3`, `eq`, `count_byte`, `index_of_byte`, `i64_to_str`, `u64_to_str`, `f64_to_str`, `bool_to_str` |
| `std.array` | `std/array/array.av` | `sum_i32`, `min_i32`, `max_i32`, `contains_i32`, `index_of_i32` |
| `std.collections` | `std/collections/collections.av` | Generic `Map<K: Hash + Eq, V>`, `Set<T: Hash + Eq>`, `Stack<T>`, `Hash`/`Eq` traits, `IntMap`, `StrMap`, `IntSet`, `StrSet` |
| `std.fs` | `std/filesystem/fs.av` | `read_file`, `write_file`, `append_file`, `remove_file`, `create_dir`, `remove_dir`, `read_dir`, `exists`, `is_file`, `is_dir`, `metadata` |
| `std.path` | `std/path/path.av` | `join`, `file_name`, `parent`, `extension`, `has_ext` |
| `std.env` | `std/env/env.av` | `args() -> Vec<str>`, `var(name: str) -> Option<str>`, `current_dir() -> Result<str, str>` |
| `std.time` | `std/time/time.av` | `now_ms() -> i64`, `sleep_ms(ms: i64)`, `elapsed_ms(start_ms: i64) -> i64` |
| `std.memory` | `std/memory/memory.av` | `Arena` (bump allocator with automatic `Drop`), `Rc<T>` (reference-counted pointer with automatic `Drop`) |
| `std.process` | `std/process/process.av` | `run_command(cmd: str) -> Result<i64, str>` (Windows `CreateProcessA` / Linux `fork`+`execve`+`wait4`) |
| `std.net` | `std/networking/net.av` | `Ipv4Addr::parse`, `TcpListener`, `TcpStream`, `UdpSocket` (RAII `Drop` socket cleanup; Winsock2 / Linux sockets) |
| `std.http` | `std/networking/http.av` | `http_get`, `http_post`, `HttpRequest`, `HttpResponse`, `HttpServer::bind`/`serve_one` (with `fn` pointer / lambda handlers) |
| `std.thread` | `std/concurrency/thread.av` | `spawn`, `spawn_arg`, `JoinHandle` (RAII `Drop` auto-join; Win32 threads / Linux `clone`+`futex`) |
| `std.sync` | `std/sync/sync.av` | `AtomicI64` (`load`/`store`/`fetch_add`/`compare_exchange`), `Mutex<T>` & `MutexGuard<T>` (RAII unlock), MPSC `Channel<T>` |
| `std.crypto` | `std/crypto/crypto.av` | Audited OS-backed `random_bytes`, `sha256`, `sha256_hex`, `hmac_sha256_hex` (Windows CNG `bcrypt.dll` / Linux `getrandom` + `AF_ALG`) |
| `std.ffi` | `std/ffi/ffi.av` | C string FFI helpers: `cstr_len`, `cstr_to_str`, `str_to_cstr` |
| `std.alloc` | `std/alloc/alloc.av` | **Freestanding** zero-OS allocators: `Allocator` trait, `BumpBuffer`, `FixedPool` |
| `std.gpio` | `std/gpio/gpio.av` | Linux GPIO v2 chardev (`/dev/gpiochip*`): `GpioChip`, `GpioLine` (`Drop`), `open`, `num_lines`, `request_output`/`request_input`, `set_value`, `get_value` *(Pi hardware validation pending)* |
| `std.i2c` | `std/i2c/i2c.av` | Linux `i2c-dev` (`/dev/i2c-*`): `I2cBus` (`Drop`), `open`, `set_addr`, `write_bytes`, `read_bytes`, `write_byte`, `read_byte` *(Pi hardware validation pending)* |
| `std.spi` | `std/spi/spi.av` | Linux `spidev` (`/dev/spidev*`): `SpiDevice` (`Drop`), `open`, `configure`, `write_bytes`, `read_bytes` *(Pi hardware validation pending)* |
| `std.uart` | `std/uart/uart.av` | Linux serial/UART (`/dev/tty*`): `UartPort` (`Drop`), `open`, `write_str`, `write_bytes`, `read_bytes` *(Pi hardware validation pending)* |
| `std.hal` | `std/hal/hal.av` | **Freestanding** bare-metal HAL: `mmio_read/write_u32/u8`, `mmio_set/clear_bits`, `cpu_halt`, `Lm3sUart0`, `SysTick` *(QEMU Cortex-M3 verified; silicon pending)* |
| `std.json` | `std/json/json.av` | Explicit `enum JsonValue` + arena-backed `JsonDoc` (`Drop`), `parse`, `get`, `at`, `len`, `value`, `stringify` (no `Any`/reflection; depth limit `64`) |

> Plus built-in compiler-supported core types: `Option<T>`, `Result<T, E>`, `Box<T>`, `Vec<T>` (`Vector<T>`), `Drop` trait, and `str` methods (`.len()`, `.byte_at()`, `.slice()`, `.starts_with()`, `.ends_with()`, `.contains()`).
