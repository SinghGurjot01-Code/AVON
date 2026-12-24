# compiler/ir (Planned Stage 3 A-IR)

**Status:** Contract defined; working `v0.0.1` A-IR generator lives in [../../bootstrap/assembly/ir.asm](../../bootstrap/assembly/ir.asm).

## `v0.0.1` Opcodes (Target-Independent)
- `IR_FN_BEGIN (1)`
- `IR_CONST_STR (2)` — loads string constant into virtual slot
- `IR_CALL_PRINT (3)` — invokes print primitive on string slot
- `IR_RET (4)` — returns exit code `0`
- `IR_FN_END (5)`
- `IR_NOP (6)` — eliminated by optimizer

Planned evolution (`v0.0.2`–`v0.4.0`): typed virtual registers, memory ops, CFG basic blocks, SSA `phi` nodes.
