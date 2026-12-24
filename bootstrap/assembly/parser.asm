; ============================================================================
; parser.asm — AVON v0.0.2 Recursive-Descent Parser & AST Builder
; Grammar:
;   program   := { NL } fn_decl { NL } EOF
;   fn_decl   := "fn" IDENT "(" ")" { NL } "{" { NL | ";" } { stmt sep } [stmt] "}"
;   stmt      := let_decl | mut_decl | assign_stmt | call_stmt
;   let_decl  := "let" IDENT [ ":" TYPE ] "=" atom
;   mut_decl  := "mut" IDENT [ ":" TYPE ] "=" atom
;   assign    := IDENT "=" atom
;   call_stmt := IDENT "(" atom ")"
;   atom      := STRING | ["-"] INT | "true" | "false" | CHAR | IDENT
; ============================================================================

section .text

; tok_ptr(rsi = idx) -> rax = pointer to token struct
tok_ptr:
    mov rax, rsi
    shl rax, 5
    mov r10, [rel ptr_tok_buf]
    add rax, r10
    ret

; ast_alloc() -> rax = pointer to new AST node, edx = index (0 on ovf)
ast_alloc:
    sub rsp, 0x28
    mov rdx, [rel ast_count]
    cmp rdx, AST_CAP
    jae .overflow
    mov rax, rdx
    shl rax, 5
    mov r10, [rel ptr_ast_buf]
    add rax, r10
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

; ast_at(ecx = idx) -> rax = pointer to AST node
ast_at:
    mov eax, ecx
    shl rax, 5
    add rax, [rel ptr_ast_buf]
    ret

; parse_atom() -> eax = node_idx (or -1 on error)
parse_atom:
    push rbx
    push r12
    sub rsp, 0x28
    call tok_ptr
    mov r12, rax
    mov ecx, [r12 + 0x00]
    cmp ecx, TOK_STRING
    je .a_str
    cmp ecx, TOK_INT
    je .a_int_pos
    cmp ecx, TOK_MINUS
    je .a_int_neg
    cmp ecx, TOK_KW_TRUE
    je .a_true
    cmp ecx, TOK_KW_FALSE
    je .a_false
    cmp ecx, TOK_CHAR
    je .a_char
    cmp ecx, TOK_IDENT
    je .a_var

    lea rcx, [rel e008_code]
    lea rdx, [rel msg_exp_value]
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    mov eax, -1
    jmp .ret

.a_str:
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

.a_int_pos:
    xor ebx, ebx
    jmp .a_int_emit

.a_int_neg:
    mov ebx, 1
    inc rsi
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_INT
    je .a_int_emit
    lea rcx, [rel e008_code]
    lea rdx, [rel msg_exp_int_after_minus]
    mov r8d, [r12 + 0x04]
    mov r9d, [r12 + 0x08]
    call diag_err_at
    mov eax, -1
    jmp .ret

.a_int_emit:
    call ast_alloc
    test rax, rax
    jz .ovf
    mov dword [rax + 0x00], AST_LIT_INT
    mov ecx, [r12 + 0x04]
    mov [rax + 0x04], ecx
    mov ecx, [r12 + 0x08]
    mov [rax + 0x08], ecx
    mov [rax + 0x0C], ebx
    mov rcx, [r12 + 0x10]
    mov [rax + 0x10], rcx
    mov dword [rax + 0x18], TY_UNKNOWN
    mov ecx, [r12 + 0x0C]
    mov [rax + 0x1C], ecx
    inc rsi
    mov eax, edx
    jmp .ret

.a_true:
    mov ebx, 1
    jmp .a_bool_emit
.a_false:
    xor ebx, ebx
.a_bool_emit:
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

.a_char:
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

.a_var:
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

; parse_program() -> eax (1 ok, 0 err)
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
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_IDENT
    jne .err_expect_type
    mov rcx, [rel ptr_src_buf]
    add rcx, [r12 + 0x10]
    mov edx, [r12 + 0x0C]
    call lookup_type_name
    test eax, eax
    jz .err_unknown_type
    cmp eax, TY_F32_UNIMPL
    je .err_float_type
    cmp eax, TY_F64_UNIMPL
    je .err_float_type
    mov [rsp + 0x24], eax
    inc rsi

.decl_eq:
    call tok_ptr
    mov r12, rax
    cmp dword [r12 + 0x00], TOK_EQ
    jne .err_expect_eq
    inc rsi

    call parse_atom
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
    call parse_atom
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
    call parse_atom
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
.err_expect_type:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_exp_type]
    jmp .emit_tok_err
.err_unknown_type:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_unk_type]
    jmp .emit_tok_err
.err_float_type:
    lea rcx, [rel e025_code]
    lea rdx, [rel msg_float_type_unimpl]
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

; print_atom_node(ecx = node_idx)
print_atom_node:
    push rbx
    sub rsp, 0x20
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LIT_STR
    je .pa_str
    cmp eax, AST_LIT_INT
    je .pa_int
    cmp eax, AST_LIT_BOOL
    je .pa_bool
    cmp eax, AST_LIT_CHAR
    je .pa_char
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    jmp .done
.pa_str:
    lea rcx, [rel s_quote]
    call print_out_cstr
    mov rcx, [rel ptr_str_raw_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_escaped_bytes
    lea rcx, [rel s_quote]
    call print_out_cstr
    jmp .done
.pa_int:
    cmp dword [rbx + 0x0C], 0
    je .pa_pos
    lea rcx, [rel s_minus_ch]
    call print_out_cstr
.pa_pos:
    mov rcx, [rbx + 0x10]
    call print_u64_out
    jmp .done
.pa_bool:
    cmp dword [rbx + 0x0C], 0
    je .pa_f
    lea rcx, [rel s_true]
    call print_out_cstr
    jmp .done
.pa_f:
    lea rcx, [rel s_false]
    call print_out_cstr
    jmp .done
.pa_char:
    lea rcx, [rel s_squote]
    call print_out_cstr
    lea rcx, [rbx + 0x0C]
    mov edx, 1
    call print_escaped_bytes
    lea rcx, [rel s_squote]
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
    call print_atom_node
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
    call print_atom_node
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
    call print_atom_node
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
    msg_ast_ovf:             db "AST buffer capacity exceeded", 0
    msg_exp_fn:              db "expected 'fn' declaration at top level", 0
    msg_exp_fn_name:         db "expected function name identifier", 0
    msg_exp_var_name:        db "expected variable name identifier", 0
    msg_exp_lparen:          db "expected '('", 0
    msg_exp_rparen:          db "expected ')'", 0
    msg_exp_lbrace:          db "expected '{'", 0
    msg_exp_rbrace:          db "expected '}' to close function body", 0
    msg_exp_eq:              db "expected '=' in variable declaration", 0
    msg_exp_type:            db "expected type name after ':'", 0
    msg_unk_type:            db "unknown type name", 0
    msg_float_type_unimpl:   db "floating-point types 'f32'/'f64' are scheduled for Stage 2 / v0.0.6", 0
    msg_bad_stmt:            db "expected variable declaration, assignment, or call statement", 0
    msg_exp_sep:             db "expected newline, ';', or '}' after statement", 0
    msg_exp_value:           db "expected string, integer, bool, char literal, or variable", 0
    msg_exp_int_after_minus: db "expected integer literal after '-'", 0

    s_ast_hdr:       db "=== AST ===\n", 0
    s_ast_fn:        db "FN ", 0
    s_ast_stmts:     db " stmts=", 0
    s_ast_call:      db "  CALL ", 0
    s_ast_let:       db "  LET ", 0
    s_ast_mut:       db "  MUT ", 0
    s_ast_asgn:      db "  ASSIGN ", 0
    s_ast_eq:        db " = ", 0
    s_minus_ch:      db "-", 0
    s_true:          db "true", 0
    s_false:         db "false", 0
    s_squote:        db "'", 0
    s_pos_open:      db " (", 0
    s_pos_close:     db ")\n", 0
