# compiler/optimizer (Planned Stage 3 Optimizer)

**Status:** Contract defined; working `v0.0.1` optimizer lives in [../../bootstrap/assembly/optimizer.asm](../../bootstrap/assembly/optimizer.asm).

## `v0.0.1` Passes
- **String-pool deduplication:** Identical string literals share a single `.rdata` entry (with trailing `\n`), replacing duplicate `IR_CONST_STR` instructions with `IR_NOP` and rewriting `IR_CALL_PRINT` operands.

## Planned Passes
- Constant folding & propagation (`v0.0.3`)
- Dead code elimination (`v0.0.4`)
- Common subexpression elimination, copy propagation, inlining (`v0.4.0`)
