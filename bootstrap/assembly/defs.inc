; ============================================================================
; AVON Stage 1 Compiler — Shared Constants & Structure Layouts (v0.0.5)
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

; Dynamic VirtualAlloc arena capacities
SRC_BUF_CAP             equ 1048576
TOK_CAP                 equ 262144
TOK_SIZE                equ 32
TOK_BUF_CAP             equ 8388608

STR_RAW_CAP             equ 1048576
AST_CAP                 equ 131072
AST_SIZE                equ 32
AST_BUF_CAP             equ 4194304

STMT_LIST_CAP           equ 131072
STMT_LIST_BUF_CAP       equ 524288      ; 131072 * 4 bytes

SYM_CAP                 equ 16384
SYM_SIZE                equ 48
SYM_BUF_CAP             equ 786432

SCOPE_MAX_ACTIVE        equ 16384
SCOPE_BUF_CAP           equ 65536       ; 16384 * 4 bytes (active sym_ids)

IR_CAP                  equ 524288
IR_SIZE                 equ 32
IR_BUF_CAP              equ 16777216

POOL_BUF_CAP            equ 1048576
POOL_META_CAP           equ 16384
POOL_META_SIZE          equ 32
POOL_META_BUF_CAP       equ 524288

FIXUP_CAP               equ 262144
FIXUP_SIZE              equ 16
FIXUP_BUF_CAP           equ 4194304

LABEL_CAP               equ 65536
LABEL_BUF_CAP           equ 262144

CODE_BUF_CAP            equ 4194304
PE_BUF_CAP              equ 4194304
SLOT_MAP_CAP            equ 65536
SLOT_MAP_BUF_CAP        equ 262144
LOCAL_META_CAP          equ 65536
LOCAL_META_SIZE         equ 16
LOCAL_META_BUF_CAP      equ 1048576

FN_CAP                  equ 1024
FN_SIZE                 equ 48
FN_BUF_CAP              equ 49152

PARAM_CAP               equ 8192
PARAM_SIZE              equ 24
PARAM_BUF_CAP           equ 196608

CALL_ARG_CAP            equ 131072
CALL_ARG_BUF_CAP        equ 524288

IR_ARG_CAP              equ 131072
IR_ARG_BUF_CAP          equ 524288

LOOP_STACK_CAP          equ 256
PATH_BUF_CAP            equ 512
ARGV_MAX                equ 16
ARGV_BUF_CAP            equ 4096

; ---------------------------------------------------------------------------
; Token kinds (v0.0.1–v0.0.3 preserved + v0.0.4 control flow)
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
TOK_PLUS                equ 19
TOK_STAR                equ 20
TOK_SLASH               equ 21
TOK_PERCENT             equ 22
TOK_EQEQ                equ 23
TOK_NEQ                 equ 24
TOK_LT                  equ 25
TOK_LE                  equ 26
TOK_GT                  equ 27
TOK_GE                  equ 28
TOK_ANDAND              equ 29
TOK_OROR                equ 30
TOK_BANG                equ 31
TOK_KW_AS               equ 32
TOK_KW_IF               equ 33
TOK_KW_ELSE             equ 34
TOK_KW_WHILE            equ 35
TOK_KW_FOR              equ 36
TOK_KW_IN               equ 37
TOK_KW_LOOP             equ 38
TOK_KW_BREAK            equ 39
TOK_KW_CONTINUE         equ 40
TOK_DOTDOT              equ 41
TOK_DOTDOTEQ            equ 42
TOK_COMMA               equ 43
TOK_ARROW               equ 44
TOK_KW_RETURN           equ 45

; ---------------------------------------------------------------------------
; Primitive Type IDs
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
; Operators
; ---------------------------------------------------------------------------
BIN_ADD                 equ 1
BIN_SUB                 equ 2
BIN_MUL                 equ 3
BIN_DIV                 equ 4
BIN_MOD                 equ 5
BIN_EQ                  equ 6
BIN_NEQ                 equ 7
BIN_LT                  equ 8
BIN_LE                  equ 9
BIN_GT                  equ 10
BIN_GE                  equ 11
BIN_AND                 equ 12
BIN_OR                  equ 13

UN_NEG                  equ 1
UN_NOT                  equ 2

; ---------------------------------------------------------------------------
; AST Node Kinds (32 bytes each)
; ---------------------------------------------------------------------------
AST_FN_DECL             equ 1   ; 0x0C name_len, 0x10 name_off, 0x18 body_blk_idx, 0x1C stmt_count
AST_CALL_STMT           equ 2   ; 0x0C callee_len, 0x10 callee_off, 0x18 arg_expr, 0x1C arg_ty
AST_LET_DECL            equ 3   ; 0x0C name_len, 0x10 name_off, 0x18 flags(is_mut|annot<<8|res<<16|sym_id?), 0x1C init_expr (store sym_id in 0x14? NO: 0x0C name_len packed? Check below!)
AST_ASSIGN              equ 4   ; 0x0C name_len, 0x10 name_off, 0x18 sym_id, 0x1C rhs_expr
AST_LIT_STR             equ 5
AST_LIT_INT             equ 6
AST_LIT_BOOL            equ 7
AST_LIT_CHAR            equ 8
AST_VAR_REF             equ 9
AST_BINARY              equ 10
AST_UNARY               equ 11
AST_CAST                equ 12
AST_BLOCK               equ 13  ; 0x0C count, 0x10 list_start, 0x18 0, 0x1C 0
AST_IF                  equ 14  ; 0x0C cond_idx, 0x10 then_blk_idx, 0x14 else_node_idx (-1 if none)
AST_WHILE               equ 15  ; 0x0C cond_idx, 0x10 body_blk_idx
AST_LOOP                equ 16  ; 0x10 body_blk_idx
AST_FOR                 equ 17  ; 0x0C name_len, 0x10 name_off, 0x18 start_expr, 0x1C end_expr
                                ; WAIT: need body_blk, inclusive, sym_id, elem_ty -> put extra in AST_FOR_TAIL or 2-field!
                                ; Use a dedicated small extra slot? NO: put AST_FOR aux node AST_FOR_META immediately after AST_FOR!
                                ; AST_FOR:      0x0C name_len, 0x10 name_off, 0x18 body_blk_idx, 0x1C meta_idx
                                ; AST_FOR_META: 0x00=18, 0x04=inclusive, 0x08=start_expr, 0x0C=end_expr, 0x10=sym_id, 0x14=elem_ty
AST_FOR_META            equ 18
AST_BREAK               equ 19
AST_CONTINUE            equ 20
AST_CALL_EXPR           equ 21  ; 0x0C callee_len, 0x10 callee_off, 0x14 arg_start, 0x18 arg_count, 0x1C packed(fn_id|ret_ty<<16)
AST_RETURN              equ 22  ; 0x0C expr_idx (-1 for bare return)
AST_CALL_EXPR_STMT      equ 23  ; 0x0C call_expr_idx

; NOTE: AST_LET_DECL stores sym_id in 0x18? No, AST_LET_DECL is 32 bytes:
;   0x00 kind=3, 0x04 line, 0x08 col, 0x0C name_len, 0x10 name_off (u32), 0x14 sym_id (u32), 0x18 packed(is_mut|annot<<8|res<<16), 0x1C init_expr!
;   (src_buf fits well within u32 = 4 GiB!)
; AST_ASSIGN stores name_off as u32 in 0x10, 0x14 reserved, 0x18 sym_id, 0x1C rhs_expr.

; ---------------------------------------------------------------------------
; A-IR Opcodes (target-independent, 32 bytes each)
; ---------------------------------------------------------------------------
IR_FN_BEGIN             equ 1
IR_CONST_STR            equ 2
IR_CALL_PRINT           equ 3
IR_RET                  equ 4
IR_FN_END               equ 5
IR_NOP                  equ 6
IR_ALLOCA               equ 7
IR_STORE_INT            equ 8
IR_STORE_STR            equ 9
IR_COPY_LOCAL           equ 10
IR_PRINT_LOCAL          equ 11
IR_PRINT_INT            equ 12
IR_LOAD_CONST           equ 13
IR_LOAD_LOCAL           equ 14
IR_STORE_TMP            equ 15
IR_PRINT_TMP            equ 16
IR_BINOP                equ 17
IR_UNOP                 equ 18
IR_CAST                 equ 19
IR_LABEL                equ 20
IR_JMP                  equ 21
IR_JZ                   equ 22
IR_JNZ                  equ 23
IR_MOV_TMP              equ 24
IR_PARAM                equ 25  ; dst = local_id, op0 = param_idx, op1 = type_id
IR_CALL                 equ 26  ; dst = ret_tmp (or -1 if void), op0 = (fn_id<<32)|argc, op1 = (ret_ty<<32)|ir_arg_start
IR_RET_VAL              equ 27  ; dst = type_id, op0 = src_tmp

; Fixup target kinds
FIX_IAT_GETSTDHANDLE    equ 1
FIX_IAT_WRITEFILE       equ 2
FIX_IAT_EXITPROCESS     equ 3
FIX_POOL_STR            equ 4
FIX_CODE_RT_U64         equ 5
FIX_CODE_RT_I64         equ 6
FIX_CODE_RT_BOOL        equ 7
FIX_CODE_RT_CHAR        equ 8
FIX_CODE_TRAP_OVF       equ 9
FIX_CODE_TRAP_DIV0      equ 10
FIX_CODE_LABEL          equ 11
FIX_POOL_RAW_OVF        equ 12
FIX_POOL_RAW_DIV0       equ 13
FIX_CODE_FN             equ 14
FIX_BSS_STDOUT          equ 15
FIX_CODE_INTR           equ 16
FIX_BSS_BASE            equ 17
FIX_IAT_VIRTUALALLOC    equ 18
FIX_IAT_GETCMDLINE      equ 19
FIX_IAT_CREATEFILE      equ 20
FIX_IAT_READFILE        equ 21
FIX_IAT_CLOSEHANDLE     equ 22
FIX_IAT_DELETEFILE      equ 23
FIX_IAT_CREATEPROC      equ 24
FIX_IAT_WAITOBJ         equ 25
FIX_IAT_GETEXITCODE     equ 26
FIX_IAT_GETFILESIZE     equ 27
FIX_IAT_VIRTUALFREE     equ 36
FIX_IAT_CREATEDIR       equ 43
FIX_IAT_REMOVEDIR       equ 44
FIX_IAT_GETFILEATTRS    equ 45
FIX_IAT_FINDFIRST       equ 46
FIX_IAT_FINDNEXT        equ 47
FIX_IAT_FINDCLOSE       equ 48

INTR_COUNT              equ 27
INTR_MEM_ALLOC          equ 1
INTR_MEM_LOAD_U8        equ 2
INTR_MEM_STORE_U8       equ 3
INTR_MEM_LOAD_I64       equ 4
INTR_MEM_STORE_I64      equ 5
INTR_MEM_COPY           equ 6
INTR_STR_PTR            equ 7
INTR_STR_LEN            equ 8
INTR_BIT_AND            equ 9
INTR_BIT_OR             equ 10
INTR_BIT_XOR            equ 11
INTR_BIT_SHL            equ 12
INTR_BIT_SHR            equ 13
INTR_ARG_COUNT          equ 14
INTR_ARG_LEN            equ 15
INTR_ARG_COPY           equ 16
INTR_FILE_READ          equ 17
INTR_FILE_WRITE         equ 18
INTR_FILE_DELETE        equ 19
INTR_PRINT_BUF          equ 20
INTR_RUN_EXE            equ 21
INTR_EXIT               equ 22
INTR_DIR_CREATE         equ 23
INTR_DIR_REMOVE         equ 24
INTR_FILE_ATTRS         equ 25
INTR_DIR_LIST           equ 26
INTR_FILE_SIZE          equ 27

; Extended .idata layout (20 kernel32.dll imports when rt_need_sys != 0)
EMIT_IDATA_SYS_IAT_OFF  equ 0xD0
EMIT_IDATA_SYS_IAT_SIZE equ 168
EMIT_IDATA_SYS_RAW_SIZE equ 0x400
EMIT_BSS_SYS_SIZE       equ 0x1100
BSS_ARG_BASE_OFF        equ 0x08

; Emitted PE32+ layout constants (4 sections: .text, .rdata, .idata, .bss)
PE_IMAGE_BASE_LO        equ 0x40000000
PE_IMAGE_BASE_HI        equ 0x00000001
PE_FILE_ALIGN           equ 0x200
PE_SECT_ALIGN           equ 0x1000
PE_HEADERS_SIZE         equ 0x400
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
