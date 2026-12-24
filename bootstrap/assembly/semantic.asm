; ============================================================================
; semantic.asm — AVON v0.0.3 Semantic Analyzer & Expression Type Checker
; ============================================================================

section .text

sym_lookup:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20
    mov r12, rcx
    mov r13d, edx
    mov rsi, [rel sym_count]
    mov rdi, [rel ptr_sym_buf]
.loop:
    test rsi, rsi
    jz .not_found
    dec rsi
    mov rbx, rsi
    imul rbx, SYM_SIZE
    add rbx, rdi
    cmp dword [rbx + 0x08], r13d
    jne .loop
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x00]
    mov rdx, [rel ptr_src_buf]
    add rdx, r12
    mov r8d, r13d
    call mem_eq
    test eax, eax
    jz .loop
    mov eax, esi
    jmp .ret
.not_found:
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

sym_ptr:
    mov eax, ecx
    imul rax, SYM_SIZE
    add rax, [rel ptr_sym_buf]
    ret

; unify_pair(ecx = lhs_idx, edx = rhs_idx, r8d = expected_int_ty, r9 = bin_node_ptr) -> eax = unified_ty (0 on err)
; Handles literal bidirectional inference + lossless same-signedness widening.
unify_pair:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    mov r12d, ecx                       ; lhs_idx
    mov r13d, edx                       ; rhs_idx
    mov r14d, r8d                       ; expected_int_ty (0 or int type)
    mov r15, r9                         ; bin_node ptr

    ; Check if lhs / rhs are unconstrained integer literals
    call ast_at
    mov ebx, [rax + 0x00]
    mov [rsp + 0x20], ebx               ; lhs kind
    mov ecx, r13d
    call ast_at
    mov ebx, [rax + 0x00]
    mov [rsp + 0x24], ebx               ; rhs kind

    cmp dword [rsp + 0x20], AST_LIT_INT
    jne .lhs_concrete
    cmp dword [rsp + 0x24], AST_LIT_INT
    jne .lhs_lit_rhs_conc

    ; Both are integer literals -> use expected_int_ty (or TY_I32 default)
    mov ebx, r14d
    test ebx, ebx
    jnz .both_lit_ty
    mov ebx, TY_I32
.both_lit_ty:
    mov ecx, r12d
    mov edx, ebx
    call check_expr
    test eax, eax
    jz .fail
    mov ecx, r13d
    mov edx, ebx
    call check_expr
    test eax, eax
    jz .fail
    mov eax, ebx
    jmp .ret

.lhs_lit_rhs_conc:
    ; Typecheck rhs first to get its concrete type
    mov ecx, r13d
    mov edx, r14d
    call check_expr
    test eax, eax
    jz .fail
    mov ebx, eax                        ; rhs concrete ty
    ; Now infer lhs literal against rhs concrete ty (if rhs is int)
    mov ecx, ebx
    call type_is_int
    test eax, eax
    jz .lhs_lit_def
    mov ecx, r12d
    mov edx, ebx
    call check_expr
    test eax, eax
    jz .fail
    mov eax, ebx
    jmp .ret
.lhs_lit_def:
    mov ecx, r12d
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    jmp .err_mismatch

.lhs_concrete:
    cmp dword [rsp + 0x24], AST_LIT_INT
    jne .both_concrete
    ; lhs concrete, rhs int literal
    mov ecx, r12d
    mov edx, r14d
    call check_expr
    test eax, eax
    jz .fail
    mov ebx, eax                        ; lhs concrete ty
    mov ecx, ebx
    call type_is_int
    test eax, eax
    jz .rhs_lit_def
    mov ecx, r13d
    mov edx, ebx
    call check_expr
    test eax, eax
    jz .fail
    mov eax, ebx
    jmp .ret
.rhs_lit_def:
    mov ecx, r13d
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    jmp .err_mismatch

.both_concrete:
    mov ecx, r12d
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov ebx, eax                        ; lhs ty
    mov ecx, r13d
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov r14d, eax                       ; rhs ty
    ; Check widening either direction
    mov ecx, ebx
    mov edx, r14d
    call type_can_widen
    test eax, eax
    jnz .ret_rhs
    mov ecx, r14d
    mov edx, ebx
    call type_can_widen
    test eax, eax
    jnz .ret_lhs
    jmp .err_mismatch
.ret_rhs:
    mov eax, r14d
    jmp .ret
.ret_lhs:
    mov eax, ebx
    jmp .ret

.err_mismatch:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_type_mismatch]
    mov r8d, [r15 + 0x04]
    mov r9d, [r15 + 0x08]
    call diag_err_at
.fail:
    xor eax, eax
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; check_expr(ecx = node_idx, edx = expected_ty) -> eax = resolved_ty (0 on err)
check_expr:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28

    mov r12d, edx                       ; expected_ty
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]

    cmp eax, AST_LIT_STR
    je .chk_str
    cmp eax, AST_LIT_BOOL
    je .chk_bool
    cmp eax, AST_LIT_CHAR
    je .chk_char
    cmp eax, AST_LIT_INT
    je .chk_int
    cmp eax, AST_VAR_REF
    je .chk_var
    cmp eax, AST_UNARY
    je .chk_unary
    cmp eax, AST_CAST
    je .chk_cast
    cmp eax, AST_BINARY
    je .chk_binary
    xor eax, eax
    jmp .ret

.chk_str:
    mov r13d, TY_STR
    jmp .check_compat
.chk_bool:
    mov r13d, TY_BOOL
    jmp .check_compat
.chk_char:
    mov r13d, TY_CHAR
    jmp .check_compat

.chk_int:
    mov ecx, r12d
    call type_is_int
    test eax, eax
    jz .int_no_exp
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    mov r8d, r12d
    call int_fits_in_type
    test eax, eax
    jz .err_int_range
    mov [rbx + 0x18], r12d
    mov eax, r12d
    jmp .ret
.int_no_exp:
    test r12d, r12d
    jnz .err_type_mismatch
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    mov r8d, TY_I32
    call int_fits_in_type
    test eax, eax
    jz .err_int_def_range
    mov dword [rbx + 0x18], TY_I32
    mov eax, TY_I32
    jmp .ret

.chk_var:
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call sym_lookup
    cmp eax, -1
    je .err_undecl
    mov [rbx + 0x18], eax
    mov ecx, eax
    call sym_ptr
    mov r13d, [rax + 0x0C]
    mov [rbx + 0x1C], r13d
    jmp .check_compat

.chk_unary:
    cmp dword [rbx + 0x0C], UN_NEG
    je .un_neg
    ; UN_NOT: operand must be bool (pass TY_UNKNOWN so non-bool yields E027!)
    mov ecx, [rbx + 0x10]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_bad_op
    mov dword [rbx + 0x18], TY_BOOL
    mov r13d, TY_BOOL
    jmp .check_compat
.un_neg:
    mov ecx, [rbx + 0x10]
    mov edx, r12d
    call check_expr
    test eax, eax
    jz .fail
    mov r13d, eax
    mov ecx, r13d
    call type_is_signed_int
    test eax, eax
    jz .err_bad_op
    mov [rbx + 0x18], r13d
    jmp .check_compat

.chk_cast:
    ; Target type cannot be void or str
    mov r13d, [rbx + 0x0C]              ; target_ty
    cmp r13d, TY_VOID
    je .err_bad_cast
    cmp r13d, TY_STR
    je .err_bad_cast
    ; Typecheck source expression unconstrained
    mov ecx, [rbx + 0x10]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov r14d, eax                       ; src_ty
    cmp r14d, TY_VOID
    je .err_bad_cast
    cmp r14d, TY_STR
    je .err_bad_cast
    mov [rbx + 0x14], r14d              ; src_ty
    mov [rbx + 0x18], r13d              ; resolved_ty = target_ty
    jmp .check_compat

.chk_binary:
    mov r14d, [rbx + 0x0C]              ; op (BIN_*)
    cmp r14d, BIN_AND
    je .bin_logic
    cmp r14d, BIN_OR
    je .bin_logic
    cmp r14d, BIN_EQ
    jge .bin_cmp

    ; Arithmetic: + - * / %
    mov ecx, r12d
    call type_is_int
    mov r8d, 0
    test eax, eax
    jz .arith_go
    mov r8d, r12d                       ; propagate expected integer type into literal exprs!
.arith_go:
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x14]
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov r13d, eax                       ; unified operand type
    mov ecx, r13d
    call type_is_int
    test eax, eax
    jz .err_bad_op
    mov [rbx + 0x18], r13d              ; result type
    mov [rbx + 0x1C], r13d              ; operand type
    jmp .check_compat

.bin_cmp:
    ; Comparison: == != < <= > >=
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x14]
    xor r8d, r8d
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov r13d, eax                       ; unified operand type
    ; Reject str comparisons in v0.0.3 (scheduled for v0.0.6)
    cmp r13d, TY_STR
    je .err_bad_op
    ; Reject bool with < <= > >= (only == != allowed on bool)
    cmp r13d, TY_BOOL
    jne .cmp_ok
    cmp r14d, BIN_LT
    jae .err_bad_op
.cmp_ok:
    mov [rbx + 0x1C], r13d              ; operand type
    mov dword [rbx + 0x18], TY_BOOL     ; result type = bool
    mov r13d, TY_BOOL
    jmp .check_compat

.bin_logic:
    ; Logical && || — strictly bool operands, NO truthy/falsy (E027)!
    mov ecx, [rbx + 0x10]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_bad_op
    mov ecx, [rbx + 0x14]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_bad_op
    mov dword [rbx + 0x18], TY_BOOL
    mov dword [rbx + 0x1C], TY_BOOL
    mov r13d, TY_BOOL

.check_compat:
    test r12d, r12d
    jz .ret_ok
    mov ecx, r13d
    mov edx, r12d
    call type_can_widen
    test eax, eax
    jz .err_type_mismatch
    mov eax, r12d
    jmp .ret
.ret_ok:
    mov eax, r13d
    jmp .ret

.err_undecl:
    lea rcx, [rel e023_code]
    lea rdx, [rel msg_undecl_var]
    jmp .diag
.err_int_range:
    lea rcx, [rel e024_code]
    lea rdx, [rel msg_int_range]
    jmp .diag
.err_int_def_range:
    lea rcx, [rel e024_code]
    lea rdx, [rel msg_int_i32_range]
    jmp .diag
.err_type_mismatch:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_type_mismatch]
    jmp .diag
.err_bad_op:
    lea rcx, [rel e027_code]
    lea rdx, [rel msg_bad_op]
    jmp .diag
.err_bad_cast:
    lea rcx, [rel e028_code]
    lea rdx, [rel msg_bad_cast]
.diag:
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
.fail:
    xor eax, eax
.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sem_check() -> eax (1 ok, 0 err)
sem_check:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30

    mov qword [rel main_fn_count], 0
    mov qword [rel main_fn_idx], 0
    mov qword [rel sym_count], 0
    mov qword [rel local_count], 0
    xor rsi, rsi
    mov r12, [rel ptr_ast_buf]

.loop:
    cmp rsi, [rel ast_count]
    jae .after_loop
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, AST_FN_DECL
    je .check_fn
    cmp eax, AST_LET_DECL
    je .check_let
    cmp eax, AST_ASSIGN
    je .check_assign
    cmp eax, AST_CALL_STMT
    je .check_call
    jmp .next

.check_fn:
    cmp dword [rbx + 0x0C], 4
    jne .err_bad_fn
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    lea rdx, [rel s_main_name]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jz .err_bad_fn
    cmp qword [rel main_fn_count], 0
    jne .err_dup_main
    mov [rel main_fn_idx], rsi
    mov qword [rel main_fn_count], 1
    jmp .next

.check_let:
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call sym_lookup
    cmp eax, -1
    jne .err_redecl

    mov eax, [rbx + 0x18]
    shr eax, 8
    and eax, 0xFF
    cmp eax, TY_VOID
    je .err_void_var

    mov ecx, [rbx + 0x1C]
    mov edx, eax
    call check_expr
    test eax, eax
    jz .fail
    mov r13d, eax
    mov ecx, r13d
    shl ecx, 16
    or dword [rbx + 0x18], ecx

    mov rdi, [rel sym_count]
    cmp rdi, SYM_CAP
    jae .err_sym_ovf
    mov r14, rdi
    imul r14, SYM_SIZE
    add r14, [rel ptr_sym_buf]
    mov rcx, [rbx + 0x10]
    mov [r14 + 0x00], rcx
    mov ecx, [rbx + 0x0C]
    mov [r14 + 0x08], ecx
    mov [r14 + 0x0C], r13d
    mov ecx, [rbx + 0x18]
    and ecx, 1
    mov [r14 + 0x10], ecx
    mov ecx, [rbx + 0x04]
    mov [r14 + 0x14], ecx
    mov ecx, [rbx + 0x08]
    mov [r14 + 0x18], ecx
    mov rcx, [rel local_count]
    mov [r14 + 0x1C], ecx
    inc rcx
    mov [rel local_count], rcx
    mov dword [r14 + 0x20], 0
    inc rdi
    mov [rel sym_count], rdi
    jmp .next

.check_assign:
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call sym_lookup
    cmp eax, -1
    je .err_undecl_asgn
    mov [rbx + 0x18], eax
    mov ecx, eax
    call sym_ptr
    mov r14, rax
    cmp dword [r14 + 0x10], 0
    je .err_immut
    mov ecx, [rbx + 0x1C]
    mov edx, [r14 + 0x0C]
    call check_expr
    test eax, eax
    jz .fail
    jmp .next

.check_call:
    cmp dword [rbx + 0x0C], 5
    jne .err_bad_call
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    lea rdx, [rel s_print_name]
    mov r8d, 5
    call mem_eq
    test eax, eax
    jz .err_bad_call
    mov ecx, [rbx + 0x18]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov [rbx + 0x1C], eax
    jmp .next

.next:
    inc rsi
    jmp .loop

.after_loop:
    cmp qword [rel main_fn_count], 0
    je .err_no_main
    mov eax, 1
    jmp .ret

.err_no_main:
    lea rcx, [rel e010_code]
    lea rdx, [rel msg_no_main]
    call diag_err
    jmp .fail
.err_dup_main:
    lea rcx, [rel e011_code]
    lea rdx, [rel msg_dup_main]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_bad_fn:
    lea rcx, [rel e011_code]
    lea rdx, [rel msg_only_main]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_bad_call:
    lea rcx, [rel e012_code]
    lea rdx, [rel msg_only_print]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_redecl:
    mov ecx, eax
    call sym_ptr
    mov r14d, [rax + 0x14]
    lea rcx, [rel e022_code]
    lea rdx, [rel msg_redecl]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    lea r10, [rel note_prev_decl]
    mov [rsp + 0x20], r10
    mov [rsp + 0x28], r14
    call diag_err_at_note
    jmp .fail
.err_void_var:
    lea rcx, [rel e026_code]
    lea rdx, [rel msg_void_var]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_undecl_asgn:
    lea rcx, [rel e023_code]
    lea rdx, [rel msg_undecl_var]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_immut:
    mov r13d, [r14 + 0x14]
    lea rcx, [rel e020_code]
    lea rdx, [rel msg_immut]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    lea r10, [rel note_immut_decl]
    mov [rsp + 0x20], r10
    mov [rsp + 0x28], r13
    call diag_err_at_note
    jmp .fail
.err_sym_ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_sym_ovf]
    call diag_err
.fail:
    xor eax, eax
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

section .rdata
    s_main_name:       db "main", 0
    s_print_name:      db "print", 0
    msg_no_main:       db "missing required 'fn main()' entry point", 0
    msg_dup_main:      db "duplicate 'fn main()' declaration", 0
    msg_only_main:     db "only 'fn main()' is supported in v0.0.3 (user functions arrive in v0.0.5)", 0
    msg_only_print:    db "unknown function call (only 'print' built-in exists in v0.0.3)", 0
    msg_undecl_var:    db "undeclared variable", 0
    msg_redecl:        db "cannot re-declare variable in the same scope", 0
    msg_void_var:      db "cannot declare a variable of type 'void'", 0
    msg_immut:         db "cannot assign to immutable variable", 0
    msg_type_mismatch: db "type mismatch (only lossless same-signedness widening is implicit)", 0
    msg_int_range:     db "integer literal is out of range for target type", 0
    msg_int_i32_range: db "integer literal overflows default type 'i32' (add an explicit annotation like ': i64' or ': u64')", 0
    msg_bad_op:        db "invalid operand type for operator", 0
    msg_bad_cast:      db "invalid explicit 'as' cast (cannot cast to/from 'void' or 'str')", 0
    msg_sym_ovf:       db "symbol table capacity exceeded", 0
    note_prev_decl:    db "variable was previously declared on line ", 0
    note_immut_decl:   db "declared as immutable with 'let' on line ", 0
