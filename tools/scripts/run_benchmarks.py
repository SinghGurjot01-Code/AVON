#!/usr/bin/env python3
"""
AVON Honest Cross-Language 9-Workload Benchmark Suite Runner.
Reads identical algorithms directly from examples/benchmarks/suite/ across
every available compiler/runtime on the host:
  1. fib35       — recursive Fibonacci (expected: 9227465)
  2. fib40       — recursive Fibonacci (expected: 102334155)
  3. sieve100k   — Sieve of Eratosthenes <= 100,000 (expected: 9592)
  4. sieve1m     — Sieve of Eratosthenes <= 1,000,000 (expected: 78498)
  5. arith50m    — 50,000,000-iteration integer + bitwise loop (expected: 1742591808)
  6. collatz500k — Collatz stopping-time sum 1..500,000 (expected: 62134795)
  7. mandel400   — 400x400 Mandelbrot, strict IEEE-754 (expected: 10652928)
  8. qsort50k    — quicksort 50,000 deterministic PRNG ints (expected: 1629877284)
  9. hello       — cold-start process launch + print + exit (expected: Hello, World!)

Asserts exact output equality on every cell before recording any timing.
"""

from __future__ import annotations

import argparse
import json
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

BENCHMARKS = [
    ("fib35", "9227465"),
    ("fib40", "102334155"),
    ("sieve100k", "9592"),
    ("sieve1m", "78498"),
    ("arith50m", "1742591808"),
    ("collatz500k", "62134795"),
    ("mandel400", "10652928"),
    ("qsort50k", "1629877284"),
    ("hello", "Hello, World!"),
]


def run_cmd(cmd, cwd=None, timeout=180):
    t0 = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    dt_ms = (time.perf_counter() - t0) * 1000.0
    if p.returncode != 0:
        raise RuntimeError(f"Command failed ({p.returncode}): {cmd}\nstderr: {p.stderr}")
    return (p.stdout or p.stderr).strip(), dt_ms


def bench_cmd(cmd, expected_out, runs=5, cwd=None, use_stderr=False):
    # 1 warmup run (also verifies output)
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=180)
    if p.returncode != 0:
        raise RuntimeError(f"Warmup failed ({p.returncode}): {cmd}\nstderr: {p.stderr}")
    raw = (p.stderr if use_stderr else p.stdout).strip()
    if raw != expected_out:
        raise AssertionError(f"Output mismatch for {cmd}: got {raw!r}, expected {expected_out!r}")
    times = []
    for _ in range(runs):
        t0 = time.perf_counter()
        p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=180)
        dt_ms = (time.perf_counter() - t0) * 1000.0
        if p.returncode != 0:
            raise RuntimeError(f"Run failed ({p.returncode}): {cmd}\nstderr: {p.stderr}")
        got = (p.stderr if use_stderr else p.stdout).strip()
        if got != expected_out:
            raise AssertionError(f"Output mismatch for {cmd}: got {got!r}, expected {expected_out!r}")
        times.append(dt_ms)
    times_sorted = sorted(times)
    if len(times_sorted) >= 4:
        qs = statistics.quantiles(times_sorted, n=4, method="inclusive")
        q1_ms, q3_ms = qs[0], qs[2]
    else:
        q1_ms, q3_ms = times_sorted[0], times_sorted[-1]
    return {
        "median_ms": round(statistics.median(times_sorted), 2),
        "q1_ms": round(q1_ms, 2),
        "q3_ms": round(q3_ms, 2),
        "iqr_ms": round(q3_ms - q1_ms, 2),
        "min_ms": round(times_sorted[0], 2),
        "max_ms": round(times_sorted[-1], 2),
    }


def tool_version(cmd):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True)
        txt = (p.stdout or p.stderr).strip()
        return txt.splitlines()[0] if txt else "unknown"
    except Exception:
        return "unknown"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--av", default=os.path.join(ROOT, "build", "compiler", "av" + EXE))
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--hello-runs", type=int, default=15)
    ap.add_argument("--json-out", default="")
    ap.add_argument("--only", default="", help="comma-separated benchmark names")
    args = ap.parse_args()

    av_bin = os.path.abspath(args.av)
    if not os.path.isfile(av_bin):
        raise SystemExit(f"AVON compiler not found: {av_bin}")

    selected = BENCHMARKS
    if args.only:
        want = {x.strip() for x in args.only.split(",") if x.strip()}
        selected = [b for b in BENCHMARKS if b[0] in want]

    tmp = tempfile.mkdtemp(prefix="avon_bench_")
    data = {
        "env": {
            "system": platform.system(),
            "machine": platform.machine(),
            "platform": platform.platform(),
            "runs": args.runs,
            "hello_runs": args.hello_runs,
        },
        "versions": {
            "av": tool_version([av_bin, "--version"]),
        },
        "benchmarks": {},
    }

    zig = shutil.which("zig")
    cc = shutil.which("clang") or shutil.which("gcc")
    cc_is_zig = False
    if not cc and zig:
        cc = zig
        cc_is_zig = True
    javac = shutil.which("javac")
    java = shutil.which("java")
    node = shutil.which("node")

    if zig:
        data["versions"]["zig"] = tool_version([zig, "version"])
    if cc:
        data["versions"]["cc"] = tool_version([cc, "cc", "--version"] if cc_is_zig else [cc, "--version"])
    if javac and java:
        data["versions"]["java"] = tool_version([java, "-version"])
    if node:
        data["versions"]["node"] = tool_version([node, "--version"])
    data["versions"]["python"] = tool_version([sys.executable, "--version"])

    runners = ["av_rel", "av_dbg"]
    if zig:
        runners += ["zig_safe", "zig_fast"]
    if cc:
        runners += ["c_o2"]
    if javac and java:
        runners += ["java"]
    if node:
        runners += ["node"]
    runners += ["py"]

    try:
        for name, expected in selected:
            runs = args.hello_runs if name == "hello" else args.runs
            row = {"expected": expected, "results": {}}

            # AVON release & debug
            for mode, flag in [("av_rel", ["--release"]), ("av_dbg", [])]:
                src = os.path.join(SUITE, f"{name}.av")
                out_bin = os.path.join(tmp, f"{mode}_{name}{EXE}")
                _, c_ms = run_cmd([av_bin, "build", *flag, src, "-o", out_bin])
                r = bench_cmd([out_bin], expected, runs=runs)
                r["compile_ms"] = round(c_ms, 1)
                r["size_bytes"] = os.path.getsize(out_bin)
                row["results"][mode] = r

            # Zig ReleaseSafe & ReleaseFast
            if zig and os.path.isfile(os.path.join(SUITE, f"{name}.zig")):
                zsrc = os.path.join(SUITE, f"{name}.zig")
                for mode, opt in [("zig_safe", "-OReleaseSafe"), ("zig_fast", "-OReleaseFast")]:
                    out_bin = os.path.join(tmp, f"{mode}_{name}{EXE}")
                    _, c_ms = run_cmd([zig, "build-exe", opt, zsrc, f"-femit-bin={out_bin}"], cwd=tmp)
                    r = bench_cmd([out_bin], expected, runs=runs, use_stderr=True)
                    r["compile_ms"] = round(c_ms, 1)
                    r["size_bytes"] = os.path.getsize(out_bin)
                    row["results"][mode] = r

            # C (-O2 -ffp-contract=off for strict IEEE-754 parity on mandel400)
            if cc and os.path.isfile(os.path.join(SUITE, f"{name}.c")):
                csrc = os.path.join(SUITE, f"{name}.c")
                out_bin = os.path.join(tmp, f"c_o2_{name}{EXE}")
                cmd = [cc, "cc"] if cc_is_zig else [cc]
                cmd += ["-O2", "-ffp-contract=off", csrc, "-o", out_bin]
                if not IS_WIN:
                    cmd.append("-lm")
                _, c_ms = run_cmd(cmd)
                r = bench_cmd([out_bin], expected, runs=runs)
                r["compile_ms"] = round(c_ms, 1)
                r["size_bytes"] = os.path.getsize(out_bin)
                row["results"][("c_o2")] = r

            # Java (HotSpot)
            if javac and java and os.path.isfile(os.path.join(SUITE, f"{name}.java")):
                jdir = os.path.join(tmp, f"java_{name}")
                os.makedirs(jdir, exist_ok=True)
                jsrc = os.path.join(jdir, f"{name}.java")
                shutil.copy2(os.path.join(SUITE, f"{name}.java"), jsrc)
                _, c_ms = run_cmd([javac, jsrc])
                r = bench_cmd([java, "-cp", jdir, name], expected, runs=runs)
                r["compile_ms"] = round(c_ms, 1)
                r["size_bytes"] = None
                row["results"]["java"] = r

            # Node.js (V8)
            if node and os.path.isfile(os.path.join(SUITE, f"{name}.js")):
                js_src = os.path.join(SUITE, f"{name}.js")
                r = bench_cmd([node, js_src], expected, runs=runs)
                r["compile_ms"] = None
                r["size_bytes"] = None
                row["results"]["node"] = r

            # Python (CPython)
            if os.path.isfile(os.path.join(SUITE, f"{name}.py")):
                py_src = os.path.join(SUITE, f"{name}.py")
                py_runs = min(3, runs) if name != "hello" else runs
                r = bench_cmd([sys.executable, py_src], expected, runs=py_runs)
                r["compile_ms"] = None
                r["size_bytes"] = None
                row["results"]["py"] = r

            data["benchmarks"][name] = row

        # Self-compile measurement
        sh_out = os.path.join(tmp, f"av_self{EXE}")
        _, sh_ms = run_cmd([av_bin, "build", os.path.join(ROOT, "compiler", "main.av"), "--release", "-o", sh_out])
        data["selfhost"] = {"compile_ms": round(sh_ms, 1), "size_bytes": os.path.getsize(sh_out)}

        # Markdown table output
        print(f"### Benchmark Environment: {data['env']['system']} {data['env']['machine']} ({data['env']['platform']})")
        print("| Workload | " + " | ".join(runners) + " |")
        print("| --- |" + " ---: |" * len(runners))
        for name, _ in selected:
            res = data["benchmarks"][name]["results"]
            cells = [f"{res[k]['median_ms']:.2f}" if k in res else "—" for k in runners]
            print(f"| `{name}` | " + " | ".join(cells) + " |")
        print(f"\nSelf-compile (`av build compiler/main.av --release`): {data['selfhost']['compile_ms']:.1f} ms, {data['selfhost']['size_bytes']:,} B")
        if "hello" in data["benchmarks"]:
            hr = data["benchmarks"]["hello"]["results"]
            print("`hello` sizes: " + ", ".join(f"{k}={hr[k]['size_bytes']:,} B" for k in runners if k in hr and hr[k]["size_bytes"]))
        if args.json_out:
            with open(args.json_out, "w", encoding="utf-8") as f:
                json.dump(data, f, indent=2)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
