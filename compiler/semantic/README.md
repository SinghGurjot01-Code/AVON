# compiler/semantic (Planned Stage 3 Semantic Analyzer)

**Status:** Contract defined; working `v0.0.1` checker lives in [../../bootstrap/assembly/semantic.asm](../../bootstrap/assembly/semantic.asm).

## Checks (`v0.0.1`)
- Exactly one `fn main()` declaration (`E010` missing, `E011` duplicate or unsupported function name)
- Every call statement resolves to the `print` intrinsic (`E012`)

## Planned (`v0.0.2+`)
- Lexical symbol tables, mutability enforcement (`let` vs `mut`), initialization tracking, ownership & borrow checking (`v0.2.0`), `unsafe` boundary verification.
