# AVON v0.7.0 — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **Networking (`std.net`, `std.http`):** Native TCP & UDP sockets (`Ipv4Addr`, `SocketAddr`, `TcpStream`, `TcpListener`, `UdpSocket` with `Drop` RAII) and HTTP/1.1 client/server (`HttpRequest`, `HttpResponse`, `http_get`, `http_post`, `HttpServer` with `fn` pointer handlers) on Windows Winsock2 and direct Linux syscalls.
- **Concurrency (`std.thread`, `std.sync`):** Native OS threads (`spawn`, `spawn_arg`, `JoinHandle` with `Drop` auto-join) on Windows `CreateThread` and Linux `clone`/`futex`, hardware atomics (`AtomicI64`), `Mutex<T>`/`MutexGuard<T>` RAII, and thread-safe MPSC `Channel<T>`.
- **Audited OS-Backed `std.crypto`:** Windows CNG (`BCryptGenRandom`, `BCryptHash` SHA-256 & HMAC-SHA256) and Linux `getrandom(2)` + kernel `AF_ALG` (with documented FIPS 180-4 / RFC 2104 fallback), plus `hex_encode` and `constant_time_eq`.
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `avon-v0.7.0-windows-x86_64.zip` (544108 bytes): `9AAF2B6023261A230DDCE0276B76F201B398C37A08339B023A363741530E2107`
- `bin/av.exe` (1231360 bytes): `D152114CFFEFDBB6C04204E759944099E0EB4004D561F2C32F79F3B57367E0D3`
