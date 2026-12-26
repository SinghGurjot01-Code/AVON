#!/usr/bin/env python3
"""
AVON v1.0.0 Honest Cross-Language Benchmark Runner.
Runs 4 identical workloads across every available compiler/runtime on the host:
  1. fib(35)       — recursive call overhead (expected: 9227465)
  2. sieve(100000) — Sieve of Eratosthenes prime count (expected: 9592)
  3. arith(50M)    — 50,000,000-iteration integer arithmetic + bitwise loop
  4. hello         — cold-start process latency (20-run median) + standalone binary size

Verifies exact numerical output equality before recording any timing.
"""

from __future__ import annotations

import argparse
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SUITE = os.path.join(ROOT, "examples", "benchmarks", "suite")
IS_WIN = os.name == "nt"
EXE = ".exe" if IS_WIN else ""

EXPECTED = {
    "fib35": "9227465",
    "sieve100k": "9592",
    "arith50m": None,  # computed deterministically from Python/AVON and cross-checked across all languages
    "hello": "Hello, World!",
}

# Exact equivalent source code for every reference language
SOURCES = {
    "c": {
        "fib35": '#include <stdio.h>\n#include <stdint.h>\nstatic int64_t fib(int64_t n){return n<=1?n:fib(n-1)+fib(n-2);}\nint main(void){printf("%lld\\n",(long long)fib(35));return 0;}\n',
        "sieve100k": '#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\nint main(void){int64_t n=100000;int64_t *a=(int64_t*)malloc((size_t)(n+1)*sizeof(int64_t));for(int64_t i=0;i<=n;i++)a[i]=1;a[0]=0;a[1]=0;for(int64_t p=2;p*p<=n;p++)if(a[p])for(int64_t m=p*p;m<=n;m+=p)a[m]=0;int64_t c=0;for(int64_t k=2;k<=n;k++)if(a[k])c++;printf("%lld\\n",(long long)c);free(a);return 0;}\n',
        "arith50m": '#include <stdio.h>\n#include <stdint.h>\nint main(void){int64_t acc=0;for(int64_t i=0;i<50000000;i++)acc=(acc+((i*3)^(i>>2)))&2147483647LL;printf("%lld\\n",(long long)acc);return 0;}\n',
        "hello": '#include <stdio.h>\nint main(void){puts("Hello, World!");return 0;}\n',
    },
    "rust": {
        "fib35": 'fn fib(n: i64) -> i64 { if n <= 1 { n } else { fib(n - 1) + fib(n - 2) } }\nfn main() { println!("{}", fib(35)); }\n',
        "sieve100k": 'fn main() { let n: usize = 100000; let mut a = vec![1i64; n + 1]; a[0] = 0; a[1] = 0; let mut p = 2; while p * p <= n { if a[p] == 1 { let mut m = p * p; while m <= n { a[m] = 0; m += p; } } p += 1; } let c: i64 = a[2..=n].iter().sum(); println!("{}", c); }\n',
        "arith50m": 'fn main() { let mut acc: i64 = 0; for i in 0i64..50000000 { acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647; } println!("{}", acc); }\n',
        "hello": 'fn main() { println!("Hello, World!"); }\n',
    },
    "go": {
        "fib35": 'package main\nimport "fmt"\nfunc fib(n int64) int64 { if n <= 1 { return n }; return fib(n-1) + fib(n-2) }\nfunc main() { fmt.Println(fib(35)) }\n',
        "sieve100k": 'package main\nimport "fmt"\nfunc main() { n := 100000; a := make([]int64, n+1); for i := range a { a[i] = 1 }; a[0], a[1] = 0, 0; for p := 2; p*p <= n; p++ { if a[p] == 1 { for m := p * p; m <= n; m += p { a[m] = 0 } } }; var c int64; for k := 2; k <= n; k++ { if a[k] == 1 { c++ } }; fmt.Println(c) }\n',
        "arith50m": 'package main\nimport "fmt"\nfunc main() { var acc int64; for i := int64(0); i < 50000000; i++ { acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647 }; fmt.Println(acc) }\n',
        "hello": 'package main\nimport "fmt"\nfunc main() { fmt.Println("Hello, World!") }\n',
    },
    "node": {
        "fib35": 'function fib(n){return n<=1?n:fib(n-1)+fib(n-2);} console.log(fib(35));\n',
        "sieve100k": 'const n=100000; const a=new Int32Array(n+1).fill(1); a[0]=0; a[1]=0; for(let p=2;p*p<=n;p++)if(a[p])for(let m=p*p;m<=n;m+=p)a[m]=0; let c=0; for(let k=2;k<=n;k++)if(a[k])c++; console.log(c);\n',
        "arith50m": 'let acc=0; for(let i=0;i<50000000;i++) acc=(acc+((i*3)^(i>>2)))&2147483647; console.log(acc);\n',
        "hello": 'console.log("Hello, World!");\n',
    },
    "python": {
        "fib35": 'def fib(n):\n    return n if n <= 1 else fib(n-1) + fib(n-2)\nprint(fib(35))\n',
        "sieve100k": 'n = 100000\na = [1] * (n + 1)\na[0] = a[1] = 0\np = 2\nwhile p * p <= n:\n    if a[p]:\n        for m in range(p * p, n + 1, p):\n            a[m] = 0\n    p += 1\nprint(sum(a[2:]))\n',
        "arith50m": 'acc = 0\nfor i in range(50000000):\n    acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647\nprint(acc)\n',
        "hello": 'print("Hello, World!")\n',
    },
    "java": {
        "fib35": 'public class Main { static long fib(long n){return n<=1?n:fib(n-1)+fib(n-2);} public static void main(String[] a){System.out.println(fib(35));} }\n',
        "sieve100k": 'public class Main { public static void main(String[] args){ int n=100000; long[] a=new long[n+1]; for(int i=0;i<=n;i++)a[i]=1; a[0]=0; a[1]=0; for(int p=2;p*p<=n;p++)if(a[p]==1)for(int m=p*p;m<=n;m+=p)a[m]=0; long c=0; for(int k=2;k<=n;k++)if(a[k]==1)c++; System.out.println(c);} }\n',
        "arith50m": 'public class Main { public static void main(String[] args){ long acc=0; for(long i=0;i<50000000L;i++) acc=(acc+((i*3)^(i>>2)))&2147483647L; System.out.println(acc);} }\n',
        "hello": 'public class Main { public static void main(String[] args){ System.out.println("Hello, World!"); } }\n',
    },
}


def run_cmd(cmd, cwd=None):
    t0 = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    dt_ms = (time.perf_counter() - t0) * 1000.0
    if p.returncode != 0:
        raise RuntimeError(f"Command failed ({p.returncode}): {cmd}\nstderr: {p.stderr}")
    return p.stdout.strip(), dt_ms


def bench_cmd(cmd, expected_out, runs=5, cwd=None):
    times = []
    out_val = None
    for _ in range(runs):
        out, dt = run_cmd(cmd, cwd=cwd)
        if expected_out is not None and out != expected_out:
            raise AssertionError(f"Output mismatch for {cmd}: got {out!r}, expected {expected_out!r}")
        out_val = out
        times.append(dt)
    return out_val, statistics.median(times)


def tool_version(cmd):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True)
        txt = (p.stdout or p.stderr).strip().splitlines()[0]
        return txt
    except Exception:
        return "unknown"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--av", default=os.path.join(ROOT, "build", "compiler", "av" + EXE))
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--hello-runs", type=int, default=15)
    args = ap.parse_args()

    av_bin = os.path.abspath(args.av)
    if not os.path.isfile(av_bin):
        raise SystemExit(f"AVON compiler not found: {av_bin}")

    tmp = tempfile.mkdtemp(prefix="avon_bench_")
    try:
        results = {}  # lang -> {fib35, sieve100k, arith50m, hello_ms, bin_bytes, compile_ms, version}

        # 1. AVON v1.0.0 (--release)
        av_ver = tool_version([av_bin, "--version"])
        av_num = av_ver.split()[1] if len(av_ver.split()) > 1 else "1.x"
        av_label = f"AVON {av_num} (`--release`)"
        av_res = {"version": av_ver}
        for name in ("fib35", "sieve100k", "arith50m", "hello"):
            out_bin = os.path.join(tmp, f"av_{name}{EXE}")
            _, c_ms = run_cmd([av_bin, "build", "--release", os.path.join(SUITE, f"{name}.av"), "-o", out_bin])
            if name == "hello":
                av_res["compile_ms"] = c_ms
                av_res["bin_bytes"] = os.path.getsize(out_bin)
                _, av_res["hello_ms"] = bench_cmd([out_bin], EXPECTED["hello"], runs=args.hello_runs)
            else:
                out_v, av_res[name] = bench_cmd([out_bin], EXPECTED[name], runs=args.runs)
                if EXPECTED[name] is None:
                    EXPECTED[name] = out_v
        results[av_label] = av_res

        # 2. C (gcc -O2 and gcc -O0) if available
        gcc = shutil.which("gcc")
        if gcc:
            g_ver = tool_version([gcc, "--version"])
            for opt, label in [("-O2", "C (`gcc -O2`)"), ("-O0", "C (`gcc -O0`)")]:
                r = {"version": g_ver}
                for name in ("fib35", "sieve100k", "arith50m", "hello"):
                    c_src = os.path.join(tmp, f"{name}.c")
                    with open(c_src, "w") as f:
                        f.write(SOURCES["c"][name])
                    out_bin = os.path.join(tmp, f"c_{opt[1:]}_{name}{EXE}")
                    _, c_ms = run_cmd([gcc, opt, c_src, "-o", out_bin])
                    if name == "hello":
                        r["compile_ms"] = c_ms
                        r["bin_bytes"] = os.path.getsize(out_bin)
                        _, r["hello_ms"] = bench_cmd([out_bin], EXPECTED["hello"], runs=args.hello_runs)
                    else:
                        _, r[name] = bench_cmd([out_bin], EXPECTED[name], runs=args.runs)
                results[label] = r

        # 3. Rust (rustc -O) if available
        rustc = shutil.which("rustc")
        if rustc:
            r = {"version": tool_version([rustc, "--version"])}
            for name in ("fib35", "sieve100k", "arith50m", "hello"):
                rs_src = os.path.join(tmp, f"{name}.rs")
                with open(rs_src, "w") as f:
                    f.write(SOURCES["rust"][name])
                out_bin = os.path.join(tmp, f"rs_{name}{EXE}")
                _, c_ms = run_cmd([rustc, "-O", rs_src, "-o", out_bin])
                if name == "hello":
                    r["compile_ms"] = c_ms
                    r["bin_bytes"] = os.path.getsize(out_bin)
                    _, r["hello_ms"] = bench_cmd([out_bin], EXPECTED["hello"], runs=args.hello_runs)
                else:
                    _, r[name] = bench_cmd([out_bin], EXPECTED[name], runs=args.runs)
            results["Rust (`rustc -O`)"] = r

        # 4. Go if available
        go = shutil.which("go")
        if go:
            r = {"version": tool_version([go, "version"])}
            for name in ("fib35", "sieve100k", "arith50m", "hello"):
                go_src = os.path.join(tmp, f"{name}.go")
                with open(go_src, "w") as f:
                    f.write(SOURCES["go"][name])
                out_bin = os.path.join(tmp, f"go_{name}{EXE}")
                _, c_ms = run_cmd([go, "build", "-o", out_bin, go_src])
                if name == "hello":
                    r["compile_ms"] = c_ms
                    r["bin_bytes"] = os.path.getsize(out_bin)
                    _, r["hello_ms"] = bench_cmd([out_bin], EXPECTED["hello"], runs=args.hello_runs)
                else:
                    _, r[name] = bench_cmd([out_bin], EXPECTED[name], runs=args.runs)
            results["Go (`go build`)"] = r

        # 5. Java (javac + java) if available
        javac = shutil.which("javac")
        java = shutil.which("java")
        if javac and java:
            r = {"version": tool_version([java, "-version"])}
            for name in ("fib35", "sieve100k", "arith50m", "hello"):
                jdir = os.path.join(tmp, f"java_{name}")
                os.makedirs(jdir, exist_ok=True)
                jsrc = os.path.join(jdir, "Main.java")
                with open(jsrc, "w") as f:
                    f.write(SOURCES["java"][name])
                _, c_ms = run_cmd([javac, jsrc])
                if name == "hello":
                    r["compile_ms"] = c_ms
                    r["bin_bytes"] = None
                    _, r["hello_ms"] = bench_cmd([java, "-cp", jdir, "Main"], EXPECTED["hello"], runs=args.hello_runs)
                else:
                    _, r[name] = bench_cmd([java, "-cp", jdir, "Main"], EXPECTED[name], runs=args.runs)
            results["Java (HotSpot JIT)"] = r

        # 6. Node.js (V8 JIT) if available
        node = shutil.which("node")
        if node:
            r = {"version": f"Node.js {tool_version([node, '--version'])}"}
            for name in ("fib35", "sieve100k", "arith50m", "hello"):
                js_src = os.path.join(tmp, f"{name}.js")
                with open(js_src, "w") as f:
                    f.write(SOURCES["node"][name])
                if name == "hello":
                    r["compile_ms"] = None
                    r["bin_bytes"] = None
                    _, r["hello_ms"] = bench_cmd([node, js_src], EXPECTED["hello"], runs=args.hello_runs)
                else:
                    _, r[name] = bench_cmd([node, js_src], EXPECTED[name], runs=args.runs)
            results["Node.js (V8 JIT)"] = r

        # 7. Python (CPython)
        r = {"version": tool_version([sys.executable, "--version"])}
        for name in ("fib35", "sieve100k", "arith50m", "hello"):
            py_src = os.path.join(tmp, f"{name}.py")
            with open(py_src, "w") as f:
                f.write(SOURCES["python"][name])
            if name == "hello":
                r["compile_ms"] = None
                r["bin_bytes"] = None
                _, r["hello_ms"] = bench_cmd([sys.executable, py_src], EXPECTED["hello"], runs=args.hello_runs)
            else:
                # 3 runs for Python on heavy compute so CI stays fast
                _, r[name] = bench_cmd([sys.executable, py_src], EXPECTED[name], runs=min(3, args.runs))
        results["Python (CPython)"] = r

        print(f"### Benchmark Environment: {platform.system()} {platform.machine()} ({platform.platform()})")
        print(f"Verified outputs: fib(35)={EXPECTED['fib35']}, sieve(100k)={EXPECTED['sieve100k']}, arith(50M)={EXPECTED['arith50m']}\n")
        print("| Language | `fib(35)` (ms) | `sieve(100k)` (ms) | `arith(50M)` (ms) | Cold Start `hello` (ms) | `hello` Binary Size | `hello` Compile (ms) |")
        print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
        for lang, d in results.items():
            bsz = f"{d['bin_bytes']:,} B" if d["bin_bytes"] is not None else "N/A (VM/JIT)"
            cms = f"{d['compile_ms']:.1f}" if d["compile_ms"] is not None else "N/A"
            print(f"| {lang} | {d['fib35']:.1f} | {d['sieve100k']:.1f} | {d['arith50m']:.1f} | {d['hello_ms']:.1f} | {bsz} | {cms} |")
        print("\nVersions:")
        for lang, d in results.items():
            print(f"- {lang}: {d['version']}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
