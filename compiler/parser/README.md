# compiler/parser (Planned Stage 3 Self-Hosted Parser)

**Status:** Contract defined; working `v0.0.1` parser lives in [../../bootstrap/assembly/parser.asm](../../bootstrap/assembly/parser.asm).

## Interface Contract
- Input: Token stream from `lexer`
- Output: Flat AST node list (`ast`)
- Method: Hand-written recursive descent with Pratt expression parsing planned for `v0.0.3`
- Errors: `E005`, `E006`, `E007`, `E008`, `E013`
