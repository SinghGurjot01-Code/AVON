; ============================================================================
; parser.asm — AVON v0.0.4 Recursive-Descent Parser + Nested Block AST
; Supports:
;   fn name(p1: T1, p2: T2) [-> RetTy] <block>
;   stmt := let_decl | mut_decl | assign | call_stmt | return | if | while
;         | loop | for | break | continue | block
;   primary adds: IDENT '(' [ expr { ',' expr } ] ')'
; ============================================================================

section .text

tok_ptr:
    mov rax, rsi
    shl rax, 5
    add rax, [rel ptr_tok_buf]
    ret

ast_alloc:
    sub rsp, 0x28
    mov rdx, [rel ast_count]
    cmp rdx, AST_CAP
    jae .overflow
    mov rax, rdx
    shl rax, 5
    add rax, [rel ptr_ast_buf]
    inc rdx
    mov [rel ast_count], rdx
    dec rdx
    add rsp, 0x28
    ret
.overflow:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_ast_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

ast_at:
    mov eax, ecx
    shl rax, 5
    add rax, [rel ptr_ast_buf]
    ret

make_bin_node:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x28
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_BINARY
    mov [rax + 0x04], r15d
    mov ecx, [rsp + 0x70]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r12d
    mov [rax + 0x10], r13d
    mov [rax + 0x14], r14d
    mov dword [rax + 0x18], TY_UNKNOWN
    mov dword [rax + 0x1C], TY_UNKNOWN
    mov eax, edx
    add rsp, 0x28
    pop r15
    pop r14
    pop r13
    pop r12
    ret
.ovf:
    mov eax, -1
    add rsp, 0x28
    pop r15
    pop r14
    pop r13
    pop r12
    ret

parse_type_token:
    push r12
    sub rsp, 0x20
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_IDENT
    jne .err_exp
    mov rcx, [rel ptr_src_buf]
    add rcx, [r12 + 0x10]
    mov edx, [r12 + 0x0C]
    call lookup_type_name
    test eax, eax
    jz .err_unk
    cmp eax, TY_F32_UNIMPL
    je .err_flt
    cmp eax, TY_F64_UNIMPL
    je .err_flt
    inc rsi
    add rsp, 0x20
    pop r12
    ret
.err_exp:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_exp_type]
    jmp .diag
.err_unk:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_unk_type]
    jmp .diag
.err_flt:
    lea rcx, [rel e025_code]
    lea rdx, [rel msg_float_type_unimpl]
.diag:
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    xor eax, eax
    add rsp, 0x20
    pop r12
    ret

; ---- Expressions ----
parse_primary:
    push rbx
    push r12
    sub rsp, 0x28
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_LPAREN
    je .p_group
    cmp ecx, TOK_STRING
    je .p_str
    cmp ecx, TOK_INT
    je .p_int
    cmp ecx, TOK_KW_TRUE
    je .p_true
    cmp ecx, TOK_KW_FALSE
    je .p_false
    cmp ecx, TOK_CHAR
    je .p_char
    cmp ecx, TOK_IDENT
    je .p_var
    lea rcx, [rel e008_code]
    lea rdx, [rel msg_exp_value]
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    mov eax, -1
    jmp .ret
.p_group:
    inc rsi
    call parse_expr
    cmp eax, -1
    je .ret
    mov ebx, eax
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_RPAREN
    jne .err_rparen
    inc rsi
    mov eax, ebx
    jmp .ret
.err_rparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rparen]
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    mov eax, -1
    jmp .ret
.p_str:
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_STR
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], 0
    mov dword [rax + 0x1C], 0
    inc rsi
    mov eax, edx
    jmp .ret
.p_int:
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_INT
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov dword [rax + 0x0C], 0
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], TY_UNKNOWN
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x1C], ecx
    inc rsi
    mov eax, edx
    jmp .ret
.p_true:  mov ebx, 1
    jmp .p_bool
.p_false: xor ebx, ebx
.p_bool:
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_BOOL
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], ebx
    mov qword [rax + 0x10], 0
    mov dword [rax + 0x18], TY_BOOL
    mov dword [rax + 0x1C], 0
    inc rsi
    mov eax, edx
    jmp .ret
.p_char:
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_CHAR
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov rcx, [r12 + 0x10]
    mov [rax + 0x0C], ecx
    mov qword [rax + 0x10], 0
    mov dword [rax + 0x18], TY_CHAR
    mov dword [rax + 0x1C], 0
    inc rsi
    mov eax, edx
    jmp .ret
.p_var:
    ; Check if followed by '(' -> AST_CALL_EXPR!
    inc rsi
    call tok_ptr
    cmp dword [rax + 0x00], TOK_LPAREN
    je .p_call_expr
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_VAR_REF
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], 0
    mov dword [rax + 0x1C], TY_UNKNOWN
    mov eax, edx
    jmp .ret

.p_call_expr:
    ; r12 = callee IDENT token; current tok = '('
    inc rsi                             ; consume '('
    mov rcx, r12
    call parse_call_expr_rest
    jmp .ret
.ovf:
    mov eax, -1
.ret:
    add rsp, 0x28
    pop r12
    pop rbx
    ret

; parse_call_expr_rest(rcx = callee IDENT token ptr) -> eax = AST_CALL_EXPR idx (-1 on err)
; Assumes '(' has already been consumed. Uses arg_tmp_buf stack for nested calls!
parse_call_expr_rest:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20
    mov r12, rcx                        ; callee token
    mov r13, [rel arg_tmp_sp]           ; arg_tmp_start
    call skip_nl
    call tok_ptr
    cmp dword [rax + 0x00], TOK_RPAREN
    je .close_args
.arg_loop:
    call skip_nl
    call parse_expr
    cmp eax, -1
    je .err
    mov rcx, [rel arg_tmp_sp]
    cmp rcx, 256
    jae .err_ovf
    lea rdx, [rel arg_tmp_buf]
    mov [rdx + rcx*4], eax
    inc rcx
    mov [rel arg_tmp_sp], rcx
    call skip_nl
    call tok_ptr
    cmp dword [rax + 0x00], TOK_COMMA
    je .next_arg
    cmp dword [rax + 0x00], TOK_RPAREN
    je .close_args
    mov r12, rax
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rparen]
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    jmp .err
.next_arg:
    inc rsi
    jmp .arg_loop
.close_args:
    inc rsi                             ; consume ')'
    mov r14, [rel arg_tmp_sp]
    sub r14, r13                        ; argc
    mov r15, [rel call_arg_count]       ; arg_start
    lea rax, [r15 + r14]
    cmp rax, CALL_ARG_CAP
    ja .err_ovf
    test r14, r14
    jz .no_copy
    mov rcx, r15
    shl rcx, 2
    add rcx, [rel ptr_call_arg_buf]
    lea rdx, [rel arg_tmp_buf]
    lea rdx, [rdx + r13*4]
    mov r8, r14
    shl r8, 2
    call mem_copy
.no_copy:
    lea rax, [r15 + r14]
    mov [rel call_arg_count], rax
    mov [rel arg_tmp_sp], r13

    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CALL_EXPR
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x0C], ecx               ; callee_len
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], ecx               ; callee_off
    mov [rax + 0x14], r15d              ; arg_start
    mov [rax + 0x18], r14d              ; arg_count
    mov dword [rax + 0x1C], 0           ; fn_id | ret_ty<<16 (semantic)
    mov eax, edx
    jmp .ret
.err_ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_ast_ovf]
    call diag_err
.err:
    mov [rel arg_tmp_sp], r13
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_unary:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_MINUS
    je .u_minus
    cmp ecx, TOK_BANG
    je .u_bang
    call parse_primary
    jmp .ret
.u_minus:
    mov r13d, [r12 + 0x04]
    mov ebx, [r12 + 0x08]
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_INT
    jne .u_neg_expr
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_INT
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov dword [rax + 0x0C], 1
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], TY_UNKNOWN
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x1C], ecx
    inc rsi
    mov eax, edx
    jmp .ret
.u_neg_expr:
    call parse_unary
    cmp eax, -1
    je .ret
    mov r12d, eax
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_UNARY
    mov [rax + 0x04], r13d
    mov [rax + 0x08], ebx
    mov dword [rax + 0x0C], UN_NEG
    mov [rax + 0x10], r12d
    mov dword [rax + 0x14], 0
    mov dword [rax + 0x18], TY_UNKNOWN
    mov dword [rax + 0x1C], 0
    mov eax, edx
    jmp .ret
.u_bang:
    mov r13d, [r12 + 0x04]
    mov ebx, [r12 + 0x08]
    inc rsi
    call parse_unary
    cmp eax, -1
    je .ret
    mov r12d, eax
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_UNARY
    mov [rax + 0x04], r13d
    mov [rax + 0x08], ebx
    mov dword [rax + 0x0C], UN_NOT
    mov [rax + 0x10], r12d
    mov dword [rax + 0x14], 0
    mov dword [rax + 0x18], TY_BOOL
    mov dword [rax + 0x1C], 0
    mov eax, edx
    jmp .ret
.ovf:
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r13
    pop r12
    pop rbx
    ret

parse_cast:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    call parse_unary
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_KW_AS
    jne .done
    mov r13d, [r12 + 0x04]
    mov r14d, [r12 + 0x08]
    inc rsi
    call parse_type_token
    test eax, eax
    jz .err
    push rax
    sub rsp, 0x28
    call ast_alloc
    add rsp, 0x28
    pop rcx
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CAST
    mov [rax + 0x04], r13d
    mov [rax + 0x08], r14d
    mov [rax + 0x0C], ecx
    mov [rax + 0x10], ebx
    mov dword [rax + 0x14], TY_UNKNOWN
    mov [rax + 0x18], ecx
    mov dword [rax + 0x1C], 0
    mov ebx, edx
    jmp .loop
.done: mov eax, ebx
    jmp .ret
.err: mov eax, -1
.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_mul:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    call parse_cast
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_STAR
    je .om
    cmp ecx, TOK_SLASH
    je .od
    cmp ecx, TOK_PERCENT
    je .op
    mov eax, ebx
    jmp .ret
.om: mov r13d, BIN_MUL
    jmp .go
.od: mov r13d, BIN_DIV
    jmp .go
.op: mov r13d, BIN_MOD
.go:
    mov r14d, [r12 + 0x04]
    mov r15d, [r12 + 0x08]
    inc rsi
    call parse_cast
    cmp eax, -1
    je .ret
    mov ecx, r13d
    mov edx, ebx
    mov r8d, eax
    mov r9d, r14d
    mov [rsp + 0x20], r15
    call make_bin_node
    cmp eax, -1
    je .ret
    mov ebx, eax
    jmp .loop
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_add:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    call parse_mul
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_PLUS
    je .oa
    cmp ecx, TOK_MINUS
    je .os
    mov eax, ebx
    jmp .ret
.oa: mov r13d, BIN_ADD
    jmp .go
.os: mov r13d, BIN_SUB
.go:
    mov r14d, [r12 + 0x04]
    mov r15d, [r12 + 0x08]
    inc rsi
    call parse_mul
    cmp eax, -1
    je .ret
    mov ecx, r13d
    mov edx, ebx
    mov r8d, eax
    mov r9d, r14d
    mov [rsp + 0x20], r15
    call make_bin_node
    cmp eax, -1
    je .ret
    mov ebx, eax
    jmp .loop
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_cmp:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    call parse_add
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_EQEQ
    je .oeq
    cmp ecx, TOK_NEQ
    je .one
    cmp ecx, TOK_LT
    je .olt
    cmp ecx, TOK_LE
    je .ole
    cmp ecx, TOK_GT
    je .ogt
    cmp ecx, TOK_GE
    je .oge
    mov eax, ebx
    jmp .ret
.oeq: mov r13d, BIN_EQ
    jmp .go
.one: mov r13d, BIN_NEQ
    jmp .go
.olt: mov r13d, BIN_LT
    jmp .go
.ole: mov r13d, BIN_LE
    jmp .go
.ogt: mov r13d, BIN_GT
    jmp .go
.oge: mov r13d, BIN_GE
.go:
    mov r14d, [r12 + 0x04]
    mov r15d, [r12 + 0x08]
    inc rsi
    call parse_add
    cmp eax, -1
    je .ret
    mov ecx, r13d
    mov edx, ebx
    mov r8d, eax
    mov r9d, r14d
    mov [rsp + 0x20], r15
    call make_bin_node
    cmp eax, -1
    je .ret
    mov ebx, eax
    jmp .loop
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_and:
    push rbx
    push r12
    push r14
    push r15
    sub rsp, 0x38
    call parse_cmp
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_ANDAND
    jne .done
    mov r14d, [r12 + 0x04]
    mov r15d, [r12 + 0x08]
    inc rsi
    call parse_cmp
    cmp eax, -1
    je .ret
    mov ecx, BIN_AND
    mov edx, ebx
    mov r8d, eax
    mov r9d, r14d
    mov [rsp + 0x20], r15
    call make_bin_node
    cmp eax, -1
    je .ret
    mov ebx, eax
    jmp .loop
.done: mov eax, ebx
.ret:
    add rsp, 0x38
    pop r15
    pop r14
    pop r12
    pop rbx
    ret

parse_expr:
    push rbx
    push r12
    push r14
    push r15
    sub rsp, 0x38
    call parse_and
    cmp eax, -1
    je .ret
    mov ebx, eax
.loop:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_OROR
    jne .done
    mov r14d, [r12 + 0x04]
    mov r15d, [r12 + 0x08]
    inc rsi
    call parse_and
    cmp eax, -1
    je .ret
    mov ecx, BIN_OR
    mov edx, ebx
    mov r8d, eax
    mov r9d, r14d
    mov [rsp + 0x20], r15
    call make_bin_node
    cmp eax, -1
    je .ret
    mov ebx, eax
    jmp .loop
.done: mov eax, ebx
.ret:
    add rsp, 0x38
    pop r15
    pop r14
    pop r12
    pop rbx
    ret

; ---- Statements & Nested Blocks ----
; skip_nl() skips TOK_NEWLINE tokens
skip_nl:
.loop:
    mov rax, rsi
    shl rax, 5
    add rax, [rel ptr_tok_buf]
    cmp dword [rax + 0x00], TOK_NEWLINE
    jne .done
    inc rsi
    jmp .loop
.done:
    ret

; parse_if() -> eax = AST_IF node_idx (-1 on err)
parse_if:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20
    call tok_ptr
    mov r12, rax                        ; 'if' token
    mov r13d, [r12 + 0x04]
    mov r14d, [r12 + 0x08]
    inc rsi

    call parse_expr
    cmp eax, -1
    je .err
    mov ebx, eax                        ; cond_idx

    call skip_nl
    call parse_block
    cmp eax, -1
    je .err
    mov r15d, eax                       ; then_blk_idx

    ; Optional 'else' (may follow newline? allow 'else' on same line or next)
    mov r12d, -1                        ; else_node_idx = -1
    mov rcx, rsi                        ; save pos in case no 'else'
    call skip_nl
    call tok_ptr
    cmp dword [rax + 0x00], TOK_KW_ELSE
    je .has_else
    mov rsi, rcx                        ; restore (don't swallow statement separator newline!)
    jmp .emit_if

.has_else:
    inc rsi
    call skip_nl
    call tok_ptr
    cmp dword [rax + 0x00], TOK_KW_IF
    je .else_if
    call parse_block
    cmp eax, -1
    je .err
    mov r12d, eax
    jmp .emit_if
.else_if:
    call parse_if
    cmp eax, -1
    je .err
    mov r12d, eax

.emit_if:
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_IF
    mov [rax + 0x04], r13d
    mov [rax + 0x08], r14d
    mov [rax + 0x0C], ebx               ; cond_idx
    mov [rax + 0x10], r15d              ; then_blk_idx
    mov [rax + 0x14], r12d              ; else_node_idx (-1 if none)
    mov dword [rax + 0x18], 0
    mov dword [rax + 0x1C], 0
    mov eax, edx
    jmp .ret
.err:
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; parse_block() -> eax = AST_BLOCK node_idx (-1 on err)
parse_block:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x40

    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_LBRACE
    jne .err_lbrace
    mov [rsp + 0x28], r12               ; save '{' token ptr (stable)
    inc rsi

    mov r13, [rel stmt_tmp_sp]          ; block_tmp_start

.stmt_loop:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_NEWLINE
    je .skip_sep
    cmp ecx, TOK_SEMI
    je .skip_sep
    cmp ecx, TOK_RBRACE
    je .close_blk
    cmp ecx, TOK_EOF
    je .err_rbrace

    cmp ecx, TOK_KW_LET
    je .st_let
    cmp ecx, TOK_KW_MUT
    je .st_mut
    cmp ecx, TOK_KW_IF
    je .st_if
    cmp ecx, TOK_KW_WHILE
    je .st_while
    cmp ecx, TOK_KW_LOOP
    je .st_loop
    cmp ecx, TOK_KW_FOR
    je .st_for
    cmp ecx, TOK_KW_BREAK
    je .st_break
    cmp ecx, TOK_KW_CONTINUE
    je .st_cont
    cmp ecx, TOK_KW_RETURN
    je .st_return
    cmp ecx, TOK_LBRACE
    je .st_blk
    cmp ecx, TOK_IDENT
    je .st_ident
    jmp .err_bad_stmt

.skip_sep:
    inc rsi
    jmp .stmt_loop

.push_stmt_need_sep:
    mov rcx, [rel stmt_tmp_sp]
    cmp rcx, 4096
    jae .err_tmp_ovf
    lea rdx, [rel stmt_tmp_buf]
    mov [rdx + rcx*4], eax
    inc rcx
    mov [rel stmt_tmp_sp], rcx
    ; require NL, ';', or '}'
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_NEWLINE
    je .stmt_loop
    cmp ecx, TOK_SEMI
    je .stmt_loop
    cmp ecx, TOK_RBRACE
    je .stmt_loop
    jmp .err_sep

.push_stmt_block_end:
    mov rcx, [rel stmt_tmp_sp]
    cmp rcx, 4096
    jae .err_tmp_ovf
    lea rdx, [rel stmt_tmp_buf]
    mov [rdx + rcx*4], eax
    inc rcx
    mov [rel stmt_tmp_sp], rcx
    ; Block-terminated statements allow optional NL / ';' / '}'
    jmp .stmt_loop

.st_let:
    mov dword [rsp + 0x20], 0
    jmp .st_decl
.st_mut:
    mov dword [rsp + 0x20], 1
.st_decl:
    inc rsi
    call tok_ptr
    mov r14, rax
    cmp dword [r14 + 0x00], TOK_IDENT
    jne .err_var_name
    inc rsi
    mov dword [rsp + 0x24], TY_UNKNOWN
    call tok_ptr
    cmp dword [rax + 0x00], TOK_COLON
    jne .decl_eq
    inc rsi
    call parse_type_token
    test eax, eax
    jz .err
    mov [rsp + 0x24], eax
.decl_eq:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EQ
    jne .err_eq
    inc rsi
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_LET_DECL
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r14 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r14 + 0x10]
    mov [rax + 0x10], ecx               ; name_off (u32)
    mov dword [rax + 0x14], 0           ; sym_id (filled by semantic)
    mov ecx, [rsp + 0x24]
    shl ecx, 8
    or ecx, [rsp + 0x20]
    mov [rax + 0x18], ecx
    mov [rax + 0x1C], r15d
    mov eax, edx
    jmp .push_stmt_need_sep

.st_ident:
    mov r14, r12
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EQ
    je .st_assign
    cmp dword [r12 + 0x00], TOK_LPAREN
    je .st_call
    jmp .err_bad_stmt

.st_assign:
    inc rsi
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_ASSIGN
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r14 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r14 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], 0
    mov [rax + 0x1C], r15d
    mov eax, edx
    jmp .push_stmt_need_sep

.st_call:
    inc rsi                             ; consume '('
    ; Built-in print(...) keeps AST_CALL_STMT (1 arg); everything else uses AST_CALL_EXPR_STMT!
    cmp dword [r14 + 0x0C], 5
    jne .st_user_call
    mov rcx, [rel ptr_src_buf]
    add rcx, [r14 + 0x10]
    lea rdx, [rel s_print_name]
    mov r8d, 5
    call mem_eq
    test eax, eax
    jz .st_user_call
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_RPAREN
    jne .err_rparen
    inc rsi
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CALL_STMT
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r14 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r14 + 0x10]
    mov [rax + 0x10], rcx
    mov [rax + 0x18], r15d
    mov dword [rax + 0x1C], 0
    mov eax, edx
    jmp .push_stmt_need_sep

.st_user_call:
    mov rcx, r14
    call parse_call_expr_rest
    cmp eax, -1
    je .err
    mov r15d, eax                       ; call_expr_idx
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CALL_EXPR_STMT
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r15d
    mov eax, edx
    jmp .push_stmt_need_sep

.st_return:
    mov r14, r12
    inc rsi
    mov r15d, -1                        ; bare return by default
    call tok_ptr
    mov ecx, [rax + 0x00]
    cmp ecx, TOK_NEWLINE
    je .ret_emit
    cmp ecx, TOK_SEMI
    je .ret_emit
    cmp ecx, TOK_RBRACE
    je .ret_emit
    cmp ecx, TOK_EOF
    je .ret_emit
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax
.ret_emit:
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_RETURN
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r15d
    mov eax, edx
    jmp .push_stmt_need_sep

.st_if:
    call parse_if
    cmp eax, -1
    je .err
    jmp .push_stmt_block_end

.st_while:
    mov r14, r12
    inc rsi
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax                       ; cond
    call skip_nl
    call parse_block
    cmp eax, -1
    je .err
    mov ebx, eax                        ; body_blk
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_WHILE
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r15d
    mov [rax + 0x10], ebx
    mov eax, edx
    jmp .push_stmt_block_end

.st_loop:
    mov r14, r12
    inc rsi
    call skip_nl
    call parse_block
    cmp eax, -1
    je .err
    mov ebx, eax
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_LOOP
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x10], ebx
    mov eax, edx
    jmp .push_stmt_block_end

.st_for:
    mov [rsp + 0x30], r12               ; 'for' tok
    inc rsi
    call tok_ptr
    mov r14, rax                        ; loop var IDENT
    cmp dword [r14 + 0x00], TOK_IDENT
    jne .err_var_name
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_KW_IN
    jne .err_in
    inc rsi
    call parse_expr
    cmp eax, -1
    je .err
    mov [rsp + 0x38], eax               ; start_expr
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_DOTDOT
    je .for_excl
    cmp dword [r12 + 0x00], TOK_DOTDOTEQ
    je .for_incl
    jmp .err_range
.for_excl: mov dword [rsp + 0x24], 0
    jmp .for_end
.for_incl: mov dword [rsp + 0x24], 1
.for_end:
    inc rsi
    call parse_expr
    cmp eax, -1
    je .err
    mov r15d, eax                       ; end_expr
    call skip_nl
    call parse_block
    cmp eax, -1
    je .err
    mov ebx, eax                        ; body_blk_idx

    ; Emit AST_FOR_META first
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_FOR_META
    mov ecx, [rsp + 0x24]               ; inclusive
    mov [rax + 0x04], ecx
    mov ecx, [rsp + 0x38]               ; start_expr
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r15d              ; end_expr
    mov dword [rax + 0x10], 0           ; sym_id (filled by semantic)
    mov dword [rax + 0x14], TY_UNKNOWN  ; elem_ty
    mov r15d, edx                       ; meta_idx

    ; Emit AST_FOR
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_FOR
    mov r12, [rsp + 0x30]
    mov ecx, [r14 + 0x04]               ; loop var line/col
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r14 + 0x0C]               ; var name_len
    mov [rax + 0x0C], ecx
    mov rcx, [r14 + 0x10]               ; var name_off
    mov [rax + 0x10], rcx
    mov [rax + 0x18], ebx               ; body_blk_idx
    mov [rax + 0x1C], r15d              ; meta_idx
    mov eax, edx
    jmp .push_stmt_block_end

.st_break:
    mov r14, r12
    inc rsi
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_BREAK
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov eax, edx
    jmp .push_stmt_need_sep

.st_cont:
    mov r14, r12
    inc rsi
    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CONTINUE
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov eax, edx
    jmp .push_stmt_need_sep

.st_blk:
    call parse_block
    cmp eax, -1
    je .err
    jmp .push_stmt_block_end

.close_blk:
    inc rsi                             ; consume '}'
    ; Copy stmt_tmp_buf[r13 .. stmt_tmp_sp) into stmt_list_buf
    mov r14, [rel stmt_tmp_sp]
    sub r14, r13                        ; count
    mov r15, [rel stmt_list_count]      ; start
    lea rax, [r15 + r14]
    cmp rax, STMT_LIST_CAP
    ja .err_tmp_ovf
    test r14, r14
    jz .empty_copy
    mov rcx, r15
    shl rcx, 2
    add rcx, [rel ptr_stmt_list_buf]
    lea rdx, [rel stmt_tmp_buf]
    lea rdx, [rdx + r13*4]
    mov r8, r14
    shl r8, 2
    call mem_copy
.empty_copy:
    lea rax, [r15 + r14]
    mov [rel stmt_list_count], rax
    mov [rel stmt_tmp_sp], r13          ; pop tmp stack

    call ast_alloc
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_BLOCK
    mov r12, [rsp + 0x28]
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], r14d              ; count
    mov [rax + 0x10], r15d              ; start
    mov dword [rax + 0x18], 0
    mov dword [rax + 0x1C], 0
    mov eax, edx
    jmp .ret

.err_lbrace:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_lbrace]
    jmp .diag
.err_rbrace:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rbrace]
    jmp .diag
.err_rparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rparen]
    jmp .diag
.err_var_name:
    mov r12, r14
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_var_name]
    jmp .diag
.err_eq:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_eq]
    jmp .diag
.err_in:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_in]
    jmp .diag
.err_range:
    lea rcx, [rel e007_code]
    lea rdx, [rel msg_exp_range]
    jmp .diag
.err_bad_stmt:
    lea rcx, [rel e007_code]
    lea rdx, [rel msg_bad_stmt]
    jmp .diag
.err_sep:
    lea rcx, [rel e007_code]
    lea rdx, [rel msg_exp_sep]
.diag:
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    jmp .err
.err_tmp_ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_ast_ovf]
    call diag_err
.err:
    mov eax, -1
.ret:
    add rsp, 0x40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_program:
    push rbx
    push rsi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x38

    mov qword [rel ast_count], 0
    mov qword [rel stmt_list_count], 0
    mov qword [rel stmt_tmp_sp], 0
    mov qword [rel fn_count], 0
    mov qword [rel param_count], 0
    mov qword [rel call_arg_count], 0
    mov qword [rel arg_tmp_sp], 0
    xor rsi, rsi

.fn_loop:
    call skip_nl
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EOF
    je .done_ok
    cmp dword [r12 + 0x00], TOK_KW_FN
    jne .err_expect_fn
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_IDENT
    jne .err_expect_fn_name
    inc rsi
    mov rbx, r12                        ; fn name token
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_LPAREN
    jne .err_expect_lparen
    inc rsi

    ; Parse parameter list: [ name ':' type { ',' name ':' type } ]
    mov r14, [rel param_count]          ; param_start
    xor r15, r15                        ; param_cnt
    call skip_nl
    call tok_ptr
    cmp dword [rax + 0x00], TOK_RPAREN
    je .params_done
.param_loop:
    call skip_nl
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_IDENT
    jne .err_expect_param_name
    mov [rsp + 0x20], r12               ; param name token
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_COLON
    jne .err_expect_colon
    inc rsi
    call parse_type_token
    test eax, eax
    jz .fail
    mov ecx, eax                        ; param type_id
    ; Append to param_buf
    mov rdx, [rel param_count]
    cmp rdx, PARAM_CAP
    jae .err_param_ovf
    imul rdx, PARAM_SIZE
    add rdx, [rel ptr_param_buf]
    mov r12, [rsp + 0x20]
    mov eax, [r12 + 0x10]
    mov [rdx + 0x00], eax               ; name_off
    mov eax, [r12 + 0x0C]
    mov [rdx + 0x04], eax               ; name_len
    mov [rdx + 0x08], ecx               ; type_id
    mov eax, [r12 + 0x04]
    mov [rdx + 0x0C], eax               ; line
    mov eax, [r12 + 0x08]
    mov [rdx + 0x10], eax               ; col
    mov dword [rdx + 0x14], 0           ; sym_id
    inc qword [rel param_count]
    inc r15

    call skip_nl
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_COMMA
    je .next_param
    cmp dword [r12 + 0x00], TOK_RPAREN
    je .params_done
    jmp .err_expect_rparen
.next_param:
    inc rsi
    jmp .param_loop
.params_done:
    inc rsi                             ; consume ')'

    ; Optional '-> <type>' (defaults to TY_VOID)
    mov dword [rsp + 0x28], TY_VOID
    call tok_ptr
    cmp dword [rax + 0x00], TOK_ARROW
    jne .no_ret_ty
    inc rsi
    call parse_type_token
    test eax, eax
    jz .fail
    mov [rsp + 0x28], eax
.no_ret_ty:
    call skip_nl
    call parse_block
    cmp eax, -1
    je .fail
    mov r13d, eax                       ; body_blk_idx

    ; Register AST_FN_DECL
    call ast_alloc
    test rax, rax
    jz .fail
    mov r12, [rel fn_count]
    cmp r12, FN_CAP
    jae .err_param_ovf
    mov dword [rax + 0x00], AST_FN_DECL
    mov ecx, [rbx + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [rbx + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [rbx + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [rbx + 0x10]
    mov [rax + 0x10], ecx
    mov [rax + 0x14], r12d              ; fn_id
    mov [rax + 0x18], r13d              ; body_blk_idx
    mov dword [rax + 0x1C], 0

    ; Fill fn_buf[fn_id]
    mov rcx, r12
    imul rcx, FN_SIZE
    add rcx, [rel ptr_fn_buf]
    mov eax, [rbx + 0x10]
    mov [rcx + 0x00], eax               ; name_off
    mov eax, [rbx + 0x0C]
    mov [rcx + 0x04], eax               ; name_len
    mov [rcx + 0x08], r14d              ; param_start
    mov [rcx + 0x0C], r15d              ; param_count
    mov eax, [rsp + 0x28]
    mov [rcx + 0x10], eax               ; ret_ty
    mov [rcx + 0x14], edx               ; ast_idx
    mov [rcx + 0x18], r13d              ; body_blk_idx
    mov eax, [rbx + 0x04]
    mov [rcx + 0x1C], eax               ; decl_line
    mov eax, [rbx + 0x08]
    mov [rcx + 0x20], eax               ; decl_col
    mov dword [rcx + 0x24], 0           ; local_count
    mov dword [rcx + 0x28], 0           ; temp_count
    mov dword [rcx + 0x2C], 0           ; max_call_args
    inc qword [rel fn_count]
    jmp .fn_loop

.err_expect_fn:
    lea rcx, [rel e005_code]
    lea rdx, [rel msg_exp_fn]
    jmp .diag
.err_expect_fn_name:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_fn_name]
    jmp .diag
.err_expect_param_name:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_var_name]
    jmp .diag
.err_expect_colon:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_colon]
    jmp .diag
.err_expect_lparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_lparen]
    jmp .diag
.err_expect_rparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rparen]
.diag:
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    jmp .fail
.err_param_ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_ast_ovf]
    call diag_err
.fail:
    xor eax, eax
    jmp .ret
.done_ok:
    mov eax, 1
.ret:
    add rsp, 0x38
    pop r15
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

; ---- AST Printer (--emit-ast) ----
print_expr_node:
    push rbx
    sub rsp, 0x20
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LIT_STR
    je .pe_str
    cmp eax, AST_LIT_INT
    je .pe_int
    cmp eax, AST_LIT_BOOL
    je .pe_bool
    cmp eax, AST_LIT_CHAR
    je .pe_char
    cmp eax, AST_VAR_REF
    je .pe_var
    cmp eax, AST_BINARY
    je .pe_bin
    cmp eax, AST_UNARY
    je .pe_un
    cmp eax, AST_CAST
    je .pe_cast
    cmp eax, AST_CALL_EXPR
    je .pe_call
    jmp .done
.pe_str:
    lea rcx, [rel s_quote]
    call print_out_cstr
    mov rcx, [rel ptr_str_raw_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_escaped_bytes
    lea rcx, [rel s_quote]
    call print_out_cstr
    jmp .done
.pe_int:
    cmp dword [rbx + 0x0C], 0
    je .pi_p
    lea rcx, [rel s_minus_ch]
    call print_out_cstr
.pi_p:
    mov rcx, [rbx + 0x10]
    call print_u64_out
    jmp .done
.pe_bool:
    cmp dword [rbx + 0x0C], 0
    je .pb_f
    lea rcx, [rel s_true]
    call print_out_cstr
    jmp .done
.pb_f:
    lea rcx, [rel s_false]
    call print_out_cstr
    jmp .done
.pe_char:
    lea rcx, [rel s_squote]
    call print_out_cstr
    lea rcx, [rbx + 0x0C]
    mov edx, 1
    call print_escaped_bytes
    lea rcx, [rel s_squote]
    call print_out_cstr
    jmp .done
.pe_var:
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    jmp .done
.pe_bin:
    lea rcx, [rel s_lp_ch]
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call print_expr_node
    lea rcx, [rel s_op_sp]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call print_u64_out
    lea rcx, [rel s_space]
    call print_out_cstr
    mov ecx, [rbx + 0x14]
    call print_expr_node
    lea rcx, [rel s_rp_ch]
    call print_out_cstr
    jmp .done
.pe_un:
    lea rcx, [rel s_lp_ch]
    call print_out_cstr
    cmp dword [rbx + 0x0C], UN_NEG
    je .pu_n
    lea rcx, [rel s_bang_ch]
    jmp .pu_p
.pu_n: lea rcx, [rel s_minus_ch]
.pu_p:
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call print_expr_node
    lea rcx, [rel s_rp_ch]
    call print_out_cstr
    jmp .done
.pe_cast:
    lea rcx, [rel s_lp_ch]
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call print_expr_node
    lea rcx, [rel s_as_sp]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call type_name_cstr
    mov rcx, rax
    call print_out_cstr
    lea rcx, [rel s_rp_ch]
    call print_out_cstr
    jmp .done
.pe_call:
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x10]
    add rcx, rax
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_lp_ch]
    call print_out_cstr
    mov ecx, [rbx + 0x18]
    call print_u64_out
    lea rcx, [rel s_rp_ch]
    call print_out_cstr
.done:
    add rsp, 0x20
    pop rbx
    ret

emit_ast_block:
    push rbx
    push rsi
    push r12
    push r13
    push r14
    sub rsp, 0x20
    call ast_at
    mov r12d, [rax + 0x0C]              ; count
    mov r13d, [rax + 0x10]              ; start
    xor rsi, rsi
.loop:
    cmp esi, r12d
    jae .done
    lea r14, [r13 + rsi]
    mov rax, [rel ptr_stmt_list_buf]
    mov ecx, [rax + r14*4]
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_CALL_STMT
    je .p_call
    cmp eax, AST_CALL_EXPR_STMT
    je .p_call_expr_stmt
    cmp eax, AST_RETURN
    je .p_ret
    cmp eax, AST_LET_DECL
    je .p_let
    cmp eax, AST_ASSIGN
    je .p_asgn
    cmp eax, AST_IF
    je .p_if
    cmp eax, AST_WHILE
    je .p_while
    cmp eax, AST_LOOP
    je .p_loop
    cmp eax, AST_FOR
    je .p_for
    cmp eax, AST_BREAK
    je .p_brk
    cmp eax, AST_CONTINUE
    je .p_cnt
    cmp eax, AST_BLOCK
    je .p_blk
    jmp .next
.p_call:
    lea rcx, [rel s_ast_call]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_space]
    call print_out_cstr
    mov ecx, [rbx + 0x18]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_call_expr_stmt:
    lea rcx, [rel s_ast_call]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_ret:
    lea rcx, [rel s_ast_ret]
    call print_out_cstr
    cmp dword [rbx + 0x0C], -1
    je .p_ret_nl
    lea rcx, [rel s_space]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call print_expr_node
.p_ret_nl:
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_let:
    mov eax, [rbx + 0x18]
    test eax, 1
    jnz .pm
    lea rcx, [rel s_ast_let]
    jmp .plh
.pm: lea rcx, [rel s_ast_mut]
.plh:
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x10]
    add rcx, rax
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_ast_eq]
    call print_out_cstr
    mov ecx, [rbx + 0x1C]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_asgn:
    lea rcx, [rel s_ast_asgn]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_ast_eq]
    call print_out_cstr
    mov ecx, [rbx + 0x1C]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_if:
    lea rcx, [rel s_ast_if]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call emit_ast_block
    jmp .next
.p_while:
    lea rcx, [rel s_ast_while]
    call print_out_cstr
    mov ecx, [rbx + 0x0C]
    call print_expr_node
    lea rcx, [rel s_nl]
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call emit_ast_block
    jmp .next
.p_loop:
    lea rcx, [rel s_ast_loop]
    call print_out_cstr
    mov ecx, [rbx + 0x10]
    call emit_ast_block
    jmp .next
.p_for:
    lea rcx, [rel s_ast_for]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_nl]
    call print_out_cstr
    mov ecx, [rbx + 0x18]
    call emit_ast_block
    jmp .next
.p_brk:
    lea rcx, [rel s_ast_brk]
    call print_out_cstr
    jmp .next
.p_cnt:
    lea rcx, [rel s_ast_cnt]
    call print_out_cstr
    jmp .next
.p_blk:
    lea rcx, [rel s_ast_blk]
    call print_out_cstr
    mov rax, [rel ptr_stmt_list_buf]
    mov ecx, [rax + r14*4]
    call emit_ast_block
.next:
    inc esi
    jmp .loop
.done:
    add rsp, 0x20
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

emit_ast:
    push rbx
    push rsi
    push r12
    sub rsp, 0x20
    lea rcx, [rel s_ast_hdr]
    call print_out_cstr
    xor rsi, rsi
    mov r12, [rel ptr_ast_buf]
.loop:
    cmp rsi, [rel ast_count]
    jae .done
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    cmp dword [rbx + 0x00], AST_FN_DECL
    jne .next
    lea rcx, [rel s_ast_fn]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_pos_open]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_colon]
    call print_out_cstr
    mov ecx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_pos_close]
    call print_out_cstr
    mov ecx, [rbx + 0x18]
    call emit_ast_block
.next:
    inc rsi
    jmp .loop
.done:
    add rsp, 0x20
    pop r12
    pop rsi
    pop rbx
    ret

section .rdata
    msg_ast_ovf:           db "AST buffer capacity exceeded", 0
    msg_exp_fn:            db "expected 'fn' declaration at top level", 0
    msg_exp_fn_name:       db "expected function name identifier", 0
    msg_exp_var_name:      db "expected variable name identifier", 0
    msg_exp_lparen:        db "expected '('", 0
    msg_exp_rparen:        db "expected ')'", 0
    msg_exp_lbrace:        db "expected '{'", 0
    msg_exp_rbrace:        db "expected '}' to close block", 0
    msg_exp_eq:            db "expected '=' in variable declaration", 0
    msg_exp_colon:         db "expected ':' before parameter type", 0
    msg_exp_in:            db "expected 'in' in 'for' loop", 0
    msg_exp_range:         db "expected '..' or '..=' range operator in 'for' loop", 0
    msg_exp_type:          db "expected type name after ':' or 'as'", 0
    msg_unk_type:          db "unknown type name", 0
    msg_float_type_unimpl: db "floating-point types 'f32'/'f64' are scheduled for Stage 2 / v0.0.6", 0
    msg_bad_stmt:          db "expected statement inside block", 0
    msg_exp_sep:           db "expected newline, ';', or '}' after statement", 0
    msg_exp_value:         db "expected string, integer, bool, char literal, or variable", 0

    s_ast_hdr:       db "=== AST ===\n", 0
    s_ast_fn:        db "FN ", 0
    s_ast_call:      db "  CALL ", 0
    s_ast_ret:       db "  RETURN", 0
    s_ast_let:       db "  LET ", 0
    s_ast_mut:       db "  MUT ", 0
    s_ast_asgn:      db "  ASSIGN ", 0
    s_ast_if:        db "  IF ", 0
    s_ast_while:     db "  WHILE ", 0
    s_ast_loop:      db "  LOOP\n", 0
    s_ast_for:       db "  FOR ", 0
    s_ast_brk:       db "  BREAK\n", 0
    s_ast_cnt:       db "  CONTINUE\n", 0
    s_ast_blk:       db "  BLOCK\n", 0
    s_ast_eq:        db " = ", 0
    s_minus_ch:      db "-", 0
    s_bang_ch:       db "!", 0
    s_lp_ch:         db "(", 0
    s_rp_ch:         db ")", 0
    s_op_sp:         db " op#", 0
    s_as_sp:         db " as ", 0
    s_true:          db "true", 0
    s_false:         db "false", 0
    s_squote:        db "'", 0
    s_pos_open:      db " (", 0
    s_pos_close:     db ")\n", 0
