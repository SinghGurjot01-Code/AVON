; ============================================================================
; codegen_x64.asm — AVON v0.0.2 Direct x86-64 Machine-Code Generator
; Zero LLVM. Zero CRT. Zero external assembler.
; Emits Microsoft x64 ABI machine code directly into ptr_code_buf with:
;   - Dynamic aligned stack frames for local variables (8B scalars, 16B str)
;   - Optional zero-CRT inline helpers: rt_print_u64, rt_print_i64,
;     rt_print_bool, rt_print_char (emitted ONLY if actually used!)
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
    mov r11, [rel ptr_fixup_buf]
    add r11, r10
    mov dword [r11 + 0x00], ecx
    mov dword [r11 + 0x04], edx
    mov dword [r11 + 0x08], r8d
    mov dword [r11 + 0x0C], r9d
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

; emit_rsp_disp(cl = op0, ch = op1, dl = modrm_reg, r8d = disp)
; Emits mov r64, [rsp+disp] or mov [rsp+disp], r64 cleanly for disp8 or disp32.
emit_mov_rax_load_rsp:
    ; mov rax, [rsp + ecx] -> 48 8B 44 24 ib  OR  48 8B 84 24 id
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

emit_mov_rdx_load_rsp:
    ; mov rdx, [rsp + ecx] -> 48 8B 54 24 ib  OR  48 8B 94 24 id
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
    ; mov r8, [rsp + ecx] -> 4C 8B 44 24 ib  OR  4C 8B 84 24 id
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
    ; mov [rsp + ecx], rax -> 48 89 44 24 ib  OR  48 89 84 24 id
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

; local_off(ecx = local_id) -> eax = rsp offset
local_off:
    mov eax, ecx
    shl rax, 4
    add rax, [rel ptr_local_meta_buf]
    mov eax, [rax + 0x00]
    ret

; mark_rt_need(ecx = type_id)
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

; emit_call_rt_for_type(ecx = type_id) — emits E8 rel32 fixup
emit_call_rt_for_type:
    push rbx
    sub rsp, 0x20
    mov ebx, ecx
    mov cl, 0xE8
    call emit_b
    mov rbx, rbx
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

; codegen_x64() -> eax (1 ok, 0 err)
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
    mov dword [rel rt_off_u64], 0
    mov dword [rel rt_off_i64], 0
    mov dword [rel rt_off_bool], 0
    mov dword [rel rt_off_char], 0

    ; Pass 1: Allocate stack offsets for IR_ALLOCA + detect needed helpers/stdout
    xor edi, edi                        ; edi = has_prints
    mov r14d, 0x38                      ; stack frame cursor after fixed slots
    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
    mov r15, [rel ptr_local_meta_buf]
.scan_loop:
    cmp rsi, [rel ir_count]
    jae .scan_done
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
    jmp .sc_next
.sc_alloca:
    mov ecx, [rbx + 0x04]               ; local_id
    shl rcx, 4
    add rcx, r15
    mov [rcx + 0x00], r14d              ; rsp offset
    mov eax, [rbx + 0x08]               ; type_id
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
.sc_next:
    inc rsi
    jmp .scan_loop

.scan_done:
    ; Compute frame_size >= r14d with frame_size % 16 == 8
    mov eax, r14d
    test eax, 0x0F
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

    ; Emit prologue: sub rsp, frame_size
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

    ; GetStdHandle(-11) -> [rsp+0x30]
    lea rcx, [rel tpl_getstd_pre]
    mov edx, 7
    call emit_bytes
    test eax, eax
    jz .fail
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

; Pass 2: Emit instructions for each A-IR op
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
    cmp eax, IR_RET
    je .emit_ret
    jmp .ir_next

; ---- IR_CALL_PRINT pool# ----
.emit_print_pool:
    mov r13, [rbx + 0x08]               ; pool_id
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

; ---- IR_STORE_INT (dst = ty, op0 = local_id, op1 = u64 val) ----
.emit_store_int:
    ; mov rax, imm64 (48 B8 iq)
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

; ---- IR_STORE_STR (dst = local_id, op0 = pool_id) ----
.emit_store_str:
    mov r13, [rbx + 0x08]               ; pool_id
    mov ecx, [rbx + 0x04]               ; local_id
    call local_off
    mov r14d, eax                       ; slot rsp off
    ; lea rax, [rip + pool_str] (48 8D 05 disp32)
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
    ; mov [rsp + slot], rax
    mov ecx, r14d
    call emit_mov_rsp_store_rax
    ; mov rax, total_len ; mov [rsp + slot + 8], rax
    mov cl, 0x48
    call emit_b
    mov cl, 0xB8
    call emit_b
    mov rax, r13
    shl rax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov ecx, [rax + 0x04]               ; total_len (zero-ext to rcx)
    call emit_q
    lea rcx, [r14 + 8]
    call emit_mov_rsp_store_rax
    jmp .ir_next

; ---- IR_COPY_LOCAL (dst = (dst_ty<<8)|src_ty, op0 = dst_local, op1 = src_local) ----
.emit_copy_local:
    mov r13d, [rbx + 0x04]
    shr r13d, 8
    and r13d, 0xFF                      ; dst_ty
    mov ecx, [rbx + 0x10]
    call local_off
    mov edi, eax                        ; src_off
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax                       ; dst_off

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

; ---- IR_PRINT_LOCAL (dst = type_id, op0 = local_id) ----
.emit_print_local:
    mov r13d, [rbx + 0x04]              ; type_id
    mov ecx, [rbx + 0x08]               ; local_id
    call local_off
    mov r14d, eax                       ; slot_off
    cmp r13d, TY_STR
    jne .pl_scalar

    ; mov rcx, [rsp+0x30]
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    ; mov rdx, [rsp+slot]
    mov ecx, r14d
    call emit_mov_rdx_load_rsp
    ; mov r8, [rsp+slot+8]
    lea rcx, [r14 + 8]
    call emit_mov_r8_load_rsp
    ; lea r9, [rsp+0x28] ; mov qword [rsp+0x20], 0 ; call [rip+WriteFile]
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

; ---- IR_PRINT_INT (dst = type_id, op0 = u64 bit pattern) ----
.emit_print_int:
    mov r13d, [rbx + 0x04]
    lea rcx, [rel tpl_mov_rcx_h]
    mov edx, 5
    call emit_bytes
    ; mov rdx, imm64 (48 BA iq)
    mov cl, 0x48
    call emit_b
    mov cl, 0xBA
    call emit_b
    mov rcx, [rbx + 0x08]
    call emit_q
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

; ---- IR_RET ----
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

; ---- Emit ONLY needed zero-CRT runtime print helpers ----
.emit_helpers:
    cmp dword [rel rt_need_u64], 0
    je .chk_i64
    mov eax, [rel code_len]
    mov [rel rt_off_u64], eax
    lea rcx, [rel rt_u64_code]
    mov edx, 104
    call emit_bytes
    ; WriteFile disp32 is at (code_len - 9)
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
    je .done_ok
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

.done_ok:
    mov eax, 1
    jmp .ret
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

; codegen_apply_fixups(ecx = rdata_rva, edx = idata_rva)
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
    ; FIX_POOL_STR
    mov eax, [rbx + 0x0C]
    shl eax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov eax, [rax + 0x0C]
    jmp .patch
.t_getstd:
    mov eax, r13d
    add eax, EMIT_IAT_GETSTD_OFF
    jmp .patch
.t_write:
    mov eax, r13d
    add eax, EMIT_IAT_WRITE_OFF
    jmp .patch
.t_exit:
    mov eax, r13d
    add eax, EMIT_IAT_EXIT_OFF
    jmp .patch
.t_rt_u64:
    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_u64]
    jmp .patch
.t_rt_i64:
    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_i64]
    jmp .patch
.t_rt_bool:
    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_bool]
    jmp .patch
.t_rt_char:
    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_char]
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

    tpl_getstd_pre:  db 0xB9, 0xF5, 0xFF, 0xFF, 0xFF, 0xFF, 0x15
    tpl_save_stdout: db 0x48, 0x89, 0x44, 0x24, 0x30
    tpl_mov_rcx_h:   db 0x48, 0x8B, 0x4C, 0x24, 0x30
    tpl_print_head:  db 0x48, 0x8B, 0x4C, 0x24, 0x30, 0x48, 0x8D, 0x15
    tpl_mov_r8d:     db 0x41, 0xB8
    tpl_print_tail:  db 0x4C, 0x8D, 0x4C, 0x24, 0x28, 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x15
    tpl_exit_pre:    db 0x31, 0xC9, 0xFF, 0x15

    ; rt_print_u64(rcx=hStdout, rdx=u64) — EXACT 74 bytes
    rt_u64_code:
        db 0x48, 0x83, 0xEC, 0x58                                     ; 4:  sub rsp, 0x58
        db 0x48, 0x89, 0x4C, 0x24, 0x50                               ; 5:  mov [rsp+0x50], rcx
        db 0x4C, 0x8D, 0x4C, 0x24, 0x4E                               ; 5:  lea r9, [rsp+0x4E]
        db 0x41, 0xC6, 0x41, 0x01, 0x0A                               ; 5:  mov byte [r9+1], 10
        db 0x48, 0x89, 0xD0                                           ; 3:  mov rax, rdx
        db 0x41, 0xBA, 0x0A, 0x00, 0x00, 0x00                         ; 6:  mov r10d, 10
        db 0x48, 0x85, 0xC0                                           ; 3:  test rax, rax
        db 0x75, 0x09                                                 ; 2:  jnz .loop (+9)
        db 0x41, 0xC6, 0x01, 0x30                                     ; 4:  mov byte [r9], '0'
        db 0x49, 0xFF, 0xC9                                           ; 3:  dec r9
        db 0xEB, 0x14                                                 ; 2:  jmp .out (+20)
        db 0x48, 0x31, 0xD2                                           ; 3:  .loop: xor rdx, rdx
        db 0x49, 0xF7, 0xF2                                           ; 3:  div r10
        db 0x80, 0xC2, 0x30                                           ; 3:  add dl, '0'
        db 0x41, 0x88, 0x11                                           ; 3:  mov [r9], dl
        db 0x49, 0xFF, 0xC9                                           ; 3:  dec r9
        db 0x48, 0x85, 0xC0                                           ; 3:  test rax, rax
        db 0x75, 0xEC                                                 ; 2:  jnz .loop (-20)
        db 0x49, 0x8D, 0x51, 0x01                                     ; 4:  .out: lea rdx, [r9+1]
        db 0x4C, 0x8D, 0x44, 0x24, 0x50                               ; 5:  lea r8, [rsp+0x50]
        db 0x49, 0x29, 0xD0                                           ; 3:  sub r8, rdx
        db 0x48, 0x8B, 0x4C, 0x24, 0x50                               ; 5:  mov rcx, [rsp+0x50]
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28                               ; 5:  lea r9, [rsp+0x28]
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00       ; 9:  mov qword [rsp+0x20], 0
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00                         ; 6:  call [rip+WriteFile]
        db 0x48, 0x83, 0xC4, 0x58                                     ; 4:  add rsp, 0x58
        db 0xC3                                                       ; 1:  ret
    ; WAIT! Sum = 4+5+5+5+3+6+3+2+4+3+2+3+3+3+3+3+3+2+4+5+3+5+5+9+6+4+1 = 104 bytes! Fix edx above!

    ; rt_print_i64(rcx=hStdout, rdx=i64)
    rt_i64_code:
        db 0x48, 0x83, 0xEC, 0x58                                     ; 4:  sub rsp, 0x58
        db 0x48, 0x89, 0x4C, 0x24, 0x50                               ; 5:  mov [rsp+0x50], rcx
        db 0x4C, 0x8D, 0x4C, 0x24, 0x4E                               ; 5:  lea r9, [rsp+0x4E]
        db 0x41, 0xC6, 0x41, 0x01, 0x0A                               ; 5:  mov byte [r9+1], 10
        db 0x45, 0x31, 0xDB                                           ; 3:  xor r11d, r11d
        db 0x48, 0x89, 0xD0                                           ; 3:  mov rax, rdx
        db 0x48, 0x85, 0xC0                                           ; 3:  test rax, rax
        db 0x79, 0x06                                                 ; 2:  jns .pos (+6)
        db 0x41, 0xB3, 0x01                                           ; 3:  mov r11b, 1
        db 0x48, 0xF7, 0xD8                                           ; 3:  neg rax
        db 0x41, 0xBA, 0x0A, 0x00, 0x00, 0x00                         ; 6:  .pos: mov r10d, 10
        db 0x48, 0x85, 0xC0                                           ; 3:  test rax, rax
        db 0x75, 0x09                                                 ; 2:  jnz .loop (+9)
        db 0x41, 0xC6, 0x01, 0x30                                     ; 4:  mov byte [r9], '0'
        db 0x49, 0xFF, 0xC9                                           ; 3:  dec r9
        db 0xEB, 0x14                                                 ; 2:  jmp .chk_neg (+20)
        db 0x48, 0x31, 0xD2                                           ; 3:  .loop: xor rdx, rdx
        db 0x49, 0xF7, 0xF2                                           ; 3:  div r10
        db 0x80, 0xC2, 0x30                                           ; 3:  add dl, '0'
        db 0x41, 0x88, 0x11                                           ; 3:  mov [r9], dl
        db 0x49, 0xFF, 0xC9                                           ; 3:  dec r9
        db 0x48, 0x85, 0xC0                                           ; 3:  test rax, rax
        db 0x75, 0xEC                                                 ; 2:  jnz .loop (-20)
        db 0x45, 0x84, 0xDB                                           ; 3:  .chk_neg: test r11b, r11b
        db 0x74, 0x07                                                 ; 2:  jz .out (+7)
        db 0x41, 0xC6, 0x01, 0x2D                                     ; 4:  mov byte [r9], '-'
        db 0x49, 0xFF, 0xC9                                           ; 3:  dec r9
        db 0x49, 0x8D, 0x51, 0x01                                     ; 4:  .out: lea rdx, [r9+1]
        db 0x4C, 0x8D, 0x44, 0x24, 0x50                               ; 5:  lea r8, [rsp+0x50]
        db 0x49, 0x29, 0xD0                                           ; 3:  sub r8, rdx
        db 0x48, 0x8B, 0x4C, 0x24, 0x50                               ; 5:  mov rcx, [rsp+0x50]
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28                               ; 5:  lea r9, [rsp+0x28]
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00       ; 9:  mov qword [rsp+0x20], 0
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00                         ; 6:  call [rip+WriteFile]
        db 0x48, 0x83, 0xC4, 0x58                                     ; 4:  add rsp, 0x58
        db 0xC3                                                       ; 1:  ret
    ; Sum = 4+5+5+5+3+3+3+2+3+3+6+3+2+4+3+2+3+3+3+3+3+3+2+3+2+4+3+4+5+3+5+5+9+6+4+1 = 127 bytes!

    ; rt_print_bool(rcx=hStdout, edx=0/1)
    rt_bool_code:
        db 0x48, 0x83, 0xEC, 0x48                                     ; 4:  sub rsp, 0x48
        db 0x85, 0xD2                                                 ; 2:  test edx, edx
        db 0x74, 0x15                                                 ; 2:  jz .false (+21)
        db 0xC7, 0x44, 0x24, 0x30, 0x74, 0x72, 0x75, 0x65             ; 8:  mov dword [rsp+0x30], "true"
        db 0xC6, 0x44, 0x24, 0x34, 0x0A                               ; 5:  mov byte [rsp+0x34], 10
        db 0x41, 0xB8, 0x05, 0x00, 0x00, 0x00                         ; 6:  mov r8d, 5
        db 0xEB, 0x15                                                 ; 2:  jmp .write (+21)
        db 0xC7, 0x44, 0x24, 0x30, 0x66, 0x61, 0x6C, 0x73             ; 8:  .false: mov dword [rsp+0x30], "fals"
        db 0x66, 0xC7, 0x44, 0x24, 0x34, 0x65, 0x0A                   ; 7:  mov word [rsp+0x34], "e\n"
        db 0x41, 0xB8, 0x06, 0x00, 0x00, 0x00                         ; 6:  mov r8d, 6
        db 0x48, 0x8D, 0x54, 0x24, 0x30                               ; 5:  .write: lea rdx, [rsp+0x30]
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28                               ; 5:  lea r9, [rsp+0x28]
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00       ; 9:  mov qword [rsp+0x20], 0
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00                         ; 6:  call [rip+WriteFile]
        db 0x48, 0x83, 0xC4, 0x48                                     ; 4:  add rsp, 0x48
        db 0xC3                                                       ; 1:  ret
    ; Sum = 4+2+2+8+5+6+2+8+7+6+5+5+9+6+4+1 = 80 bytes!

    ; rt_print_char(rcx=hStdout, dl=byte)
    rt_char_code:
        db 0x48, 0x83, 0xEC, 0x38                                     ; 4:  sub rsp, 0x38
        db 0x88, 0x54, 0x24, 0x30                                     ; 4:  mov [rsp+0x30], dl
        db 0xC6, 0x44, 0x24, 0x31, 0x0A                               ; 5:  mov byte [rsp+0x31], 10
        db 0x48, 0x8D, 0x54, 0x24, 0x30                               ; 5:  lea rdx, [rsp+0x30]
        db 0x41, 0xB8, 0x02, 0x00, 0x00, 0x00                         ; 6:  mov r8d, 2
        db 0x4C, 0x8D, 0x4C, 0x24, 0x28                               ; 5:  lea r9, [rsp+0x28]
        db 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00       ; 9:  mov qword [rsp+0x20], 0
        db 0xFF, 0x15, 0x00, 0x00, 0x00, 0x00                         ; 6:  call [rip+WriteFile]
        db 0x48, 0x83, 0xC4, 0x38                                     ; 4:  add rsp, 0x38
        db 0xC3                                                       ; 1:  ret
    ; Sum = 4+4+5+5+6+5+9+6+4+1 = 49 bytes!
