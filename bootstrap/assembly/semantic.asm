; ============================================================================
; semantic.asm — AVON v0.0.5 Semantic Analyzer, Multi-Fn & Type Checker
; Supports:
;   - Forward & recursive calls across arbitrary top-level function order
;   - Per-function isolated lexical scope stacks & local_id numbering
;   - E010 (missing main), E011 (dup main / bad main sig), E012 (unknown fn)
;   - E050 (dup fn), E051 (arg count), E052 (val return in void fn),
;     E053 (bare return in non-void fn), E054 (missing return), E055 (void value)
; ============================================================================

section .text

fn_ptr:
    mov eax, ecx
    imul rax, FN_SIZE
    add rax, [rel ptr_fn_buf]
    ret

param_ptr:
    mov eax, ecx
    imul rax, PARAM_SIZE
    add rax, [rel ptr_param_buf]
    ret

; fn_lookup(rcx = name_off, edx = name_len) -> eax = fn_id (or -1)
fn_lookup:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20
    mov r12, rcx
    mov r13d, edx
    xor rsi, rsi
    mov rdi, [rel ptr_fn_buf]
.loop:
    cmp rsi, [rel fn_count]
    jae .not_found
    mov rbx, rsi
    imul rbx, FN_SIZE
    add rbx, rdi
    cmp dword [rbx + 0x04], r13d
    jne .next
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x00]
    add rcx, rax
    mov rdx, [rel ptr_src_buf]
    add rdx, r12
    mov r8d, r13d
    call mem_eq
    test eax, eax
    jz .next
    mov eax, esi
    jmp .ret
.next:
    inc rsi
    jmp .loop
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
    mov eax, [r14 + rsi*4]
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
    jb .not_found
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
    mov eax, [rsp + 0x70]
    mov [r12 + 0x14], eax
    mov eax, [rsp + 0x78]
    mov [r12 + 0x18], eax
    ; Per-function local_id numbering!
    mov r13d, [rel cur_fn_local_cnt]
    mov [r12 + 0x1C], r13d
    inc r13d
    mov [rel cur_fn_local_cnt], r13d
    mov eax, [rel scope_depth]
    mov [r12 + 0x20], eax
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

; check_call_expr(ecx = AST_CALL_EXPR idx, edx = allow_void (0/1)) -> eax = ret_ty (0 on err)
check_call_expr:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20
    mov r12d, edx                       ; allow_void
    call ast_at
    mov rbx, rax

    mov ecx, [rbx + 0x10]               ; callee_off
    mov edx, [rbx + 0x0C]               ; callee_len
    call fn_lookup
    cmp eax, -1
    jne .found_user_fn

    ; Fallback: Stage 1.5 bootstrap intrinsics (__mem_*, __bit_*, __arg_*, __file_*, ...)
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call intr_lookup
    test eax, eax
    jz .err_unknown
    mov r13d, eax                       ; intr_id (1..INTR_COUNT)
    mov ecx, r13d
    call intr_spec                      ; eax=argc, edx=ret_ty, r8d=packed param types
    cmp [rbx + 0x18], eax
    jne .err_argc
    mov r14d, edx                       ; ret_ty
    mov r15d, r8d                       ; packed p0..p3
    ; Track max outgoing call args
    cmp eax, [rel cur_fn_max_args]
    jbe .imax_ok
    mov [rel cur_fn_max_args], eax
.imax_ok:
    xor rsi, rsi
    mov edi, [rbx + 0x14]               ; arg_start
.iarg_loop:
    cmp esi, [rbx + 0x18]
    jae .iargs_ok
    mov edx, r15d
    mov ecx, esi
    shl ecx, 3
    shr edx, cl
    and edx, 0xFF                       ; expected param type
    lea rax, [rdi + rsi]
    mov rcx, [rel ptr_call_arg_buf]
    mov ecx, [rcx + rax*4]
    call check_expr
    test eax, eax
    jz .fail
    inc esi
    jmp .iarg_loop
.iargs_ok:
    mov eax, r14d                       ; ret_ty
    mov ecx, r14d
    shl ecx, 16
    mov edx, r13d
    or edx, 0x8000                      ; intrinsic tag bit!
    or ecx, edx
    mov [rbx + 0x1C], ecx
    cmp eax, TY_VOID
    jne .ret
    test r12d, r12d
    jnz .ret
    lea rcx, [rel e055_code]
    lea rdx, [rel msg_void_call_val]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail

.found_user_fn:
    mov r13d, eax                       ; fn_id
    mov ecx, eax
    call fn_ptr
    mov r14, rax                        ; fn entry

    ; Check argc == param_count
    mov ecx, [rbx + 0x18]               ; arg_count
    cmp ecx, [r14 + 0x0C]
    jne .err_argc

    ; Track max outgoing call args for current fn stack frame!
    mov eax, [rbx + 0x18]
    cmp eax, [rel cur_fn_max_args]
    jbe .max_ok
    mov [rel cur_fn_max_args], eax
.max_ok:
    ; Typecheck each argument against parameter type (supports bidirectional literals + widening!)
    xor rsi, rsi
    mov r15d, [r14 + 0x08]              ; param_start
    mov edi, [rbx + 0x14]               ; arg_start
.arg_loop:
    cmp esi, [rbx + 0x18]
    jae .args_ok
    lea rcx, [r15 + rsi]
    call param_ptr
    mov edx, [rax + 0x08]               ; param expected type
    lea rax, [rdi + rsi]
    mov rcx, [rel ptr_call_arg_buf]
    mov ecx, [rcx + rax*4]              ; arg expr idx
    call check_expr
    test eax, eax
    jz .fail
    inc esi
    jmp .arg_loop

.args_ok:
    mov eax, [r14 + 0x10]               ; ret_ty
    ; Stamp packed (fn_id | ret_ty<<16) into AST_CALL_EXPR.0x1C
    mov ecx, eax
    shl ecx, 16
    or ecx, r13d
    mov [rbx + 0x1C], ecx
    cmp eax, TY_VOID
    jne .ret
    test r12d, r12d
    jnz .ret
    ; void call used in value position!
    lea rcx, [rel e055_code]
    lea rdx, [rel msg_void_call_val]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail

.err_unknown:
    lea rcx, [rel e012_code]
    lea rdx, [rel msg_only_print]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.err_argc:
    lea rcx, [rel e051_code]
    lea rdx, [rel msg_bad_argc]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
.fail:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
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
    cmp eax, AST_CALL_EXPR
    je .chk_call
    xor eax, eax
    jmp .ret
.chk_call:
    xor edx, edx                        ; allow_void = 0
    call check_call_expr
    test eax, eax
    jz .fail
    mov r13d, eax
    jmp .check_compat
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

; node_always_returns(ecx = AST node_idx) -> eax (1 if every path returns)
node_always_returns:
    push rbx
    push rsi
    push r12
    push r13
    sub rsp, 0x28
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_RETURN
    je .yes
    cmp eax, AST_IF
    je .chk_if
    cmp eax, AST_BLOCK
    je .chk_blk
    jmp .no
.chk_if:
    cmp dword [rbx + 0x14], -1
    je .no
    mov ecx, [rbx + 0x10]
    call node_always_returns
    test eax, eax
    jz .no
    mov ecx, [rbx + 0x14]
    call node_always_returns
    jmp .ret
.chk_blk:
    mov r12d, [rbx + 0x0C]
    mov r13d, [rbx + 0x10]
    xor rsi, rsi
.bl_loop:
    cmp esi, r12d
    jae .no
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    call node_always_returns
    test eax, eax
    jnz .yes
    inc esi
    jmp .bl_loop
.yes: mov eax, 1
    jmp .ret
.no:  xor eax, eax
.ret:
    add rsp, 0x28
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

sem_check_if:
    push rbx
    push r12
    sub rsp, 0x28
    call ast_at
    mov rbx, rax
    mov ecx, [rbx + 0x0C]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    cmp eax, TY_BOOL
    jne .err_cond
    mov ecx, [rbx + 0x10]
    call sem_check_block
    test eax, eax
    jz .fail
    mov r12d, [rbx + 0x14]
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
    mov r12d, [rax + 0x0C]
    mov r13d, [rax + 0x10]
    mov r15, [rel active_sym_count]
    inc dword [rel scope_depth]
    xor rsi, rsi
.loop:
    cmp esi, r12d
    jae .ok
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    mov [rsp + 0x3C], ecx               ; save stmt idx
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LET_DECL
    je .c_let
    cmp eax, AST_ASSIGN
    je .c_assign
    cmp eax, AST_CALL_STMT
    je .c_call
    cmp eax, AST_CALL_EXPR_STMT
    je .c_call_stmt
    cmp eax, AST_RETURN
    je .c_return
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
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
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
    mov r14d, eax
    mov ecx, r14d
    shl ecx, 16
    or dword [rbx + 0x18], ecx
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
    mov [rbx + 0x14], eax
    jmp .next

.c_assign:
    mov ecx, [rbx + 0x10]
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
    mov ecx, [rbx + 0x18]
    xor edx, edx
    call check_expr
    test eax, eax
    jz .fail
    mov [rbx + 0x1C], eax
    jmp .next

.c_call_stmt:
    mov ecx, [rbx + 0x0C]               ; AST_CALL_EXPR idx
    mov edx, 1                          ; allow_void = 1
    call check_call_expr
    test eax, eax
    jz .fail
    jmp .next

.c_return:
    mov r14d, [rbx + 0x0C]              ; expr_idx (-1 if bare)
    mov eax, [rel cur_fn_ret_ty]
    cmp eax, TY_VOID
    jne .ret_nonvoid
    cmp r14d, -1
    je .next
    lea rcx, [rel e052_code]
    lea rdx, [rel msg_ret_in_void]
    mov r8d, [rbx + 0x04]
    mov r9d, [rbx + 0x08]
    call diag_err_at
    jmp .fail
.ret_nonvoid:
    cmp r14d, -1
    je .err_bare_ret
    mov ecx, r14d
    mov edx, eax                        ; expected = cur_fn_ret_ty
    call check_expr
    test eax, eax
    jz .fail
    jmp .next

.c_if:
    mov ecx, [rsp + 0x3C]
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
    mov ecx, [rbx + 0x1C]
    call ast_at
    mov r14, rax
    mov ecx, [r14 + 0x08]
    mov edx, [r14 + 0x0C]
    xor r8d, r8d
    mov r9, rbx
    call unify_pair
    test eax, eax
    jz .fail
    mov [rsp + 0x30], eax
    mov ecx, eax
    call type_is_int
    test eax, eax
    jz .err_for_int
    mov eax, [rsp + 0x30]
    mov [r14 + 0x14], eax

    mov [rsp + 0x38], r15
    mov rdi, [rel active_sym_count]
    inc dword [rel scope_depth]
    mov ecx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    mov r8d, [rsp + 0x30]
    xor r9d, r9d
    mov eax, [rbx + 0x04]
    mov [rsp + 0x20], rax
    mov eax, [rbx + 0x08]
    mov [rsp + 0x28], rax
    call sym_add
    cmp eax, -1
    je .fail
    mov [r14 + 0x10], eax
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x18]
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
    mov ecx, [rsp + 0x3C]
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
.err_bare_ret:
    lea rcx, [rel e053_code]
    lea rdx, [rel msg_bare_ret]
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
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x40

    mov qword [rel main_fn_count], 0
    mov qword [rel main_fn_idx], 0
    mov qword [rel sym_count], 0
    mov qword [rel active_sym_count], 0

    ; Pass 1: Validate unique function signatures & locate main()
    xor rsi, rsi
.sig_loop:
    cmp rsi, [rel fn_count]
    jae .pass2
    mov ecx, esi
    call fn_ptr
    mov rbx, rax
    ; Check duplicate name against earlier functions [0..rsi)
    xor rdi, rdi
.dup_loop:
    cmp rdi, rsi
    jae .chk_is_main
    mov ecx, edi
    call fn_ptr
    mov r12, rax
    mov eax, [rbx + 0x04]
    cmp eax, [r12 + 0x04]
    jne .dup_next
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x00]
    add rcx, rax
    mov rdx, [rel ptr_src_buf]
    mov eax, [r12 + 0x00]
    add rdx, rax
    mov r8d, [rbx + 0x04]
    call mem_eq
    test eax, eax
    jnz .err_dup_fn
.dup_next:
    inc rdi
    jmp .dup_loop

.chk_is_main:
    cmp dword [rbx + 0x04], 4
    jne .chk_params
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x00]
    add rcx, rax
    lea rdx, [rel s_main_name]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jz .chk_params
    ; main must take 0 params and return void
    cmp dword [rbx + 0x0C], 0
    jne .err_bad_main
    cmp dword [rbx + 0x10], TY_VOID
    jne .err_bad_main
    mov [rel main_fn_idx], rsi
    mov qword [rel main_fn_count], 1

.chk_params:
    cmp dword [rbx + 0x0C], 16
    ja .err_too_many_params
    xor rdi, rdi
    mov r13d, [rbx + 0x08]
.pm_loop:
    cmp edi, [rbx + 0x0C]
    jae .sig_next
    lea rcx, [r13 + rdi]
    call param_ptr
    cmp dword [rax + 0x08], TY_VOID
    je .err_void_param
    inc edi
    jmp .pm_loop
.sig_next:
    inc rsi
    jmp .sig_loop

.pass2:
    cmp qword [rel main_fn_count], 0
    je .err_no_main

    xor rsi, rsi
.body_loop:
    cmp rsi, [rel fn_count]
    jae .ok
    mov ecx, esi
    call fn_ptr
    mov rbx, rax
    mov [rel cur_fn_id], esi
    mov eax, [rbx + 0x10]
    mov [rel cur_fn_ret_ty], eax
    mov dword [rel cur_fn_local_cnt], 0
    mov dword [rel cur_fn_max_args], 0
    mov qword [rel active_sym_count], 0
    mov dword [rel scope_depth], 1
    mov dword [rel loop_depth], 0

    ; Add immutable parameter symbols
    xor rdi, rdi
    mov r13d, [rbx + 0x08]
.add_pm:
    cmp edi, [rbx + 0x0C]
    jae .chk_fn_body
    lea rcx, [r13 + rdi]
    call param_ptr
    mov r14, rax
    mov ecx, [r14 + 0x00]
    mov edx, [r14 + 0x04]
    call sym_lookup_cur_scope
    cmp eax, -1
    jne .err_dup_param
    mov ecx, [r14 + 0x00]
    mov edx, [r14 + 0x04]
    mov r8d, [r14 + 0x08]
    xor r9d, r9d
    mov eax, [r14 + 0x0C]
    mov [rsp + 0x20], rax
    mov eax, [r14 + 0x10]
    mov [rsp + 0x28], rax
    call sym_add
    cmp eax, -1
    je .fail
    mov [r14 + 0x14], eax               ; param sym_id
    inc edi
    jmp .add_pm

.chk_fn_body:
    mov ecx, [rbx + 0x18]               ; body_blk_idx
    call sem_check_block
    test eax, eax
    jz .fail

    ; Definite return check for non-void functions
    cmp dword [rbx + 0x10], TY_VOID
    je .save_fn_stats
    mov ecx, [rbx + 0x18]
    call node_always_returns
    test eax, eax
    jz .err_missing_ret

.save_fn_stats:
    mov eax, [rel cur_fn_local_cnt]
    mov [rbx + 0x24], eax
    mov eax, [rel cur_fn_max_args]
    mov [rbx + 0x2C], eax
    inc rsi
    jmp .body_loop

.ok:
    mov eax, 1
    jmp .ret

.err_no_main:
    lea rcx, [rel e010_code]
    lea rdx, [rel msg_no_main]
    call diag_err
    jmp .fail
.err_dup_fn:
    ; Keep E011 specifically for duplicate main()!
    cmp dword [rbx + 0x04], 4
    jne .dup_non_main
    mov rcx, [rel ptr_src_buf]
    mov eax, [rbx + 0x00]
    add rcx, rax
    lea rdx, [rel s_main_name]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jz .dup_non_main
    lea rcx, [rel e011_code]
    lea rdx, [rel msg_dup_main]
    jmp .diag_rbx
.dup_non_main:
    lea rcx, [rel e050_code]
    lea rdx, [rel msg_dup_fn]
    jmp .diag_rbx
.err_bad_main:
    lea rcx, [rel e011_code]
    lea rdx, [rel msg_bad_main]
    jmp .diag_rbx
.err_too_many_params:
    lea rcx, [rel e051_code]
    lea rdx, [rel msg_max_params]
    jmp .diag_rbx
.err_void_param:
    lea rcx, [rel e026_code]
    lea rdx, [rel msg_void_param]
    mov r8d, [rax + 0x0C]
    mov r9d, [rax + 0x10]
    call diag_err_at
    jmp .fail
.err_dup_param:
    lea rcx, [rel e022_code]
    lea rdx, [rel msg_dup_param]
    mov r8d, [r14 + 0x0C]
    mov r9d, [r14 + 0x10]
    call diag_err_at
    jmp .fail
.err_missing_ret:
    lea rcx, [rel e054_code]
    lea rdx, [rel msg_missing_ret]
.diag_rbx:
    mov r8d, [rbx + 0x1C]
    mov r9d, [rbx + 0x20]
    call diag_err_at
.fail:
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

section .rdata
    s_main_name:       db "main", 0
    s_print_name:      db "print", 0
    msg_no_main:       db "missing required 'fn main()' entry point", 0
    msg_dup_main:      db "duplicate 'fn main()' declaration", 0
    msg_bad_main:      db "'fn main()' must take 0 parameters and return 'void' in v0.0.5", 0
    msg_dup_fn:        db "duplicate function declaration", 0
    msg_max_params:    db "too many parameters (maximum 16 in Stage 1)", 0
    msg_void_param:    db "parameter cannot have type 'void'", 0
    msg_dup_param:     db "duplicate parameter name", 0
    msg_only_print:    db "unknown function call", 0
    msg_bad_argc:      db "wrong number of arguments in function call", 0
    msg_ret_in_void:   db "cannot return a value from a 'void' function", 0
    msg_bare_ret:      db "non-'void' function must return a value", 0
    msg_missing_ret:   db "not all control-flow paths return a value", 0
    msg_void_call_val: db "cannot use result of 'void' function as a value", 0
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
