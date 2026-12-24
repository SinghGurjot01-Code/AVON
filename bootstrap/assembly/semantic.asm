; ============================================================================
; semantic.asm — AVON v0.0.2 Semantic Analyzer & Type Checker
; Enforces:
;   - Exactly one fn main() (E010 missing, E011 duplicate/other)
;   - Only built-in print(...) calls (E012)
;   - Variable declarations (let/mut), no same-block redeclaration (E022)
;   - Immutable reassignment rejected with '= note:' (E020)
;   - Undeclared variable reference rejected (E023)
;   - Cannot bind type void to a variable (E026)
;   - Bidirectional integer literal range check (E024)
;   - Safe lossless same-signedness widening ONLY (E021 otherwise)
; ============================================================================

section .text

; sym_lookup(rcx = name_off, edx = name_len) -> eax = sym_id (or -1 if not found)
sym_lookup:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20
    mov r12, rcx                        ; name_off
    mov r13d, edx                       ; name_len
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

; sym_ptr(ecx = sym_id) -> rax = pointer to symbol struct (48B)
sym_ptr:
    mov eax, ecx
    imul rax, SYM_SIZE
    add rax, [rel ptr_sym_buf]
    ret

; check_expr_against_expected(ecx = atom_idx, edx = expected_ty) -> eax = resolved_ty (0 on err)
; If expected_ty == TY_UNKNOWN, infers default type (i32 for ints).
check_expr_against_expected:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28

    mov r12d, edx                       ; expected_ty
    call ast_at
    mov rbx, rax                        ; atom node ptr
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
    ; If expected_ty is an integer type, check literal fits directly in expected_ty!
    mov ecx, r12d
    call type_is_int
    test eax, eax
    jz .int_no_expect_int
    ; expected_ty IS an integer type — bidirectional literal inference!
    mov rcx, [rbx + 0x10]               ; mag_u64
    mov edx, [rbx + 0x0C]               ; is_neg
    mov r8d, r12d                       ; target ty
    call int_fits_in_type
    test eax, eax
    jz .err_int_range
    mov [rbx + 0x18], r12d              ; resolved_ty = expected_ty
    mov eax, r12d
    jmp .ret

.int_no_expect_int:
    test r12d, r12d                     ; expected_ty == TY_UNKNOWN?
    jnz .err_type_mismatch
    ; Default unconstrained integer literal -> i32 (must fit in i32!)
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    mov r8d, TY_I32
    call int_fits_in_type
    test eax, eax
    jz .err_int_default_range
    mov dword [rbx + 0x18], TY_I32
    mov eax, TY_I32
    jmp .ret

.chk_var:
    mov rcx, [rbx + 0x10]               ; name_off
    mov edx, [rbx + 0x0C]               ; name_len
    call sym_lookup
    cmp eax, -1
    je .err_undecl
    mov [rbx + 0x18], eax               ; sym_id
    mov ecx, eax
    call sym_ptr
    mov r13d, [rax + 0x0C]              ; variable's type_id
    mov [rbx + 0x1C], r13d              ; resolved_ty = variable's type_id

.check_compat:
    test r12d, r12d                     ; TY_UNKNOWN -> accept inferred type r13d
    jz .ret_ok
    mov ecx, r13d
    mov edx, r12d
    call type_can_widen
    test eax, eax
    jz .err_type_mismatch
    mov eax, r12d                       ; converted/target type
    jmp .ret

.ret_ok:
    mov eax, r13d
    jmp .ret

.err_undecl:
    lea rcx, [rel e023_code]
    lea rdx, [rel msg_undecl_var]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    xor eax, eax
    jmp .ret

.err_int_range:
    lea rcx, [rel e024_code]
    lea rdx, [rel msg_int_range]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    xor eax, eax
    jmp .ret

.err_int_default_range:
    lea rcx, [rel e024_code]
    lea rdx, [rel msg_int_i32_range]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    xor eax, eax
    jmp .ret

.err_type_mismatch:
    lea rcx, [rel e021_code]
    lea rdx, [rel msg_type_mismatch]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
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
    ; Check same-block redeclaration (E022)
    mov rcx, [rbx + 0x10]               ; name_off
    mov edx, [rbx + 0x0C]               ; name_len
    call sym_lookup
    cmp eax, -1
    jne .err_redecl

    ; Extract annotated type (bits 8..15 of rbx+0x18)
    mov eax, [rbx + 0x18]
    shr eax, 8
    and eax, 0xFF                       ; annot_ty (TY_UNKNOWN=0 if omitted)
    cmp eax, TY_VOID
    je .err_void_var

    ; Type check initializer against annot_ty
    mov ecx, [rbx + 0x1C]               ; init_node_idx
    mov edx, eax                        ; expected_ty
    call check_expr_against_expected
    test eax, eax
    jz .fail
    mov r13d, eax                       ; resolved_ty

    ; Store resolved_ty in bits 16..23 of AST_LET_DECL.0x18
    mov ecx, r13d
    shl ecx, 16
    or dword [rbx + 0x18], ecx

    ; Allocate symbol entry
    mov rdi, [rel sym_count]
    cmp rdi, SYM_CAP
    jae .err_sym_ovf
    mov r14, rdi
    imul r14, SYM_SIZE
    add r14, [rel ptr_sym_buf]
    mov rcx, [rbx + 0x10]
    mov [r14 + 0x00], rcx               ; name_off
    mov ecx, [rbx + 0x0C]
    mov [r14 + 0x08], ecx               ; name_len
    mov [r14 + 0x0C], r13d              ; type_id
    mov ecx, [rbx + 0x18]
    and ecx, 1
    mov [r14 + 0x10], ecx               ; is_mut
    mov ecx, [rbx + 0x04]
    mov [r14 + 0x14], ecx               ; decl_line
    mov ecx, [rbx + 0x08]
    mov [r14 + 0x18], ecx               ; decl_col
    mov rcx, [rel local_count]
    mov [r14 + 0x1C], ecx               ; local_id
    inc rcx
    mov [rel local_count], rcx
    mov dword [r14 + 0x20], 0           ; scope_depth
    inc rdi
    mov [rel sym_count], rdi
    jmp .next

.check_assign:
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call sym_lookup
    cmp eax, -1
    je .err_undecl_asgn
    mov [rbx + 0x18], eax               ; store sym_id
    mov ecx, eax
    call sym_ptr
    mov r14, rax                        ; symbol entry
    ; Check mutability
    cmp dword [r14 + 0x10], 0
    je .err_immut
    ; Type check RHS against variable's type
    mov ecx, [rbx + 0x1C]               ; rhs_node_idx
    mov edx, [r14 + 0x0C]               ; var type_id
    call check_expr_against_expected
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
    ; Type check print argument (accepts any v0.0.2 printable type)
    mov ecx, [rbx + 0x18]               ; arg_node_idx
    xor edx, edx                        ; TY_UNKNOWN
    call check_expr_against_expected
    test eax, eax
    jz .fail
    mov [rbx + 0x1C], eax               ; resolved arg type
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
    mov r14d, [rax + 0x14]              ; prior decl_line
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
    mov r13d, [r14 + 0x14]              ; decl_line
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
    s_main_name:      db "main", 0
    s_print_name:     db "print", 0
    msg_no_main:      db "missing required 'fn main()' entry point", 0
    msg_dup_main:     db "duplicate 'fn main()' declaration", 0
    msg_only_main:    db "only 'fn main()' is supported in v0.0.2 (user functions arrive in v0.0.5)", 0
    msg_only_print:   db "unknown function call (only 'print' built-in exists in v0.0.2)", 0
    msg_undecl_var:   db "undeclared variable", 0
    msg_redecl:       db "cannot re-declare variable in the same scope", 0
    msg_void_var:     db "cannot declare a variable of type 'void'", 0
    msg_immut:        db "cannot assign to immutable variable", 0
    msg_type_mismatch: db "type mismatch (only lossless same-signedness widening is implicit)", 0
    msg_int_range:    db "integer literal is out of range for target type", 0
    msg_int_i32_range: db "integer literal overflows default type 'i32' (add an explicit annotation like ': i64' or ': u64')", 0
    msg_sym_ovf:      db "symbol table capacity exceeded", 0
    note_prev_decl:   db "variable was previously declared on line ", 0
    note_immut_decl:  db "declared as immutable with 'let' on line ", 0
