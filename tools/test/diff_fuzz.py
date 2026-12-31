#!/usr/bin/env python3
"""Grammar-aware valid-program differential fuzzer for AVON (Hardening Step 1).

Covers:
  - loop_arith   : i32/i64 loops, branches, bitwise, shifts, mul
  - int_widths   : i8, i16, i32, i64, u8, u16, u32, u64 arithmetic & casts
  - float_mixed  : f32 & f64 IEEE-754 arithmetic, comparisons, LICM loops
  - tail_rec     : sum_tail, gcd, collatz_tail, 3-arg swap (tests self-TCO)
  - tree_rec     : bounded 1-level recursive self-inlining (fib-like)
  - struct_mut   : structs & sequential &mut reborrowing
  - enum_match   : payload enums, match with | or-patterns and if guards
  - vec_loop     : Vec<i64> push/index/loop summation & mutation
  - drop_raii    : impl Drop for T deterministic drop counts across scopes/returns
  - fn_ptr       : fn(i64)->i64 function pointers & non-capturing lambdas
  - trap_safety    : intentional overflow, div-by-zero, bounds, unwrap (must exit 101 in Debug & Release)
  - multi_fn       : multi-function call chains & leaf inlining
  - repr_c_structs : #[repr(C)] packed structs, mixed sub-64/64-bit fields, nested structs, fixed arrays & copies

Asserts exact stdout & exit-code equality across:
  - Windows Debug (av build) vs Release (av build --release)
  - Optional: --wasm (Node.js execution parity on Wasm32-supported subset)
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


ALL_ARCHS = [
    "loop_arith",
    "int_widths",
    "float_mixed",
    "tail_rec",
    "tree_rec",
    "struct_mut",
    "enum_match",
    "vec_loop",
    "drop_raii",
    "fn_ptr",
    "trap_safety",
    "multi_fn",
    "repr_c_structs",
]


def gen_program(rng: random.Random) -> tuple[str, bool, str, bool]:
    """Returns (source_code, wasm_safe, arch, expect_trap)."""
    arch = rng.choice(ALL_ARCHS)
    lines: list[str] = []
    wasm_safe = True
    expect_trap = False

    if arch == "loop_arith":
        n = rng.randint(15, 250)
        k1 = rng.randint(2, 7)
        sh = rng.randint(1, 4)
        mask = rng.choice([65535, 1048575, 2147483647])
        ty = rng.choice(["i32", "i64"])
        c_var = rng.randint(1, 13)
        extra_branch = rng.random() < 0.7
        lines += [
            f"fn compute(n: {ty}) -> {ty} {{",
            f"    mut acc: {ty} = {rng.randint(0, 17)}",
            f"    mut i: {ty} = 0",
            "    while i < n {",
            f"        let t1: {ty} = (i & 4095) * {k1}",
            f"        let t2: {ty} = i >> {sh}",
            f"        let t3: {ty} = t1 ^ t2",
        ]
        if extra_branch:
            lines += [
                f"        if (i & 3) == {rng.randint(0, 3)} {{",
                f"            acc = (acc + t3 + {c_var}) & {mask}",
                "        } else {",
                f"            acc = (acc ^ (t3 + i)) & {mask}",
                "        }",
            ]
        else:
            lines.append(f"        acc = (acc + t3) & {mask}")
        lines += [
            "        i = i + 1",
            "    }",
            "    return acc",
            "}",
            "fn main() {",
            f"    print(compute({n}))",
            "}",
        ]

    elif arch == "int_widths":
        # Safe mixed-width arithmetic & explicit casts across i8..u64
        s_a = rng.randint(1, 30)
        s_b = rng.randint(1, 20)
        u_a = rng.randint(1, 50)
        u_b = rng.randint(1, 40)
        k = rng.randint(1, 5)
        lines += [
            "fn mix() -> i64 {",
            f"    let a8: i8 = {s_a}",
            f"    let b8: i8 = {s_b}",
            "    let a16: i16 = a8 + b8",
            f"    let u8a: u8 = {u_a}",
            f"    let u8b: u8 = {u_b}",
            "    let u16s: u16 = u8a + u8b",
            f"    let u32v: u32 = (u16s as u32) * ({k} as u32) + (7 as u32)",
            "    let u64v: u64 = (u32v as u64) ^ (255 as u64)",
            "    let i32v: i32 = (a16 as i32) * 3 - 5",
            "    let i64v: i64 = (i32v as i64) + (u64v as i64)",
            "    return i64v",
            "}",
            "fn main() {",
            "    print(mix())",
            "}",
        ]

    elif arch == "float_mixed":
        n = rng.randint(15, 100)
        c1 = rng.choice(["0.25", "0.5", "1.25", "1.5", "2.0"])
        c2 = rng.choice(["0.125", "0.5", "2.5", "3.0"])
        use_f32 = rng.random() < 0.45
        if use_f32:
            lines += [
                "fn fl32(n: i64) -> i64 {",
                "    mut acc: f32 = 0.0 as f32",
                "    mut i: i64 = 0",
                "    while i < n {",
                "        let x: f32 = (i as f64) as f32",
                "        let nf: f32 = (n as f64) as f32",
                f"        let s: f32 = ({c1} as f32) / nf",
                f"        let v: f32 = x * s + ({c2} as f32)",
                "        if v > (1.0 as f32) { acc = acc + v } else { acc = acc + v * (0.5 as f32) }",
                "        i = i + 1",
                "    }",
                "    return (acc as f64) as i64",
                "}",
                "fn main() {",
                f"    print(fl32({n}))",
                "}",
            ]
        else:
            lines += [
                "fn fl(n: i64) -> i64 {",
                "    mut acc: f64 = 0.0",
                "    mut i: i64 = 0",
                "    while i < n {",
                "        let x: f64 = i as f64",
                "        let nf: f64 = n as f64",
                f"        let s: f64 = {c1} / nf",
                f"        let v: f64 = x * s + {c2}",
                "        if v > 1.0 { acc = acc + v } else { acc = acc + v * 0.5 }",
                "        i = i + 1",
                "    }",
                "    return acc as i64",
                "}",
                "fn main() {",
                f"    print(fl({n}))",
                "}",
            ]

    elif arch == "tail_rec":
        variant = rng.choice(["sum_tail", "gcd", "collatz_tail", "swap3", "deep_tail"])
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
        elif variant == "deep_tail":
            # Only small enough for Debug stack; tests exact TCO vs recursive parity
            n = rng.randint(200, 1200)
            lines += [
                "fn count_down(n: i64, acc: i64) -> i64 {",
                "    if n == 0 { return acc }",
                "    return count_down(n - 1, acc + 3)",
                "}",
                "fn main() {",
                f"    print(count_down({n}, {rng.randint(0, 50)}))",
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

    elif arch == "enum_match":
        n = rng.randint(5, 40)
        k = rng.randint(2, 9)
        lines += [
            "enum Msg {",
            "    Zero,",
            "    Add(i64),",
            "    Pair(i64, i64),",
            "}",
            "fn eval_msg(m: Msg) -> i64 {",
            "    match m {",
            "        Msg::Zero => { return 1 }",
            "        Msg::Add(v) if v > 10 => { return v * 2 }",
            "        Msg::Add(v) => { return v + 5 }",
            "        Msg::Pair(a, b) => { return a * 3 + b }",
            "    }",
            "}",
            "fn main() {",
            "    mut acc: i64 = 0",
            "    mut i: i64 = 0",
            f"    while i < {n} {{",
            "        let r = i % 3",
            "        if r == 0 { acc = acc + eval_msg(Msg::Zero) }",
            f"        else if r == 1 {{ acc = acc + eval_msg(Msg::Add(i + {k})) }}",
            "        else { acc = acc + eval_msg(Msg::Pair(i, i + 1)) }",
            "        i = i + 1",
            "    }",
            "    print(acc)",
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

    elif arch == "drop_raii":
        wasm_safe = True
        n = rng.randint(3, 12)
        lines += [
            "struct Tracker { id: i64, cnt: *mut i64 }",
            "impl Drop for Tracker {",
            "    fn drop(&mut self) {",
            "        unsafe { *self.cnt = *self.cnt + self.id }",
            "    }",
            "}",
            "fn scoped(p: *mut i64, k: i64) -> i64 {",
            "    let t = Tracker { id: k, cnt: p }",
            "    if (k & 1) == 0 { return k * 2 }",
            "    return k + 1",
            "}",
            "fn main() {",
            "    mut sum: i64 = 0",
            "    mut i: i64 = 1",
            f"    while i <= {n} {{",
            "        let _ = scoped(&mut sum as *mut i64, i)",
            "        i = i + 1",
            "    }",
            "    print(sum)",
            "}",
        ]

    elif arch == "fn_ptr":
        wasm_safe = False  # wasm32 call_indirect is v2.5.0
        a = rng.randint(1, 30)
        b = rng.randint(1, 30)
        k = rng.randint(2, 6)
        lines += [
            f"fn add_k(x: i64) -> i64 {{ return x + {k} }}",
            "fn dbl(x: i64) -> i64 { return x * 2 }",
            "fn apply2(f: fn(i64) -> i64, x: i64) -> i64 { return f(f(x)) }",
            "fn main() {",
            f"    let r1 = apply2(add_k, {a})",
            f"    let r2 = apply2(dbl, {b})",
            "    let r3 = apply2(|v: i64| -> i64 { return v * 3 + 1 }, r1)",
            "    print(r1 + r2 + r3)",
            "}",
        ]

    elif arch == "trap_safety":
        wasm_safe = False  # trap exit code 101 is native OS contract
        expect_trap = True
        tk = rng.choice(["ovf_add", "ovf_mul", "div_zero", "bounds", "unwrap_none", "unwrap_err"])
        if tk == "ovf_add":
            lines += [
                "fn boom(x: i64) -> i64 { return x + 1 }",
                "fn main() { print(boom(9223372036854775807)) }",
            ]
        elif tk == "ovf_mul":
            lines += [
                "fn boom(x: i64) -> i64 { return x * 3 }",
                "fn main() { print(boom(4000000000000000000)) }",
            ]
        elif tk == "div_zero":
            lines += [
                "fn boom(a: i64, b: i64) -> i64 { return a / b }",
                "fn main() { print(boom(42, 0)) }",
            ]
        elif tk == "bounds":
            lines += [
                "fn main() {",
                "    mut v: Vec<i64> = Vec::new()",
                "    v.push(1)",
                "    v.push(2)",
                "    print(v[5])",
                "}",
            ]
        elif tk == "unwrap_none":
            lines += [
                "fn main() {",
                "    let o: Option<i64> = None",
                "    print(o.unwrap())",
                "}",
            ]
        else:
            lines += [
                "fn main() {",
                "    let r: Result<i64, i64> = Error(7)",
                "    print(r.unwrap())",
                "}",
            ]

    elif arch == "repr_c_structs":
        wasm_safe = True
        sub64_types = ["i8", "u8", "i16", "u16", "i32", "u32", "bool"]
        all_scalar_types = sub64_types + ["i64", "u64"]

        def rand_val(ty: str) -> str:
            if ty == "i8":
                return str(rng.randint(-127, -1) if rng.random() < 0.5 else rng.randint(0, 127))
            if ty == "u8":
                return str(rng.randint(128, 255) if rng.random() < 0.5 else rng.randint(0, 127))
            if ty == "i16":
                return str(rng.randint(-32767, -1) if rng.random() < 0.5 else rng.randint(0, 32767))
            if ty == "u16":
                return str(rng.randint(32768, 65535) if rng.random() < 0.5 else rng.randint(0, 32767))
            if ty == "i32":
                return str(rng.randint(-2147483647, -1) if rng.random() < 0.5 else rng.randint(0, 2147483647))
            if ty == "u32":
                return str(rng.randint(2147483648, 4294967295) if rng.random() < 0.5 else rng.randint(0, 2147483647))
            if ty == "bool":
                return "true" if rng.random() < 0.5 else "false"
            if ty == "i64":
                return str(rng.randint(-4000000000000000, 4000000000000000))
            return str(rng.randint(0, 8000000000000000))

        # Inner #[repr(C)] struct: 2..5 fields, at least 1 sub-64-bit field
        n_in = rng.randint(2, 5)
        in_fields: list[tuple[str, str]] = [("a0", rng.choice(sub64_types))]
        for fi in range(1, n_in):
            in_fields.append((f"a{fi}", rng.choice(all_scalar_types)))

        def gen_inner_lit() -> str:
            parts = [f"{fn}: {rand_val(ft)}" for fn, ft in in_fields]
            return "Inner { " + ", ".join(parts) + " }"

        # Outer #[repr(C)] struct: scalar fields + nested Inner + fixed arrays
        n_sc = rng.randint(3, 6)
        outer_scalars: list[tuple[str, str]] = [
            ("f0", rng.choice(sub64_types)),
            ("f1", rng.choice(["i8", "u8", "i16", "u16"])),
        ]
        for fi in range(2, n_sc):
            outer_scalars.append((f"f{fi}", rng.choice(all_scalar_types)))

        arr_elem_ty = rng.choice(["i8", "u8", "i16", "u16", "i32", "u32", "bool", "i64", "Inner"])
        arr_len = rng.randint(2, 4)
        arr2_elem_ty = rng.choice(["i8", "u8", "i16", "u32"])
        arr2_len = rng.randint(2, 5)

        def gen_arr_lit(ety: str, alen: int) -> str:
            if ety == "Inner":
                return "[" + ", ".join(gen_inner_lit() for _ in range(alen)) + "]"
            return "[" + ", ".join(rand_val(ety) for _ in range(alen)) + "]"

        lines += [
            "#[repr(C)]",
            "struct Inner {",
        ]
        for fn, ft in in_fields:
            lines.append(f"    {fn}: {ft},")
        lines += [
            "}",
            "#[repr(C)]",
            "struct Outer {",
        ]
        for fn, ft in outer_scalars:
            lines.append(f"    {fn}: {ft},")
        lines += [
            "    inn: Inner,",
            f"    arr: [{arr_elem_ty}; {arr_len}],",
            f"    tail_arr: [{arr2_elem_ty}; {arr2_len}],",
            "}",
        ]

        # Helper: pass & return Inner by value (tests small/odd-byte struct copy & return)
        in_mut_idx = rng.randrange(len(in_fields))
        in_mut_name, in_mut_ty = in_fields[in_mut_idx]
        lines += [
            "fn tweak_inner(x: Inner) -> Inner {",
            "    mut c = x",
            f"    c.{in_mut_name} = {rand_val(in_mut_ty)}",
            "    return c",
            "}",
        ]

        # Helper: mutate Outer via &mut (tests exact-width stores without neighbor clobber)
        mut_indices = rng.sample(range(len(outer_scalars)), k=min(3, len(outer_scalars)))
        arr_mut_idx = rng.randrange(arr_len)
        arr2_mut_idx = rng.randrange(arr2_len)
        lines += [
            "fn mutate_outer(o: &mut Outer) {",
        ]
        for mi in mut_indices:
            mname, mty = outer_scalars[mi]
            lines.append(f"    o.{mname} = {rand_val(mty)}")
        lines.append(f"    o.inn.{in_fields[0][0]} = {rand_val(in_fields[0][1])}")
        if arr_elem_ty == "Inner":
            lines.append(f"    o.arr[{arr_mut_idx}].{in_fields[0][0]} = {rand_val(in_fields[0][1])}")
        else:
            lines.append(f"    o.arr[{arr_mut_idx}] = {rand_val(arr_elem_ty)}")
        lines.append(f"    o.tail_arr[{arr2_mut_idx}] = {rand_val(arr2_elem_ty)}")
        lines.append("}")

        # Helper: pass & return Outer by value
        rt_name, rt_ty = outer_scalars[rng.randrange(len(outer_scalars))]
        lines += [
            "fn roundtrip_outer(o: Outer) -> Outer {",
            "    mut copy = o",
            f"    copy.{rt_name} = {rand_val(rt_ty)}",
            "    copy.inn = tweak_inner(copy.inn)",
            "    return copy",
            "}",
        ]

        def emit_fold(var: str, weight_base: int) -> list[str]:
            out: list[str] = []
            w = weight_base

            def add_scalar_expr(expr: str, ty: str, wt: int) -> None:
                if ty == "bool":
                    out.append(f"    if {expr} {{ xh = xh ^ {wt}; os = (os + {wt}) & 2147483647 }} else {{ xh = xh ^ {wt + 100}; os = (os + {wt + 3}) & 2147483647 }}")
                else:
                    val_expr = expr if ty == "i64" else f"({expr} as i64)"
                    out.append(f"    xh = xh ^ {val_expr}")
                    out.append(f"    os = (os + ({val_expr} & 65535) * {((wt - 1) % 13) + 1}) & 2147483647")

            for fn, ft in outer_scalars:
                add_scalar_expr(f"{var}.{fn}", ft, w)
                w += 1
            for fn, ft in in_fields:
                add_scalar_expr(f"{var}.inn.{fn}", ft, w)
                w += 1
            for ai in range(arr_len):
                if arr_elem_ty == "Inner":
                    for fn, ft in in_fields:
                        add_scalar_expr(f"{var}.arr[{ai}].{fn}", ft, w)
                        w += 1
                else:
                    add_scalar_expr(f"{var}.arr[{ai}]", arr_elem_ty, w)
                    w += 1
            for ai in range(arr2_len):
                add_scalar_expr(f"{var}.tail_arr[{ai}]", arr2_elem_ty, w)
                w += 1
            return out

        lines += [
            "fn main() {",
            "    mut o0 = Outer {",
        ]
        for fn, ft in outer_scalars:
            lines.append(f"        {fn}: {rand_val(ft)},")
        lines += [
            f"        inn: {gen_inner_lit()},",
            f"        arr: {gen_arr_lit(arr_elem_ty, arr_len)},",
            f"        tail_arr: {gen_arr_lit(arr2_elem_ty, arr2_len)},",
            "    }",
            "    let o_snap = o0",
            "    mutate_outer(&mut o0)",
            "    let o1 = roundtrip_outer(o0)",
            "    mut xh: i64 = 0",
            "    mut os: i64 = 0",
        ]
        lines += emit_fold("o_snap", 1)
        lines += emit_fold("o0", 31)
        lines += emit_fold("o1", 61)
        lines += [
            "    print(xh)",
            "    print(os)",
        ]
        if outer_scalars[0][1] != "bool":
            lines.append(f"    print(o1.{outer_scalars[0][0]} as i64)")
        else:
            lines.append(f"    if o1.{outer_scalars[0][0]} {{ print(1) }} else {{ print(0) }}")
        lines.append("}")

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

    return "\n".join(lines) + "\n", wasm_safe, arch, expect_trap


def run_case(args_tuple):
    i, src, wasm_safe, arch, expect_trap, av, tmp, ext, node_bin, run_wasm_js = args_tuple
    sp = os.path.join(tmp, f"case_{i}.av")
    dbg_exe = os.path.join(tmp, f"case_{i}_dbg{ext}")
    rel_exe = os.path.join(tmp, f"case_{i}_rel{ext}")
    with open(sp, "w", encoding="utf-8") as f:
        f.write(src)

    cd = subprocess.run([av, "build", sp, "-o", dbg_exe], capture_output=True, text=True, timeout=20)
    cr = subprocess.run([av, "build", "--release", sp, "-o", rel_exe], capture_output=True, text=True, timeout=20)
    if cd.returncode != 0 or cr.returncode != 0:
        kind = "crash" if (cd.returncode not in (0, 1) or cr.returncode not in (0, 1)) else "compile_err"
        return (kind, i, arch, f"dbg=({cd.returncode},{cd.stderr.strip()}) rel=({cr.returncode},{cr.stderr.strip()})\n{src}", 0)

    pd = subprocess.run([dbg_exe], capture_output=True, text=True, timeout=15)
    pr = subprocess.run([rel_exe], capture_output=True, text=True, timeout=15)
    if expect_trap:
        if pd.returncode != 101 or pr.returncode != 101:
            return ("mismatch", i, arch, f"expected exit 101 trap, got dbg=({pd.returncode}, {pd.stdout!r}, {pd.stderr!r}) rel=({pr.returncode}, {pr.stdout!r}, {pr.stderr!r})\n{src}", 0)
        return ("ok", i, arch, "", 0)

    if pd.returncode != pr.returncode or pd.stdout.strip() != pr.stdout.strip():
        return ("mismatch", i, arch, f"dbg=({pd.returncode}, {pd.stdout.strip()!r}) vs rel=({pr.returncode}, {pr.stdout.strip()!r})\n{src}", 0)

    wasm_ok = 0
    if node_bin and wasm_safe and os.path.isfile(run_wasm_js):
        wp = os.path.join(tmp, f"case_{i}.wasm")
        cw = subprocess.run([av, "build", "--release", "--target", "wasm32", sp, "-o", wp], capture_output=True, text=True, timeout=20)
        if cw.returncode == 0:
            pw = subprocess.run([node_bin, run_wasm_js, wp], capture_output=True, text=True, timeout=15)
            if pw.returncode == 0 and pw.stdout.strip() == pd.stdout.strip():
                wasm_ok = 1
            else:
                return ("mismatch", i, arch, f"native=({pd.returncode}, {pd.stdout.strip()!r}) vs wasm=({pw.returncode}, {pw.stdout.strip()!r}, {pw.stderr.strip()!r})\n{src}", 0)
    return ("ok", i, arch, "", wasm_ok)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--av", default=os.path.join("build", "compiler", "av.exe"))
    ap.add_argument("--iters", type=int, default=200)
    ap.add_argument("--seed", type=int, default=23001)
    ap.add_argument("--jobs", type=int, default=6)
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
    seen_fail_arch: set[str] = set()
    try:
        work = [(i, src, ws, arch, et, av, tmp, ext, node_bin, run_wasm_js) for i, (src, ws, arch, et) in enumerate(cases)]
        with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as ex:
            futs = [ex.submit(run_case, w) for w in work]
            for fut in as_completed(futs):
                kind, idx, arch, msg, wok = fut.result()
                if kind == "ok":
                    ok += 1
                    wasm_ok += wok
                elif kind == "mismatch":
                    mismatches += 1
                    if arch not in seen_fail_arch:
                        seen_fail_arch.add(arch)
                        print(f"[DIFF MISMATCH] ({arch}) case {idx}: {msg}")
                elif kind == "compile_err":
                    compile_errs += 1
                    if arch not in seen_fail_arch:
                        seen_fail_arch.add(arch)
                        print(f"[COMPILE_ERR] ({arch}) case {idx}: {msg}")
                else:
                    crashes += 1
                    if arch not in seen_fail_arch:
                        seen_fail_arch.add(arch)
                        print(f"[CRASH] ({arch}) case {idx}: {msg}")
    finally:
        if not args.keep_failures:
            shutil.rmtree(tmp, ignore_errors=True)

    print(f"[DIFF-FUZZ] {args.iters} cases (seed={args.seed}, jobs={args.jobs}): ok={ok}, wasm_ok={wasm_ok}, mismatches={mismatches}, compile_errs={compile_errs}, crashes={crashes}")
    return 0 if (mismatches == 0 and crashes == 0 and compile_errs == 0) else 1


if __name__ == "__main__":
    raise SystemExit(main())
