# AVON `v1.2.0` Benchmarks — Honest, Reproducible Results

Every benchmark runs **identical algorithms**, asserts **exact numerical output equality** across all languages before recording any timing, and is 100% reproducible via:

```bash
python tools/scripts/run_benchmarks.py --runs 5 --hello-runs 15
```

Source code for all 4 workloads lives under [examples/benchmarks/suite/](../examples/benchmarks/suite/):
1. **`fib(35)`** — recursive Fibonacci (`9,227,465`), measuring function call & stack-frame overhead.
2. **`sieve(100k)`** — Sieve of Eratosthenes counting primes `<= 100,000` (`9,592`), measuring heap-allocated array indexing, loops, and branching.
3. **`arith(50M)`** — 50,000,000-iteration integer arithmetic & bitwise loop (`1,742,591,808`), measuring tight-loop throughput (AVON keeps **checked integer overflow traps enabled in `--release`**).
4. **`hello`** — cold-start process launch + print `"Hello, World!"` + exit (15-run median), plus standalone executable size and compile time.

---

## 1. Windows 11 x86-64 — `v1.2.0` Same-Run Comparison & Historical Baseline

**Environment:** Windows 11 AMD64 (`Windows-11-10.0.26300-SP0`)
**Verified Outputs:** `fib(35)=9227465`, `sieve(100k)=9592`, `arith(50M)=1742591808`

### `v1.2.0` Same-Run Results (`2026-12-27`, `--runs 5 --hello-runs 15`)

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.2.0 (`--release`)** | **138.8** | **17.4** | **123.0** | **15.6** | **2,560 B** | **15.6** |
| Java 21 (HotSpot JIT) | 148.2 | 109.6 | 144.1 | 99.4 | N/A (VM/JIT) | 742.8 |
| Node.js v24 (V8 JIT) | 217.9 | 75.4 | 128.0 | 70.9 | N/A (VM/JIT) | N/A |
| Python 3.14 (CPython) | 2,209.7 | 77.0 | 14,433.8 | 58.4 | N/A (VM/JIT) | N/A |

> **Same-run honesty note:** In this `v1.2.0` run (executed on battery/higher background load, where Java/Node/Python also ran slower in absolute ms than the plugged-in `v1.1.0` capture below), **AVON `1.2.0` beat same-run Java 21 HotSpot, Node.js v24 V8, and Python 3.14 on all 4 workloads** while keeping checked integer overflow traps enabled. Additionally, `v1.2.0`'s new A-IR optimizer passes (leaf inlining, scalar copy propagation, direct-store fusion, local DSE) shrank the self-hosted compiler binary itself by **-21.6%** (`1,462,784 B -> 1,146,368 B`).

### Earlier Plugged-In Windows 11 Reference (`v1.0.0` vs `v1.1.0`)

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| AVON 1.1.0 (`--release`, `r12`–`r15` + imm) | 98.9 | 12.8 | 146.0 | 9.1 | 2,560 B | 10.5 |
| AVON 1.0.0 (`--release`, stack locals) | 172.8 | 22.1 | 448.1 | 14.3 | 2,560 B | 16.2 |
| Java 21 (HotSpot JIT) | 90.9 | 77.4 | 89.5 | 63.8 | N/A (VM/JIT) | 455.8 |
| Node.js v24 (V8 JIT) | 129.9 | 50.4 | 78.5 | 49.1 | N/A (VM/JIT) | N/A |
| Python 3.14 (CPython) | 1,235.6 | 53.2 | 7,742.9 | 56.1 | N/A (VM/JIT) | N/A |

---

## 2. Linux x86-64 (`ubuntu-latest` CI run [`51912105675`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/51912105675) — AVON `v1.1.0` vs C, Rust, Go, Java, Node.js, Python)

**Environment:** Linux x86_64 (`Linux-7.0.0-1024-azure-x86_64-with-glibc2.43`)
**Verified Outputs:** `fib(35)=9227465`, `sieve(100k)=9592`, `arith(50M)=1742591808`

| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **AVON 1.1.0 (`--release`)** | **52.9** | **1.2** | **62.3** | **0.1** | **8,752 B** | **0.8** |
| C (`gcc -O2`) | 9.3 | 0.8 | 22.7 | 0.4 | 15,952 B | 36.2 |
| C (`gcc -O0`) | 34.4 | 1.0 | 24.3 | 0.4 | 15,952 B | 189.3 |
| Rust (`rustc -O`) | 18.5 | 0.9 | 11.8 | 0.6 | 4,492,320 B | 47.2 |
| Go (`go build`) | 32.5 | 1.6 | 23.6 | 1.0 | 2,401,790 B | 91.4 |
| Java (HotSpot JIT) | 49.5 | 26.6 | 48.1 | 24.2 | N/A (VM/JIT) | 288.4 |
| Node.js (V8 JIT) | 73.1 | 21.4 | 211.1 | 17.9 | N/A (VM/JIT) | N/A |
| Python (CPython) | 527.1 | 13.6 | 3,803.1 | 7.9 | N/A (VM/JIT) | N/A |

> **Methodology & honesty notes:**
> - Timings are end-to-end wall-clock medians (5 runs for compute, 3 for Python compute, 15 for `hello`), including VM startup for Java/Node/Python (which dominates `sieve(100k)`).
> - Note that the `v1.0.0` CI run (`51909886080`) ran on an AWS runner (`7.0.0-1021-aws`) while `v1.1.0` (`51912105675`) ran on an Azure runner (`7.0.0-1024-azure`), so compare AVON `v1.1.0` primarily against same-run competitors above (`sieve(100k)` beats Go, `arith(50M)` is **3.4× faster** than Node.js V8, **61× faster** than CPython, and within **1.3×** of Java 25 HotSpot). For an exact apples-to-apples `v1.0.0 -> v1.1.0` comparison, use the same-machine Windows 11 table in Section 1.

---

## 3. Honest Engineering Takeaways

### Where AVON `v1.2.0` Excels
- **Sub-millisecond Linux compile time & instant startup:** `0.8 ms` Linux compile (`v1.1.0` CI, **45× faster** than `gcc -O2`, **59×** than `rustc -O`, **114×** than `go build`, **360×** than `javac`) and `0.1 ms` cold start.
- **Tiny, zero-dependency native binaries:** `2,560 B` Windows PE32+ (`kernel32.dll` only, valid `CheckSum`) and `8,752 B` static zero-libc Linux ELF64; self-hosted compiler itself shrank **-21.6%** in `v1.2.0` (`1,146,368 B`).
- **Real native speed with zero LLVM:** On Windows 11 `v1.2.0`, beats same-run Java 21 HotSpot, Node.js v24 V8, and Python 3.14 across all 4 workloads while keeping checked integer overflow traps enabled.

### Where AVON `v1.2.0` Is Still Honestly Slower (and Why)
- Against same-run C (`gcc -O2`), Rust (`rustc -O`), and Go on Linux (`v1.1.0` CI baseline; `v1.2.0` Linux CI numbers will be updated once pushed):
  - `arith(50M)` (`62.3 ms`): **2.6×** slower than Go (`23.6 ms`), **2.7×** than `gcc -O2` (`22.7 ms`), **5.3×** than `rustc -O` (`11.8 ms`).
  - `fib(35)` (`52.9 ms`): **1.6×** slower than Go (`32.5 ms`), **2.9×** than `rustc -O` (`18.5 ms`), **5.7×** than `gcc -O2` (`9.3 ms`).
  - `sieve(100k)` (`1.2 ms`): **1.3×** slower than `rustc -O` (`0.9 ms`), **1.5×** than `gcc -O2` (`0.8 ms`).
- **Two exact root causes:** (1) AVON keeps **checked integer overflow traps enabled in `--release`**, whereas `gcc -O2` and `rustc -O` omit overflow checks; (2) AVON still allocates temporaries to stack slots around callee-saved home registers (`r12`–`r15` on x86-64, `x19`–`x22` on ARM64) rather than full SSA graph coloring or proven-safe loop-bounds check hoisting.
