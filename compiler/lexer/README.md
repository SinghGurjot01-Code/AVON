# compiler/lexer (Planned Stage 3 Self-Hosted Lexer)

**Status:** Contract defined; working `v0.0.1` lexer lives in [../../bootstrap/assembly/lexer.asm](../../bootstrap/assembly/lexer.asm).

## Interface Contract
- Input: UTF-8 source buffer `(ptr, len)`
- Output: Flat token array of `(kind, line, col, len, ptr)` ending with `TOK_EOF`
- Errors: `E002` (unterminated string), `E003` (bad escape), `E004` (unexpected char), `E013` (buffer full), `E014` (unterminated block comment)
- Future (`v0.0.2+`): numeric literals, operators, `let`/`mut`/type keywords, nesting block comments.
