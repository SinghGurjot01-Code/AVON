; ============================================================================
; optimizer.asm — AVON v0.0.3 A-IR Optimizer
; Pass 1: Constant string-pool deduplication (IR_CALL_PRINT, IR_STORE_STR)
; Pass 2: Safe constant folding on IR_BINOP (comparisons, +/-/* when proven
;         non-overflowing at exact target width). Overflowing ops & div-by-zero
;         stay unfolded so runtime traps fire cleanly (and dead short-circuit
;         branches like `false && (1 / 0 == 0)` never fail compilation).
; ============================================================================

section .text

; opt_try_fold_bin(r14d = op, r15d = ty, rcx = lhs_u64, rdx = rhs_u64) -> eax (1 folded, 0 skip), r8 = result
opt_try_fold_bin:
    push rbx
    push rsi
    push rdi
    mov rbx, rcx                        ; lhs
    mov rsi, rdx                        ; rhs

    cmp r14d, BIN_ADD
    je .f_add
    cmp r14d, BIN_SUB
    je .f_sub
    cmp r14d, BIN_MUL
    je .f_mul
    cmp r14d, BIN_DIV
    je .f_div
    cmp r14d, BIN_MOD
    je .f_mod
    cmp r14d, BIN_EQ
    je .f_eq
    cmp r14d, BIN_NEQ
    je .f_neq
    cmp r14d, BIN_LT
    je .f_lt
    cmp r14d, BIN_LE
    je .f_le
    cmp r14d, BIN_GT
    je .f_gt
    cmp r14d, BIN_GE
    je .f_ge
    jmp .skip

.f_add:
    ; Signed/unsigned exact-width overflow check via 64-bit add + int_fits_in_type
    cmp r15d, TY_I64
    je .fa_i64
    cmp r15d, TY_ISIZE
    je .fa_i64
    cmp r15d, TY_U64
    je .fa_u64
    cmp r15d, TY_USIZE
    je .fa_u64
    mov rax, rbx
    add rax, rsi
    jo .skip
    jmp .chk_fit_signed_or_unsigned
.fa_i64:
    mov rax, rbx
    add rax, rsi
    jo .skip
    mov r8, rax
    mov eax, 1
    jmp .ret
.fa_u64:
    mov rax, rbx
    add rax, rsi
    jc .skip
    mov r8, rax
    mov eax, 1
    jmp .ret

.f_sub:
    cmp r15d, TY_I64
    je .fs_i64
    cmp r15d, TY_ISIZE
    je .fs_i64
    cmp r15d, TY_U64
    je .fs_u64
    cmp r15d, TY_USIZE
    je .fs_u64
    mov rax, rbx
    sub rax, rsi
    jo .skip
    jmp .chk_fit_signed_or_unsigned
.fs_i64:
    mov rax, rbx
    sub rax, rsi
    jo .skip
    mov r8, rax
    mov eax, 1
    jmp .ret
.fs_u64:
    mov rax, rbx
    sub rax, rsi
    jc .skip
    mov r8, rax
    mov eax, 1
    jmp .ret

.f_mul:
    cmp r15d, TY_U8
    jb .fm_signed
    cmp r15d, TY_USIZE
    jbe .fm_unsigned
.fm_signed:
    mov rax, rbx
    imul rax, rsi
    jo .skip
    cmp r15d, TY_I64
    je .fm_ok
    cmp r15d, TY_ISIZE
    je .fm_ok
    jmp .chk_fit_signed_or_unsigned
.fm_unsigned:
    mov rax, rbx
    mul rsi
    test rdx, rdx
    jnz .skip
    cmp r15d, TY_U64
    je .fm_ok
    cmp r15d, TY_USIZE
    je .fm_ok
    jmp .chk_fit_signed_or_unsigned
.fm_ok:
    mov r8, rax
    mov eax, 1
    jmp .ret

.f_div:
    test rsi, rsi
    jz .skip
    cmp r15d, TY_U8
    jb .fd_s
    cmp r15d, TY_USIZE
    jbe .fd_u
.fd_s:
    ; Skip INT_MIN / -1 (trap at runtime)
    cmp rsi, -1
    jne .fd_s_go
    mov rax, 0x8000000000000000
    cmp rbx, rax
    je .skip
    cmp r15d, TY_I8
    jne .fd_s_16
    cmp rbx, -128
    je .skip
.fd_s_16:
    cmp r15d, TY_I16
    jne .fd_s_32
    cmp rbx, -32768
    je .skip
.fd_s_32:
    cmp r15d, TY_I32
    jne .fd_s_go
    mov rax, -2147483648
    cmp rbx, rax
    je .skip
.fd_s_go:
    mov rax, rbx
    cqo
    idiv rsi
    mov r8, rax
    mov eax, 1
    jmp .ret
.fd_u:
    mov rax, rbx
    xor rdx, rdx
    div rsi
    mov r8, rax
    mov eax, 1
    jmp .ret

.f_mod:
    test rsi, rsi
    jz .skip
    cmp r15d, TY_U8
    jb .fmd_s
    cmp r15d, TY_USIZE
    jbe .fmd_u
.fmd_s:
    cmp rsi, -1
    jne .fmd_s_go
    mov rax, 0x8000000000000000
    cmp rbx, rax
    je .skip
    cmp r15d, TY_I8
    jne .fmd_s_16
    cmp rbx, -128
    je .skip
.fmd_s_16:
    cmp r15d, TY_I16
    jne .fmd_s_32
    cmp rbx, -32768
    je .skip
.fmd_s_32:
    cmp r15d, TY_I32
    jne .fmd_s_go
    mov rax, -2147483648
    cmp rbx, rax
    je .skip
.fmd_s_go:
    mov rax, rbx
    cqo
    idiv rsi
    mov r8, rdx
    mov eax, 1
    jmp .ret
.fmd_u:
    mov rax, rbx
    xor rdx, rdx
    div rsi
    mov r8, rdx
    mov eax, 1
    jmp .ret

.chk_fit_signed_or_unsigned:
    mov rdi, rax                        ; candidate result
    mov rcx, rdi
    xor edx, edx
    test rdi, rdi
    jns .cf_pos
    mov edx, 1
    neg rcx
.cf_pos:
    mov r8d, r15d
    call int_fits_in_type
    test eax, eax
    jz .skip
    mov r8, rdi
    mov eax, 1
    jmp .ret

.f_eq:
    xor r8, r8
    cmp rbx, rsi
    jne .fc_done
    mov r8d, 1
    jmp .fc_done
.f_neq:
    xor r8, r8
    cmp rbx, rsi
    je .fc_done
    mov r8d, 1
    jmp .fc_done
.f_lt:
    xor r8, r8
    cmp r15d, TY_U8
    jb .flt_s
    cmp r15d, TY_USIZE
    jbe .flt_u
    cmp r15d, TY_CHAR
    je .flt_u
.flt_s:
    cmp rbx, rsi
    jge .fc_done
    mov r8d, 1
    jmp .fc_done
.flt_u:
    cmp rbx, rsi
    jae .fc_done
    mov r8d, 1
    jmp .fc_done
.f_le:
    xor r8, r8
    cmp r15d, TY_U8
    jb .fle_s
    cmp r15d, TY_USIZE
    jbe .fle_u
    cmp r15d, TY_CHAR
    je .fle_u
.fle_s:
    cmp rbx, rsi
    jg .fc_done
    mov r8d, 1
    jmp .fc_done
.fle_u:
    cmp rbx, rsi
    ja .fc_done
    mov r8d, 1
    jmp .fc_done
.f_gt:
    xor r8, r8
    cmp r15d, TY_U8
    jb .fgt_s
    cmp r15d, TY_USIZE
    jbe .fgt_u
    cmp r15d, TY_CHAR
    je .fgt_u
.fgt_s:
    cmp rbx, rsi
    jle .fc_done
    mov r8d, 1
    jmp .fc_done
.fgt_u:
    cmp rbx, rsi
    jbe .fc_done
    mov r8d, 1
    jmp .fc_done
.f_ge:
    xor r8, r8
    cmp r15d, TY_U8
    jb .fge_s
    cmp r15d, TY_USIZE
    jbe .fge_u
    cmp r15d, TY_CHAR
    je .fge_u
.fge_s:
    cmp rbx, rsi
    jl .fc_done
    mov r8d, 1
    jmp .fc_done
.fge_u:
    cmp rbx, rsi
    jb .fc_done
    mov r8d, 1
.fc_done:
    mov eax, 1
    jmp .ret

.skip:
    xor eax, eax
.ret:
    pop rdi
    pop rsi
    pop rbx
    ret

opt_run:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20

    mov qword [rel pool_len], 0
    mov qword [rel pool_count], 0
    mov qword [rel opt_dedup_count], 0
    mov qword [rel opt_fold_count], 0

    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
    mov r13, [rel ptr_pool_meta_buf]

; Pass 1a: String pool deduplication
.scan_loop:
    cmp rsi, [rel ir_count]
    jae .rewrite_refs
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    cmp dword [rbx + 0x00], IR_CONST_STR
    jne .scan_next
    mov r14, [rbx + 0x08]
    mov r15, [rbx + 0x10]
    xor rdi, rdi
.search_pool:
    cmp rdi, [rel pool_count]
    jae .add_new
    mov rax, rdi
    shl rax, 5
    add rax, r13
    mov ecx, [rax + 0x08]
    cmp rcx, r15
    jne .search_next
    mov rcx, [rel ptr_pool_buf]
    mov edx, [rax + 0x00]
    add rcx, rdx
    mov rdx, [rel ptr_str_raw_buf]
    add rdx, r14
    mov r8, r15
    call mem_eq
    test eax, eax
    jnz .found_dup
.search_next:
    inc rdi
    jmp .search_pool
.found_dup:
    mov eax, [rbx + 0x04]
    mov rcx, [rel ptr_slot_to_pool]
    mov dword [rcx + rax*4], edi
    mov dword [rbx + 0x00], IR_NOP
    mov qword [rbx + 0x18], 1
    inc qword [rel opt_dedup_count]
    jmp .scan_next
.add_new:
    mov rdi, [rel pool_count]
    cmp rdi, POOL_META_CAP
    jae .ovf_meta
    mov rax, [rel pool_len]
    lea rcx, [rax + r15]
    inc rcx
    cmp rcx, POOL_BUF_CAP
    ja .ovf_pool
    push rax
    sub rsp, 0x28
    mov rcx, [rel ptr_pool_buf]
    add rcx, rax
    mov rdx, [rel ptr_str_raw_buf]
    add rdx, r14
    mov r8, r15
    call mem_copy
    add rsp, 0x28
    pop rax
    mov rcx, [rel ptr_pool_buf]
    lea rdx, [rax + r15]
    mov byte [rcx + rdx], 10
    lea rcx, [rdx + 1]
    mov [rel pool_len], rcx
    mov rcx, rdi
    shl rcx, 5
    add rcx, r13
    mov dword [rcx + 0x00], eax
    mov edx, r15d
    inc edx
    mov dword [rcx + 0x04], edx
    mov dword [rcx + 0x08], r15d
    mov dword [rcx + 0x0C], 0
    mov qword [rcx + 0x10], 0
    mov qword [rcx + 0x18], 0
    mov eax, [rbx + 0x04]
    mov rcx, [rel ptr_slot_to_pool]
    mov dword [rcx + rax*4], edi
    inc qword [rel pool_count]
.scan_next:
    inc rsi
    jmp .scan_loop

; Pass 1b: Rewrite str_slot -> pool_id
.rewrite_refs:
    xor rsi, rsi
    mov r14, [rel ptr_slot_to_pool]
.rw_loop:
    cmp rsi, [rel ir_count]
    jae .fold_pass
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_CALL_PRINT
    je .rw_op0
    cmp eax, IR_STORE_STR
    je .rw_op0
    jmp .rw_next
.rw_op0:
    mov eax, [rbx + 0x08]
    mov eax, [r14 + rax*4]
    mov qword [rbx + 0x08], rax
.rw_next:
    inc rsi
    jmp .rw_loop

; Pass 2: Straight-line safe constant folding
.fold_pass:
    mov rdi, [rel ptr_opt_is_const]
    xor eax, eax
    mov ecx, LOCAL_META_CAP
    rep stosb

    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
.f_loop:
    cmp rsi, [rel ir_count]
    jae .done_ok
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]

; Clear constant-folding knowledge across function boundaries, labels, calls, params
    cmp eax, IR_LABEL
    je .f_clear
    cmp eax, IR_FN_BEGIN
    je .f_clear
    cmp eax, IR_CALL
    je .f_clear
    cmp eax, IR_PARAM
    je .f_clear
    cmp eax, IR_LOAD_CONST
    je .f_lc
    cmp eax, IR_BINOP
    je .f_bin
    jmp .f_next

.f_clear:
    mov rdi, [rel ptr_opt_is_const]
    xor eax, eax
    mov ecx, LOCAL_META_CAP
    rep stosb
    jmp .f_next

.f_lc:
    mov eax, [rbx + 0x04]               ; dst tmp
    mov rcx, [rel ptr_opt_is_const]
    mov byte [rcx + rax], 1
    mov rcx, [rel ptr_opt_const_val]
    mov rdx, [rbx + 0x10]
    mov [rcx + rax*8], rdx
    jmp .f_next

.f_bin:
    mov r14, [rbx + 0x08]
    mov r15d, r14d                      ; operand_ty
    shr r14, 32                         ; op (BIN_*)
    mov rcx, [rbx + 0x10]
    mov edx, ecx                        ; rhs_tmp
    shr rcx, 32                         ; lhs_tmp
    mov rax, [rel ptr_opt_is_const]
    cmp byte [rax + rcx], 0
    je .f_next
    cmp byte [rax + rdx], 0
    je .f_next
    mov rax, [rel ptr_opt_const_val]
    mov rcx, [rax + rcx*8]              ; lhs_val
    mov rdx, [rax + rdx*8]              ; rhs_val
    call opt_try_fold_bin
    test eax, eax
    jz .f_next
    ; Replace IR_BINOP with IR_LOAD_CONST(dst, res_ty, folded_val)
    mov eax, r15d                       ; operand_ty
    cmp r14d, BIN_EQ
    jb .res_ty_ok
    mov eax, TY_BOOL                    ; comparison yields bool
.res_ty_ok:
    mov dword [rbx + 0x00], IR_LOAD_CONST
    mov qword [rbx + 0x08], rax
    mov qword [rbx + 0x10], r8
    mov qword [rbx + 0x18], 2           ; folded flag
    mov ecx, [rbx + 0x04]               ; dst tmp
    mov rdx, [rel ptr_opt_is_const]
    mov byte [rdx + rcx], 1
    mov rdx, [rel ptr_opt_const_val]
    mov [rdx + rcx*8], r8
    inc qword [rel opt_fold_count]

.f_next:
    inc rsi
    jmp .f_loop

.done_ok:
    mov eax, 1
    jmp .ret
.ovf_meta:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_pool_meta_ovf]
    call diag_err
    xor eax, eax
    jmp .ret
.ovf_pool:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_pool_ovf]
    call diag_err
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

section .rdata
    msg_pool_meta_ovf: db "string pool metadata capacity exceeded", 0
    msg_pool_ovf:      db "string pool buffer capacity exceeded", 0
