# compiler/types (Planned Stage 3 Type Checker)

**Status:** Planned (`v0.0.2+`). Not needed in `v0.0.1` (only `str` literals passed to `print`).

## Planned Responsibilities
- Primitive type registry (`i8..i64`, `u8..u64`, `f32`, `f64`, `bool`, `char`, `str`, `()`)
- Compound types (`array`, `slice`, `struct`, `enum`, `ptr<T>`, `ref T`, `Option<T>`, `Result<T, E>`)
- Bi-directional local type inference with zero implicit narrowing/sign conversions
- Canonical layout calculation (size, alignment, field offsets)
