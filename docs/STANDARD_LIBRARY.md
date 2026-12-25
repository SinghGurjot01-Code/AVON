# AVON Standard Library Specification

**Status:** `v0.3.0` implements `std.io` (including `print_str`, `eprint`, `eprintln`, `read_line`), `std.env` (`args`, `var`, `current_dir`), `std.time` (`now_ms`, `sleep_ms`, `elapsed_ms`), `std.math`, `std.string`, `std.array`, `std.fs`, `std.path`, and `std.collections` (`IntMap`, `StrMap`, `IntSet`, `StrSet` with `impl` methods + generic `Stack<T>`) in pure AVON under `std\` (plus built-in generic `Vec<T>`); `std.net`, `std.http`, `std.thread`, `std.sync`, `std.crypto`, `std.process` remain planned for `v0.5.0+`.

---

## 1. Naming Convention (Approved)

Singular canonical module names under `std.`:

| Module | Directory | Milestone | Responsibility |
| --- | --- | --- | --- |
| `std.io` | `std/io/` | `v0.1.0` / `v0.3.0` | `println`, `print_str`, `eprint`, `eprintln`, `read_line`, primitive print helpers |
| `std.env` | `std/env/` | `v0.3.0` | `args() -> Vec<str>`, `var(name: str) -> Option<str>`, `current_dir() -> Result<str, str>` |
| `std.time` | `std/time/` | `v0.3.0` | `now_ms() -> i64`, `sleep_ms(ms: i64)`, `elapsed_ms(start_ms: i64) -> i64` |
| `std.math` | `std/math/` | `v0.1.0` (core) | `abs`, `min`, `max`, `clamp`, `pow_i64`, `gcd`, `sqrt_f64` |
| `std.string` | `std/strings/` | `v0.1.0` (core) | UTF-8 `is_empty`, `concat`, `concat3`, `eq`, `count_byte`, `index_of_byte` |
| `std.array` | `std/array/` | `v0.1.0` (core) | Slice helpers (`sum_i32`, `min_i32`, `max_i32`, `contains_i32`, `index_of_i32`) |
| `std.collections` | `std/collections/` | `v0.2.0` / `v0.3.0` | `IntMap`, `StrMap`, `IntSet`, `StrSet` (`impl` methods + free fns), generic `Stack<T>` |
| `std.fs` | `std/filesystem/` | `v0.2.0` | `read_file`, `write_file`, `append_file`, `exists`, `metadata`, `list_dir` (returning `Result`) |
| `std.path` | `std/path/` | `v0.2.0` | Cross-platform `join`, `file_name`, `parent`, `extension`, `has_ext` |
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
