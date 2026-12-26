# AVON Core & Freestanding (`v1.5.0`)

AVON is **one language, one frontend, and one type system** organized into three conceptual layers:

1. **AVON Core (Freestanding):** Primitive types, structs, enums, tuples, traits, generics, pattern matching, ownership/borrowing, `Option<T>` / `Result<T, E>` / `?`, checked arithmetic & bounds traps, `unsafe` raw pointers, hardware atomics (`__atomic_*`), compile-time target constants, and zero-OS modules (`std.alloc`, `std.math`, `std.array`).
2. **AVON Standard Library (Hosted):** Heap-backed and OS-backed modules (`std.io`, `std.fs`, `std.path`, `std.env`, `std.time`, `std.memory`, `std.collections`, `std.string`, `std.process`, `std.net`, `std.http`, `std.thread`, `std.sync`, `std.crypto`, `std.ffi`).
3. **AVON Platform Layer:** Target-specific binary emitters and ABIs (`windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `android-arm64`).

---

## Freestanding Compilation (`--freestanding`)

```powershell
av build firmware.av --freestanding --target linux-arm64 -o firmware.elf
av check firmware.av --freestanding
```

Or configure a profile in `av.toml`:

```toml
[profile.bare]
target = "linux-x64"
freestanding = true
release = true
```

### Binary Guarantees in `--freestanding` Mode

| Target | Guarantee |
| --- | --- |
| `windows-x64` (PE32+) | 3-section PE32+ (`.text`, `.rdata`, `.bss`) with **no `.idata` section**, `DataDirectory[IMPORT] == (0, 0)`, zero `kernel32.dll` imports, valid `CheckSum`, bare-metal `ud2; jmp $` traps. |
| `linux-x64` (ELF64) | Static `ET_EXEC EM_X86_64` with **no syscall dispatch table** and **zero `syscall` (`0F 05`) instructions**, bare-metal `ud2; jmp $` traps. |
| `linux-arm64` (ELF64) | Static `ET_EXEC EM_AARCH64` with **zero `svc #0` instructions**, bare-metal `brk #1; b .` traps. |
| `android-arm64` (`.so`) | PIC `ET_DYN EM_AARCH64` library exporting `pub fn` symbols with **zero `svc #0` instructions**. |

---

## Compile-Time Capability Diagnostics (`E115`)

Under `--freestanding`, any use of a hosted OS or heap feature fails at compile time with `error[E115]`:
- `print(...)`
- `Box::new(...)`, `Box::try_new(...)`, `Vec::new()`, `Vec::with_capacity(...)`
- `str_concat(...)` and `f"..."` formatted strings
- `extern "C" "<library>"` dynamic library imports
- OS/heap intrinsics (`__mem_alloc`, `__mem_free`, filesystem, stdio, env, time, process, threads, networking, OS crypto)

Checked integer overflow, division-by-zero, array bounds checks, `assert`, `panic`, and `Option`/`Result` `unwrap` remain active using bare-metal trap instructions (`ud2` on x86-64, `brk #1` on ARM64).

---

## Compile-Time Target Constants

Available in both `const` declarations and runtime expressions (constant-folded by the optimizer):

| Constant | Type | Values |
| --- | --- | --- |
| `TARGET_OS` | `str` | `"windows"`, `"linux"`, `"macos"`, `"android"` |
| `TARGET_ARCH` | `str` | `"x86_64"`, `"aarch64"` |
| `TARGET_FREESTANDING` | `bool` | `true` under `--freestanding`, `false` otherwise |
| `TARGET_PTR_BITS` | `i64` | `64` |
| `TARGET_OS_ID` | `i64` | `0=windows-x64`, `1=linux-x64`, `2=linux-arm64`, `3=macos-arm64`, `4=android-arm64` |

---

## Freestanding Allocators (`std.alloc`)

```avon
import std.alloc

fn main() {
    mut storage: [i64; 16] = [0; 16]
    let base = ((&mut storage[0]) as *mut i64) as *mut u8
    mut bump = BumpBuffer::from_raw(base, 128)
    let p = bump.alloc_i64(42)
    assert(!p.is_null())
    unsafe { assert(*p == 42) }
    bump.reset()
}
```
