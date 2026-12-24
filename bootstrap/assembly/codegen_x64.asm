; ============================================================================
; codegen_x64.asm — AVON v0.0.3 Direct x86-64 Machine-Code Generator
; Zero LLVM. Zero CRT. Zero external assembler.
; Features:
;   - Dynamic aligned stack frames for locals + expression temporaries
;   - Exact-width checked arithmetic (+ - * / % unary -) with traps exiting 101
;   - Short-circuit && / || via IR_LABEL / IR_JMP / IR_JZ / IR_JNZ
;   - Comparisons (== != < <= > >=), explicit casts (as)
;   - On-demand zero-CRT inline printers & panic handlers (hello.exe stays 2 KiB!)
; ============================================================================

section .text

emit_b:
    mov rax, [rel code_len]
    cmp rax, CODE_BUF_CAP
    jae .ovf
    mov r10, [rel ptr_code_buf]
    mov [r10 + rax], cl
    inc rax
    mov [rel code_len], rax
    mov eax, 1
    ret
.ovf:
    sub rsp, 0x28
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_code_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

emit_d:
    mov rax, [rel code_len]
    lea r10, [rax + 4]
    cmp r10, CODE_BUF_CAP
    ja .ovf
    mov r11, [rel ptr_code_buf]
    mov dword [r11 + rax], ecx
    mov [rel code_len], r10
    mov eax, 1
    ret
.ovf:
    sub rsp, 0x28
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_code_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

emit_q:
    mov rax, [rel code_len]
    lea r10, [rax + 8]
    cmp r10, CODE_BUF_CAP
    ja .ovf
    mov r11, [rel ptr_code_buf]
    mov qword [r11 + rax], rcx
    mov [rel code_len], r10
    mov eax, 1
    ret
.ovf:
    sub rsp, 0x28
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_code_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

emit_bytes:
    push rbx
    sub rsp, 0x20
    mov rax, [rel code_len]
    mov ebx, edx
    lea r10, [rax + rbx]
    cmp r10, CODE_BUF_CAP
    ja .ovf
    mov rdx, rcx
    mov rcx, [rel ptr_code_buf]
    add rcx, rax
    mov r8, rbx
    call mem_copy
    mov rax, [rel code_len]
    add rax, rbx
    mov [rel code_len], rax
    mov eax, 1
    add rsp, 0x20
    pop rbx
    ret
.ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_code_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x20
    pop rbx
    ret

add_fixup:
    mov rax, [rel fixup_count]
    cmp rax, FIXUP_CAP
    jae .ovf
    mov r10, rax
    shl r10, 4
    add r10, [rel ptr_fixup_buf]
    mov dword [r10 + 0x00], ecx
    mov dword [r10 + 0x04], edx
    mov dword [r10 + 0x08], r8d
    mov dword [r10 + 0x0C], r9d
    inc rax
    mov [rel fixup_count], rax
    mov eax, 1
    ret
.ovf:
    sub rsp, 0x28
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_fix_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

; emit_jcc_rel32(cl = 0x80..0x8F, edx = target_kind, r8d = target_idx)
emit_jcc_rel32:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    mov r12d, edx
    mov r13d, r8d
    push rcx
    sub rsp, 0x28
    mov cl, 0x0F
    call emit_b
    add rsp, 0x28
    pop rcx
    call emit_b
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, r12d
    mov r9d, r13d
    call add_fixup
    add rsp, 0x20
    pop r13
    pop r12
    pop rbx
    ret

; emit_jmp_rel32(ecx = target_kind, edx = target_idx)
emit_jmp_rel32:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    mov r12d, ecx
    mov r13d, edx
    mov cl, 0xE9
    call emit_b
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, r12d
    mov r9d, r13d
    call add_fixup
    add rsp, 0x20
    pop r13
    pop r12
    pop rbx
    ret

; emit_mov_reg_load_rsp(ecx = off, dl = modrm_reg_byte, dh = rex_byte)
emit_mov_rax_load_rsp:
    sub rsp, 0x28
    push rcx
    mov cl, 0x48
    call emit_b
    mov cl, 0x8B
    call emit_b
    pop rcx
    cmp ecx, 127
    ja .d32
    push rcx
    mov cl, 0x44
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_b
    add rsp, 0x28
    ret
.d32:
    push rcx
    mov cl, 0x84
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_d
    add rsp, 0x28
    ret

emit_mov_rcx_load_rsp:
    sub rsp, 0x28
    push rcx
    mov cl, 0x48
    call emit_b
    mov cl, 0x8B
    call emit_b
    pop rcx
    cmp ecx, 127
    ja .d32
    push rcx
    mov cl, 0x4C
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_b
    add rsp, 0x28
    ret
.d32:
    push rcx
    mov cl, 0x8C
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_d
    add rsp, 0x28
    ret

emit_mov_rdx_load_rsp:
    sub rsp, 0x28
    push rcx
    mov cl, 0x48
    call emit_b
    mov cl, 0x8B
    call emit_b
    pop rcx
    cmp ecx, 127
    ja .d32
    push rcx
    mov cl, 0x54
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_b
    add rsp, 0x28
    ret
.d32:
    push rcx
    mov cl, 0x94
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_d
    add rsp, 0x28
    ret

emit_mov_r8_load_rsp:
    sub rsp, 0x28
    push rcx
    mov cl, 0x4C
    call emit_b
    mov cl, 0x8B
    call emit_b
    pop rcx
    cmp ecx, 127
    ja .d32
    push rcx
    mov cl, 0x44
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_b
    add rsp, 0x28
    ret
.d32:
    push rcx
    mov cl, 0x84
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_d
    add rsp, 0x28
    ret

emit_mov_rsp_store_rax:
    sub rsp, 0x28
    push rcx
    mov cl, 0x48
    call emit_b
    mov cl, 0x89
    call emit_b
    pop rcx
    cmp ecx, 127
    ja .d32
    push rcx
    mov cl, 0x44
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_b
    add rsp, 0x28
    ret
.d32:
    push rcx
    mov cl, 0x84
    call emit_b
    mov cl, 0x24
    call emit_b
    pop rcx
    call emit_d
    add rsp, 0x28
    ret

local_off:
    mov eax, ecx
    shl rax, 4
    add rax, [rel ptr_local_meta_buf]
    mov eax, [rax + 0x00]
    ret

; emit_ext_rax(ecx = type_id) — canonicalizes rax width (sign- or zero-extend)
emit_ext_rax:
    sub rsp, 0x28
    cmp ecx, TY_I8
    je .i8
    cmp ecx, TY_I16
    je .i16
    cmp ecx, TY_I32
    je .i32
    cmp ecx, TY_U8
    je .u8
    cmp ecx, TY_U16
    je .u16
    cmp ecx, TY_U32
    je .u32
    cmp ecx, TY_BOOL
    je .b
    jmp .done
.i8:  lea rcx, [rel seq_sx_i8]
    mov edx, 4
    call emit_bytes
    jmp .done
.i16: lea rcx, [rel seq_sx_i16]
    mov edx, 4
    call emit_bytes
    jmp .done
.i32: lea rcx, [rel seq_sx_i32]
    mov edx, 3
    call emit_bytes
    jmp .done
.u8:  lea rcx, [rel seq_zx_u8]
    mov edx, 4
    call emit_bytes
    jmp .done
.u16: lea rcx, [rel seq_zx_u16]
    mov edx, 4
    call emit_bytes
    jmp .done
.u32: lea rcx, [rel seq_zx_u32]
    mov edx, 2
    call emit_bytes
    jmp .done
.b:   lea rcx, [rel seq_norm_bool]
    mov edx, 9
    call emit_bytes
.done:
    add rsp, 0x28
    ret

; emit_int_min_check(ecx = type_id) — jumps to FIX_CODE_TRAP_OVF if rax == INT_MIN(ty)
emit_int_min_check:
    push rbx
    sub rsp, 0x20
    mov ebx, ecx
    ; mov rdx, INT_MIN(ty) (48 BA imm64)
    mov cl, 0x48
    call emit_b
    mov cl, 0xBA
    call emit_b
    cmp ebx, TY_I8
    je .m8
    cmp ebx, TY_I16
    je .m16
    cmp ebx, TY_I32
    je .m32
    mov rcx, 0x8000000000000000
    jmp .cmp
.m8:  mov rcx, -128
    jmp .cmp
.m16: mov rcx, -32768
    jmp .cmp
.m32: mov rcx, -2147483648
.cmp:
    call emit_q
    ; cmp rax, rdx (48 39 D0)
    lea rcx, [rel seq_cmp_rax_rdx]
    mov edx, 3
    call emit_bytes
    ; je trap_ovf
    mov cl, 0x84
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    add rsp, 0x20
    pop rbx
    ret

mark_rt_need:
    cmp ecx, TY_BOOL
    je .b
    cmp ecx, TY_CHAR
    je .c
    cmp ecx, TY_U8
    jb .signed
    cmp ecx, TY_USIZE
    jbe .unsigned
.signed:
    mov dword [rel rt_need_i64], 1
    ret
.unsigned:
    mov dword [rel rt_need_u64], 1
    ret
.b: mov dword [rel rt_need_bool], 1
    ret
.c: mov dword [rel rt_need_char], 1
    ret

emit_call_rt_for_type:
    push rbx
    sub rsp, 0x20
    mov ebx, ecx
    mov cl, 0xE8
    call emit_b
    cmp ebx, TY_BOOL
    je .fb
    cmp ebx, TY_CHAR
    je .fc
    cmp ebx, TY_U8
    jb .fi
    cmp ebx, TY_USIZE
    jbe .fu
.fi: mov r8d, FIX_CODE_RT_I64
    jmp .fix
.fu: mov r8d, FIX_CODE_RT_U64
    jmp .fix
.fb: mov r8d, FIX_CODE_RT_BOOL
    jmp .fix
.fc: mov r8d, FIX_CODE_RT_CHAR
.fix:
    mov rbx, [rel code_len]
    push r8
    sub rsp, 0x28
    xor ecx, ecx
    call emit_d
    add rsp, 0x28
    pop r8
    mov ecx, ebx
    lea rdx, [rbx + 4]
    xor r9d, r9d
    call add_fixup
    add rsp, 0x20
    pop rbx
    ret

; append_raw_pool_msg(rcx = cstr, edx = len) -> eax = pool_off
append_raw_pool_msg:
    push rbx
    sub rsp, 0x20
    mov rax, [rel pool_len]
    mov ebx, eax
    push rdx
    sub rsp, 0x28
    mov r8d, edx
    mov rdx, rcx
    mov rcx, [rel ptr_pool_buf]
    add rcx, rax
    call mem_copy
    add rsp, 0x28
    pop rdx
    add rdx, rbx
    mov [rel pool_len], rdx
    mov eax, ebx
    add rsp, 0x20
    pop rbx
    ret

codegen_x64:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20

    mov qword [rel code_len], 0
    mov qword [rel fixup_count], 0
    mov dword [rel rt_need_u64], 0
    mov dword [rel rt_need_i64], 0
    mov dword [rel rt_need_bool], 0
    mov dword [rel rt_need_char], 0
    mov dword [rel rt_need_trap_ovf], 0
    mov dword [rel rt_need_trap_div0], 0
    mov dword [rel rt_off_u64], 0
    mov dword [rel rt_off_i64], 0
    mov dword [rel rt_off_bool], 0
    mov dword [rel rt_off_char], 0
    mov dword [rel rt_off_trap_ovf], 0
    mov dword [rel rt_off_trap_div0], 0

    ; Pass 1: Allocate stack slots for locals AND expression temps
    xor edi, edi
    mov r14d, 0x38
    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
    mov r15, [rel ptr_local_meta_buf]
.scan_loop:
    cmp rsi, [rel ir_count]
    jae .alloc_temps
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_ALLOCA
    je .sc_alloca
    cmp eax, IR_CALL_PRINT
    je .sc_print
    cmp eax, IR_PRINT_LOCAL
    je .sc_ploc
    cmp eax, IR_PRINT_INT
    je .sc_pint
    cmp eax, IR_PRINT_TMP
    je .sc_pint
    cmp eax, IR_BINOP
    je .sc_bin
    cmp eax, IR_UNOP
    je .sc_un
    jmp .sc_next
.sc_alloca:
    mov ecx, [rbx + 0x04]
    shl rcx, 4
    add rcx, r15
    mov [rcx + 0x00], r14d
    mov eax, [rbx + 0x08]
    mov [rcx + 0x04], eax
    cmp eax, TY_STR
    jne .sc_scalar
    add r14d, 16
    jmp .sc_next
.sc_scalar:
    add r14d, 8
    jmp .sc_next
.sc_print:
    mov edi, 1
    jmp .sc_next
.sc_ploc:
    mov edi, 1
    mov ecx, [rbx + 0x04]
    cmp ecx, TY_STR
    je .sc_next
    call mark_rt_need
    jmp .sc_next
.sc_pint:
    mov edi, 1
    mov ecx, [rbx + 0x04]
    call mark_rt_need
    jmp .sc_next
.sc_bin:
    mov rax, [rbx + 0x08]
    shr rax, 32
    cmp eax, BIN_ADD
    je .sc_need_ovf
    cmp eax, BIN_SUB
    je .sc_need_ovf
    cmp eax, BIN_MUL
    je .sc_need_ovf
    cmp eax, BIN_DIV
    je .sc_need_div
    cmp eax, BIN_MOD
    je .sc_need_div
    jmp .sc_next
.sc_need_ovf:
    mov dword [rel rt_need_trap_ovf], 1
    jmp .sc_next
.sc_need_div:
    mov dword [rel rt_need_trap_div0], 1
    mov rax, [rbx + 0x08]
    cmp eax, TY_U8
    jb .sc_need_ovf
    jmp .sc_next
.sc_un:
    mov rax, [rbx + 0x08]
    shr rax, 32
    cmp eax, UN_NEG
    jne .sc_next
    mov dword [rel rt_need_trap_ovf], 1
.sc_next:
    inc rsi
    jmp .scan_loop

.alloc_temps:
    xor rsi, rsi
.tmp_loop:
    cmp rsi, [rel temp_count]
    jae .scan_done
    mov rax, [rel local_count]
    add rax, rsi
    shl rax, 4
    add rax, r15
    mov [rax + 0x00], r14d
    mov dword [rax + 0x04], TY_I64
    add r14d, 8
    inc rsi
    jmp .tmp_loop

.scan_done:
    mov eax, r14d
    cmp eax, 0x38
    je .fs_ok
    mov ecx, r14d
    and ecx, 0x0F
    cmp ecx, 8
    je .fs_ok
    add eax, 15
    and eax, 0xFFFFFFF0
    add eax, 8
.fs_ok:
    mov [rel frame_size], rax
    cmp rax, 127
    ja .pro_d32
    mov r13d, eax
    mov cl, 0x48
    call emit_b
    mov cl, 0x83
    call emit_b
    mov cl, 0xEC
    call emit_b
    mov cl, r13b
    call emit_b
    jmp .after_pro
.pro_d32:
    mov r13d, eax
    mov cl, 0x48
    call emit_b
    mov cl, 0x81
    call emit_b
    mov cl, 0xEC
    call emit_b
    mov ecx, r13d
    call emit_d
.after_pro:
    test edi, edi
    jz .emit_ir_loop
    lea rcx, [rel tpl_getstd_pre]
    mov edx, 7
    call emit_bytes
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, FIX_IAT_GETSTDHANDLE
    xor r9d, r9d
    call add_fixup
    lea rcx, [rel tpl_save_stdout]
    mov edx, 5
    call emit_bytes

; Pass 2: Lower A-IR stream -> x86-64 machine code
.emit_ir_loop:
    xor rsi, rsi
.ir_loop:
    cmp rsi, [rel ir_count]
    jae .emit_helpers
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_CALL_PRINT
    je .emit_print_pool
    cmp eax, IR_STORE_INT
    je .emit_store_int
    cmp eax, IR_STORE_STR
    je .emit_store_str
    cmp eax, IR_COPY_LOCAL
    je .emit_copy_local
    cmp eax, IR_PRINT_LOCAL
    je .emit_print_local
    cmp eax, IR_PRINT_INT
    je .emit_print_int
    cmp eax, IR_LOAD_CONST
    je .emit_load_const
    cmp eax, IR_LOAD_LOCAL
    je .emit_load_local
    cmp eax, IR_STORE_TMP
    je .emit_store_tmp
    cmp eax, IR_PRINT_TMP
    je .emit_print_tmp
    cmp eax, IR_BINOP
    je .emit_binop
    cmp eax, IR_UNOP
    je .emit_unop
    cmp eax, IR_CAST
    je .emit_cast
    cmp eax, IR_LABEL
    je .emit_label
    cmp eax, IR_JMP
    je .emit_jmp
    cmp eax, IR_JZ
    je .emit_jz
    cmp eax, IR_JNZ
    je .emit_jnz
    cmp eax, IR_MOV_TMP
    je .emit_mov_tmp
    cmp eax, IR_RET
    je .emit_ret
    jmp .ir_next

.emit_print_pool:
    mov r13, [rbx + 0x08]
    lea rcx, [rel tpl_print_head]
    mov edx, 8
    call emit_bytes
    mov rdi, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, edi
    lea rdx, [rdi + 4]
    mov r8d, FIX_POOL_STR
    mov r9d, r13d
    call add_fixup
    lea rcx, [rel tpl_mov_r8d]
    mov edx, 2
    call emit_bytes
    mov rax, r13
    shl rax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov ecx, [rax + 0x04]
    call emit_d
    lea rcx, [rel tpl_print_tail]
    mov edx, 16
    call emit_bytes
    mov rdi, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, edi
    lea rdx, [rdi + 4]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup
    jmp .ir_next

.emit_store_int:
    mov cl, 0x48
    call emit_b
    mov cl, 0xB8
    call emit_b
    mov rcx, [rbx + 0x10]
    call emit_q
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_store_str:
    mov r13, [rbx + 0x08]
    mov ecx, [rbx + 0x04]
    call local_off
    mov r14d, eax
    mov cl, 0x48
    call emit_b
    mov cl, 0x8D
    call emit_b
    mov cl, 0x05
    call emit_b
    mov rdi, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, edi
    lea rdx, [rdi + 4]
    mov r8d, FIX_POOL_STR
    mov r9d, r13d
    call add_fixup
    mov ecx, r14d
    call emit_mov_rsp_store_rax
    mov cl, 0x48
    call emit_b
    mov cl, 0xB8
    call emit_b
    mov rax, r13
    shl rax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov ecx, [rax + 0x04]
    call emit_q
    lea rcx, [r14 + 8]
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_copy_local:
    mov r13d, [rbx + 0x04]
    shr r13d, 8
    and r13d, 0xFF
    mov ecx, [rbx + 0x10]
    call local_off
    mov edi, eax
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    mov ecx, edi
    call emit_mov_rax_load_rsp
    mov ecx, r14d
    call emit_mov_rsp_store_rax
    cmp r13d, TY_STR
    jne .ir_next
    lea rcx, [rdi + 8]
    call emit_mov_rax_load_rsp
    lea rcx, [r14 + 8]
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_print_local:
    mov r13d, [rbx + 0x04]
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    cmp r13d, TY_STR
    jne .pl_scalar
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    mov ecx, r14d
    call emit_mov_rdx_load_rsp
    lea rcx, [r14 + 8]
    call emit_mov_r8_load_rsp
    lea rcx, [rel tpl_print_tail]
    mov edx, 16
    call emit_bytes
    mov rdi, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, edi
    lea rdx, [rdi + 4]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup
    jmp .ir_next
.pl_scalar:
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    mov ecx, r14d
    call emit_mov_rdx_load_rsp
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

.emit_print_int:
    mov r13d, [rbx + 0x04]
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    mov cl, 0x48
    call emit_b
    mov cl, 0xBA
    call emit_b
    mov rcx, [rbx + 0x08]
    call emit_q
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

.emit_load_const:
    mov cl, 0x48
    call emit_b
    mov cl, 0xB8
    call emit_b
    mov rcx, [rbx + 0x10]
    call emit_q
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_load_local:
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_store_tmp:
    mov ecx, [rbx + 0x10]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_mov_tmp:
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

.emit_print_tmp:
    mov r13d, [rbx + 0x04]
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rdx_load_rsp
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

; ---- IR_BINOP: exact-width checked arithmetic & comparisons ----
.emit_binop:
    mov r14, [rbx + 0x08]
    mov r13d, r14d                      ; operand_ty
    shr r14, 32                         ; op (BIN_*)
    ; Load lhs -> rax, rhs -> rcx
    mov rax, [rbx + 0x10]
    shr rax, 32
    mov ecx, eax
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    mov rax, [rbx + 0x10]
    mov ecx, eax
    call local_off
    mov ecx, eax
    call emit_mov_rcx_load_rsp

    cmp r14d, BIN_ADD
    je .bo_add
    cmp r14d, BIN_SUB
    je .bo_sub
    cmp r14d, BIN_MUL
    je .bo_mul
    cmp r14d, BIN_DIV
    je .bo_div
    cmp r14d, BIN_MOD
    je .bo_mod
    jmp .bo_cmp

.bo_add:
    cmp r13d, TY_I8
    je .add8s
    cmp r13d, TY_I16
    je .add16s
    cmp r13d, TY_I32
    je .add32s
    cmp r13d, TY_U8
    je .add8u
    cmp r13d, TY_U16
    je .add16u
    cmp r13d, TY_U32
    je .add32u
    cmp r13d, TY_U64
    je .add64u
    cmp r13d, TY_USIZE
    je .add64u
    ; i64 / isize
    lea rcx, [rel seq_add64]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store
.add8s:
    lea rcx, [rel seq_add8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.add16s:
    lea rcx, [rel seq_add16]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.add32s:
    lea rcx, [rel seq_add32]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.add8u:
    lea rcx, [rel seq_add8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x82                        ; jc (CF=1)
    jmp .bo_trap_ext
.add16u:
    lea rcx, [rel seq_add16]
    mov edx, 3
    call emit_bytes
    mov cl, 0x82
    jmp .bo_trap_ext
.add32u:
    lea rcx, [rel seq_add32]
    mov edx, 2
    call emit_bytes
    mov cl, 0x82
    jmp .bo_trap_ext
.add64u:
    lea rcx, [rel seq_add64]
    mov edx, 3
    call emit_bytes
    mov cl, 0x82
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store

.bo_sub:
    cmp r13d, TY_I8
    je .sub8s
    cmp r13d, TY_I16
    je .sub16s
    cmp r13d, TY_I32
    je .sub32s
    cmp r13d, TY_U8
    je .sub8u
    cmp r13d, TY_U16
    je .sub16u
    cmp r13d, TY_U32
    je .sub32u
    cmp r13d, TY_U64
    je .sub64u
    cmp r13d, TY_USIZE
    je .sub64u
    lea rcx, [rel seq_sub64]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store
.sub8s:
    lea rcx, [rel seq_sub8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.sub16s:
    lea rcx, [rel seq_sub16]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.sub32s:
    lea rcx, [rel seq_sub32]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.sub8u:
    lea rcx, [rel seq_sub8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x82
    jmp .bo_trap_ext
.sub16u:
    lea rcx, [rel seq_sub16]
    mov edx, 3
    call emit_bytes
    mov cl, 0x82
    jmp .bo_trap_ext
.sub32u:
    lea rcx, [rel seq_sub32]
    mov edx, 2
    call emit_bytes
    mov cl, 0x82
    jmp .bo_trap_ext
.sub64u:
    lea rcx, [rel seq_sub64]
    mov edx, 3
    call emit_bytes
    mov cl, 0x82
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store

.bo_mul:
    cmp r13d, TY_I8
    je .mul8s
    cmp r13d, TY_I16
    je .mul16s
    cmp r13d, TY_I32
    je .mul32s
    cmp r13d, TY_U8
    je .mul8u
    cmp r13d, TY_U16
    je .mul16u
    cmp r13d, TY_U32
    je .mul32u
    cmp r13d, TY_U64
    je .mul64u
    cmp r13d, TY_USIZE
    je .mul64u
    lea rcx, [rel seq_imul64]
    mov edx, 4
    call emit_bytes
    mov cl, 0x80
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store
.mul8s:
    lea rcx, [rel seq_imul8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul16s:
    lea rcx, [rel seq_imul16]
    mov edx, 4
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul32s:
    lea rcx, [rel seq_imul32]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul8u:
    lea rcx, [rel seq_mul8]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul16u:
    lea rcx, [rel seq_mul16]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul32u:
    lea rcx, [rel seq_mul32]
    mov edx, 2
    call emit_bytes
    mov cl, 0x80
    jmp .bo_trap_ext
.mul64u:
    lea rcx, [rel seq_mul64]
    mov edx, 3
    call emit_bytes
    mov cl, 0x80
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    jmp .bo_store

.bo_trap_ext:
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    mov ecx, r13d
    call emit_ext_rax
    jmp .bo_store

.bo_div:
.bo_mod:
    ; Guard: if rcx == 0 -> trap_div0
    lea rcx, [rel seq_test_rcx]
    mov edx, 3
    call emit_bytes
    mov cl, 0x84                        ; jz
    mov edx, FIX_CODE_TRAP_DIV0
    xor r8d, r8d
    call emit_jcc_rel32

    cmp r13d, TY_U8
    jb .div_signed
    cmp r13d, TY_USIZE
    jbe .div_unsigned
.div_signed:
    ; Guard: if rcx == -1 && rax == INT_MIN(r13d) -> trap_ovf
    ; Emit: cmp rcx, -1 (48 83 F9 FF) ; jne +skip ; int_min_check
    ; Use a temp label or simple skip via short jne? Better: emit_jcc_rel32 to a tiny internal skip?
    ; Even cleaner: push/check via label? No, alloc_label isn't safe after pass 1 — wait:
    ; INT_MIN / -1 can emit `cmp rcx, -1; jne +24` — OR just compute exact byte length (19 bytes!):
    ;   mov rdx, imm64 (10) + cmp rax, rdx (3) + je rel32 (6) = 19 bytes (0x13)!
    lea rcx, [rel seq_cmp_rcx_m1_jne]   ; 48 83 F9 FF 75 13 (6 bytes)
    mov edx, 6
    call emit_bytes
    mov ecx, r13d
    call emit_int_min_check
    lea rcx, [rel seq_cqo_idiv]         ; 48 99 48 F7 F9 (5 bytes)
    mov edx, 5
    call emit_bytes
    cmp r14d, BIN_MOD
    jne .div_done
    lea rcx, [rel seq_mov_rax_rdx]      ; 48 89 D0 (3 bytes)
    mov edx, 3
    call emit_bytes
.div_done:
    mov ecx, r13d
    call emit_ext_rax
    jmp .bo_store
.div_unsigned:
    lea rcx, [rel seq_xor_rdx_div]      ; 48 31 D2 48 F7 F1 (6 bytes)
    mov edx, 6
    call emit_bytes
    cmp r14d, BIN_MOD
    jne .bo_store
    lea rcx, [rel seq_mov_rax_rdx]
    mov edx, 3
    call emit_bytes
    jmp .bo_store

.bo_cmp:
    ; cmp rax, rcx (48 39 C8) ; setcc al (0F 9x C0) ; movzx eax, al (0F B6 C0)
    lea rcx, [rel seq_cmp_rax_rcx]
    mov edx, 3
    call emit_bytes
    mov cl, 0x0F
    call emit_b
    ; Choose setcc opcode based on op & signedness
    mov r15d, 0x94                      ; sete
    cmp r14d, BIN_EQ
    je .setcc_go
    mov r15d, 0x95                      ; setne
    cmp r14d, BIN_NEQ
    je .setcc_go
    ; Check unsigned/char vs signed
    cmp r13d, TY_U8
    jb .cmp_signed
    cmp r13d, TY_USIZE
    jbe .cmp_unsigned
    cmp r13d, TY_CHAR
    je .cmp_unsigned
.cmp_signed:
    cmp r14d, BIN_LT
    je .sl
    cmp r14d, BIN_LE
    je .sle
    cmp r14d, BIN_GT
    je .sg
    mov r15d, 0x9D                      ; setge
    jmp .setcc_go
.sl:  mov r15d, 0x9C
    jmp .setcc_go
.sle: mov r15d, 0x9E
    jmp .setcc_go
.sg:  mov r15d, 0x9F
    jmp .setcc_go
.cmp_unsigned:
    cmp r14d, BIN_LT
    je .ul
    cmp r14d, BIN_LE
    je .ule
    cmp r14d, BIN_GT
    je .ug
    mov r15d, 0x93                      ; setae
    jmp .setcc_go
.ul:  mov r15d, 0x92
    jmp .setcc_go
.ule: mov r15d, 0x96
    jmp .setcc_go
.ug:  mov r15d, 0x97
.setcc_go:
    mov cl, r15b
    call emit_b
    lea rcx, [rel seq_setcc_tail]       ; C0 0F B6 C0 (4 bytes)
    mov edx, 4
    call emit_bytes

.bo_store:
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

; ---- IR_UNOP ----
.emit_unop:
    mov r14, [rbx + 0x08]
    mov r13d, r14d                      ; type_id
    shr r14, 32                         ; UN_*
    mov ecx, [rbx + 0x10]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    cmp r14d, UN_NEG
    je .uo_neg
    ; UN_NOT: xor al, 1 (34 01) -> already 0/1
    lea rcx, [rel seq_xor_al_1]
    mov edx, 2
    call emit_bytes
    jmp .uo_store
.uo_neg:
    mov ecx, r13d
    call emit_int_min_check
    lea rcx, [rel seq_neg_rax]
    mov edx, 3
    call emit_bytes
    mov ecx, r13d
    call emit_ext_rax
.uo_store:
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

; ---- IR_CAST ----
.emit_cast:
    mov r14, [rbx + 0x08]
    shr r14, 32                         ; dst_ty
    mov ecx, [rbx + 0x10]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    mov ecx, r14d
    call emit_ext_rax
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_mov_rsp_store_rax
    jmp .ir_next

; ---- Short-circuit labels & jumps ----
.emit_label:
    mov eax, [rbx + 0x04]
    mov rcx, [rel ptr_label_offs]
    mov edx, [rel code_len]
    mov [rcx + rax*4], edx
    jmp .ir_next

.emit_jmp:
    mov ecx, FIX_CODE_LABEL
    mov edx, [rbx + 0x04]
    call emit_jmp_rel32
    jmp .ir_next

.emit_jz:
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    lea rcx, [rel seq_test_rax]
    mov edx, 3
    call emit_bytes
    mov cl, 0x84
    mov edx, FIX_CODE_LABEL
    mov r8d, [rbx + 0x04]
    call emit_jcc_rel32
    jmp .ir_next

.emit_jnz:
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_mov_rax_load_rsp
    lea rcx, [rel seq_test_rax]
    mov edx, 3
    call emit_bytes
    mov cl, 0x85
    mov edx, FIX_CODE_LABEL
    mov r8d, [rbx + 0x04]
    call emit_jcc_rel32
    jmp .ir_next

.emit_ret:
    lea rcx, [rel tpl_exit_pre]
    mov edx, 4
    call emit_bytes
    mov rdi, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, edi
    lea rdx, [rdi + 4]
    mov r8d, FIX_IAT_EXITPROCESS
    xor r9d, r9d
    call add_fixup
    mov cl, 0xCC
    call emit_b

.ir_next:
    inc rsi
    jmp .ir_loop

; ---- Emit ONLY needed zero-CRT runtime helpers & trap stubs ----
.emit_helpers:
    cmp dword [rel rt_need_u64], 0
    je .chk_i64
    mov eax, [rel code_len]
    mov [rel rt_off_u64], eax
    lea rcx, [rel rt_u64_code]
    mov edx, 104
    call emit_bytes
    mov rax, [rel code_len]
    lea rcx, [rax - 9]
    lea rdx, [rax - 5]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup

.chk_i64:
    cmp dword [rel rt_need_i64], 0
    je .chk_bool
    mov eax, [rel code_len]
    mov [rel rt_off_i64], eax
    lea rcx, [rel rt_i64_code]
    mov edx, 130
    call emit_bytes
    mov rax, [rel code_len]
    lea rcx, [rax - 9]
    lea rdx, [rax - 5]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup

.chk_bool:
    cmp dword [rel rt_need_bool], 0
    je .chk_char
    mov eax, [rel code_len]
    mov [rel rt_off_bool], eax
    lea rcx, [rel rt_bool_code]
    mov edx, 80
    call emit_bytes
    mov rax, [rel code_len]
    lea rcx, [rax - 9]
    lea rdx, [rax - 5]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup

.chk_char:
    cmp dword [rel rt_need_char], 0
    je .chk_trap_ovf
    mov eax, [rel code_len]
    mov [rel rt_off_char], eax
    lea rcx, [rel rt_char_code]
    mov edx, 49
    call emit_bytes
    mov rax, [rel code_len]
    lea rcx, [rax - 9]
    lea rdx, [rax - 5]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup

.chk_trap_ovf:
    cmp dword [rel rt_need_trap_ovf], 0
    je .chk_trap_div0
    lea rcx, [rel msg_trap_ovf]
    mov edx, 32
    call append_raw_pool_msg
    mov [rel trap_ovf_pool_off], eax
    mov eax, [rel code_len]
    mov [rel rt_off_trap_ovf], eax
    mov ecx, FIX_POOL_RAW_OVF
    call emit_trap_stub

.chk_trap_div0:
    cmp dword [rel rt_need_trap_div0], 0
    je .done_ok
    lea rcx, [rel msg_trap_div0]
    mov edx, 32
    call append_raw_pool_msg
    mov [rel trap_div0_pool_off], eax
    mov eax, [rel code_len]
    mov [rel rt_off_trap_div0], eax
    mov ecx, FIX_POOL_RAW_DIV0
    call emit_trap_stub

.done_ok:
    mov eax, 1
    jmp .ret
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

; emit_trap_stub(ecx = FIX_POOL_RAW_*)
; Emits: sub rsp, 0x38 ; mov ecx, -12 ; call [GetStdHandle] ; mov rcx, rax ;
;        lea rdx, [rip+msg] ; mov r8d, 32 ; lea r9, [rsp+0x28] ; mov qword [rsp+0x20], 0 ;
;        call [WriteFile] ; mov ecx, 101 ; call [ExitProcess] ; int3
emit_trap_stub:
    push rbx
    push r12
    sub rsp, 0x28
    mov r12d, ecx                       ; FIX_POOL_RAW_*

    lea rcx, [rel tpl_trap_head]        ; 48 83 EC 38 B9 F4 FF FF FF FF 15 (11 bytes)
    mov edx, 11
    call emit_bytes
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, FIX_IAT_GETSTDHANDLE
    xor r9d, r9d
    call add_fixup

    lea rcx, [rel tpl_trap_mid]         ; 48 89 C1 48 8D 15 (6 bytes)
    mov edx, 6
    call emit_bytes
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, r12d
    xor r9d, r9d
    call add_fixup

    lea rcx, [rel tpl_mov_r8d]
    mov edx, 2
    call emit_bytes
    mov ecx, 32
    call emit_d

    lea rcx, [rel tpl_print_tail]
    mov edx, 16
    call emit_bytes
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, FIX_IAT_WRITEFILE
    xor r9d, r9d
    call add_fixup

    lea rcx, [rel tpl_trap_exit]        ; B9 65 00 00 00 FF 15 (7 bytes -> exit 101)
    mov edx, 7
    call emit_bytes
    mov rbx, [rel code_len]
    xor ecx, ecx
    call emit_d
    mov ecx, ebx
    lea rdx, [rbx + 4]
    mov r8d, FIX_IAT_EXITPROCESS
    xor r9d, r9d
    call add_fixup
    mov cl, 0xCC
    call emit_b

    add rsp, 0x28
    pop r12
    pop rbx
    ret

codegen_apply_fixups:
    push rbx
    push rsi
    push r12
    push r13
    push r14
    push r15

    mov r12d, ecx
    mov r13d, edx
    mov r14, [rel ptr_fixup_buf]
    mov r15, [rel ptr_code_buf]

    xor rsi, rsi
.meta_loop:
    cmp rsi, [rel pool_count]
    jae .fix_loop_init
    mov rbx, rsi
    shl rbx, 5
    add rbx, [rel ptr_pool_meta_buf]
    mov eax, [rbx + 0x00]
    add eax, r12d
    mov [rbx + 0x0C], eax
    inc rsi
    jmp .meta_loop

.fix_loop_init:
    xor rsi, rsi
.fix_loop:
    cmp rsi, [rel fixup_count]
    jae .done
    mov rbx, rsi
    shl rbx, 4
    add rbx, r14
    mov eax, [rbx + 0x08]
    cmp eax, FIX_IAT_GETSTDHANDLE
    je .t_getstd
    cmp eax, FIX_IAT_WRITEFILE
    je .t_write
    cmp eax, FIX_IAT_EXITPROCESS
    je .t_exit
    cmp eax, FIX_CODE_RT_U64
    je .t_rt_u64
    cmp eax, FIX_CODE_RT_I64
    je .t_rt_i64
    cmp eax, FIX_CODE_RT_BOOL
    je .t_rt_bool
    cmp eax, FIX_CODE_RT_CHAR
    je .t_rt_char
    cmp eax, FIX_CODE_TRAP_OVF
    je .t_trap_ovf
    cmp eax, FIX_CODE_TRAP_DIV0
    je .t_trap_div0
    cmp eax, FIX_CODE_LABEL
    je .t_label
    cmp eax, FIX_POOL_RAW_OVF
    je .t_raw_ovf
    cmp eax, FIX_POOL_RAW_DIV0
    je .t_raw_div0
    ; FIX_POOL_STR
    mov eax, [rbx + 0x0C]
    shl eax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov eax, [rax + 0x0C]
    jmp .patch
.t_getstd:    mov eax, r13d
    add eax, EMIT_IAT_GETSTD_OFF
    jmp .patch
.t_write:     mov eax, r13d
    add eax, EMIT_IAT_WRITE_OFF
    jmp .patch
.t_exit:      mov eax, r13d
    add eax, EMIT_IAT_EXIT_OFF
    jmp .patch
.t_rt_u64:    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_u64]
    jmp .patch
.t_rt_i64:    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_i64]
    jmp .patch
.t_rt_bool:   mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_bool]
    jmp .patch
.t_rt_char:   mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_char]
    jmp .patch
.t_trap_ovf:  mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_trap_ovf]
    jmp .patch
.t_trap_div0: mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_trap_div0]
    jmp .patch
.t_label:
    mov eax, [rbx + 0x0C]
    mov rcx, [rel ptr_label_offs]
    mov eax, [rcx + rax*4]
    add eax, PE_TEXT_RVA
    jmp .patch
.t_raw_ovf:
    mov eax, r12d
    add eax, [rel trap_ovf_pool_off]
    jmp .patch
.t_raw_div0:
    mov eax, r12d
    add eax, [rel trap_div0_pool_off]
.patch:
    mov ecx, [rbx + 0x04]
    add ecx, PE_TEXT_RVA
    sub eax, ecx
    mov edx, [rbx + 0x00]
    mov dword [r15 + rdx], eax
    inc rsi
    jmp .fix_loop
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

section .rdata
    msg_code_ovf:    db "x86-64 code buffer capacity exceeded", 0
    msg_fix_ovf:     db "fixup table capacity exceeded", 0
    msg_trap_ovf:    db "runtime panic: integer overflow\n"   ; exact 32 bytes
    msg_trap_div0:   db "runtime panic: division by zero\n"   ; exact 32 bytes

    tpl_getstd_pre:  db 0xB9, 0xF5, 0xFF, 0xFF, 0xFF, 0xFF, 0x15
    tpl_save_stdout: db 0x48, 0x89, 0x44, 0x24, 0x30
    tpl_mov_rcx_h:   db 0x48, 0x8B, 0x4C, 0x24, 0x30
    tpl_print_head:  db 0x48, 0x8B, 0x4C, 0x24, 0x30, 0x48, 0x8D, 0x15
    tpl_mov_r8d:     db 0x41, 0xB8
    tpl_print_tail:  db 0x4C, 0x8D, 0x4C, 0x24, 0x28, 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x15
    tpl_exit_pre:    db 0x31, 0xC9, 0xFF, 0x15

    tpl_trap_head:   db 0x48, 0x83, 0xEC, 0x30, 0xB9, 0xF4, 0xFF, 0xFF, 0xFF, 0xFF, 0x15
    tpl_trap_mid:    db 0x48, 0x89, 0xC1, 0x48, 0x8D, 0x15
    tpl_trap_exit:   db 0xB9, 0x65, 0x00, 0x00, 0x00, 0xFF, 0x15

    ; Instruction snippets
    seq_add8:            db 0x00, 0xC8
    seq_add16:           db 0x66, 0x01, 0xC8
    seq_add32:           db 0x01, 0xC8
    seq_add64:           db 0x48, 0x01, 0xC8
    seq_sub8:            db 0x28, 0xC8
    seq_sub16:           db 0x66, 0x29, 0xC8
    seq_sub32:           db 0x29, 0xC8
    seq_sub64:           db 0x48, 0x29, 0xC8
    seq_imul8:           db 0xF6, 0xE9
    seq_imul16:          db 0x66, 0x0F, 0xAF, 0xC1
    seq_imul32:          db 0x0F, 0xAF, 0xC1
    seq_imul64:          db 0x48, 0x0F, 0xAF, 0xC1
    seq_mul8:            db 0xF6, 0xE1
    seq_mul16:           db 0x66, 0xF7, 0xE1
    seq_mul32:           db 0xF7, 0xE1
    seq_mul64:           db 0x48, 0xF7, 0xE1
    seq_test_rcx:        db 0x48, 0x85, 0xC9
    seq_test_rax:        db 0x48, 0x85, 0xC0
    seq_cmp_rcx_m1_jne:  db 0x48, 0x83, 0xF9, 0xFF, 0x75, 0x13
    seq_cmp_rax_rdx:     db 0x48, 0x39, 0xD0
    seq_cmp_rax_rcx:     db 0x48, 0x39, 0xC8
    seq_cqo_idiv:        db 0x48, 0x99, 0x48, 0xF7, 0xF9
    seq_xor_rdx_div:     db 0x48, 0x31, 0xD2, 0x48, 0xF7, 0xF1
    seq_mov_rax_rdx:     db 0x48, 0x89, 0xD0
    seq_setcc_tail:      db 0xC0, 0x0F, 0xB6, 0xC0
    seq_xor_al_1:        db 0x34, 0x01
    seq_neg_rax:         db 0x48, 0xF7, 0xD8
    seq_sx_i8:           db 0x48, 0x0F, 0xBE, 0xC0
    seq_sx_i16:          db 0x48, 0x0F, 0xBF, 0xC0
    seq_sx_i32:          db 0x48, 0x63, 0xC0
    seq_zx_u8:           db 0x48, 0x0F, 0xB6, 0xC0
    seq_zx_u16:          db 0x48, 0x0F, 0xB7, 0xC0
    seq_zx_u32:          db 0x89, 0xC0
    seq_norm_bool:       db 0x48, 0x85, 0xC0, 0x0F, 0x95, 0xC0, 0x0F, 0xB6, 0xC0

    ; rt_print_u64 (104 bytes)
    rt_u64_code:
        db 0x48, 0x83, 0xEC, 0x58
        db 0x48, 0x89, 0x4C, 0x24, 0x50
        db 0x4C, 0x8D, 0x4C, 0x24, 0x4E
        db 0x41, 0xC6, 0x41, 0x01, 0x0A
        db 0x48, 0x89, 0xD0
        db 0x41, 0xBA, 0x0A, 0x00, 0x00, 0x00
        db 0x48, 0x85, 0xC0
        db 0x75, 0x09
        db 0x41, 0xC6, 0x01, 0x30
        db 0x49, 0xFF, 0xC9
        db 0xEB, 0x14
        db 0x48, 0x31, 0xD2
        db 0x49, 0xF7, 0xF2
        db 0x80, 0xC2, 0x30
        db 0x41, 0x88, 0x11
        db 0x49, 0xFF, 0xC9
        db 0x48, 0x85, 0xC0
        db 0x75, 0xEC
        db 0x49, 0x8D, 0x51, 0x01
        db 0x4C, 0x8D, 0x44, 0x24, 0x50
        db 0x49, 0x29, 0xD0
        db 0x48, 0x8B, 0x4C, 0x24, 0x50
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00
        db 0x48, 0x83, 0xC4, 0x58
        db 0xC3

    ; rt_print_i64 (130 bytes)
    rt_i64_code:
        db 0x48, 0x83, 0xEC, 0x58
        db 0x48, 0x89, 0x4C, 0x24, 0x50
        db 0x4C, 0x8D, 0x4C, 0x24, 0x4E
        db 0x41, 0xC6, 0x41, 0x01, 0x0A
        db 0x45, 0x31, 0xDB
        db 0x48, 0x89, 0xD0
        db 0x48, 0x85, 0xC0
        db 0x79, 0x06
        db 0x41, 0xB3, 0x01
        db 0x48, 0xF7, 0xD8
        db 0x41, 0xBA, 0x0A, 0x00, 0x00, 0x00
        db 0x48, 0x85, 0xC0
        db 0x75, 0x09
        db 0x41, 0xC6, 0x01, 0x30
        db 0x49, 0xFF, 0xC9
        db 0xEB, 0x14
        db 0x48, 0x31, 0xD2
        db 0x49, 0xF7, 0xF2
        db 0x80, 0xC2, 0x30
        db 0x41, 0x88, 0x11
        db 0x49, 0xFF, 0xC9
        db 0x48, 0x85, 0xC0
        db 0x75, 0xEC
        db 0x45, 0x84, 0xDB
        db 0x74, 0x07
        db 0x41, 0xC6, 0x01, 0x2D
        db 0x49, 0xFF, 0xC9
        db 0x49, 0x8D, 0x51, 0x01
        db 0x4C, 0x8D, 0x44, 0x24, 0x50
        db 0x49, 0x29, 0xD0
        db 0x48, 0x8B, 0x4C, 0x24, 0x50
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00
        db 0x48, 0x83, 0xC4, 0x58
        db 0xC3

    ; rt_print_bool (80 bytes)
    rt_bool_code:
        db 0x48, 0x83, 0xEC, 0x48
        db 0x85, 0xD2
        db 0x74, 0x15
        db 0xC7, 0x44, 0x24, 0x30, 0x74, 0x72, 0x75, 0x65
        db 0xC6, 0x44, 0x24, 0x34, 0x0A
        db 0x41, 0xB8, 0x05, 0x00, 0x00, 0x00
        db 0xEB, 0x15
        db 0xC7, 0x44, 0x24, 0x30, 0x66, 0x61, 0x6C, 0x73
        db 0x66, 0xC7, 0x44, 0x24, 0x34, 0x65, 0x0A
        db 0x41, 0xB8, 0x06, 0x00, 0x00, 0x00
        db 0x48, 0x8D, 0x54, 0x24, 0x30
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00
        db 0x48, 0x83, 0xC4, 0x48
        db 0xC3

    ; rt_print_char (49 bytes)
    rt_char_code:
        db 0x48, 0x83, 0xEC, 0x38
        db 0x88, 0x54, 0x24, 0x30
        db 0xC6, 0x44, 0x24, 0x31, 0x0A
        db 0x48, 0x8D, 0x54, 0x24, 0x30
        db 0x41, 0xB8, 0x02, 0x00, 0x00, 0x00
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00
        db 0x48, 0x83, 0xC4, 0x38
        db 0xC3
