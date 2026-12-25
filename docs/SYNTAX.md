# AVON Syntax Reference

This document summarizes AVON's concrete grammar in EBNF-style notation. All `v0.0.1`–`v0.3.0` syntax (variables, expressions, bitwise/floats, control flow, functions, arrays/slices, `Vec<T>`, `struct`/`enum`/tuples/`match`, `Option`/`Result`/`?`/`Box`, `&T`/`&mut T`/`*r`, `import`/`pub`, `impl`/`Self`, and user-defined generics `<T, ...>` + turbofish `::<T>`) is implemented in `build\compiler\av.exe`; `v0.4.0+` items remain marked `[planned]`.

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
- `av fmt` will enforce these rules once implemented `[planned — v0.7.0]`.
