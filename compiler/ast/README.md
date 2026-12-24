# compiler/ast (Planned Stage 3 AST Definitions)

**Status:** Contract defined; `v0.0.1` 32-byte node layout is implemented in [../../bootstrap/assembly/parser.asm](../../bootstrap/assembly/parser.asm) and documented in [../../docs/COMPILER_DESIGN.md](../../docs/COMPILER_DESIGN.md).

## Node Kinds (`v0.0.1`)
- `AST_FN_DECL` (`kind = 1`) — function declaration (`name`, `line`, `col`, `first_stmt`, `stmt_count`)
- `AST_CALL_STMT` (`kind = 2`) — call statement with string literal (`callee`, `arg_off`, `arg_len`, `line`, `col`)
