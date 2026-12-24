; ============================================================================
; semantic.asm — AVON v0.0.4 Semantic Analyzer, Scoped Shadowing & Types
; ============================================================================

section .text

; sym_lookup_active(rcx = name_off, edx = name_len) -> eax = sym_id (or -1)
; Searches active scope stack backwards so inner bindings shadow outer ones.
sym_lookup_active:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x20
    mov r12, rcx
    mov r13d, edx
    mov rsi, [rel active_sym_count]
    mov r14, [rel ptr_scope_buf]
    mov rdi, [rel ptr_sym_buf]
.loop:
    test rsi, rsi
    jz .not_found
    dec rsi
    mov eax, [r14 + rsi*4]              ; sym_id
    mov rbx, rax
    imul rbx, SYM_SIZE
    add rbx, rdi
    cmp dword [rbx + 0x08], r13d
    jne .loop
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x00]
    mov rdx, [rel ptr_src_buf]
    add rdx, r12
    mov r8d, r13d
    push rax
    sub rsp, 0x28
    call mem_eq
    add rsp, 0x28
    mov rcx, rax
    pop rax
    test ecx, ecx
    jz .loop
    jmp .ret
.not_found:
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; sym_lookup_cur_scope(rcx = name_off, edx = name_len) -> eax = sym_id (or -1)
; Stops once sym.scope_depth < cur scope_depth -> allows inner shadowing, forbids same-block redecl!
sym_lookup_cur_scope:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x20
    mov r12, rcx
    mov r13d, edx
    mov rsi, [rel active_sym_count]
    mov r14, [rel ptr_scope_buf]
    mov rdi, [rel ptr_sym_buf]
.loop:
    test rsi, rsi
    jz .not_found
    dec rsi
    mov eax, [r14 + rsi*4]
    mov rbx, rax
    imul rbx, SYM_SIZE
    add rbx, rdi
    mov ecx, [rbx + 0x20]
    cmp ecx, [rel scope_depth]
    jb .not_found                       ; crossed into outer scope!
    cmp dword [rbx + 0x08], r13d
    jne .loop
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x00]
    mov rdx, [rel ptr_src_buf]
    add rdx, r12
    mov r8d, r13d
    push rax
    sub rsp, 0x28
    call mem_eq
    add rsp, 0x28
    mov rcx, rax
    pop rax
    test ecx, ecx
    jz .loop
    jmp .ret
.not_found:
    mov eax, -1
.ret:
    add rsp, 0x20
    pop r14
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

; sym_add(name_off=rcx, name_len=edx, type_id=r8d, is_mut=r9d, [rsp+0x28]=line, [rsp+0x30]=col) -> eax=sym_id (-1 ovf)
sym_add:
    push rbx
    push rdi
    push r12
    push r13
    sub rsp, 0x28
    mov rdi, [rel sym_count]
    cmp rdi, SYM_CAP
    jae .ovf
    mov rbx, [rel active_sym_count]
    cmp rbx, SCOPE_MAX_ACTIVE
    jae .ovf
    mov r12, rdi
    imul r12, SYM_SIZE
    add r12, [rel ptr_sym_buf]
    mov [r12 + 0x00], rcx
    mov [r12 + 0x08], edx
    mov [r12 + 0x0C], r8d
    mov [r12 + 0x10], r9d
    ; caller args shifted by 4*8 (0x20) + sub (0x28) = 0x48
    mov eax, [rsp + 0x70]               ; 0x48 + 0x28
    mov [r12 + 0x14], eax
    mov eax, [rsp + 0x78]               ; 0x48 + 0x30
    mov [r12 + 0x18], eax
    mov r13, [rel local_count]
    mov [r12 + 0x1C], r13d              ; local_id
    inc r13
    mov [rel local_count], r13
    mov eax, [rel scope_depth]
    mov [r12 + 0x20], eax
    ; Push onto active scope stack
    mov rax, [rel ptr_scope_buf]
    mov [rax + rbx*4], edi
    inc rbx
    mov [rel active_sym_count], rbx
    mov eax, edi
    inc rdi
    mov [rel sym_count], rdi
    jmp .ret
.ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_sym_ovf]
    call diag_err
    mov eax, -1
.ret:
    add rsp, 0x28
    pop r13
    pop r12
    pop rdi
    pop rbx
    ret

unify_pair:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15, r9

    call ast_at
    mov ebx, [rax + 0x00]
    mov [rsp + 0x20], ebx
    mov ecx, r13d
    call ast_at
    mov ebx, [rax + 0x00]
    mov [rsp + 0x24], ebx

    cmp dword [rsp + 0x20], AST_LIT_INT
    jne .lhs_concrete
    cmp dword [rsp + 0x24], AST_LIT_INT
    jne .lhs_lit_rhs_conc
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
    mov ecx, r13d
    mov edx, r14d
    call check_expr
    test eax, eax
    jz .fail
    mov ebx, eax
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
    mov ecx, r12d
    mov edx, r14d
    call check_expr
    test eax, eax
    jz .fail
    mov ebx, eax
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
    mov ebx, eax
    mov ecx, r13d
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov r14d, eax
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
.ret_rhs: mov eax, r14d
    jmp .ret
.ret_lhs: mov eax, ebx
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

check_expr:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    mov r12d, edx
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
.chk_str:  mov r13d, TY_STR
    jmp .check_compat
.chk_bool: mov r13d, TY_BOOL
    jmp .check_compat
.chk_char: mov r13d, TY_CHAR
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
    call sym_lookup_active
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
    mov r13d, [rbx + 0x0C]
    cmp r13d, TY_VOID
    je .err_bad_cast
    cmp r13d, TY_STR
    je .err_bad_cast
    mov ecx, [rbx + 0x10]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov r14d, eax
    cmp r14d, TY_VOID
    je .err_bad_cast
    cmp r14d, TY_STR
    je .err_bad_cast
    mov [rbx + 0x14], r14d
    mov [rbx + 0x18], r13d
    jmp .check_compat
.chk_binary:
    mov r14d, [rbx + 0x0C]
    cmp r14d, BIN_AND
    je .bin_logic
    cmp r14d, BIN_OR
    je .bin_logic
    cmp r14d, BIN_EQ
    jge .bin_cmp
    mov ecx, r12d
    call type_is_int
    mov r8d, 0
    test eax, eax
    jz .arith_go
    mov r8d, r12d
.arith_go:
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x14]
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov r13d, eax
    mov ecx, r13d
    call type_is_int
    test eax, eax
    jz .err_bad_op
    mov [rbx + 0x18], r13d
    mov [rbx + 0x1C], r13d
    jmp .check_compat
.bin_cmp:
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x14]
    xor r8d, r8d
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov r13d, eax
    cmp r13d, TY_STR
    je .err_bad_op
    cmp r13d, TY_BOOL
    jne .cmp_ok
    cmp r14d, BIN_LT
    jae .err_bad_op
.cmp_ok:
    mov [rbx + 0x1C], r13d
    mov dword [rbx + 0x18], TY_BOOL
    mov r13d, TY_BOOL
    jmp .check_compat
.bin_logic:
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

; sem_check_if(ecx = AST_IF node_idx) -> eax (1/0)
sem_check_if:
    push rbx
    push r12
    sub rsp, 0x28
    call ast_at
    mov rbx, rax
    mov ecx, [rbx + 0x0C]               ; cond_idx
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_cond
    mov ecx, [rbx + 0x10]               ; then_blk
    call sem_check_block
    test eax, eax
    jz .fail
    mov r12d, [rbx + 0x14]              ; else_node
    cmp r12d, -1
    je .ok
    mov ecx, r12d
    call ast_at
    cmp dword [rax + 0x00], AST_IF
    je .else_if
    mov ecx, r12d
    call sem_check_block
    jmp .ret
.else_if:
    mov ecx, r12d
    call sem_check_if
    jmp .ret
.err_cond:
    lea rcx, [rel e041_code]
    lea rdx, [rel msg_cond_bool]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
.fail:
    xor eax, eax
    jmp .ret
.ok:
    mov eax, 1
.ret:
    add rsp, 0x28
    pop r12
    pop rbx
    ret

; sem_check_block(ecx = AST_BLOCK node_idx) -> eax (1/0)
sem_check_block:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x40

    call ast_at
    mov r12d, [rax + 0x0C]              ; count
    mov r13d, [rax + 0x10]              ; start

    ; Enter new lexical scope
    mov r15, [rel active_sym_count]     ; saved active count
    inc dword [rel scope_depth]

    xor rsi, rsi
.loop:
    cmp esi, r12d
    jae .ok
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LET_DECL
    je .c_let
    cmp eax, AST_ASSIGN
    je .c_assign
    cmp eax, AST_CALL_STMT
    je .c_call
    cmp eax, AST_IF
    je .c_if
    cmp eax, AST_WHILE
    je .c_while
    cmp eax, AST_LOOP
    je .c_loop
    cmp eax, AST_FOR
    je .c_for
    cmp eax, AST_BREAK
    je .c_brk
    cmp eax, AST_CONTINUE
    je .c_brk
    cmp eax, AST_BLOCK
    je .c_blk
    jmp .next

.c_let:
    mov ecx, [rbx + 0x10]               ; name_off (u32)
    mov edx, [rbx + 0x0C]               ; name_len
    call sym_lookup_cur_scope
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
    mov r14d, eax                       ; resolved_ty
    mov ecx, r14d
    shl ecx, 16
    or dword [rbx + 0x18], ecx
    ; sym_add(name_off, name_len, type_id, is_mut, line, col)
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    mov r8d, r14d
    mov r9d, [rbx + 0x18]
    and r9d, 1
    mov eax, [rbx + 0x04]
    mov [rsp + 0x20], rax
    mov eax, [rbx + 0x08]
    mov [rsp + 0x28], rax
    call sym_add
    cmp eax, -1
    je .fail
    mov [rbx + 0x14], eax               ; stamp sym_id into AST_LET_DECL!
    jmp .next

.c_assign:
    mov rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call sym_lookup_active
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

.c_call:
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

.c_if:
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    call sem_check_if
    test eax, eax
    jz .fail
    jmp .next

.c_while:
    mov ecx, [rbx + 0x0C]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_cond
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x10]
    call sem_check_block
    dec dword [rel loop_depth]
    test eax, eax
    jz .fail
    jmp .next

.c_loop:
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x10]
    call sem_check_block
    dec dword [rel loop_depth]
    test eax, eax
    jz .fail
    jmp .next

.c_for:
    mov ecx, [rbx + 0x1C]               ; meta_idx
    call ast_at
    mov r14, rax                        ; AST_FOR_META
    mov ecx, [r14 + 0x08]               ; start_expr
    mov edx, [r14 + 0x0C]               ; end_expr
    xor r8d, r8d
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov [rsp + 0x30], eax               ; elem_ty
    mov ecx, eax
    call type_is_int
    test eax, eax
    jz .err_for_int
    mov eax, [rsp + 0x30]
    mov [r14 + 0x14], eax               ; store elem_ty

    ; Open loop-variable scope wrapping the body block (allows shadowing outer loop var!)
    mov [rsp + 0x38], r15               ; save outer active_sym_count
    mov rdi, [rel active_sym_count]
    inc dword [rel scope_depth]
    mov ecx, [rbx + 0x10]               ; var name_off
    mov edx, [rbx + 0x0C]               ; var name_len
    mov r8d, [rsp + 0x30]               ; elem_ty
    xor r9d, r9d                        ; loop var is immutable!
    mov eax, [rbx + 0x04]
    mov [rsp + 0x20], rax
    mov eax, [rbx + 0x08]
    mov [rsp + 0x28], rax
    call sym_add
    cmp eax, -1
    je .fail
    mov [r14 + 0x10], eax               ; stamp sym_id into AST_FOR_META!
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x18]               ; body_blk_idx
    call sem_check_block
    dec dword [rel loop_depth]
    dec dword [rel scope_depth]
    mov [rel active_sym_count], rdi
    mov r15, [rsp + 0x38]
    test eax, eax
    jz .fail
    jmp .next

.c_brk:
    cmp dword [rel loop_depth], 0
    je .err_brk_outside
    jmp .next

.c_blk:
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    call sem_check_block
    test eax, eax
    jz .fail

.next:
    inc esi
    jmp .loop

.ok:
    dec dword [rel scope_depth]
    mov [rel active_sym_count], r15
    mov eax, 1
    jmp .ret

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
    mov r14d, [r14 + 0x14]
    lea rcx, [rel e020_code]
    lea rdx, [rel msg_immut]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    lea r10, [rel note_immut_decl]
    mov [rsp + 0x20], r10
    mov [rsp + 0x28], r14
    call diag_err_at_note
    jmp .fail
.err_bad_call:
    lea rcx, [rel e012_code]
    lea rdx, [rel msg_only_print]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_cond:
    lea rcx, [rel e041_code]
    lea rdx, [rel msg_cond_bool]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_for_int:
    lea rcx, [rel e027_code]
    lea rdx, [rel msg_for_int]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_brk_outside:
    lea rcx, [rel e040_code]
    lea rdx, [rel msg_brk_outside]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
.fail:
    dec dword [rel scope_depth]
    mov [rel active_sym_count], r15
    xor eax, eax
.ret:
    add rsp, 0x40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

sem_check:
    push rbx
    push rsi
    push r12
    sub rsp, 0x20
    mov qword [rel main_fn_count], 0
    mov qword [rel main_fn_idx], 0
    mov qword [rel sym_count], 0
    mov qword [rel active_sym_count], 0
    mov dword [rel scope_depth], 0
    mov dword [rel loop_depth], 0
    mov qword [rel local_count], 0
    xor rsi, rsi
    mov r12, [rel ptr_ast_buf]
.loop:
    cmp rsi, [rel ast_count]
    jae .after
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    cmp dword [rbx + 0x00], AST_FN_DECL
    jne .next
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
    mov ecx, [rbx + 0x18]               ; body_blk_idx
    call sem_check_block
    test eax, eax
    jz .fail
.next:
    inc rsi
    jmp .loop
.after:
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
.fail:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop r12
    pop rsi
    pop rbx
    ret

section .rdata
    s_main_name:       db "main", 0
    s_print_name:      db "print", 0
    msg_no_main:       db "missing required 'fn main()' entry point", 0
    msg_dup_main:      db "duplicate 'fn main()' declaration", 0
    msg_only_main:     db "only 'fn main()' is supported in v0.0.4 (user functions arrive in v0.0.5)", 0
    msg_only_print:    db "unknown function call (only 'print' built-in exists in v0.0.4)", 0
    msg_undecl_var:    db "undeclared variable", 0
    msg_redecl:        db "cannot re-declare variable in the same scope", 0
    msg_void_var:      db "cannot declare a variable of type 'void'", 0
    msg_immut:         db "cannot assign to immutable variable", 0
    msg_type_mismatch: db "type mismatch (only lossless same-signedness widening is implicit)", 0
    msg_int_range:     db "integer literal is out of range for target type", 0
    msg_int_i32_range: db "integer literal overflows default type 'i32' (add an explicit annotation like ': i64' or ': u64')", 0
    msg_bad_op:        db "invalid operand type for operator", 0
    msg_bad_cast:      db "invalid explicit 'as' cast (cannot cast to/from 'void' or 'str')", 0
    msg_cond_bool:     db "condition must have type 'bool' (no implicit truthy/falsy conversions)", 0
    msg_for_int:       db "'for' range bounds must be integer expressions", 0
    msg_brk_outside:   db "'break' / 'continue' can only be used inside a loop", 0
    msg_sym_ovf:       db "symbol table capacity exceeded", 0
    note_prev_decl:    db "variable was previously declared on line ", 0
    note_immut_decl:   db "declared as immutable with 'let' on line ", 0
