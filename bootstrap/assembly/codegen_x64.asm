; ============================================================================
; codegen_x64.asm — AVON v0.0.5 Direct x86-64 Machine-Code Generator
; Zero LLVM. Zero CRT. Zero external assembler.
; Features:
;   - Win64 RBP-framed functions (push rbp; mov rbp, rsp; sub rsp, frame_size)
;   - _start stub caches g_h_stdout in .bss once, calls fn_main, ExitProcess(0)
;   - Incoming/outgoing register args (rcx,rdx,r8,r9) & stack args (>=4)
;   - Internal str ABI: pass pointer to {ptr,len} pair, return (rax,rdx)
;   - Exact-width checked arithmetic (+ - * / % unary -) with traps exiting 101
;   - Short-circuit && / || via IR_LABEL / IR_JMP / IR_JZ / IR_JNZ
;   - On-demand zero-CRT inline printers & panic handlers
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

; emit_call_rel32(ecx = target_kind, edx = target_idx)
emit_call_rel32:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    mov r12d, ecx
    mov r13d, edx
    mov cl, 0xE8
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

; emit_rip_fixup_d(ecx = target_kind, edx = target_idx)
emit_rip_fixup_d:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    mov r12d, ecx
    mov r13d, edx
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

; emit_rbp_neg_op(cl = rex, ch = opcode, dl = modrm_reg (0..7), r8d = pos_dist_from_rbp)
; Encodes [rbp - r8d] using disp8 when r8d <= 128, disp32 otherwise.
emit_rbp_neg_op:
    push rbx
    push r12
    push r13
    sub rsp, 0x20
    mov r12d, ecx                       ; cl=rex, ch=opc
    mov r13d, edx                       ; dl=reg field (0..7)
    mov ebx, r8d                        ; dist > 0
    mov cl, r12b
    call emit_b
    mov ecx, r12d
    shr ecx, 8
    call emit_b
    cmp ebx, 128
    ja .d32
    mov ecx, r13d
    shl ecx, 3
    or ecx, 0x45                        ; mod=01, rm=5 (rbp)
    call emit_b
    mov ecx, ebx
    neg ecx
    call emit_b
    jmp .done
.d32:
    mov ecx, r13d
    shl ecx, 3
    or ecx, 0x85                        ; mod=10, rm=5 (rbp)
    call emit_b
    mov ecx, ebx
    neg ecx
    call emit_d
.done:
    add rsp, 0x20
    pop r13
    pop r12
    pop rbx
    ret

; Convenience wrappers (ecx = positive distance d from rbp -> [rbp - d])
emit_load_rax_rbp:
    mov r8d, ecx
    mov ecx, 0x8B48
    xor edx, edx
    jmp emit_rbp_neg_op

emit_load_rcx_rbp:
    mov r8d, ecx
    mov ecx, 0x8B48
    mov edx, 1
    jmp emit_rbp_neg_op

emit_load_rdx_rbp:
    mov r8d, ecx
    mov ecx, 0x8B48
    mov edx, 2
    jmp emit_rbp_neg_op

emit_load_r8_rbp:
    mov r8d, ecx
    mov ecx, 0x8B4C
    xor edx, edx
    jmp emit_rbp_neg_op

emit_load_r9_rbp:
    mov r8d, ecx
    mov ecx, 0x8B4C
    mov edx, 1
    jmp emit_rbp_neg_op

emit_lea_rax_rbp:
    mov r8d, ecx
    mov ecx, 0x8D48
    xor edx, edx
    jmp emit_rbp_neg_op

emit_lea_rcx_rbp:
    mov r8d, ecx
    mov ecx, 0x8D48
    mov edx, 1
    jmp emit_rbp_neg_op

emit_lea_rdx_rbp:
    mov r8d, ecx
    mov ecx, 0x8D48
    mov edx, 2
    jmp emit_rbp_neg_op

emit_lea_r8_rbp:
    mov r8d, ecx
    mov ecx, 0x8D4C
    xor edx, edx
    jmp emit_rbp_neg_op

emit_lea_r9_rbp:
    mov r8d, ecx
    mov ecx, 0x8D4C
    mov edx, 1
    jmp emit_rbp_neg_op

emit_store_rbp_rax:
    mov r8d, ecx
    mov ecx, 0x8948
    xor edx, edx
    jmp emit_rbp_neg_op

emit_store_rbp_rdx:
    mov r8d, ecx
    mov ecx, 0x8948
    mov edx, 2
    jmp emit_rbp_neg_op

emit_store_rbp_r10:
    mov r8d, ecx
    mov ecx, 0x894C
    mov edx, 2
    jmp emit_rbp_neg_op

emit_store_rbp_r11:
    mov r8d, ecx
    mov ecx, 0x894C
    mov edx, 3
    jmp emit_rbp_neg_op

; emit_load_rax_rbp_pos(ecx = positive disp from rbp -> [rbp + disp])
emit_load_rax_rbp_pos:
    push rbx
    sub rsp, 0x20
    mov ebx, ecx
    mov cl, 0x48
    call emit_b
    mov cl, 0x8B
    call emit_b
    cmp ebx, 127
    ja .d32
    mov cl, 0x45
    call emit_b
    mov cl, bl
    call emit_b
    jmp .done
.d32:
    mov cl, 0x85
    call emit_b
    mov ecx, ebx
    call emit_d
.done:
    add rsp, 0x20
    pop rbx
    ret

; emit_store_rsp_pos_rax(ecx = positive disp from rsp -> [rsp + disp])
emit_store_rsp_pos_rax:
    push rbx
    sub rsp, 0x20
    mov ebx, ecx
    mov cl, 0x48
    call emit_b
    mov cl, 0x89
    call emit_b
    cmp ebx, 127
    ja .d32
    mov cl, 0x44
    call emit_b
    mov cl, 0x24
    call emit_b
    mov cl, bl
    call emit_b
    jmp .done
.d32:
    mov cl, 0x84
    call emit_b
    mov cl, 0x24
    call emit_b
    mov ecx, ebx
    call emit_d
.done:
    add rsp, 0x20
    pop rbx
    ret

; emit_load_stdout_rcx() — mov rcx, [rip + g_h_stdout]
emit_load_stdout_rcx:
    sub rsp, 0x28
    lea rcx, [rel tpl_mov_rcx_bss]
    mov edx, 3
    call emit_bytes
    mov ecx, FIX_BSS_STDOUT
    xor edx, edx
    call emit_rip_fixup_d
    add rsp, 0x28
    ret

; emit_print_tail_rbp() — lea r9, [rbp-8]; mov [rsp+0x20], 0; call [WriteFile]
emit_print_tail_rbp:
    sub rsp, 0x28
    lea rcx, [rel tpl_print_tail_rbp]
    mov edx, 15
    call emit_bytes
    mov ecx, FIX_IAT_WRITEFILE
    xor edx, edx
    call emit_rip_fixup_d
    add rsp, 0x28
    ret

; emit_epilogue() — mov rsp, rbp; pop rbp; ret
emit_epilogue:
    lea rcx, [rel tpl_epilogue]
    mov edx, 5
    jmp emit_bytes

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
    lea rcx, [rel seq_cmp_rax_rdx]
    mov edx, 3
    call emit_bytes
    mov cl, 0x84
    mov edx, FIX_CODE_TRAP_OVF
    xor r8d, r8d
    call emit_jcc_rel32
    add rsp, 0x20
    pop rbx
    ret

mark_rt_need:
    cmp ecx, TY_STR
    je .ignore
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
.ignore:
    ret

emit_call_rt_for_type:
    cmp ecx, TY_BOOL
    je .fb
    cmp ecx, TY_CHAR
    je .fc
    cmp ecx, TY_U8
    jb .fi
    cmp ecx, TY_USIZE
    jbe .fu
.fi: mov ecx, FIX_CODE_RT_I64
    xor edx, edx
    jmp emit_call_rel32
.fu: mov ecx, FIX_CODE_RT_U64
    xor edx, edx
    jmp emit_call_rel32
.fb: mov ecx, FIX_CODE_RT_BOOL
    xor edx, edx
    jmp emit_call_rel32
.fc: mov ecx, FIX_CODE_RT_CHAR
    xor edx, edx
    jmp emit_call_rel32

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

; setup_fn_frame(ecx = fn_id, edx = ir_begin_idx) -> r14 = next ir_idx after IR_FN_END (actually returns in eax = frame_size)
setup_fn_frame:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20

    mov r13d, edx                       ; ir_begin_idx
    call fn_ptr
    mov r14, rax                        ; fn entry
    mov r15d, [r14 + 0x24]              ; local_count
    add r15d, [r14 + 0x28]              ; total_slots = local_count + temp_count

    ; Zero type metadata for [0 .. total_slots)
    mov rdi, [rel ptr_local_meta_buf]
    xor eax, eax
    mov ecx, r15d
    shl ecx, 4
    test ecx, ecx
    jz .scan_types
    rep stosb

.scan_types:
    mov r12, [rel ptr_ir_buf]
    mov rdi, [rel ptr_local_meta_buf]
    mov esi, r13d
.st_loop:
    cmp rsi, [rel ir_count]
    jae .assign_offs
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_FN_END
    je .assign_offs
    cmp eax, IR_ALLOCA
    je .st_alloca
    cmp eax, IR_PARAM
    je .st_param
    cmp eax, IR_STORE_STR
    je .st_str
    cmp eax, IR_LOAD_LOCAL
    je .st_ll
    cmp eax, IR_CALL
    je .st_call
    jmp .st_next
.st_alloca:
    mov eax, [rbx + 0x08]
    jmp .st_mark_if_str
.st_param:
    mov eax, [rbx + 0x10]
    jmp .st_mark_if_str
.st_ll:
    mov eax, [rbx + 0x10]
    jmp .st_mark_if_str
.st_call:
    cmp dword [rbx + 0x04], -1
    je .st_next
    mov rax, [rbx + 0x10]
    shr rax, 32                         ; ret_ty
.st_mark_if_str:
    cmp eax, TY_STR
    jne .st_next
.st_str:
    mov eax, [rbx + 0x04]
    shl rax, 4
    mov dword [rdi + rax + 0x04], TY_STR
.st_next:
    inc esi
    jmp .st_loop

.assign_offs:
    ; Reserve [rbp - 8] for WriteFile bytes_written scratch.
    ; Scalars occupy 8B at [rbp - off].
    ; TY_STR occupies 16B: ptr at [rbp - off], len at [rbp - (off - 8)].
    mov r13d, 16
    xor esi, esi
.ao_loop:
    cmp esi, r15d
    jae .ao_done
    mov rax, rsi
    shl rax, 4
    add rax, rdi
    cmp dword [rax + 0x04], TY_STR
    jne .ao_scalar
    lea rcx, [r13 + 8]
    mov [rax + 0x00], ecx
    add r13d, 16
    jmp .ao_next
.ao_scalar:
    mov [rax + 0x00], r13d
    add r13d, 8
.ao_next:
    inc esi
    jmp .ao_loop

.ao_done:
    mov eax, r13d
    sub eax, 8                          ; locals_bytes (includes 8B bytes_written)
    mov ecx, 0x28                       ; min outgoing: 0x20 shadow + 0x08 WriteFile lpOverlapped
    mov edx, [r14 + 0x2C]               ; max_call_args
    cmp edx, 4
    jbe .out_ok
    sub edx, 4
    shl edx, 3
    add edx, 0x20
    cmp edx, ecx
    jbe .out_ok
    mov ecx, edx
.out_ok:
    add eax, ecx                        ; total unaligned
    add eax, 15
    and eax, 0xFFFFFFF0                 ; multiple of 16
    cmp eax, 0x30
    jae .fs_done
    mov eax, 0x30
.fs_done:
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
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
    mov dword [rel rt_need_sys], 0
    mov dword [rel rt_need_arg_helper], 0
    lea rdi, [rel intr_need]
    xor eax, eax
    mov ecx, 32
    rep stosb
    mov dword [rel rt_off_u64], 0
    mov dword [rel rt_off_i64], 0
    mov dword [rel rt_off_bool], 0
    mov dword [rel rt_off_char], 0
    mov dword [rel rt_off_trap_ovf], 0
    mov dword [rel rt_off_trap_div0], 0

    ; Pass 1: Global scan across all functions for print & runtime helper needs
    xor edi, edi                        ; global_has_print
    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
.scan_loop:
    cmp rsi, [rel ir_count]
    jae .emit_start_stub
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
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
    cmp eax, IR_CALL
    je .sc_call
    jmp .sc_next
.sc_call:
    mov rax, [rbx + 0x08]
    shr rax, 32
    test eax, 0x8000
    jz .sc_next
    and eax, 0x7FFF
    lea rcx, [rel intr_need]
    mov byte [rcx + rax], 1
    push rax
    sub rsp, 0x28
    mov ecx, eax
    call intr_is_sys
    test eax, eax
    jz .sc_chk_arg
    mov dword [rel rt_need_sys], 1
.sc_chk_arg:
    mov ecx, [rsp + 0x28]
    call intr_needs_arg_helper
    test eax, eax
    jz .sc_call_done
    mov dword [rel rt_need_arg_helper], 1
.sc_call_done:
    add rsp, 0x28
    pop rax
    jmp .sc_next
.sc_print:
    mov edi, 1
    jmp .sc_next
.sc_ploc:
    mov edi, 1
    mov ecx, [rbx + 0x04]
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

; Emit _start entry stub at PE_TEXT_RVA + 0
.emit_start_stub:
    lea rcx, [rel tpl_start_sub]        ; sub rsp, 0x28
    mov edx, 4
    call emit_bytes
    test edi, edi
    jz .start_call_main
    lea rcx, [rel tpl_getstd_pre]       ; mov ecx, -11; call [GetStdHandle]
    mov edx, 7
    call emit_bytes
    mov ecx, FIX_IAT_GETSTDHANDLE
    xor edx, edx
    call emit_rip_fixup_d
    lea rcx, [rel tpl_save_stdout_bss]  ; mov [rip + g_h_stdout], rax
    mov edx, 3
    call emit_bytes
    mov ecx, FIX_BSS_STDOUT
    xor edx, edx
    call emit_rip_fixup_d
.start_call_main:
    mov ecx, FIX_CODE_FN
    mov edx, [rel main_fn_idx]
    call emit_call_rel32
    lea rcx, [rel tpl_exit_pre]         ; xor ecx, ecx; call [ExitProcess]
    mov edx, 4
    call emit_bytes
    mov ecx, FIX_IAT_EXITPROCESS
    xor edx, edx
    call emit_rip_fixup_d
    mov cl, 0xCC
    call emit_b

; Pass 2: Lower A-IR stream per function -> RBP-framed x86-64 machine code
    xor rsi, rsi
.ir_loop:
    cmp rsi, [rel ir_count]
    jae .emit_helpers
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_FN_BEGIN
    je .emit_fn_begin
    cmp eax, IR_FN_END
    je .ir_next
    cmp eax, IR_PARAM
    je .emit_param
    cmp eax, IR_CALL
    je .emit_call
    cmp eax, IR_RET_VAL
    je .emit_ret_val
    cmp eax, IR_RET
    je .emit_ret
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
    jmp .ir_next

.emit_fn_begin:
    mov ecx, [rbx + 0x04]               ; fn_id
    mov rax, [rel ptr_fn_code_offs]
    mov edx, [rel code_len]
    mov [rax + rcx*4], edx
    mov edx, esi
    call setup_fn_frame                 ; eax = frame_size (%16==0, >=0x30)
    mov r13d, eax
    mov [rel frame_size], rax
    ; push rbp ; mov rbp, rsp ; sub rsp, frame_size
    lea rcx, [rel tpl_prologue]
    mov edx, 4
    call emit_bytes
    cmp r13d, 127
    ja .pro_d32
    mov cl, 0x48
    call emit_b
    mov cl, 0x83
    call emit_b
    mov cl, 0xEC
    call emit_b
    mov cl, r13b
    call emit_b
    jmp .ir_next
.pro_d32:
    mov cl, 0x48
    call emit_b
    mov cl, 0x81
    call emit_b
    mov cl, 0xEC
    call emit_b
    mov ecx, r13d
    call emit_d
    cmp r13d, 4096
    jb .ir_next
    lea rcx, [rel tpl_chkstk]
    mov edx, 23
    call emit_bytes
    jmp .ir_next

; ---- IR_PARAM(dst=local_id, op0=param_idx, op1=type_id) ----
.emit_param:
    mov r13d, [rbx + 0x08]              ; param_idx
    mov r14d, [rbx + 0x10]              ; type_id
    mov ecx, [rbx + 0x04]
    call local_off
    mov r15d, eax                       ; dst_off (positive distance from rbp)

    ; Move incoming param into volatile rax without clobbering rcx/rdx/r8/r9!
    cmp r13d, 0
    je .pm_rcx
    cmp r13d, 1
    je .pm_rdx
    cmp r13d, 2
    je .pm_r8
    cmp r13d, 3
    je .pm_r9
    ; Stack arg: [rbp + 0x30 + (param_idx - 4) * 8]
    mov ecx, r13d
    sub ecx, 4
    shl ecx, 3
    add ecx, 0x30
    call emit_load_rax_rbp_pos
    jmp .pm_store
.pm_rcx:
    lea rcx, [rel seq_mov_rax_rcx]
    mov edx, 3
    call emit_bytes
    jmp .pm_store
.pm_rdx:
    lea rcx, [rel seq_mov_rax_rdx]
    mov edx, 3
    call emit_bytes
    jmp .pm_store
.pm_r8:
    lea rcx, [rel seq_mov_rax_r8]
    mov edx, 3
    call emit_bytes
    jmp .pm_store
.pm_r9:
    lea rcx, [rel seq_mov_rax_r9]
    mov edx, 3
    call emit_bytes
.pm_store:
    cmp r14d, TY_STR
    jne .pm_scalar
    ; Dereference caller {ptr,len} pointer into callee 16B slot via volatile r10,r11
    lea rcx, [rel seq_load_str_rax_r10_r11]
    mov edx, 7
    call emit_bytes
    mov ecx, r15d
    call emit_store_rbp_r10
    lea rcx, [r15 - 8]
    call emit_store_rbp_r11
    jmp .ir_next
.pm_scalar:
    mov ecx, r15d
    call emit_store_rbp_rax
    jmp .ir_next

; ---- IR_CALL(dst=ret_tmp|-1, op0=(fn_id<<32)|argc, op1=(ret_ty<<32)|ir_arg_start) ----
.emit_call:
    mov rax, [rbx + 0x08]
    mov r14d, eax                       ; argc
    shr rax, 32
    mov r13d, eax                       ; fn_id (or 0x8000 | intr_id)
    test r13d, 0x8000
    jnz .emit_call_intr
    mov ecx, r13d
    call fn_ptr
    mov r15, rax                        ; callee fn_buf entry
    mov edi, [rbx + 0x10]               ; ir_arg_start

    ; Pass 1: stack args (i = 4 .. argc - 1) -> [rsp + 0x20 + (i-4)*8]
    mov r11d, 4
.call_stk_loop:
    cmp r11d, r14d
    jae .call_reg_args
    push r11
    sub rsp, 0x28
    lea rax, [rdi + r11]
    mov rcx, [rel ptr_ir_arg_buf]
    mov ecx, [rcx + rax*4]              ; arg_tmp
    call local_off
    mov r10d, eax                       ; arg_off
    mov ecx, [r15 + 0x08]               ; callee param_start
    add ecx, r11d
    call param_ptr
    mov eax, [rax + 0x08]               ; param type_id
    cmp eax, TY_STR
    jne .cs_val
    mov ecx, r10d
    call emit_lea_rax_rbp
    jmp .cs_store
.cs_val:
    mov ecx, r10d
    call emit_load_rax_rbp
.cs_store:
    mov r11, [rsp + 0x28]
    mov ecx, r11d
    sub ecx, 4
    shl ecx, 3
    add ecx, 0x20
    call emit_store_rsp_pos_rax
    add rsp, 0x28
    pop r11
    inc r11d
    jmp .call_stk_loop

    ; Pass 2: register args (i = 0 .. min(argc,4)-1) -> rcx, rdx, r8, r9
.call_reg_args:
    xor r11d, r11d
.call_reg_loop:
    cmp r11d, r14d
    jae .call_emit
    cmp r11d, 4
    jae .call_emit
    push r11
    sub rsp, 0x28
    lea rax, [rdi + r11]
    mov rcx, [rel ptr_ir_arg_buf]
    mov ecx, [rcx + rax*4]
    call local_off
    mov r10d, eax                       ; arg_off
    mov ecx, [r15 + 0x08]
    add ecx, r11d
    call param_ptr
    mov eax, [rax + 0x08]               ; param type_id
    mov r11, [rsp + 0x28]
    cmp eax, TY_STR
    je .cr_str
    mov ecx, r10d
    cmp r11d, 0
    je .cr_v0
    cmp r11d, 1
    je .cr_v1
    cmp r11d, 2
    je .cr_v2
    call emit_load_r9_rbp
    jmp .cr_next
.cr_v0: call emit_load_rcx_rbp
    jmp .cr_next
.cr_v1: call emit_load_rdx_rbp
    jmp .cr_next
.cr_v2: call emit_load_r8_rbp
    jmp .cr_next
.cr_str:
    mov ecx, r10d
    cmp r11d, 0
    je .cr_s0
    cmp r11d, 1
    je .cr_s1
    cmp r11d, 2
    je .cr_s2
    call emit_lea_r9_rbp
    jmp .cr_next
.cr_s0: call emit_lea_rcx_rbp
    jmp .cr_next
.cr_s1: call emit_lea_rdx_rbp
    jmp .cr_next
.cr_s2: call emit_lea_r8_rbp
.cr_next:
    add rsp, 0x28
    pop r11
    inc r11d
    jmp .call_reg_loop

.call_emit:
    mov ecx, FIX_CODE_FN
    mov edx, r13d
    call emit_call_rel32
    jmp .call_store_ret

.emit_call_intr:
    and r13d, 0x7FFF                    ; intr_id
    mov ecx, r13d
    call intr_spec                      ; r8d = packed param types
    mov r15d, r8d                       ; save packed param types
    mov edi, [rbx + 0x10]               ; ir_arg_start
    xor r11d, r11d
.ic_reg_loop:
    cmp r11d, r14d
    jae .ic_emit
    push r11
    sub rsp, 0x28
    lea rax, [rdi + r11]
    mov rcx, [rel ptr_ir_arg_buf]
    mov ecx, [rcx + rax*4]
    call local_off
    mov r10d, eax                       ; arg_off
    mov r11, [rsp + 0x28]
    mov eax, r15d
    mov ecx, r11d
    shl ecx, 3
    shr eax, cl
    and eax, 0xFF                       ; param type_id
    cmp eax, TY_STR
    je .ic_str
    mov ecx, r10d
    cmp r11d, 0
    je .ic_v0
    cmp r11d, 1
    je .ic_v1
    cmp r11d, 2
    je .ic_v2
    call emit_load_r9_rbp
    jmp .ic_next
.ic_v0: call emit_load_rcx_rbp
    jmp .ic_next
.ic_v1: call emit_load_rdx_rbp
    jmp .ic_next
.ic_v2: call emit_load_r8_rbp
    jmp .ic_next
.ic_str:
    mov ecx, r10d
    cmp r11d, 0
    je .ic_s0
    cmp r11d, 1
    je .ic_s1
    cmp r11d, 2
    je .ic_s2
    call emit_lea_r9_rbp
    jmp .ic_next
.ic_s0: call emit_lea_rcx_rbp
    jmp .ic_next
.ic_s1: call emit_lea_rdx_rbp
    jmp .ic_next
.ic_s2: call emit_lea_r8_rbp
.ic_next:
    add rsp, 0x28
    pop r11
    inc r11d
    jmp .ic_reg_loop
.ic_emit:
    mov ecx, FIX_CODE_INTR
    mov edx, r13d
    call emit_call_rel32

.call_store_ret:
    ; Store return value if dst != -1
    mov ecx, [rbx + 0x04]
    cmp ecx, -1
    je .ir_next
    call local_off
    mov r14d, eax
    mov ecx, r14d
    call emit_store_rbp_rax
    mov rax, [rbx + 0x10]
    shr rax, 32                         ; ret_ty
    cmp eax, TY_STR
    jne .ir_next
    lea rcx, [r14 - 8]
    call emit_store_rbp_rdx
    jmp .ir_next

.emit_ret_val:
    mov r13d, [rbx + 0x04]              ; type_id
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    mov ecx, r14d
    call emit_load_rax_rbp
    cmp r13d, TY_STR
    jne .rv_epi
    lea rcx, [r14 - 8]
    call emit_load_rdx_rbp
.rv_epi:
    call emit_epilogue
    jmp .ir_next

.emit_ret:
    call emit_epilogue
    jmp .ir_next

.emit_print_pool:
    mov r13, [rbx + 0x08]
    call emit_load_stdout_rcx
    lea rcx, [rel tpl_lea_rdx_rip]
    mov edx, 3
    call emit_bytes
    mov ecx, FIX_POOL_STR
    mov edx, r13d
    call emit_rip_fixup_d
    lea rcx, [rel tpl_mov_r8d]
    mov edx, 2
    call emit_bytes
    mov rax, r13
    shl rax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov ecx, [rax + 0x04]
    call emit_d
    call emit_print_tail_rbp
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
    call emit_store_rbp_rax
    jmp .ir_next

.emit_store_str:
    mov r13, [rbx + 0x08]
    mov ecx, [rbx + 0x04]
    call local_off
    mov r14d, eax
    lea rcx, [rel tpl_lea_rax_rip]
    mov edx, 3
    call emit_bytes
    mov ecx, FIX_POOL_STR
    mov edx, r13d
    call emit_rip_fixup_d
    mov ecx, r14d
    call emit_store_rbp_rax
    mov cl, 0x48
    call emit_b
    mov cl, 0xB8
    call emit_b
    mov rax, r13
    shl rax, 5
    add rax, [rel ptr_pool_meta_buf]
    mov ecx, [rax + 0x08]               ; raw_len WITHOUT trailing '\n'!
    call emit_q
    lea rcx, [r14 - 8]
    call emit_store_rbp_rax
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
    call emit_load_rax_rbp
    mov ecx, r14d
    call emit_store_rbp_rax
    cmp r13d, TY_STR
    jne .ir_next
    lea rcx, [rdi - 8]
    call emit_load_rax_rbp
    lea rcx, [r14 - 8]
    call emit_store_rbp_rax
    jmp .ir_next

.emit_print_local:
    mov r13d, [rbx + 0x04]
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    cmp r13d, TY_STR
    jne .pl_scalar
    call emit_load_stdout_rcx
    mov ecx, r14d
    call emit_load_rdx_rbp
    lea rcx, [r14 - 8]
    call emit_load_r8_rbp
    call emit_print_tail_rbp
    ; Print trailing '\n' using [rbp - 4] byte scratch
    call emit_load_stdout_rcx
    lea rcx, [rel tpl_print_nl_rbp]
    mov edx, 14
    call emit_bytes
    call emit_print_tail_rbp
    jmp .ir_next
.pl_scalar:
    call emit_load_stdout_rcx
    mov ecx, r14d
    call emit_load_rdx_rbp
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

.emit_print_int:
    mov r13d, [rbx + 0x04]
    call emit_load_stdout_rcx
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
    call emit_store_rbp_rax
    jmp .ir_next

.emit_load_local:
    mov r13d, [rbx + 0x10]              ; type_id
    mov ecx, [rbx + 0x08]
    call local_off
    mov edi, eax
    mov ecx, [rbx + 0x04]
    call local_off
    mov r14d, eax
    mov ecx, edi
    call emit_load_rax_rbp
    mov ecx, r14d
    call emit_store_rbp_rax
    cmp r13d, TY_STR
    jne .ir_next
    lea rcx, [rdi - 8]
    call emit_load_rax_rbp
    lea rcx, [r14 - 8]
    call emit_store_rbp_rax
    jmp .ir_next

.emit_store_tmp:
    mov r13d, [rbx + 0x04]              ; type_id
    mov ecx, [rbx + 0x10]
    call local_off
    mov edi, eax
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    mov ecx, edi
    call emit_load_rax_rbp
    mov ecx, r14d
    call emit_store_rbp_rax
    cmp r13d, TY_STR
    jne .ir_next
    lea rcx, [rdi - 8]
    call emit_load_rax_rbp
    lea rcx, [r14 - 8]
    call emit_store_rbp_rax
    jmp .ir_next

.emit_mov_tmp:
    mov ecx, [rbx + 0x08]
    call local_off
    mov ecx, eax
    call emit_load_rax_rbp
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_store_rbp_rax
    jmp .ir_next

.emit_print_tmp:
    mov r13d, [rbx + 0x04]
    mov ecx, [rbx + 0x08]
    call local_off
    mov r14d, eax
    cmp r13d, TY_STR
    jne .pt_scalar
    call emit_load_stdout_rcx
    mov ecx, r14d
    call emit_load_rdx_rbp
    lea rcx, [r14 - 8]
    call emit_load_r8_rbp
    call emit_print_tail_rbp
    ; Print trailing '\n' using [rbp - 4] byte scratch
    call emit_load_stdout_rcx
    lea rcx, [rel tpl_print_nl_rbp]
    mov edx, 14
    call emit_bytes
    call emit_print_tail_rbp
    jmp .ir_next
.pt_scalar:
    call emit_load_stdout_rcx
    mov ecx, r14d
    call emit_load_rdx_rbp
    mov ecx, r13d
    call emit_call_rt_for_type
    jmp .ir_next

; ---- IR_BINOP: exact-width checked arithmetic & comparisons ----
.emit_binop:
    mov r14, [rbx + 0x08]
    mov r13d, r14d                      ; operand_ty
    shr r14, 32                         ; op (BIN_*)
    mov rax, [rbx + 0x10]
    shr rax, 32
    mov ecx, eax
    call local_off
    mov ecx, eax
    call emit_load_rax_rbp
    mov rax, [rbx + 0x10]
    mov ecx, eax
    call local_off
    mov ecx, eax
    call emit_load_rcx_rbp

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
    mov cl, 0x82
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
    lea rcx, [rel seq_test_rcx]
    mov edx, 3
    call emit_bytes
    mov cl, 0x84
    mov edx, FIX_CODE_TRAP_DIV0
    xor r8d, r8d
    call emit_jcc_rel32

    cmp r13d, TY_U8
    jb .div_signed
    cmp r13d, TY_USIZE
    jbe .div_unsigned
.div_signed:
    lea rcx, [rel seq_cmp_rcx_m1_jne]
    mov edx, 6
    call emit_bytes
    mov ecx, r13d
    call emit_int_min_check
    lea rcx, [rel seq_cqo_idiv]
    mov edx, 5
    call emit_bytes
    cmp r14d, BIN_MOD
    jne .div_done
    lea rcx, [rel seq_mov_rax_rdx]
    mov edx, 3
    call emit_bytes
.div_done:
    mov ecx, r13d
    call emit_ext_rax
    jmp .bo_store
.div_unsigned:
    lea rcx, [rel seq_xor_rdx_div]
    mov edx, 6
    call emit_bytes
    cmp r14d, BIN_MOD
    jne .bo_store
    lea rcx, [rel seq_mov_rax_rdx]
    mov edx, 3
    call emit_bytes
    jmp .bo_store

.bo_cmp:
    lea rcx, [rel seq_cmp_rax_rcx]
    mov edx, 3
    call emit_bytes
    mov cl, 0x0F
    call emit_b
    mov r15d, 0x94
    cmp r14d, BIN_EQ
    je .setcc_go
    mov r15d, 0x95
    cmp r14d, BIN_NEQ
    je .setcc_go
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
    mov r15d, 0x9D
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
    mov r15d, 0x93
    jmp .setcc_go
.ul:  mov r15d, 0x92
    jmp .setcc_go
.ule: mov r15d, 0x96
    jmp .setcc_go
.ug:  mov r15d, 0x97
.setcc_go:
    mov cl, r15b
    call emit_b
    lea rcx, [rel seq_setcc_tail]
    mov edx, 4
    call emit_bytes

.bo_store:
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_store_rbp_rax
    jmp .ir_next

; ---- IR_UNOP ----
.emit_unop:
    mov r14, [rbx + 0x08]
    mov r13d, r14d
    shr r14, 32
    mov ecx, [rbx + 0x10]
    call local_off
    mov ecx, eax
    call emit_load_rax_rbp
    cmp r14d, UN_NEG
    je .uo_neg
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
    call emit_store_rbp_rax
    jmp .ir_next

; ---- IR_CAST ----
.emit_cast:
    mov r14, [rbx + 0x08]
    shr r14, 32
    mov ecx, [rbx + 0x10]
    call local_off
    mov ecx, eax
    call emit_load_rax_rbp
    mov ecx, r14d
    call emit_ext_rax
    mov ecx, [rbx + 0x04]
    call local_off
    mov ecx, eax
    call emit_store_rbp_rax
    jmp .ir_next

; ---- Labels & Jumps ----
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
    call emit_load_rax_rbp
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
    call emit_load_rax_rbp
    lea rcx, [rel seq_test_rax]
    mov edx, 3
    call emit_bytes
    mov cl, 0x85
    mov edx, FIX_CODE_LABEL
    mov r8d, [rbx + 0x04]
    call emit_jcc_rel32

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
    call intr_emit_all_needed
    mov eax, 1
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

emit_trap_stub:
    push rbx
    push r12
    sub rsp, 0x28
    mov r12d, ecx

    lea rcx, [rel tpl_trap_head]
    mov edx, 11
    call emit_bytes
    mov ecx, FIX_IAT_GETSTDHANDLE
    xor edx, edx
    call emit_rip_fixup_d

    lea rcx, [rel tpl_trap_mid]
    mov edx, 6
    call emit_bytes
    mov ecx, r12d
    xor edx, edx
    call emit_rip_fixup_d

    lea rcx, [rel tpl_mov_r8d]
    mov edx, 2
    call emit_bytes
    mov ecx, 32
    call emit_d

    lea rcx, [rel tpl_print_tail_rsp]
    mov edx, 16
    call emit_bytes
    mov ecx, FIX_IAT_WRITEFILE
    xor edx, edx
    call emit_rip_fixup_d

    lea rcx, [rel tpl_trap_exit]
    mov edx, 7
    call emit_bytes
    mov ecx, FIX_IAT_EXITPROCESS
    xor edx, edx
    call emit_rip_fixup_d
    mov cl, 0xCC
    call emit_b

    add rsp, 0x28
    pop r12
    pop rbx
    ret

; codegen_apply_fixups(ecx = rdata_rva, edx = idata_rva, r8d = bss_rva)
codegen_apply_fixups:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    mov r12d, ecx
    mov r13d, edx
    mov edi, r8d                        ; bss_rva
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
    cmp eax, FIX_CODE_FN
    je .t_fn
    cmp eax, FIX_CODE_INTR
    je .t_intr
    cmp eax, FIX_BSS_STDOUT
    je .t_bss_stdout
    cmp eax, FIX_BSS_BASE
    je .t_bss_stdout
    cmp eax, FIX_IAT_VIRTUALALLOC
    je .t_iat_va
    cmp eax, FIX_IAT_GETCMDLINE
    je .t_iat_gcl
    cmp eax, FIX_IAT_CREATEFILE
    je .t_iat_cf
    cmp eax, FIX_IAT_READFILE
    je .t_iat_rf
    cmp eax, FIX_IAT_CLOSEHANDLE
    je .t_iat_ch
    cmp eax, FIX_IAT_DELETEFILE
    je .t_iat_df
    cmp eax, FIX_IAT_CREATEPROC
    je .t_iat_cp
    cmp eax, FIX_IAT_WAITOBJ
    je .t_iat_wait
    cmp eax, FIX_IAT_GETEXITCODE
    je .t_iat_gec
    cmp eax, FIX_IAT_GETFILESIZE
    je .t_iat_gfs
    cmp eax, FIX_IAT_VIRTUALFREE
    je .t_iat_vf
    cmp eax, FIX_IAT_CREATEDIR
    je .t_iat_cd
    cmp eax, FIX_IAT_REMOVEDIR
    je .t_iat_rd
    cmp eax, FIX_IAT_GETFILEATTRS
    je .t_iat_gfa
    cmp eax, FIX_IAT_FINDFIRST
    je .t_iat_ff
    cmp eax, FIX_IAT_FINDNEXT
    je .t_iat_fn
    cmp eax, FIX_IAT_FINDCLOSE
    je .t_iat_fc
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
.t_getstd:     mov eax, r13d
    add eax, [rel idata_iat_base_off]
    jmp .patch
.t_write:      mov eax, r13d
    add eax, [rel idata_iat_base_off]
    add eax, 8
    jmp .patch
.t_exit:       mov eax, r13d
    add eax, [rel idata_iat_base_off]
    add eax, 16
    jmp .patch
.t_iat_va:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 24
    jmp .patch
.t_iat_gcl:    mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 32
    jmp .patch
.t_iat_cf:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 40
    jmp .patch
.t_iat_rf:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 48
    jmp .patch
.t_iat_ch:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 56
    jmp .patch
.t_iat_df:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 64
    jmp .patch
.t_iat_cp:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 72
    jmp .patch
.t_iat_wait:   mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 80
    jmp .patch
.t_iat_gec:    mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 88
    jmp .patch
.t_iat_gfs:    mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 96
    jmp .patch
.t_iat_vf:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 104
    jmp .patch
.t_iat_cd:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 112
    jmp .patch
.t_iat_rd:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 120
    jmp .patch
.t_iat_gfa:    mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 128
    jmp .patch
.t_iat_ff:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 136
    jmp .patch
.t_iat_fn:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 144
    jmp .patch
.t_iat_fc:     mov eax, r13d
    add eax, EMIT_IDATA_SYS_IAT_OFF + 152
    jmp .patch
.t_intr:
    mov eax, [rbx + 0x0C]
    lea rcx, [rel intr_code_offs]
    mov eax, [rcx + rax*4]
    add eax, PE_TEXT_RVA
    jmp .patch
.t_rt_u64:     mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_u64]
    jmp .patch
.t_rt_i64:     mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_i64]
    jmp .patch
.t_rt_bool:    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_bool]
    jmp .patch
.t_rt_char:    mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_char]
    jmp .patch
.t_trap_ovf:   mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_trap_ovf]
    jmp .patch
.t_trap_div0:  mov eax, PE_TEXT_RVA
    add eax, [rel rt_off_trap_div0]
    jmp .patch
.t_label:
    mov eax, [rbx + 0x0C]
    mov rcx, [rel ptr_label_offs]
    mov eax, [rcx + rax*4]
    add eax, PE_TEXT_RVA
    jmp .patch
.t_fn:
    mov eax, [rbx + 0x0C]
    mov rcx, [rel ptr_fn_code_offs]
    mov eax, [rcx + rax*4]
    add eax, PE_TEXT_RVA
    jmp .patch
.t_bss_stdout:
    mov eax, edi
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
    pop rdi
    pop rsi
    pop rbx
    ret

section .rdata
    msg_code_ovf:         db "x86-64 code buffer capacity exceeded", 0
    msg_fix_ovf:          db "fixup table capacity exceeded", 0
    msg_trap_ovf:         db "runtime panic: integer overflow\n"
    msg_trap_div0:        db "runtime panic: division by zero\n"

    tpl_start_sub:        db 0x48, 0x83, 0xEC, 0x28
    tpl_getstd_pre:       db 0xB9, 0xF5, 0xFF, 0xFF, 0xFF, 0xFF, 0x15
    tpl_save_stdout_bss:  db 0x48, 0x89, 0x05
    tpl_mov_rcx_bss:      db 0x48, 0x8B, 0x0D
    tpl_lea_rax_rip:      db 0x48, 0x8D, 0x05
    tpl_lea_rdx_rip:      db 0x48, 0x8D, 0x15
    tpl_mov_r8d:          db 0x41, 0xB8
    tpl_print_tail_rbp:   db 0x4C, 0x8D, 0x4D, 0xF8, 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x15
    ; mov byte [rbp-4], 10 (4B) ; lea rdx, [rbp-4] (4B) ; mov r8d, 1 (5B? 41 B8 01 00 00 00 = 6B!)
    tpl_print_nl_rbp:     db 0xC6, 0x45, 0xFC, 0x0A, 0x48, 0x8D, 0x55, 0xFC, 0x41, 0xB8, 0x01, 0x00, 0x00, 0x00
    tpl_print_tail_rsp:   db 0x4C, 0x8D, 0x4C, 0x24, 0x28, 0x48, 0xC7, 0x44, 0x24, 0x20, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x15
    tpl_prologue:         db 0x55, 0x48, 0x89, 0xE5
    tpl_chkstk:           db 0x48, 0x89, 0xE8, 0x48, 0x2D, 0x00, 0x10, 0x00, 0x00, 0x48, 0x39, 0xE0, 0x72, 0x05, 0x48, 0x85, 0x00, 0xEB, 0xF0, 0x48, 0x85, 0x04, 0x24
    tpl_epilogue:         db 0x48, 0x89, 0xEC, 0x5D, 0xC3
    tpl_exit_pre:         db 0x31, 0xC9, 0xFF, 0x15

    tpl_trap_head:        db 0x48, 0x83, 0xEC, 0x30, 0xB9, 0xF4, 0xFF, 0xFF, 0xFF, 0xFF, 0x15
    tpl_trap_mid:         db 0x48, 0x89, 0xC1, 0x48, 0x8D, 0x15
    tpl_trap_exit:        db 0xB9, 0x65, 0x00, 0x00, 0x00, 0xFF, 0x15

    ; Parameter shuffle sequences (non-clobbering volatile loads)
    seq_mov_rax_rcx:           db 0x48, 0x89, 0xC8
    seq_mov_rax_rdx:           db 0x48, 0x89, 0xD0
    seq_mov_rax_r8:            db 0x4C, 0x89, 0xC0
    seq_mov_rax_r9:            db 0x4C, 0x89, 0xC8
    seq_load_str_rax_r10_r11:  db 0x4C, 0x8B, 0x10, 0x4C, 0x8B, 0x58, 0x08

    ; Arithmetic / compare / extension sequences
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
