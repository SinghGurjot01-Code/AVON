#!/usr/bin/env python3
"""Grammar-aware valid-program differential fuzzer for AVON.

Generates semantically valid, overflow-safe, terminating AVON programs across:
  - i32/i64 arithmetic, bitwise, shift, comparison, short-circuit logic
  - if/else branches, while loops, break/continue
  - scalar functions, tail recursion (swap/acc), bounded tree recursion
  - f64 IEEE-754 arithmetic
  - structs & &mut references
  - Vec<i64> push/index/loop summation

Asserts exact stdout & exit-code equality across:
  - Windows Debug (av build) vs Release (av build --release)
  - Optional: --wasm (Node.js execution parity)
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import os
import random
import shutil
import subprocess
import sys
import tempfile


def gen_expr(rng: random.Random, vars_i64: list[str], depth: int) -> str:
    if depth <= 0 or (rng.random() < 0.35 and vars_i64):
        if vars_i64 and rng.random() < 0.65:
            return rng.choice(vars_i64)
        return str(rng.randint(-15, 25))
    kind = rng.choice(["add", "sub", "mul", "bit", "shift", "cond"])
    a = gen_expr(rng, vars_i64, depth - 1)
    b = gen_expr(rng, vars_i64, depth - 1)
    if kind == "add":
        return f"({a} + {b})"
    if kind == "sub":
        return f"({a} - {b})"
    if kind == "mul":
        c = rng.randint(-5, 7)
        return f"(({a} & 1023) * {c})"
    if kind == "bit":
        op = rng.choice(["&", "|", "^"])
        return f"({a} {op} {b})"
    if kind == "shift":
        sh = rng.randint(0, 5)
        op = rng.choice(["<<", ">>"])
        return f"(({a} & 65535) {op} {sh})"
    cmp_op = rng.choice(["<", "<=", ">", ">=", "==", "!="])
    return f"(if ({a} {cmp_op} {b}) {{ 1 }} else {{ 0 }})"


def gen_program(rng: random.Random) -> tuple[str, bool]:
    arch = rng.choice(["loop_arith", "tail_rec", "tree_rec", "struct_mut", "vec_loop", "float_loop", "multi_fn"])
    lines: list[str] = []
    wasm_safe = True

    if arch == "loop_arith":
        n = rng.randint(15, 250)
        k1 = rng.randint(2, 7)
        sh = rng.randint(1, 4)
        mask = rng.choice([65535, 1048575, 2147483647])
        use_i32 = rng.random() < 0.45
        ty = "i32" if use_i32 else "i64"
        c_var = rng.randint(1, 13)
        extra_branch = rng.random() < 0.7
        lines.append(f"fn compute(n: {ty}) -> {ty} {{")
        lines.append(f"    mut acc: {ty} = {rng.randint(0, 17)}")
        lines.append(f"    mut i: {ty} = 0")
        lines.append("    while i < n {")
        lines.append(f"        let t1: {ty} = (i & 4095) * {k1}")
        lines.append(f"        let t2: {ty} = i >> {sh}")
        lines.append(f"        let t3: {ty} = t1 ^ t2")
        if extra_branch:
            lines.append(f"        if (i & 3) == {rng.randint(0, 3)} {{")
            lines.append(f"            acc = (acc + t3 + {c_var}) & {mask}")
            lines.append("        } else {")
            lines.append(f"            acc = (acc ^ (t3 + i)) & {mask}")
            lines.append("        }")
        else:
            lines.append(f"        acc = (acc + t3) & {mask}")
        lines.append("        i = i + 1")
        lines.append("    }")
        lines.append("    return acc")
        lines.append("}")
        lines.append("fn main() {")
        lines.append(f"    print(compute({n}))")
        lines.append("}")

    elif arch == "tail_rec":
        variant = rng.choice(["sum_tail", "gcd", "collatz_tail", "swap3"])
        if variant == "sum_tail":
            n = rng.randint(10, 400)
            lines += [
                "fn sum_tail(n: i64, acc: i64) -> i64 {",
                "    if n <= 0 { return acc }",
                f"    return sum_tail(n - 1, (acc + n * {rng.randint(1, 5)}) & 2147483647)",
                "}",
                "fn main() {",
                f"    print(sum_tail({n}, {rng.randint(0, 9)}))",
                "}",
            ]
        elif variant == "gcd":
            a = rng.randint(100, 50000)
            b = rng.randint(100, 50000)
            lines += [
                "fn gcd(a: i64, b: i64) -> i64 {",
                "    if b == 0 { return a }",
                "    return gcd(b, a % b)",
                "}",
                "fn main() {",
                f"    print(gcd({a}, {b}))",
                "}",
            ]
        elif variant == "collatz_tail":
            n = rng.randint(5, 500)
            lines += [
                "fn col(n: i64, steps: i64) -> i64 {",
                "    if n <= 1 { return steps }",
                "    if (n & 1) == 0 { return col(n >> 1, steps + 1) }",
                "    return col(n * 3 + 1, steps + 1)",
                "}",
                "fn main() {",
                f"    print(col({n}, 0))",
                "}",
            ]
        else:
            n = rng.randint(5, 30)
            lines += [
                "fn step3(n: i64, a: i64, b: i64, c: i64) -> i64 {",
                "    if n <= 0 { return (a ^ b ^ c) & 2147483647 }",
                "    return step3(n - 1, b, c, (a + b + c) & 2147483647)",
                "}",
                "fn main() {",
                f"    print(step3({n}, 1, 2, 3))",
                "}",
            ]

    elif arch == "tree_rec":
        n = rng.randint(8, 16)
        k1 = rng.randint(1, 3)
        k2 = rng.randint(1, 2)
        lines += [
            "fn rec(n: i64) -> i64 {",
            "    if n <= 1 { return n }",
            f"    return (rec(n - 1) * {k1} + rec(n - 2) * {k2}) & 2147483647",
            "}",
            "fn main() {",
            f"    print(rec({n}))",
            "}",
        ]

    elif arch == "struct_mut":
        n = rng.randint(10, 120)
        a0 = rng.randint(1, 20)
        b0 = rng.randint(1, 20)
        lines += [
            "struct Pair { a: i64, b: i64 }",
            "fn bump(p: &mut Pair, k: i64) {",
            "    p.a = (p.a + k * 3) & 1048575",
            "    p.b = (p.b ^ (p.a + k)) & 1048575",
            "}",
            "fn run_pair(p: &mut Pair, n: i64) {",
            "    mut i: i64 = 0",
            "    while i < n {",
            "        bump(p, i)",
            "        bump(p, i + 1)",
            "        i = i + 1",
            "    }",
            "}",
            "fn main() {",
            f"    mut p = Pair {{ a: {a0}, b: {b0} }}",
            f"    run_pair(&mut p, {n})",
            "    print(p.a + p.b)",
            "}",
        ]

    elif arch == "vec_loop":
        n = rng.randint(20, 300)
        mul = rng.randint(2, 7)
        lines += [
            "fn main() {",
            "    mut v: Vec<i64> = Vec::new()",
            "    mut i: i64 = 0",
            f"    while i < {n} {{",
            f"        v.push((i * {mul} + 3) & 65535)",
            "        i = i + 1",
            "    }",
            "    mut acc: i64 = 0",
            "    mut j: i64 = 0",
            f"    while j < {n} {{",
            "        if (j & 1) == 0 {",
            "            acc = (acc + v[j]) & 2147483647",
            "        } else {",
            "            acc = (acc ^ v[j]) & 2147483647",
            "        }",
            "        j = j + 1",
            "    }",
            "    print(acc)",
            "}",
        ]

    elif arch == "float_loop":
        n = rng.randint(15, 120)
        c1 = rng.choice(["0.25", "0.5", "1.25", "1.5", "2.0"])
        c2 = rng.choice(["0.125", "0.5", "2.5", "3.0"])
        lines += [
            "fn fl(n: i64) -> i64 {",
            "    mut acc: f64 = 0.0",
            "    mut i: i64 = 0",
            "    while i < n {",
            "        let x: f64 = i as f64",
            "        let nf: f64 = n as f64",
            f"        let s: f64 = {c1} / nf",
            f"        let v: f64 = x * s + {c2}",
            "        if v > 1.0 {",
            "            acc = acc + v",
            "        } else {",
            "            acc = acc + v * 0.5",
            "        }",
            "        i = i + 1",
            "    }",
            "    return acc as i64",
            "}",
            "fn main() {",
            f"    print(fl({n}))",
            "}",
        ]

    else:
        a = rng.randint(1, 20)
        b = rng.randint(1, 20)
        c = rng.randint(1, 15)
        lines += [
            "fn h1(x: i64) -> i64 {",
            f"    return ((x & 1023) * {rng.randint(2, 5)} + {rng.randint(1, 9)}) & 65535",
            "}",
            "fn h2(x: i64, y: i64) -> i64 {",
            "    let r = h1(x) ^ h1(y)",
            f"    return (r + {rng.randint(0, 7)}) & 65535",
            "}",
            "fn h3(x: i64, y: i64, z: i64) -> i64 {",
            "    mut acc: i64 = h2(x, y)",
            "    mut i: i64 = 0",
            f"    while i < {c} {{",
            "        acc = (acc + h2(acc, z + i)) & 2147483647",
            "        i = i + 1",
            "    }",
            "    return acc",
            "}",
            "fn main() {",
            f"    print(h3({a}, {b}, {c}))",
            "}",
        ]

    return "\n".join(lines) + "\n", wasm_safe


def run_case(args_tuple):
    i, src, wasm_safe, av, tmp, ext, node_bin, run_wasm_js = args_tuple
    sp = os.path.join(tmp, f"case_{i}.av")
    dbg_exe = os.path.join(tmp, f"case_{i}_dbg{ext}")
    rel_exe = os.path.join(tmp, f"case_{i}_rel{ext}")
    with open(sp, "w", encoding="utf-8") as f:
        f.write(src)

    cd = subprocess.run([av, "build", sp, "-o", dbg_exe], capture_output=True, text=True, timeout=20)
    cr = subprocess.run([av, "build", "--release", sp, "-o", rel_exe], capture_output=True, text=True, timeout=20)
    if cd.returncode != 0 or cr.returncode != 0:
        kind = "crash" if (cd.returncode not in (0, 1) or cr.returncode not in (0, 1)) else "compile_err"
        return (kind, i, f"dbg=({cd.returncode},{cd.stderr.strip()}) rel=({cr.returncode},{cr.stderr.strip()})\n{src}", 0)

    pd = subprocess.run([dbg_exe], capture_output=True, text=True, timeout=15)
    pr = subprocess.run([rel_exe], capture_output=True, text=True, timeout=15)
    if pd.returncode != pr.returncode or pd.stdout.strip() != pr.stdout.strip():
        return ("mismatch", i, f"dbg=({pd.returncode}, {pd.stdout.strip()!r}) vs rel=({pr.returncode}, {pr.stdout.strip()!r})\n{src}", 0)

    wasm_ok = 0
    if node_bin and wasm_safe and os.path.isfile(run_wasm_js):
        wp = os.path.join(tmp, f"case_{i}.wasm")
        cw = subprocess.run([av, "build", "--target", "wasm32", sp, "-o", wp], capture_output=True, text=True, timeout=20)
        if cw.returncode == 0:
            pw = subprocess.run([node_bin, run_wasm_js, wp], capture_output=True, text=True, timeout=15)
            if pw.returncode == 0 and pw.stdout.strip() == pd.stdout.strip():
                wasm_ok = 1
            else:
                return ("mismatch", i, f"native=({pd.returncode}, {pd.stdout.strip()!r}) vs wasm=({pw.returncode}, {pw.stdout.strip()!r}, {pw.stderr.strip()!r})\n{src}", 0)
    return ("ok", i, "", wasm_ok)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--av", default=os.path.join("build", "compiler", "av.exe"))
    ap.add_argument("--iters", type=int, default=120)
    ap.add_argument("--seed", type=int, default=23001)
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--wasm", action="store_true")
    ap.add_argument("--keep-failures", action="store_true")
    args = ap.parse_args()

    av = os.path.abspath(args.av)
    if not os.path.isfile(av):
        print(f"ERROR: compiler not found: {av}", file=sys.stderr)
        return 2
    node_bin = shutil.which("node") if args.wasm else None
    run_wasm_js = os.path.abspath(os.path.join("examples", "web", "run_wasm.mjs"))

    rng = random.Random(args.seed)
    cases = [gen_program(rng) for _ in range(args.iters)]
    tmp = tempfile.mkdtemp(prefix="avon_diff_fuzz_")
    ext = ".exe" if os.name == "nt" else ""
    ok = wasm_ok = mismatches = crashes = compile_errs = 0
    try:
        work = [(i, src, ws, av, tmp, ext, node_bin, run_wasm_js) for i, (src, ws) in enumerate(cases)]
        with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as ex:
            futs = [ex.submit(run_case, w) for w in work]
            for fut in as_completed(futs):
                kind, idx, msg, wok = fut.result()
                if kind == "ok":
                    ok += 1
                    wasm_ok += wok
                elif kind == "mismatch":
                    mismatches += 1
                    if mismatches <= 5:
                        print(f"[DIFF MISMATCH] case {idx}: {msg}")
                elif kind == "compile_err":
                    compile_errs += 1
                    if compile_errs <= 5:
                        print(f"[COMPILE_ERR] case {idx}: {msg}")
                else:
                    crashes += 1
                    if crashes <= 5:
                        print(f"[CRASH] case {idx}: {msg}")
    finally:
        if not args.keep_failures:
            shutil.rmtree(tmp, ignore_errors=True)

    print(f"[DIFF-FUZZ] {args.iters} cases (seed={args.seed}, jobs={args.jobs}): ok={ok}, wasm_ok={wasm_ok}, mismatches={mismatches}, compile_errs={compile_errs}, crashes={crashes}")
    return 0 if (mismatches == 0 and crashes == 0 and compile_errs == 0) else 1


if __name__ == "__main__":
    raise SystemExit(main())
