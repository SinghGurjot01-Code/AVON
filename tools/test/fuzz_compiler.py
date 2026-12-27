#!/usr/bin/env python3
"""Deterministic seeded fuzz harness for the AVON compiler (`av check` / `av build`).

Verifies the compiler never crashes (only exit 0 or clean error[E...] exit 1)
and never hangs when fed malformed tokens, escapes, nested comments, raw/multi-line
strings, deeply nested expressions, bad types/generics, and target flags.
"""
import argparse
import os
import random
import subprocess
import sys
import tempfile

TOKENS = [
    "fn", "main", "let", "mut", "const", "struct", "enum", "trait", "impl",
    "match", "if", "else", "while", "for", "in", "loop", "break", "continue",
    "return", "import", "pub", "as", "unsafe", "extern", "true", "false",
    "(", ")", "{", "}", "[", "]", "<", ">", ",", ":", "::", ";", "->", "=>",
    "=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=",
    "+", "-", "*", "/", "%", "==", "!=", "<=", ">=", "&&", "||", "!", "&", "|", "^", "~", "?",
    "i32", "i64", "u8", "f64", "bool", "str", "char", "x", "y", "0", "42",
    '"hi"', 'r"\\n\\t"', '"""a\nb"""', '"\\x41\\u{21}"', '"\\xGG"', '"\\u{D800}"',
    "/* a /* b */", "/* ok /* in */ out */", "'a'", "'\\x41'", "f\"{x}\"",
    "\x00", "\xff", "@", "#", "$", "\\", "\n",
]

SEEDS = [
    'fn main() { print("\\x") }',
    'fn main() { print("\\u{}") }',
    'fn main() { print("\\u{110000}") }',
    'fn main() { print("\\u{D800}") }',
    'fn main() { let s = r"unterminated }',
    'fn main() { let s = """unterminated }',
    '/* /* /* unclosed */ */',
    'fn main() { ' + '(' * 80 + '1' + ')' * 80 + ' }',
    'fn main() { ' + '{ ' * 40 + '} ' * 40 + '}',
    'fn main() { mut x = 1; x += ; }',
    'fn main() { mut x = 1; x >>= 99; }',
    'fn main() { 1 += 2 }',
    'fn f<T: Missing>(x: T) -> T { return x } fn main() { f(1) }',
    'struct A { b: B } struct B { a: A } fn main() {}',
    'fn main() { match 1 { 1 | 2 if 3 => {} } }',
    'fn main() { let p: *mut i64 = 0 as *mut i64; *p += 1 }',
    'fn main() { let a = [1, 2]; a[99] += 1 }',
    'enum E { A(E) } fn main() {}',
    'extern "C" { fn foo() } fn main() {}',
    'fn main() { let s = f"{"; }',
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--av", default=os.path.join("build", "compiler", "av.exe"))
    ap.add_argument("--iters", type=int, default=80)
    ap.add_argument("--seed", type=int, default=19001)
    args = ap.parse_args()

    av = os.path.abspath(args.av)
    if not os.path.isfile(av):
        print(f"compiler not found: {av}", file=sys.stderr)
        return 2

    rng = random.Random(args.seed)
    cases = list(SEEDS)
    for _ in range(args.iters):
        k = rng.randint(2, 24)
        body = " ".join(rng.choice(TOKENS) for _ in range(k))
        if rng.random() < 0.5:
            body = f"fn main() {{\n{body}\n}}\n"
        cases.append(body)

    crashes = []
    ok_cnt = 0
    err_cnt = 0
    with tempfile.TemporaryDirectory(prefix="avon_fuzz_") as td:
        for i, src in enumerate(cases):
            p = os.path.join(td, f"fuzz_{i}.av")
            with open(p, "wb") as f:
                f.write(src.encode("latin-1", errors="replace"))
            cmd = [av, "check", p]
            if i % 7 == 0:
                cmd = [av, "check", "--freestanding", p]
            try:
                r = subprocess.run(cmd, capture_output=True, timeout=10)
            except subprocess.TimeoutExpired:
                crashes.append((i, "TIMEOUT", src[:120]))
                continue
            if r.returncode == 0:
                ok_cnt += 1
            elif r.returncode == 1:
                out = (r.stdout + r.stderr).decode("utf-8", errors="replace")
                if "error[E" in out or "warning[W" in out:
                    err_cnt += 1
                else:
                    crashes.append((i, f"RC=1 NO_DIAG: {out[:120]}", src[:120]))
            else:
                crashes.append((i, f"CRASH RC={r.returncode}", src[:120]))

    print(f"[FUZZ] {len(cases)} cases (seed={args.seed}): ok={ok_cnt}, clean_err={err_cnt}, crashes={len(crashes)}")
    for i, why, snippet in crashes[:10]:
        print(f"  CRASH #{i}: {why} | src={snippet!r}")
    return 1 if crashes else 0


if __name__ == "__main__":
    raise SystemExit(main())
