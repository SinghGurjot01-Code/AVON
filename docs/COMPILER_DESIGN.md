# AVON Compiler Design

Detailed engineering specification for the `v0.0.1` Stage 1 compiler (`bootstrap/assembly/`) and the forward path to Stage 3 (`compiler/`).

---

## 1. Stage 1 Implementation (`v0.0.1` — Intel x86-64 Assembly)

### 1.1 Memory Strategy (Zero CRT / Zero `malloc`)
Stage 1 reserves static zero-initialized buffers inside its `.bss` section (virtual size only — takes ~0 bytes on disk in PE32+!) with explicit bounds checks returning `E013` on overflow:

| Buffer | Capacity | Element Size | Purpose |
| --- | --- | --- | --- |
| `src_buf` | 64 KiB | 1 byte | Raw `.av` source text |
| `tok_buf` | 64 KiB (2,048 tokens) | 32 bytes | Lexer token stream |
| `str_raw_buf` | 64 KiB | 1 byte | Unescaped string bytes |
| `ast_buf` | 32 KiB (1,024 nodes) | 32 bytes | Flat AST node table |
| `ir_buf` | 32 KiB (1,024 ops) | 32 bytes | Flat A-IR instruction stream |
| `pool_buf` | 64 KiB | 1 byte | Deduplicated `.rdata` string pool |
| `pool_meta_buf` | 16 KiB (512 entries) | 32 bytes | Pool entry `(off, len, rva)` |
| `code_buf` | 64 KiB | 1 byte | Emitted x86-64 `.text` bytes |
| `pe_buf` | 128 KiB | 1 byte | Final assembled PE32+ file image |

In `v0.0.2`, static buffers will be upgraded to dynamically growable Win32 `VirtualAlloc` arenas.

### 1.2 Token Layout (32 bytes)
```text
offset 0x00 (u32): kind
  0 = TOK_EOF
  1 = TOK_IDENT
  2 = TOK_KW_FN
  3 = TOK_STRING
  4 = TOK_LPAREN    '('
  5 = TOK_RPAREN    ')'
  6 = TOK_LBRACE    '{'
  7 = TOK_RBRACE    '}'
  8 = TOK_SEMI      ';'
  9 = TOK_NEWLINE   '\n' | '\r\n'
offset 0x04 (u32): line (1-based)
offset 0x08 (u32): col  (1-based)
offset 0x0C (u32): len  (byte length of lexeme or unescaped string)
offset 0x10 (u64): ptr  (offset into src_buf for IDENT, or str_raw_buf for STRING)
offset 0x18 (u64): reserved (0)
```

### 1.3 AST Node Layout (32 bytes)
```text
offset 0x00 (u32): kind
  1 = AST_FN_DECL
  2 = AST_CALL_STMT
offset 0x04 (u32): line
offset 0x08 (u32): col
offset 0x0C (u32): data_len (fn name len or arg string len)
offset 0x10 (u64): name_off (offset in src_buf of fn/callee name)
offset 0x18 (u32): aux_off  (callee name len for CALL_STMT, or first child idx for FN_DECL)
offset 0x1C (u32): aux_val  (arg string offset in str_raw_buf for CALL_STMT, or child count for FN_DECL)
```

### 1.4 A-IR Instruction Layout (32 bytes)
A-IR (AVON Intermediate Representation) is completely target-independent:

```text
offset 0x00 (u32): opcode
  1 = IR_FN_BEGIN   (operand0 = fn symbol id)
  2 = IR_CONST_STR  (dst = string_slot, operand0 = raw_off, operand1 = raw_len)
  3 = IR_CALL_PRINT (operand0 = string_slot)
  4 = IR_RET        (operand0 = exit code, 0 in v0.0.1)
  5 = IR_FN_END
  6 = IR_NOP        (eliminated by optimizer)
offset 0x04 (u32): dst      (virtual register / slot id)
offset 0x08 (u64): operand0
offset 0x10 (u64): operand1
offset 0x18 (u64): flags    (bit 0: deduplicated/reused constant)
```

#### Planned A-IR Evolution
- `v0.0.2`: Typed virtual registers (`i8..i64`, `u8..u64`, `f32`, `f64`, `bool`, `str`), `IR_ALLOCA`, `IR_LOAD`, `IR_STORE`.
- `v0.0.3`: `IR_ADD`, `IR_SUB`, `IR_MUL`, `IR_DIV`, `IR_MOD`, `IR_CMP_*`, `IR_CAST`.
- `v0.0.4`: Explicit basic blocks (`BB`), `IR_BR`, `IR_CBR`, `IR_PHI` (SSA transition).
- `v0.0.5`: `IR_CALL`, `IR_PARAM`, `IR_RET_VAL`, calling-convention lowering pass.

### 1.5 Optimizer Pass (`v0.0.1`)
`opt_run` performs **constant string-pool deduplication**:
- Scans `IR_CONST_STR` instructions.
- If identical `(bytes, len)` already exists in `pool_meta_buf`, reuses that `pool_id` and marks the duplicate `IR_CONST_STR` as `IR_NOP` (updating the following `IR_CALL_PRINT` operand to point to the existing `pool_id`).
- Also appends the single `\n` byte per unique string (or emits a single shared `newline` byte in `.rdata`? Keeping each unique string followed by `\n` means **one** `WriteFile` call per `print(...)` and smaller emitted `.text`!). Wait — if two `print("hi")` appear, they share the **exact same** `"hi\n"` entry in `.rdata`!
- `--emit-ir` prints the post-optimization A-IR stream (showing reused pool IDs and count of deduplicated constants) so tests directly verify the optimizer!

### 1.6 x86-64 Code Generator (`v0.0.1` — Win64 ABI)
For `fn main()`:
1. Prologue (16-byte stack alignment + Win64 32-byte shadow space + 5th argument slot for `WriteFile` + `DWORD written` local):
   - OS loader enters `main` with `RSP % 16 == 8` (missing return address alignment).
   - `sub rsp, 0x38` (56 bytes -> `RSP % 16 == 0`!).
     - `[rsp+0x00..0x1F]`: 32-byte shadow space for callees.
     - `[rsp+0x20]`: 5th argument (`lpOverlapped = NULL`) for `WriteFile`.
     - `[rsp+0x28]`: `DWORD bytes_written` output slot.
     - `[rsp+0x30]`: saved `STD_OUTPUT_HANDLE` (only retrieved once if there is at least one `IR_CALL_PRINT`!).
2. If any `IR_CALL_PRINT` exists:
   - `mov ecx, -11` (`0xFFFFFFF5`, `STD_OUTPUT_HANDLE`)
   - `call [rip + disp32_iat_GetStdHandle]`
   - `mov rbx, rax` (Wait: `rbx` is callee-saved, OR store in `[rsp+0x30]` — storing in `[rsp+0x30]` leaves all non-volatile registers untouched!). Let's store `mov [rsp+0x30], rax`.
3. For each `IR_CALL_PRINT(pool_id)`:
   - `mov rcx, [rsp+0x30]` (`hFile`)
   - `lea rdx, [rip + disp32_str]` (`lpBuffer`)
   - `mov r8d, imm32_len` (`nNumberOfBytesToWrite`)
   - `lea r9, [rsp+0x28]` (`lpNumberOfBytesWritten`)
   - `mov qword ptr [rsp+0x20], 0` (`lpOverlapped = NULL`)
   - `call [rip + disp32_iat_WriteFile]`
4. Epilogue (`IR_RET`):
   - `xor ecx, ecx` (exit code `0`)
   - `call [rip + disp32_iat_ExitProcess]`
   - `int3` (unreachable trap guard)

Every `disp32` is computed as `target_rva - (current_rva + instruction_len)`. No relocations needed at fixed `ImageBase = 0x140000000` (with `DYNAMIC_BASE` cleared — clean minimal static-base PE32+ executable!).

### 1.7 PE32+ Native Executable Layout (`v0.0.1`)
- `ImageBase`: `0x0000000140000000`
- `FileAlignment`: `0x200` (512 bytes)
- `SectionAlignment`: `0x1000` (4096 bytes)
- `Subsystem`: `3` (`IMAGE_SUBSYSTEM_WINDOWS_CUI` — console)
- `TimeDateStamp`: `0` (deterministic reproducible output!)
- `DllCharacteristics`: `0x0100` (`NX_COMPAT`, no ASLR relocation table needed)
- Sections:
  1. `.text`  (RVA `0x1000`, file offset `0x200`, flags `0x60000020` = CODE | EXEC | READ)
  2. `.rdata` (RVA `0x2000` or next page after `.text`, flags `0x40000040` = INITIALIZED_DATA | READ) — deduplicated string pool
  3. `.idata` (next page after `.rdata`, flags `0xC0000040` = INITIALIZED_DATA | READ | WRITE) — Import Directory Table, ILT, IAT (patched by Windows loader), Hint/Name Table, `"kernel32.dll"` importing `GetStdHandle`, `WriteFile`, `ExitProcess`.

---

## 2. Debugging & Inspection Flags (`v0.0.1`)

- `--emit-tokens`: Print token stream (`KIND line:col "lexeme"`)
- `--emit-ast`: Print AST nodes (`FN main`, `CALL print "Hello, World!"`)
- `--emit-ir`: Print post-optimization A-IR instructions and pool entries
- `-o <path>`: Specify output `.exe` path (defaults to `<stem>.exe` in current working directory)
- `--version` / `version`: Print compiler version and host target triple
- `--help` / `help`: Print implemented CLI usage only
