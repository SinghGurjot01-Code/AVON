# AVON Standard Library Specification

**Status:** `v0.2.0` implements `std.io`, `std.math`, `std.string`, `std.array`, `std.fs`, `std.path`, and `std.collections` (`IntMap`, `StrMap`, `IntSet`, `StrSet`) in pure AVON under `D:\AVON\std\` (plus built-in generic `Vec<T>`); `std.time`, `std.net`, `std.http`, `std.thread`, `std.sync`, `std.crypto`, `std.process` remain planned for `v0.3.0+`.

---

## 1. Naming Convention (Approved)

Singular canonical module names under `std.`:

| Module | Directory | Milestone | Responsibility |
| --- | --- | --- | --- |
| `std.io` | `std/io/` | `v0.1.0` (core) | `print`, `write`, `eprint`, `read_line`, stdin/stdout/stderr |
| `std.math` | `std/math/` | `v0.1.0` (core) | `abs`, `min`, `max`, `clamp`, wrapping/saturating/checked arithmetic |
| `std.string` | `std/strings/` | `v0.1.0` (core) | UTF-8 `byte_len`, `char_count`, equality, slicing, explicit allocating `String` / `concat` |
| `std.array` | `std/array/` | `v0.1.0` (core) | Fixed-array & slice helpers, allocator-backed `List<T>` / dynamic array |
| `std.collections` | `std/collections/` | `v0.2.0+` | `HashMap<K, V>`, `HashSet<T>`, `Deque<T>` |
| `std.fs` | `std/filesystem/` | `v0.2.0` | `read_file`, `write_file`, `exists`, directory operations (returning `Result`) |
| `std.path` | `std/path/` | `v0.2.0` | Cross-platform path join, basename, extension, normalize |
| `std.time` | `std/time/` | `v0.3.0+` | Monotonic clocks, durations, wall-clock timestamps |
| `std.net` | `std/networking/` | `v0.5.0` | TCP/UDP sockets, DNS |
| `std.http` | `std/networking/` | `v0.5.0` | HTTP/1.1 client & server foundation |
| `std.thread` | `std/concurrency/` | `v0.5.0` | OS threads & join handles |
| `std.sync` | `std/concurrency/` | `v0.5.0` | Mutex, CondVar, atomics, channels |
| `std.crypto` | planned | `v0.5.0+` | Reviewed platform/audited crypto bindings (never hand-rolled primitives) |
| `std.process` | planned | `v0.3.0+` | CLI args, env vars, exit codes, child processes |

---

## 2. Zero-Hidden-Allocation Rule

- `str` represents an immutable borrowed/static UTF-8 byte slice `{ ptr, len }`.
- Operations that allocate memory (e.g., building a concatenated string or resizing a dynamic array) belong on explicit owned types (`String`, `List<T>`) backed by an explicit allocator parameter or documented default allocator — never hidden behind `str + str`.
