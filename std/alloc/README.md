# `std.alloc` — Freestanding Allocator Interfaces

Pure-AVON, zero-OS, zero-heap allocator module (`std/alloc/alloc.av`) compatible with both `--freestanding` and hosted builds.

- `trait Allocator` (`alloc_bytes`, `used`, `capacity`, `reset`)
- `struct BumpBuffer` — 8-byte aligned linear bump allocator over any caller-supplied stack or static byte buffer
- `struct FixedPool` — O(1) fixed-block pool allocator with an embedded intrusive freelist and pointer-bounds/alignment validation on `free_block`
