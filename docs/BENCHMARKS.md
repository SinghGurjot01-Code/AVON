# AVON `v2.3.0` Benchmarks — Honest, Reproducible Results

Every benchmark runs **identical algorithms**, asserts **exact numerical/string output equality** across all languages before recording any timing, and uses strict IEEE-754 floating-point semantics (`-ffp-contract=off` for Clang `-O2` so FMA contraction does not diverge on `mandel400`).

Reproduce the full 9-workload suite from [examples/benchmarks/suite/](../examples/benchmarks/suite/):

```bash
python tools/scripts/run_benchmarks.py --runs 9 --hello-runs 15
```

---

## 0. Windows 11 x86-64 — `v2.3.0` Same-Session Results (9 runs, 15 for `hello`)

**Host:** Windows 11 (`Windows-11-10.0.26300-SP0`, AMD64, AMD Ryzen 5 7235HS 4C/8T, 16 GB RAM)
**Toolchains:** AVON `v2.3.0` (zero LLVM, zero CRT/libc, checked overflow & bounds ON by default, source-mapped panics, self-TCO + 1-level recursive self-inlining + direct GPR ALU/`lea x3`), Zig `0.16.0`, Clang `21.1.0`, OpenJDK `21.0.12.1`, Node.js `v24.13.1`, Python `3.14.4`.

| Workload | **`v2.3.0` `av_rel`** | `av_dbg` | `zig_safe` | vs `zig_safe` | `zig_fast` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | **15.42** | 14.25 | 16.39 | **0.94×** | 14.98 | 16.86 | 99.10 | 81.83 | 59.34 |
| `fib35` | **96.41** | 163.47 | 101.52 | **0.95×** | 68.21 | 74.68 | 193.09 | 293.44 | 2,796.90 |
| `sieve100k` | **21.12** | 23.77 | 21.31 | **0.99×** | 23.09 | 28.25 | 154.68 | 116.34 | 82.49 |
| `collatz500k` | **176.12** | 228.59 | 169.85 | **1.04×** | 99.55 | 98.22 | 246.16 | 1,325.14 | 13,541.12 |
| `fib40` | **926.82** | 1,650.51 | 869.58 | **1.07×** | 553.64 | 594.59 | 824.78 | 2,247.30 | — |
| `qsort50k` | **25.01** | 27.59 | 19.36 | **1.29×** | 20.46 | 21.61 | 138.99 | 106.81 | 203.69 |
| `mandel400` | **76.17** | 187.75 | 58.14 | **1.31×** | 58.99 | 62.45 | 154.34 | 128.98 | 2,416.88 |
| `sieve1m` | **45.33** | 47.37 | 33.06 | 1.37× | 26.01 | 32.68 | 163.91 | 119.42 | 186.34 |
| `arith50m` | **88.43** | 120.33 | 53.03 | 1.67× | 55.40 | 48.40 | 200.38 | 178.13 | 12,004.54 |

- **`hello` binary sizes:** `av_rel` **2,560 B** | `av_dbg` **2,560 B** | `c_o2` **189,952 B** | `zig_fast` **805,888 B** | `zig_safe` **879,104 B** (**343× smaller** than `zig_safe`).
- **Self-compile (`av build compiler/main.av --release`):** `3,170.9 ms`, `1,564,160 B`.
- **Major `v2.3.0` wins:** **7 of 9 workloads are within `0.94×–1.31×` of `Zig ReleaseSafe`** — and AVON now **beats `Zig ReleaseSafe` on 3 workloads** (`hello` `0.94×`, `fib35` `0.95×` down from `1.56×` in `v2.2.0`, `sieve100k` `0.99×`), while slashing `fib40` from `1.60×` → **`1.07×`** and `arith50m` from `1.89×` → **`1.67×`**.

### Live Linux x86-64 CI Results (`v2.3.0`, run [`52916523902`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52916523902))

**Environment:** Linux `x86_64` (`Linux-7.0.0-1024-azure-x86_64-with-glibc2.43`, job `163826590004`, `--runs 5 --hello-runs 15`)

| Workload | **`v2.3.0` `av_rel`** | `av_dbg` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `fib35` | **41.16** | 57.00 | 27.77 | 77.58 | 113.46 | 802.71 |
| `fib40` | **458.59** | 643.84 | 314.72 | 479.36 | 963.44 | — |
| `sieve100k` | **1.31** | 1.37 | 1.01 | 33.43 | 31.51 | 13.89 |
| `sieve1m` | **17.43** | 15.75 | 8.02 | 56.66 | 38.84 | 45.80 |
| `arith50m` | **36.58** | 59.29 | 16.42 | 66.89 | 68.51 | 3,457.35 |
| `collatz500k` | **133.50** | 190.13 | 75.97 | 154.03 | 644.95 | 5,535.77 |
| `mandel400` | **69.03** | 91.03 | 30.97 | 68.03 | 62.11 | 778.45 |
| `qsort50k` | **6.66** | 7.51 | 4.12 | 45.30 | 43.31 | 67.25 |
| `hello` | **0.16** | 0.15 | 0.43 | 28.40 | 24.84 | 10.59 |

- **Linux `v2.3.0` highlights:** `fib35` **41.16 ms** (**1.87× faster** than `v2.2.0` `76.97 ms`), `fib40` **458.59 ms** (**1.85× faster** than `v2.2.0`, **beats Java 21 JIT** `479.36 ms`), `arith50m` **36.58 ms** (**1.30× faster** than `v2.2.0`), `hello` **0.16 ms** (`8,752 B` vs Clang `-O2` `0.43 ms` / `16,000 B`), self-compile **`1,397.4 ms`** (`1,553,520 B`).

---

# Historical: AVON `v2.2.0` Benchmarks

## 0. Windows 11 x86-64 — `v2.2.0` Same-Session IQR Results (9 runs, 15 for `hello`)

**Host:** Windows 11 (`Windows-11-10.0.26300-SP0`, AMD64, AMD Ryzen 5 7235HS 4C/8T, 16 GB RAM)
**Toolchains:** AVON `v2.2.0` (zero LLVM, zero CRT/libc, checked overflow & bounds ON by default), Zig `0.16.0`, Clang `21.1.0`, OpenJDK `21.0.12.1`, Node.js `v24.13.1`, Python `3.14.4`.

| Workload | **`v2.2.0` `av_rel` med [Q1–Q3]** | IQR | `av_dbg` | `zig_safe` [Q1–Q3] | vs `zig_safe` | `zig_fast` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | **15.12** [14.62–15.43] | 0.81 | 15.28 | 15.63 [14.69–16.09] | **0.97×** | 19.06 | 19.29 | 106.30 | 76.27 | 58.03 |
| `collatz500k` | **179.67** [176.36–181.78] | 5.42 | 223.57 | 167.06 [163.83–172.13] | **1.08×** | 100.89 | 101.86 | 246.98 | 1,328.81 | 16,128.40 |
| `sieve100k` | **19.66** [18.70–20.34] | 1.64 | 18.75 | 16.76 [16.22–17.16] | **1.17×** | 15.14 | 17.55 | 122.46 | 80.32 | 63.45 |
| `sieve1m` | **32.70** [32.15–33.27] | 1.12 | 35.48 | 27.42 [26.91–28.30] | **1.19×** | 23.42 | 26.60 | 127.62 | 87.65 | 145.53 |
| `qsort50k` | **26.00** [25.57–29.75] | 4.18 | 27.71 | 20.11 [19.64–20.50] | **1.29×** | 22.05 | 22.39 | 141.92 | 102.81 | 199.34 |
| `mandel400` | **77.47** [76.31–77.75] | 1.45 | 182.39 | 59.09 [58.45–60.43] | **1.31×** | 59.50 | 62.02 | 156.36 | 123.74 | 2,392.33 |
| `fib35` | **117.73** [115.90–121.04] | 5.14 | 136.80 | 75.43 [74.18–77.70] | 1.56× | 54.87 | 59.10 | 153.05 | 232.33 | 2,225.24 |
| `fib40` | **1,159.43** [1,147.78–1,168.85] | 21.08 | 1,313.43 | 722.81 [706.46–729.21] | 1.60× | 431.66 | 473.11 | 648.73 | 1,760.09 | — |
| `arith50m` | **80.34** [79.72–81.22] | 1.50 | 94.11 | 42.52 [40.52–45.08] | 1.89× | 45.42 | 41.00 | 158.36 | 131.20 | 9,923.36 |

- **`hello` binary sizes:** `av_rel` **2,560 B** | `av_dbg` **2,560 B** | `c_o2` **189,952 B** | `zig_fast` **805,888 B** | `zig_safe` **879,104 B** (**343× smaller** than `zig_safe`).
- **Self-compile (`av build compiler/main.av --release`):** `2,785.6 ms`, `1,468,928 B`.
- **What `v2.2.0` improved directly (back-to-back vs `v2.1.0` binaries on same host):** `sieve1m` **+13.1%** (`33.62 → 29.72 ms`), `qsort50k` **+7.5%** (`23.00 → 21.39 ms`), `arith50m` **+1.2%** (`75.61 → 74.70 ms`, zero `[rbp - 0xa0]` spill, `n` kept in `rdi`, `t1` in `r15`, frame `0x120 → 0xd0`), `fib40` **+1.2%** (`1,193.63 → 1,179.88 ms`), `mandel400` flat (`70.68 → 70.74 ms`; all 6 float constants + `2.0 / size` + `2.5 / size` hoisted above both loops, zero `divsd` in loops).
- **6 of 9 workloads are now within `0.97×–1.31×` of `Zig ReleaseSafe`.** Remaining 3 (`fib35`, `fib40`, `arith50m`) are the primary `v2.3.0` targets (bounded 1-level recursive self-inlining, TCO, `op == 26` `skip_st`, multi-block liveness + linear-scan regalloc).

### Live Linux x86-64 CI Results (`v2.2.0`, run [`52239988626`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52239988626))

**Environment:** Linux `x86_64` (`Linux-7.0.0-1024-azure-x86_64-with-glibc2.43`, job `161547397017`, `--runs 5 --hello-runs 15`, **`xmm6–xmm13` enabled on SysV Linux x64**)

| Workload | **`v2.2.0` `av_rel`** | `av_dbg` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `fib35` | **76.97** | 85.73 | 29.10 | 73.51 | 133.68 | 1,139.53 |
| `fib40` | **848.35** | 945.63 | 312.38 | 412.27 | 1,178.23 | — |
| `sieve100k` | **1.60** | 1.78 | 1.30 | 36.06 | 35.22 | 16.48 |
| `sieve1m` | **13.59** | 16.07 | 6.63 | 57.20 | 41.87 | 53.05 |
| `arith50m` | **47.61** | 57.98 | 16.40 | 72.40 | 68.83 | 4,327.11 |
| `collatz500k` | **115.47** | 145.25 | 62.21 | 131.19 | 963.44 | 7,076.65 |
| `mandel400` | **45.02** | 119.14 | 33.96 | 74.84 | 66.87 | 1,124.25 |
| `qsort50k` | **7.81** | 8.52 | 4.19 | 46.59 | 47.69 | 85.26 |
| `hello` | **0.28** | 0.27 | 0.70 | 32.12 | 28.72 | 12.04 |

- **`mandel400` speedup from `av_dbg` (`119.14`) → `av_rel` (`45.02`):** **2.65× faster** (`1.33×` of Clang `-O2`, `1.66×` faster than Java 21, `1.49×` faster than Node v24, `25×` faster than Python)!
- **`hello` binary sizes:** `av_rel` **8,752 B**, `c_o2` **16,000 B**; self-compile `1,930.9 ms` (`1,461,264 B`).
- *Note:* Different cloud runner CPU vs `v2.1.0` (`azure` vs `aws`), so compare same-run columns (`av_rel` vs `av_dbg`/`c_o2`/`java`/`node`/`py`) rather than raw cross-runner ms.

---

# Historical: AVON `v2.1.0` Benchmarks

Every benchmark runs **identical algorithms**, asserts **exact numerical/string output equality** across all languages before recording any timing, and uses strict IEEE-754 floating-point semantics (`-ffp-contract=off` for Clang `-O2` so FMA contraction does not diverge on `mandel400`).

Reproduce the full 9-workload suite from [examples/benchmarks/suite/](../examples/benchmarks/suite/):

```bash
python tools/scripts/run_benchmarks.py --runs 5 --hello-runs 15
```

Workloads:
1. **`fib35`** (`9227465`) & **`fib40`** (`102334155`) — recursive Fibonacci (call & frame overhead).
2. **`sieve100k`** (`9592`) & **`sieve1m`** (`78498`) — Sieve of Eratosthenes (`Vec<i64>` indexing, loops, branches).
3. **`arith50m`** (`1742591808`) — 50M-iteration integer & bitwise loop (overflow checks remain ON unless mathematically proven safe).
4. **`collatz500k`** (`62134795`) — Collatz stopping-time sum `1..500,000` (inlining, branching, shifts).
5. **`mandel400`** (`10652928`) — 400×400 Mandelbrot (`max_iter=200`, strict IEEE-754 `f64`).
6. **`qsort50k`** (`1629877284`) — recursive quicksort over 50,000 deterministic PRNG integers (`&mut Vec<i64>` reborrowing).
7. **`hello`** (`Hello, World!`) — cold-start process latency (15-run median), binary size, and compile time.

---

## 1. Windows 11 x86-64 — `v2.1.0` Same-Run Results vs `v2.0.0` Baseline

**Host:** Windows 11 (`Windows-11-10.0.26300-SP0`, AMD64, AMD Ryzen 5 7235HS 4C/8T, 16 GB RAM)
**Toolchains:**
- **AVON** `v2.1.0` (zero LLVM, zero CRT/libc, checked overflow & bounds ON by default) — benchmarked on the pre-version-bump fixpoint (`70F83255...F1A0248`; identical codegen to final `v2.1.0` bump)
- **Zig** `0.16.0` (`-OReleaseSafe` and `-OReleaseFast`)
- **Clang** `21.1.0` (`-O2 -ffp-contract=off`, via `zig cc`)
- **Java** OpenJDK `21.0.12.1` (HotSpot JIT)
- **Node.js** `v24.13.1` (V8 JIT)
- **Python** `3.14.4` (CPython)

### Execution Time — Median (ms, lower is better)

| Workload | `v2.0.0` `av_rel` | **`v2.1.0` `av_rel`** | Speedup vs `v2.0.0` | `v2.1.0` `av_dbg` | `zig_safe` | `zig_fast` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `fib35` | 135.69 | **114.53** | **1.18×** | 129.06 | 74.08 | 51.85 | 53.38 | 143.64 | 214.76 | 2,149.94 |
| `fib40` | 1,445.03 | **1,150.13** | **1.26×** | 1,289.64 | 676.50 | 423.62 | 445.40 | 612.18 | 1,682.78 | — |
| `sieve100k` | 12.31 | **16.01** | *(noise)* | 16.06 | 15.76 | 15.34 | 16.93 | 115.49 | 76.17 | 65.58 |
| `sieve1m` | 34.33 | **33.61** | **1.02×** | 37.31 | 29.13 | 22.50 | 23.84 | 118.24 | 83.77 | 137.62 |
| `arith50m` | 127.36 | **78.53** | **1.62×** | 94.54 | 41.27 | 43.71 | 38.33 | 140.41 | 123.47 | 8,900.00 |
| `collatz500k` | 305.85 | **179.10** | **1.71×** | 217.30 | 162.60 | 101.01 | 99.76 | 237.30 | 1,300.06 | 12,954.88 |
| `mandel400` | 177.57 | **75.49** | **2.35×** | 178.75 | 58.82 | 57.72 | 66.42 | 147.86 | 119.94 | 2,339.10 |
| `qsort50k` | 28.12 | **24.96** | **1.13×** | 26.33 | 19.15 | 19.81 | 21.85 | 125.01 | 94.16 | 199.78 |
| `hello` | 10.41 | **13.76** | *(noise)* | 13.66 | 14.56 | 15.82 | 16.30 | 96.58 | 69.03 | 56.40 |

> **Noise note:** Both `sieve100k` and `hello` are dominated by Windows process-launch latency (~13–16 ms); compare same-run columns (`v2.1.0` vs `zig_safe`/`c_o2`) rather than cross-session launch jitter (`v2.0.0` was captured in an earlier session at ~10 ms launch overhead). Note that `qsort50k` in `v2.0.0` ran the iterative variant because recursive `&mut Vec<i64>` reborrowing was broken until `v2.1.0`; in `v2.1.0` all languages run identical recursive quicksort.

### Compile Time & Binary Size

| Metric | `av_dbg` | **`av_rel`** | `c_o2` | `java` | `zig_fast` | `zig_safe` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Median compile time (9 progs) | **16.9 ms** | **17.8 ms** | 448.8 ms | 759.0 ms | 13,393.6 ms | 16,915.3 ms |
| `hello` standalone binary | **2,560 B** | **2,560 B** | 189,952 B | N/A (JVM) | 805,888 B | 879,104 B |
| Self-compile (`av build compiler/main.av --release`) | — | **2,431.9 ms / 1,438,720 B** | — | — | — | — |

---

## 2. What Changed in `v2.1.0`

- **Fixed `&mut` parameter reborrowing** in `compiler/semantic/semantic.av` while preserving double-`&mut` alias rejection (`E092`).
- **Fixed Android ARM64 `.so` 16 KB `PT_LOAD` alignment** and added `DT_SONAME = "libavon.so"` in `compiler/linker/elf_arm64_writer.av`.
- **Removed duplicate `opt_run(s)` calls** in `compiler/main.av` and expanded small-helper inlining thresholds in `compiler/optimizer/optimizer.av`.
- **Major x86-64 `--release` codegen upgrades** in `compiler/codegen/codegen.av`:
  - Fixed a longstanding register-allocator bug (`lm+8 != 0` was banning **all** local variables and parameters from home registers because `lm+8` stores the type ID, not a ban flag!).
  - Expanded home registers to `7` GPRs on Win64 (`r12–r15, rbx, rsi, rdi`) / `5` on SysV Linux (`r12–r15, rbx`) and added `xmm6–xmm13` float home registers on Win64 `--release`.
  - Switched both int and XMM allocators to nested loop-depth weighting (`16^depth`), prioritized locals/params over short-lived 1-def-1-use temps, and boosted cross-call values.
  - Added conservative, mathematically sound `build_no_trap_flags` interval/induction-variable/guarded-subtraction range analysis (`--release` only) to omit `jo` **only** when overflow is provably impossible (`arith50m` loop, `fib` `n-1`/`n-2` after `if n <= 1`). All unprovable arithmetic stays checked (verified by `exit 101` trap tests).
  - Added `lea [rax+rax*2]` / `shl` strength reduction (on `NO_TRAP` ops only), direct GPR-reg / GPR-imm ALU, `copy-coalescing` (`skip_j`, extended to bitwise/shifts), `op 17 -> ret` & `op 17 -> 1-arg call` peepholes, dead temp-store skipping (sound `ns_is64` + alias guarded), and fused `cmp`/`ucomisd` + inverted `jcc`.

---

## 3. Honest Engineering Assessment

### Where `v2.1.0` Excels
- **Floating-point & tight loops jumped `1.6×–2.35×`:** `mandel400` (`75.49 ms`, **2.35×** faster than `v2.0.0`, **2.37×** faster than `av_dbg`, **1.96×** faster than Java 21, **1.59×** faster than Node v24, **31×** faster than Python, within **1.14×** of Clang `-O2`!).
- **Within `1.10×–1.30×` of `Zig ReleaseSafe` on `collatz500k` (`1.10×`), `sieve1m` (`1.15×`), `mandel400` (`1.28×`), `qsort50k` (`1.30×`)** — with **zero LLVM** and **950× faster** compile times (`17.8 ms` vs `16,915 ms`).
- **Tiny native binaries & instant cold start:** `2,560 B` PE32+ (`kernel32.dll` only) and `13.76 ms` cold start — fastest in the table.

### Remaining Gaps vs `Zig ReleaseSafe` / `Clang -O2` (and Why)
- **`arith50m` (`78.53 ms` vs `41.27 ms` `zig_safe` / `38.33 ms` `c_o2`, `1.90×–2.05×`):** One intermediate temp (`t1 = i * 3`) still spills to `[rbp - 0xa0]` inside the 50M loop; full linear-scan or SSA temp allocation will remove it.
- **`fib35` / `fib40` (`114.53 ms / 1,150.13 ms` vs `74.08 / 676.50 ms` `zig_safe`, `1.55×–1.70×`):** Still uses a full `0xe0`-byte stack frame and lacks base-case specialization/unrolling that LLVM performs.
- **ARM64 & Linux x86-64:** ARM64 (`linux-arm64`, `macos-arm64`, `android-arm64`) now includes the full Stage C port (`x19–x26`, `d8–d15`, `NO_TRAP`, `add lsl #1`/`lsl` strength reduction, direct 3-op ALU/FP, copy-coalescing, fused `cmp`/`fcmp`+`b.cc`), shrinking `av_linux_arm64 --release` to `1,751,888 B` (`-12.1%`) with `420,658` instructions cleanly decoded by Capstone AArch64. Runtime ARM64 numbers will be captured on `ubuntu-24.04-arm` CI once pushed. (SysV Linux x86-64 gets `5` GPR home regs + fusion + range proofs, without Win64-only `xmm6–xmm13` yet.)

---

## 4. Live Linux x86-64 CI Results (`v2.1.0`, run [`52223967619`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52223967619))

**Environment:** Linux `x86_64` (`Linux-7.0.0-1021-aws-x86_64-with-glibc2.43`, job `161496550201`, `--runs 5 --hello-runs 15`)

| Workload | **`av_rel`** | `av_dbg` | `c_o2` | `java` | `node` | `py` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `fib35` | **38.90** | 44.31 | 21.48 | 53.96 | 95.78 | 663.40 |
| `fib40` | **428.09** | 480.83 | 231.58 | 342.28 | 804.63 | — |
| `sieve100k` | **1.01** | 1.09 | 0.80 | 24.57 | 27.96 | 11.55 |
| `sieve1m` | **13.30** | 12.75 | 7.38 | 42.67 | 32.73 | 38.33 |
| `arith50m` | **39.70** | 49.55 | 13.71 | 57.44 | 251.92 | 2,913.00 |
| `collatz500k` | **131.37** | 158.20 | 64.73 | 116.25 | 546.66 | 4,630.15 |
| `mandel400` | **75.48** | 72.65 | 24.90 | 52.74 | 51.95 | 665.69 |
| `qsort50k` | **5.56** | 6.00 | 3.42 | 39.94 | 37.36 | 58.13 |
| `hello` | **0.12** | 0.12 | 0.39 | 23.27 | 20.97 | 8.66 |

- **Self-compile (`av build compiler/main.av --release`):** **`972.6 ms`**, `1,457,168 B`
- **`hello` binary sizes:** `av_rel=8,752 B`, `av_dbg=8,752 B`, `c_o2=16,000 B`
- **Honest note:** Linux x86-64 beats Java, Node.js, and Python on `fib35`, `sieve100k`, `sieve1m`, `arith50m`, `qsort50k`, and `hello` (`0.12 ms` cold start, **3.25× faster** than `c_o2`). `mandel400` stays at `75.48 ms` on SysV Linux because `xmm6–xmm13` float home registers are currently Win64-only (`c_o2` is `24.90 ms`).
