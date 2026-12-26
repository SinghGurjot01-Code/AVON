# AVON `v1.0.0` Benchmarks — Honest, Reproducible Results

Every benchmark below runs **identical algorithms**, asserts **exact numerical output equality** across all languages before recording any timing, and is 100% reproducible via:

```bash
python tools/scripts/run_benchmarks.py --runs 5 --hello-runs 15
```

Source code for all 4 workloads lives under [examples/benchmarks/suite/](../examples/benchmarks/suite/):
1. **`fib(35)`** — recursive Fibonacci (`9,227,465`), measuring function call & stack-frame overhead.
2. **`sieve(100k)`** — Sieve of Eratosthenes counting primes `<= 100,000` (`9,592`), measuring heap-allocated array indexing, loops, and branching.
3. **`arith(50M)`** — 50,000,000-iteration integer arithmetic & bitwise loop (`1,742,591,808`), measuring tight-loop throughput (note: AVON keeps **checked integer overflow traps enabled in `--release`**).
4. **`hello`** — cold-start process launch + print `"Hello, World!"` + exit (15-run median), plus standalone executable size and compile time.

---

## 1. Windows 11 x86-64 (Measured Locally)

**Environment:** Windows 11 AMD64 (`Windows-11-10.0.26300-SP0`)
**Verified Outputs:** `fib(35)=9227465`, `sieve(100k)=9592`, `arith(50M)=1742591808`

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.0.0 (`--release`)** | **172.8** | **22.1** | **448.1** | **14.3** | **2,560 B** | **16.2** |
| Java 21 (HotSpot JIT) | 121.6 | 93.0 | 99.2 | 67.6 | N/A (VM/JIT) | 501.9 |
| Node.js v24 (V8 JIT) | 151.1 | 59.1 | 279.3 | 55.5 | N/A (VM/JIT) | N/A |
| Python 3.14 (CPython) | 1,353.2 | 74.2 | 9,803.5 | 40.9 | N/A (VM/JIT) | N/A |

**Versions:**
- AVON: `avon 1.0.0 (x86_64-windows-pe32+, stage3-modular-self-hosted)`
- Java: `openjdk version "21.0.12.1" 2026-08-18 LTS`
- Node.js: `v24.13.1`
- Python: `Python 3.14.4`

---

## 2. Linux x86-64 (`ubuntu-latest` CI — AVON vs C, Rust, Go, Java, Node.js, Python)

**Environment:** Linux x86_64 (`Linux-7.0.0-1021-aws-x86_64-with-glibc2.43`, GitHub Actions CI run [`51909886080`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/51909886080))
**Verified Outputs:** `fib(35)=9227465`, `sieve(100k)=9592`, `arith(50M)=1742591808`

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.0.0 (`--release`)** | **62.5** | **1.5** | **144.8** | **0.1** | **8,752 B** | **1.0** |
| C (`gcc -O2`) | 13.2 | 0.8 | 28.6 | 0.4 | 15,952 B | 25.5 |
| C (`gcc -O0`) | 63.1 | 1.3 | 102.8 | 0.4 | 15,952 B | 23.8 |
| Rust (`rustc -O`) | 24.0 | 0.9 | 13.7 | 0.5 | 4,492,320 B | 47.4 |
| Go (`go build`) | 36.8 | 1.4 | 29.4 | 0.9 | 2,401,790 B | 95.6 |
| Java (HotSpot JIT) | 51.3 | 21.0 | 55.8 | 19.2 | N/A (VM/JIT) | 331.9 |
| Node.js (V8 JIT) | 91.6 | 21.6 | 249.7 | 19.8 | N/A (VM/JIT) | N/A |
| Python (CPython) | 662.2 | 16.6 | 4,450.6 | 8.4 | N/A (VM/JIT) | N/A |

**Versions:**
- AVON: `avon 1.0.0 (x86_64-linux-elf64, stage3-modular-self-hosted)`
- C (`gcc -O2` / `gcc -O0`): `gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0`
- Rust (`rustc -O`): `rustc 1.100.1 (20ddd0171 2026-11-25)`
- Go (`go build`): `go version go1.26.12 linux/amd64`
- Java (HotSpot JIT): `openjdk version "25.0.5.1" 2026-11-17 LTS`
- Node.js (V8 JIT): `Node.js v24.24.0`
- Python (CPython): `Python 3.14.4`

> **Methodology note:** All timings are end-to-end wall-clock medians (5 runs for compute workloads, 3 runs for Python compute, 15 runs for cold-start `hello`), which include runtime/VM startup for Java, Node.js, and Python (notice their `sieve(100k)` times are dominated by startup: ~19–20 ms for JVM/V8, ~8 ms for CPython). Output equality is asserted before recording every number.

---

## 3. Honest Engineering Takeaways

### Where AVON `v1.0.0` Excels
- **Tiny, zero-dependency native executables:** `2,560 bytes` on Windows PE32+ (`kernel32.dll` only) and `8,752 bytes` static zero-libc ELF64 on Linux — **1.8x smaller** than dynamically-linked `gcc` (`15,952 B`), **274x smaller** than Go (`2.40 MB`), and **513x smaller** than Rust (`4.49 MB`).
- **Instant cold startup & sub-millisecond/1 ms compile speed:** On Linux, `0.1 ms` cold start (**4x faster** than `gcc`, **5x** than Rust, **9x** than Go, **84x–198x** than Python/Java/Node) and `1.0 ms` compile time (**25.5x faster** than `gcc -O2`, **47.4x** than `rustc -O`, **95.6x** than `go build`, **331.9x** than `javac`), with **zero LLVM**.
- **Competitive with `gcc -O0` and Go on allocation-light native code:** On Ubuntu `sieve(100k)`, AVON (`1.5 ms`) is virtually tied with Go (`1.4 ms`) and `gcc -O0` (`1.3 ms`); on `fib(35)`, AVON (`62.5 ms`) slightly edges `gcc -O0` (`63.1 ms`), beats Node.js (`91.6 ms`), and is **10.6x faster** than CPython (`662.2 ms`). On `arith(50M)`, AVON (`144.8 ms`) beats Node.js (`249.7 ms`) and is **30.7x faster** than CPython (`4,450.6 ms`).

### Where AVON `v1.0.0` Is Honestly Slower (and Why)
- **Tight arithmetic loops (`arith(50M)`) and deep recursion (`fib(35)`) vs optimizing backends (`gcc -O2`, `rustc -O`, Go, HotSpot JIT):**
  - On Ubuntu `arith(50M)`, AVON (`144.8 ms`) is **1.4x slower** than `gcc -O0`, **2.6x** than Java HotSpot, **4.9x** than Go, **5.1x** than `gcc -O2`, and **10.6x** than `rustc -O`.
  - On Ubuntu `fib(35)`, AVON (`62.5 ms`) is **1.2x slower** than Java HotSpot, **1.7x** than Go, **2.6x** than `rustc -O`, and **4.7x** than `gcc -O2`.
  - On Ubuntu `sieve(100k)`, AVON (`1.5 ms`) is **1.7x slower** than `rustc -O` (`0.9 ms`) and **1.9x** than `gcc -O2` (`0.8 ms`).
  1. AVON `v1.0.0` keeps **checked integer overflow traps enabled in `--release`**, emitting overflow checks on `+`, `-`, `*` that `gcc -O2` and `rustc -O` omit (note: Rust's release mode disables overflow checks by default).
  2. AVON's custom zero-LLVM backend currently stores locals in stack slots with adjacent `rax` register caching rather than a full SSA graph-coloring register allocator, loop-carried register promotion, or function inlining.
- **Post-`v1.0` Optimization Roadmap:** Moving hot loop variables into callee-saved registers (`rbx`, `r12`–`r15`), adding simple leaf-function inlining, and eliminating provably safe range/overflow checks inside bounded loops will narrow the gap toward `gcc -O2` while preserving AVON's zero-LLVM, ~1 ms compile-time identity.
