# AVON Syntax Reference (`v2.0.0`)

This document summarizes AVON's concrete grammar in EBNF-style notation. For the complete current specification see [docs/LANGUAGE_SPEC.md](LANGUAGE_SPEC.md). All `v0.0.1`–`v2.0.0` syntax (variables, expressions, bitwise/floats, control flow, functions, arrays/slices, `Vec<T>`, `struct`/`enum`/tuples/`match` with `|` or-patterns and `if` guards, `Option`/`Result`/`?`/`Box`, `&T`/`&mut T`/`*r`, `import`/`pub`, `impl`/`Self`, generics `<T, ...>`, `trait`, `const`, `type`, `f"..."`, `unsafe`, `extern "C"`, compound assignment, nested block comments, raw/multi-line strings, and `\xHH`/`\u{...}` escapes) is implemented in `av` / `av.exe` (`425/425` tests passing). Sections 1–2 below retain the historical `v0.0.1` bootstrap grammar notes for reference.

---

## 1. Active Grammar `[v0.0.1]`

```ebnf
program      := { NL } fn_decl { NL } EOF ;

fn_decl      := "fn" IDENT "(" ")" { NL } block ;

block        := "{" { NL | ";" } { stmt stmt_sep } [ stmt ] "}" ;
stmt_sep     := ( NL | ";" ) { NL | ";" } ;

stmt         := call_stmt ;
call_stmt    := IDENT "(" STRING_LIT ")" ;

IDENT        := [A-Za-z_][A-Za-z0-9_]* ;
STRING_LIT   := '"' { str_char | escape } '"' ;
escape       := '\n' | '\r' | '\t' | '\\' | '\"' | '\0' ;
NL           := '\n' | '\r\n' ;
```

Semantic constraints enforced immediately after parsing in `v0.0.1`:
- Exactly one `fn_decl` named `main` must exist (`E010`, `E011`).
- Every `call_stmt` must invoke `print` (`E012`).
- Empty bodies (`fn main() {}`) are valid and emit a native executable that exits cleanly with code `0`.
- Single-line (`fn main() { print("a"); print("b") }`) and multi-line forms are both valid.

### Planned `v0.0.2` Syntax (Next)
```avon
let name = "Gurjot"
let age: i32 = 20
let flag = true
let grade = 'A'

mut score = 100
score = 200
print(name)
print(score)
```

### Verified `v0.0.1` Examples

```avon
fn main() {
    print("Hello, World!")
}
```

```avon
// Multiple print calls and escape sequences
fn main() {
    print("Line 1")
    print("Line 2\tindented")
    print("Quote: \"AVON\"")
}
```

---

## 2. Planned Grammar `[planned — v0.0.2 to v0.1.0]`

Not yet parsed by `av.exe` `v0.0.1`. Recorded here so future milestones preserve consistency.

### Variables
```avon
let name = "Gurjot"
let age: i32 = 20

mut score = 100
score = 150
```

### Functions
```avon
fn add(a: i32, b: i32) -> i32 {
    return a + b
}
```

### Conditions
```avon
if age >= 18 {
    print("Adult")
} else if age >= 13 {
    print("Teen")
} else {
    print("Minor")
}
```

### Loops
```avon
for i in 0..10 {
    print(i)
}

for i in 0..=10 {
    print(i)
}

while score > 0 {
    score = score - 1
}
```

### Structures & Enums
```avon
struct User {
    name: str,
    age: i32
}

enum Status {
    Ok,
    Error(str)
}
```

### Expression Precedence (highest to lowest) `[planned]`
1. Primary literals, identifiers, grouping `(expr)`, calls `f(...)`, field access `a.b`, index `a[i]`
2. Unary `-`, `!`, `~`, `unsafe`
3. Cast `as`
4. Multiplicative `*`, `/`, `%`
5. Additive `+`, `-`
6. Shifts `<<`, `>>`
7. Bitwise AND `&`
8. Bitwise XOR `^`
9. Bitwise OR `|`
10. Comparisons `==`, `!=`, `<`, `<=`, `>`, `>=`
11. Range `..`, `..=`
12. Logical AND `&&`
13. Logical OR `||`
14. Assignment `=` (statement-level, non-chainable to avoid `if x = y` bugs)

---

## 3. Formatting Conventions

- 4-space indentation, no tabs.
- Opening `{` on the same line as `fn`, `if`, `else`, `for`, `while`, `struct`, `enum`.
- No trailing semicolons at end of line.
- Single trailing newline at EOF.
- `av fmt` enforces these rules and preserves raw/multi-line string contents and nested block comments verbatim.

---

## 4. Ergonomic Additions (`v1.8.1` – `v2.0.0`)

Implemented in `compiler/lexer/lexer.av`, `compiler/parser/parser.av`, and `compiler/fmt/fmt.av`:

### Compound Assignment
Statement-level operators (non-chainable; desugared to `lhs = lhs <op> (rhs)` with full type, immutability `E020`, borrow, bounds, and checked overflow enforcement):
- Arithmetic: `+=`, `-=`, `*=`, `/=`, `%=`
- Bitwise: `&=`, `|=`, `^=`, `<<=`, `>>=`
- Supported targets: `mut` variables (`x += 1`), array/slice/vec indices (`arr[i] += 1`), struct fields (`s.n += 1`), and mutable references/pointers (`*p += 1`).

> Note: because compound assignment desugars `lhs op= rhs` to `lhs = lhs op (rhs)` in the parser, avoid side-effecting calls inside index expressions on the LHS.

### Nested Block Comments
`/* outer /* inner */ outer */` tracks nesting depth; an unclosed outer comment reports `error[E014]`.

### Raw & Multi-Line Strings
- **Raw strings (`r"..."`):** no escape processing (backslashes are literal bytes); may span multiple lines and preserve exact raw bytes.
- **Multi-line strings (`"""..."""`):** may span multiple lines with full escape processing (`\n`, `\r`, `\t`, `\\`, `\"`, `\'`, `\0`, `\xHH`, `\u{...}`); normalizes `CRLF`/`CR` to `LF` for reproducible cross-platform output.

### Hex & Unicode Escape Sequences
Supported in `"..."`, `"""..."""`, `f"..."`, and char literals `'...'`:
- `\xHH`: exactly two hexadecimal digits emitting one raw byte (`0x00`–`0xFF`).
- `\u{...}`: 1–6 hexadecimal digits specifying a Unicode scalar value (`0x0000`–`0x10FFFF`, excluding surrogates `0xD800`–`0xDFFF`), encoded as UTF-8 in strings or stored as a codepoint in `char` literals. Invalid syntax or out-of-range values emit `error[E003]`.
