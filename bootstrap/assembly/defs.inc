; ============================================================================
; AVON Stage 1 Compiler — Shared Constants & Structure Layouts (v0.0.2)
; Target: Windows x86-64 PE32+ (Microsoft x64 ABI)
; ============================================================================

STD_OUTPUT_HANDLE       equ -11
STD_ERROR_HANDLE        equ -12

GENERIC_READ            equ 0x80000000
GENERIC_WRITE           equ 0x40000000
FILE_SHARE_READ         equ 1
OPEN_EXISTING           equ 3
CREATE_ALWAYS           equ 2
FILE_ATTRIBUTE_NORMAL   equ 0x80
INVALID_HANDLE_VALUE    equ -1

MEM_COMMIT_RESERVE      equ 0x3000
PAGE_READWRITE          equ 0x04

; Dynamic VirtualAlloc arena capacities (demand-paged lazily by Windows)
SRC_BUF_CAP             equ 1048576     ; 1 MiB source file max (grows if file > 1 MiB)
TOK_CAP                 equ 131072      ; 131,072 tokens
TOK_SIZE                equ 32
TOK_BUF_CAP             equ 4194304     ; 4 MiB

STR_RAW_CAP             equ 1048576     ; 1 MiB unescaped strings
AST_CAP                 equ 65536       ; 65,536 AST nodes
AST_SIZE                equ 32
AST_BUF_CAP             equ 2097152     ; 2 MiB

SYM_CAP                 equ 16384       ; 16,384 local symbols
SYM_SIZE                equ 48
SYM_BUF_CAP             equ 786432      ; 768 KiB

IR_CAP                  equ 65536       ; 65,536 A-IR ops
IR_SIZE                 equ 32
IR_BUF_CAP              equ 2097152     ; 2 MiB

POOL_BUF_CAP            equ 1048576     ; 1 MiB deduplicated .rdata pool
POOL_META_CAP           equ 16384       ; 16,384 unique pool entries
POOL_META_SIZE          equ 32
POOL_META_BUF_CAP       equ 524288      ; 512 KiB

FIXUP_CAP               equ 65536       ; 65,536 fixups
FIXUP_SIZE              equ 16
FIXUP_BUF_CAP           equ 1048576     ; 1 MiB

CODE_BUF_CAP            equ 2097152     ; 2 MiB generated x86-64 machine code
PE_BUF_CAP              equ 4194304     ; 4 MiB generated PE32+ executable
SLOT_MAP_CAP            equ 65536       ; 65,536 slot_to_pool dwords (256 KiB)
SLOT_MAP_BUF_CAP        equ 262144
LOCAL_META_CAP          equ 16384       ; 16,384 local frame slots (16B each = 256 KiB)
LOCAL_META_SIZE         equ 16
LOCAL_META_BUF_CAP      equ 262144

PATH_BUF_CAP            equ 512
ARGV_MAX                equ 16
ARGV_BUF_CAP            equ 4096

; ---------------------------------------------------------------------------
; Token kinds (v0.0.1 preserved + v0.0.2 additions)
; ---------------------------------------------------------------------------
TOK_EOF                 equ 0
TOK_IDENT               equ 1
TOK_KW_FN               equ 2
TOK_STRING              equ 3
TOK_LPAREN              equ 4
TOK_RPAREN              equ 5
TOK_LBRACE              equ 6
TOK_RBRACE              equ 7
TOK_SEMI                equ 8
TOK_NEWLINE             equ 9
TOK_KW_LET              equ 10
TOK_KW_MUT              equ 11
TOK_KW_TRUE             equ 12
TOK_KW_FALSE            equ 13
TOK_INT                 equ 14
TOK_CHAR                equ 15
TOK_COLON               equ 16
TOK_EQ                  equ 17
TOK_MINUS               equ 18

; Token struct (32 bytes):
;   0x00 u32 kind
;   0x04 u32 line (1-based)
;   0x08 u32 col  (1-based)
;   0x0C u32 len  (lexeme length, or unescaped str len)
;   0x10 u64 val  (src_buf off for IDENT, str_raw_buf off for STRING, u64 mag for INT, scalar for CHAR)
;   0x18 u64 extra (0)

; ---------------------------------------------------------------------------
; Primitive Type IDs (v0.0.2)
; ---------------------------------------------------------------------------
TY_UNKNOWN              equ 0
TY_VOID                 equ 1
TY_I8                   equ 2
TY_I16                  equ 3
TY_I32                  equ 4
TY_I64                  equ 5
TY_ISIZE                equ 6
TY_U8                   equ 7
TY_U16                  equ 8
TY_U32                  equ 9
TY_U64                  equ 10
TY_USIZE                equ 11
TY_BOOL                 equ 12
TY_CHAR                 equ 13
TY_STR                  equ 14
TY_F32_UNIMPL           equ 15
TY_F64_UNIMPL           equ 16

; ---------------------------------------------------------------------------
; AST Node Kinds (32 bytes each)
; ---------------------------------------------------------------------------
AST_FN_DECL             equ 1
AST_CALL_STMT           equ 2
AST_LET_DECL            equ 3
AST_ASSIGN              equ 4
AST_LIT_STR             equ 5
AST_LIT_INT             equ 6
AST_LIT_BOOL            equ 7
AST_LIT_CHAR            equ 8
AST_VAR_REF             equ 9

; AST_FN_DECL (32 bytes):
;   0x00 kind=1, 0x04 line, 0x08 col, 0x0C name_len, 0x10 name_off, 0x18 first_stmt_idx, 0x1C stmt_count
; AST_CALL_STMT (32 bytes):
;   0x00 kind=2, 0x04 line, 0x08 col, 0x0C arg_str_len (if str lit, kept for compat) OR arg_ast_idx
;   Wait — cleanly store:
;   0x00 kind=2, 0x04 line, 0x08 col, 0x0C callee_len, 0x10 callee_off, 0x18 arg_node_idx, 0x1C arg_flags
; AST_LET_DECL (32 bytes):
;   0x00 kind=3, 0x04 line, 0x08 col, 0x0C name_len, 0x10 name_off, 0x18 packed(is_mut:1 | annot_ty:8 | resolved_ty:8<<16), 0x1C init_node_idx
; AST_ASSIGN (32 bytes):
;   0x00 kind=4, 0x04 line, 0x08 col, 0x0C name_len, 0x10 name_off, 0x18 sym_id, 0x1C rhs_node_idx
; AST_LIT_STR (32 bytes):
;   0x00 kind=5, 0x04 line, 0x08 col, 0x0C raw_len, 0x10 raw_off, 0x18 0, 0x1C 0
; AST_LIT_INT (32 bytes):
;   0x00 kind=6, 0x04 line, 0x08 col, 0x0C is_neg (0/1), 0x10 u64 magnitude, 0x18 resolved_ty, 0x1C lex_len
; AST_LIT_BOOL (32 bytes):
;   0x00 kind=7, 0x04 line, 0x08 col, 0x0C val (0/1), 0x10 0, 0x18 TY_BOOL, 0x1C 0
; AST_LIT_CHAR (32 bytes):
;   0x00 kind=8, 0x04 line, 0x08 col, 0x0C scalar, 0x10 0, 0x18 TY_CHAR, 0x1C 0
; AST_VAR_REF (32 bytes):
;   0x00 kind=9, 0x04 line, 0x08 col, 0x0C name_len, 0x10 name_off, 0x18 sym_id, 0x1C resolved_ty

; ---------------------------------------------------------------------------
; Symbol Entry (48 bytes)
;   0x00 u64 name_off
;   0x08 u32 name_len
;   0x0C u32 type_id
;   0x10 u32 is_mut (0/1)
;   0x14 u32 decl_line
;   0x18 u32 decl_col
;   0x1C u32 local_id
;   0x20 u32 scope_depth
;   0x24 u32 reserved0
;   0x28 u64 reserved1
; ---------------------------------------------------------------------------

; ---------------------------------------------------------------------------
; A-IR Opcodes (target-independent, 32 bytes each)
; ---------------------------------------------------------------------------
IR_FN_BEGIN             equ 1
IR_CONST_STR            equ 2
IR_CALL_PRINT           equ 3
IR_RET                  equ 4
IR_FN_END               equ 5
IR_NOP                  equ 6
IR_ALLOCA               equ 7   ; dst = local_id, op0 = type_id
IR_STORE_INT            equ 8   ; dst = type_id, op0 = local_id, op1 = u64 bit pattern
IR_STORE_STR            equ 9   ; dst = local_id, op0 = str_slot (rewritten to pool_id)
IR_COPY_LOCAL           equ 10  ; dst = (dst_ty << 8) | src_ty, op0 = dst_local, op1 = src_local
IR_PRINT_LOCAL          equ 11  ; dst = type_id, op0 = local_id
IR_PRINT_INT            equ 12  ; dst = type_id, op0 = u64 bit pattern

; Pool meta entry (32 bytes):
;   0x00 u32 pool_off, 0x04 u32 total_len (with '\n'), 0x08 u32 raw_len, 0x0C u32 rva

; Fixup entry (16 bytes):
;   0x00 u32 patch_off, 0x04 u32 next_off, 0x08 u32 target_kind, 0x0C u32 target_idx
FIX_IAT_GETSTDHANDLE    equ 1
FIX_IAT_WRITEFILE       equ 2
FIX_IAT_EXITPROCESS     equ 3
FIX_POOL_STR            equ 4
FIX_CODE_RT_U64         equ 5
FIX_CODE_RT_I64         equ 6
FIX_CODE_RT_BOOL        equ 7
FIX_CODE_RT_CHAR        equ 8

; Emitted PE32+ layout constants
PE_IMAGE_BASE_LO        equ 0x40000000
PE_IMAGE_BASE_HI        equ 0x00000001
PE_FILE_ALIGN           equ 0x200
PE_SECT_ALIGN           equ 0x1000
PE_HEADERS_SIZE         equ 0x200
PE_TEXT_RVA             equ 0x1000

; Fixed .idata offsets in emitted executables (159 bytes total)
EMIT_IDATA_SIZE         equ 159
EMIT_IDT_SIZE           equ 40
EMIT_ILT_OFF            equ 0x28
EMIT_IAT_OFF            equ 0x48
EMIT_IAT_SIZE           equ 32
EMIT_IAT_GETSTD_OFF     equ 0x48
EMIT_IAT_WRITE_OFF      equ 0x50
EMIT_IAT_EXIT_OFF       equ 0x58
EMIT_HN0_OFF            equ 0x68
EMIT_HN1_OFF            equ 0x78
EMIT_HN2_OFF            equ 0x84
EMIT_DLL_OFF            equ 0x92
