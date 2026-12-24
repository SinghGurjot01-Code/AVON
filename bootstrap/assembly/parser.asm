; ============================================================================
; parser.asm — AVON v0.0.3 Recursive-Descent Parser + Precedence Expressions
; Precedence (lowest to highest):
;   1. ||             (left-assoc)
;   2. &&             (left-assoc)
;   3. == != < <= > >= (left-assoc)
;   4. + -            (left-assoc)
;   5. * / %          (left-assoc)
;   6. as <type>      (postfix left-assoc)
;   7. unary - !      (right-assoc; '-' directly before INT folds into AST_LIT_INT)
;   8. primary: STRING | INT | true | false | CHAR | IDENT | '(' expr ')'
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

; make_bin_node(ecx = op, edx = lhs, r8d = rhs, r9d = line, [rsp+0x28] = col) -> eax = node_idx (-1 on err)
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
    mov ecx, [rsp + 0x70]               ; 4 pushes (0x20) + sub (0x28) + caller 5th arg (0x28)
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

; parse_type_token() -> eax = TY_* (or 0 on error)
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

; ---- Level 8: Primary ----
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
    mov dword [rax + 0x0C], 0           ; is_neg = 0
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], TY_UNKNOWN
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x1C], ecx
    inc rsi
    mov eax, edx
    jmp .ret

.p_true:
    mov ebx, 1
    jmp .p_bool
.p_false:
    xor ebx, ebx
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
    inc rsi
    mov eax, edx
    jmp .ret

.ovf:
    mov eax, -1
.ret:
    add rsp, 0x28
    pop r12
    pop rbx
    ret

; ---- Level 7: Unary (- ! ) — right-assoc ----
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
    mov r13d, [r12 + 0x04]              ; line
    mov ebx, [r12 + 0x08]               ; col
    inc rsi
    call tok_ptr
    mov r12, rax
    ; Direct '-' before integer literal -> fold into AST_LIT_INT (handles INT64_MIN!)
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
    mov dword [rax + 0x0C], 1           ; is_neg = 1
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
    mov r12d, eax                       ; child_idx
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

; ---- Level 6: Postfix cast (`expr as <type>`) ----
parse_cast:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    call parse_unary
    cmp eax, -1
    je .ret
    mov ebx, eax                        ; lhs node_idx
.loop:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_KW_AS
    jne .done
    mov r13d, [r12 + 0x04]              ; line
    mov r14d, [r12 + 0x08]              ; col
    inc rsi
    call parse_type_token
    test eax, eax
    jz .err
    push rax
    sub rsp, 0x28
    call ast_alloc
    add rsp, 0x28
    pop rcx                             ; target_ty
    test rax, rax
    jz .err
    mov dword [rax + 0x00], AST_CAST
    mov [rax + 0x04], r13d
    mov [rax + 0x08], r14d
    mov [rax + 0x0C], ecx               ; target_ty
    mov [rax + 0x10], ebx               ; child_idx
    mov dword [rax + 0x14], TY_UNKNOWN  ; src_ty
    mov [rax + 0x18], ecx               ; resolved_ty
    mov dword [rax + 0x1C], 0
    mov ebx, edx
    jmp .loop
.done:
    mov eax, ebx
    jmp .ret
.err:
    mov eax, -1
.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ---- Level 5: Multiplicative (* / %) ----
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
    je .op_mul
    cmp ecx, TOK_SLASH
    je .op_div
    cmp ecx, TOK_PERCENT
    je .op_mod
    mov eax, ebx
    jmp .ret
.op_mul: mov r13d, BIN_MUL
    jmp .do_bin
.op_div: mov r13d, BIN_DIV
    jmp .do_bin
.op_mod: mov r13d, BIN_MOD
.do_bin:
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

; ---- Level 4: Additive (+ -) ----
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
    je .op_add
    cmp ecx, TOK_MINUS
    je .op_sub
    mov eax, ebx
    jmp .ret
.op_add: mov r13d, BIN_ADD
    jmp .do_bin
.op_sub: mov r13d, BIN_SUB
.do_bin:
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

; ---- Level 3: Comparisons (== != < <= > >=) ----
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
    je .op_eq
    cmp ecx, TOK_NEQ
    je .op_neq
    cmp ecx, TOK_LT
    je .op_lt
    cmp ecx, TOK_LE
    je .op_le
    cmp ecx, TOK_GT
    je .op_gt
    cmp ecx, TOK_GE
    je .op_ge
    mov eax, ebx
    jmp .ret
.op_eq:  mov r13d, BIN_EQ
    jmp .do_bin
.op_neq: mov r13d, BIN_NEQ
    jmp .do_bin
.op_lt:  mov r13d, BIN_LT
    jmp .do_bin
.op_le:  mov r13d, BIN_LE
    jmp .do_bin
.op_gt:  mov r13d, BIN_GT
    jmp .do_bin
.op_ge:  mov r13d, BIN_GE
.do_bin:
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

; ---- Level 2: Logical AND (&&) ----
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
.done:
    mov eax, ebx
.ret:
    add rsp, 0x38
    pop r15
    pop r14
    pop r12
    pop rbx
    ret

; ---- Level 1: Logical OR (||) ----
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
.done:
    mov eax, ebx
.ret:
    add rsp, 0x38
    pop r15
    pop r14
    pop r12
    pop rbx
    ret

; ---- Program / Statement Parser ----
parse_program:
    push rbx
    push rsi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x38

    mov qword [rel ast_count], 0
    xor rsi, rsi

.skip_top_nl:
    call tok_ptr
    cmp dword [rax + 0x00], TOK_NEWLINE
    jne .check_top_eof
    inc rsi
    jmp .skip_top_nl

.check_top_eof:
    cmp dword [rax + 0x00], TOK_EOF
    je .done_ok

.fn_loop:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EOF
    je .done_ok
    cmp dword [r12 + 0x00], TOK_NEWLINE
    je .skip_between_fn
    cmp dword [r12 + 0x00], TOK_KW_FN
    jne .err_expect_fn

    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_IDENT
    jne .err_expect_fn_name
    inc rsi

    call ast_alloc
    test rax, rax
    jz .fail
    mov r13, rax
    mov dword [r13 + 0x00], AST_FN_DECL
    mov ecx, [r12 + 0x04]
    mov [r13 + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [r13 + 0x08], ecx
    mov ecx, [r12 + 0x0C]
    mov [r13 + 0x0C], ecx
    mov rcx, [r12 + 0x10]
    mov [r13 + 0x10], rcx
    mov rcx, [rel ast_count]
    mov [r13 + 0x18], ecx
    mov dword [r13 + 0x1C], 0

    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_LPAREN
    jne .err_expect_lparen
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_RPAREN
    jne .err_expect_rparen
    inc rsi

.skip_before_lbrace:
    call tok_ptr
    cmp dword [rax + 0x00], TOK_NEWLINE
    jne .expect_lbrace
    inc rsi
    jmp .skip_before_lbrace

.expect_lbrace:
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_LBRACE
    jne .err_expect_lbrace
    inc rsi

.body_loop:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_NEWLINE
    je .body_skip
    cmp ecx, TOK_SEMI
    je .body_skip
    cmp ecx, TOK_RBRACE
    je .body_end
    cmp ecx, TOK_EOF
    je .err_expect_rbrace

    cmp ecx, TOK_KW_LET
    je .parse_let
    cmp ecx, TOK_KW_MUT
    je .parse_mut
    cmp ecx, TOK_IDENT
    je .parse_ident_stmt
    jmp .err_bad_stmt

.parse_let:
    mov dword [rsp + 0x20], 0
    jmp .parse_decl_common
.parse_mut:
    mov dword [rsp + 0x20], 1
.parse_decl_common:
    inc rsi
    call tok_ptr
    mov r14, rax
    cmp dword [r14 + 0x00], TOK_IDENT
    jne .err_expect_var_name
    inc rsi

    mov dword [rsp + 0x24], TY_UNKNOWN
    call tok_ptr
    cmp dword [rax + 0x00], TOK_COLON
    jne .decl_eq
    inc rsi
    call parse_type_token
    test eax, eax
    jz .fail
    mov [rsp + 0x24], eax

.decl_eq:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EQ
    jne .err_expect_eq
    inc rsi

    call parse_expr
    cmp eax, -1
    je .fail
    mov r15d, eax

    call ast_alloc
    test rax, rax
    jz .fail
    mov dword [rax + 0x00], AST_LET_DECL
    mov ecx, [r14 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r14 + 0x08]
    mov [rax + 0x08], ecx
    mov ecx, [r14 + 0x0C]
    mov [rax + 0x0C], ecx
    mov rcx, [r14 + 0x10]
    mov [rax + 0x10], rcx
    mov ecx, [rsp + 0x24]
    shl ecx, 8
    or ecx, [rsp + 0x20]
    mov [rax + 0x18], ecx
    mov [rax + 0x1C], r15d
    inc dword [r13 + 0x1C]
    jmp .expect_stmt_sep

.parse_ident_stmt:
    mov r14, r12
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EQ
    je .parse_assign
    cmp dword [r12 + 0x00], TOK_LPAREN
    je .parse_call
    jmp .err_bad_stmt

.parse_assign:
    inc rsi
    call parse_expr
    cmp eax, -1
    je .fail
    mov r15d, eax

    call ast_alloc
    test rax, rax
    jz .fail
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
    inc dword [r13 + 0x1C]
    jmp .expect_stmt_sep

.parse_call:
    inc rsi
    call parse_expr
    cmp eax, -1
    je .fail
    mov r15d, eax

    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_RPAREN
    jne .err_expect_rparen
    inc rsi

    call ast_alloc
    test rax, rax
    jz .fail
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
    inc dword [r13 + 0x1C]

.expect_stmt_sep:
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_NEWLINE
    je .body_loop
    cmp ecx, TOK_SEMI
    je .body_loop
    cmp ecx, TOK_RBRACE
    je .body_loop
    jmp .err_expect_sep

.body_skip:
    inc rsi
    jmp .body_loop
.body_end:
    inc rsi
    jmp .fn_loop
.skip_between_fn:
    inc rsi
    jmp .fn_loop

.err_expect_fn:
    lea rcx, [rel e005_code]
    lea rdx, [rel msg_exp_fn]
    jmp .emit_tok_err
.err_expect_fn_name:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_fn_name]
    jmp .emit_tok_err
.err_expect_var_name:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_var_name]
    jmp .emit_tok_err
.err_expect_lparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_lparen]
    jmp .emit_tok_err
.err_expect_rparen:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rparen]
    jmp .emit_tok_err
.err_expect_lbrace:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_lbrace]
    jmp .emit_tok_err
.err_expect_rbrace:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_rbrace]
    jmp .emit_tok_err
.err_expect_eq:
    lea rcx, [rel e006_code]
    lea rdx, [rel msg_exp_eq]
    jmp .emit_tok_err
.err_bad_stmt:
    lea rcx, [rel e007_code]
    lea rdx, [rel msg_bad_stmt]
    jmp .emit_tok_err
.err_expect_sep:
    lea rcx, [rel e007_code]
    lea rdx, [rel msg_exp_sep]
.emit_tok_err:
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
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

; print_expr_node(ecx = node_idx)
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
    lea rcx, [rel s_sp_op]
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
    je .pu_neg
    lea rcx, [rel s_bang_ch]
    jmp .pu_p
.pu_neg:
    lea rcx, [rel s_minus_ch]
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
.done:
    add rsp, 0x20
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
    mov eax, [rbx + 0x00]
    cmp eax, AST_FN_DECL
    je .p_fn
    cmp eax, AST_CALL_STMT
    je .p_call
    cmp eax, AST_LET_DECL
    je .p_let
    cmp eax, AST_ASSIGN
    je .p_assign
    jmp .next
.p_fn:
    lea rcx, [rel s_ast_fn]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_ast_stmts]
    call print_out_cstr
    mov ecx, [rbx + 0x1C]
    call print_u64_out
    lea rcx, [rel s_pos_open]
    call print_out_cstr
    jmp .p_pos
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
    lea rcx, [rel s_pos_open]
    call print_out_cstr
    jmp .p_pos
.p_let:
    mov eax, [rbx + 0x18]
    test eax, 1
    jnz .pl_mut
    lea rcx, [rel s_ast_let]
    jmp .pl_hdr
.pl_mut:
    lea rcx, [rel s_ast_mut]
.pl_hdr:
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    lea rcx, [rel s_ast_eq]
    call print_out_cstr
    mov ecx, [rbx + 0x1C]
    call print_expr_node
    lea rcx, [rel s_pos_open]
    call print_out_cstr
    jmp .p_pos
.p_assign:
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
    lea rcx, [rel s_pos_open]
    call print_out_cstr
.p_pos:
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_colon]
    call print_out_cstr
    mov ecx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_pos_close]
    call print_out_cstr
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
    msg_exp_rbrace:        db "expected '}' to close function body", 0
    msg_exp_eq:            db "expected '=' in variable declaration", 0
    msg_exp_type:          db "expected type name after ':' or 'as'", 0
    msg_unk_type:          db "unknown type name", 0
    msg_float_type_unimpl: db "floating-point types 'f32'/'f64' are scheduled for Stage 2 / v0.0.6", 0
    msg_bad_stmt:          db "expected variable declaration, assignment, or call statement", 0
    msg_exp_sep:           db "expected newline, ';', or '}' after statement", 0
    msg_exp_value:         db "expected string, integer, bool, char literal, or variable", 0

    s_ast_hdr:       db "=== AST ===\n", 0
    s_ast_fn:        db "FN ", 0
    s_ast_stmts:     db " stmts=", 0
    s_ast_call:      db "  CALL ", 0
    s_ast_let:       db "  LET ", 0
    s_ast_mut:       db "  MUT ", 0
    s_ast_asgn:      db "  ASSIGN ", 0
    s_ast_eq:        db " = ", 0
    s_minus_ch:      db "-", 0
    s_bang_ch:       db "!", 0
    s_lp_ch:         db "(", 0
    s_rp_ch:         db ")", 0
    s_op_sp:         db " op#", 0
    s_sp_op:         db " ", 0
    s_as_sp:         db " as ", 0
    s_true:          db "true", 0
    s_false:         db "false", 0
    s_squote:        db "'", 0
    s_pos_open:      db " (", 0
    s_pos_close:     db ")\n", 0
