; ============================================================================
; ir.asm — AVON v0.0.2 Target-Independent A-IR Generator
; ============================================================================

section .text

; ir_emit(ecx = opcode, edx = dst, r8 = op0, r9 = op1) -> eax (1 ok, 0 ovf)
ir_emit:
    sub rsp, 0x28
    mov rax, [rel ir_count]
    cmp rax, IR_CAP
    jae .overflow
    mov r10, rax
    shl r10, 5
    mov r11, [rel ptr_ir_buf]
    add r11, r10
    mov dword [r11 + 0x00], ecx
    mov dword [r11 + 0x04], edx
    mov qword [r11 + 0x08], r8
    mov qword [r11 + 0x10], r9
    mov qword [r11 + 0x18], 0
    inc rax
    mov [rel ir_count], rax
    mov eax, 1
    add rsp, 0x28
    ret
.overflow:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_ir_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

; emit_store_atom(ecx = dst_local_id, edx = dst_ty, r8d = atom_node_idx) -> eax (1/0)
emit_store_atom:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    mov r12d, ecx                       ; dst_local_id
    mov r13d, edx                       ; dst_ty
    mov ecx, r8d
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LIT_STR
    je .st_str
    cmp eax, AST_LIT_INT
    je .st_int
    cmp eax, AST_LIT_BOOL
    je .st_bool_char
    cmp eax, AST_LIT_CHAR
    je .st_bool_char
    ; AST_VAR_REF
    mov ecx, [rbx + 0x18]               ; src_sym_id
    call sym_ptr
    mov r14d, [rax + 0x1C]              ; src_local_id
    mov r9d, [rax + 0x0C]               ; src_ty
    mov edx, r13d
    shl edx, 8
    or edx, r9d                         ; dst = (dst_ty << 8) | src_ty
    mov ecx, IR_COPY_LOCAL
    mov r8d, r12d
    mov r9d, r14d
    call ir_emit
    jmp .ret

.st_str:
    mov rax, [rel slot_count]
    mov r14d, eax
    inc rax
    mov [rel slot_count], rax
    mov ecx, IR_CONST_STR
    mov edx, r14d
    mov r8, [rbx + 0x10]                ; raw_off
    mov r9d, [rbx + 0x0C]               ; raw_len
    call ir_emit
    test eax, eax
    jz .ret
    mov ecx, IR_STORE_STR
    mov edx, r12d                       ; dst_local_id
    mov r8d, r14d                       ; str_slot
    xor r9, r9
    call ir_emit
    jmp .ret

.st_int:
    mov r9, [rbx + 0x10]                ; mag_u64
    cmp dword [rbx + 0x0C], 0
    je .si_pos
    neg r9
.si_pos:
    mov ecx, IR_STORE_INT
    mov edx, r13d                       ; dst_ty
    mov r8d, r12d                       ; local_id
    call ir_emit
    jmp .ret

.st_bool_char:
    mov r9d, [rbx + 0x0C]
    mov ecx, IR_STORE_INT
    mov edx, r13d
    mov r8d, r12d
    call ir_emit

.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ir_lower() -> eax (1 ok, 0 err)
ir_lower:
    push rbx
    push rsi
    push r12
    push r13
    push r14
    sub rsp, 0x20

    mov qword [rel ir_count], 0
    mov qword [rel slot_count], 0

    mov ecx, IR_FN_BEGIN
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail

    xor rsi, rsi
    mov r12, [rel ptr_ast_buf]

.loop:
    cmp rsi, [rel ast_count]
    jae .after_stmts
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, AST_LET_DECL
    je .l_let
    cmp eax, AST_ASSIGN
    je .l_assign
    cmp eax, AST_CALL_STMT
    je .l_call
    jmp .next

.l_let:
    mov rcx, [rbx + 0x10]               ; name_off
    mov edx, [rbx + 0x0C]               ; name_len
    call sym_lookup
    mov ecx, eax
    call sym_ptr
    mov r13d, [rax + 0x1C]              ; local_id
    mov r14d, [rax + 0x0C]              ; type_id

    mov ecx, IR_ALLOCA
    mov edx, r13d
    mov r8d, r14d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail

    mov ecx, r13d
    mov edx, r14d
    mov r8d, [rbx + 0x1C]               ; init_node_idx
    call emit_store_atom
    test eax, eax
    jz .fail
    jmp .next

.l_assign:
    mov ecx, [rbx + 0x18]               ; sym_id
    call sym_ptr
    mov ecx, [rax + 0x1C]               ; local_id
    mov edx, [rax + 0x0C]               ; type_id
    mov r8d, [rbx + 0x1C]               ; rhs_node_idx
    call emit_store_atom
    test eax, eax
    jz .fail
    jmp .next

.l_call:
    mov r13d, [rbx + 0x1C]              ; resolved arg type
    mov ecx, [rbx + 0x18]               ; arg_node_idx
    call ast_at
    mov r14, rax
    mov eax, [r14 + 0x00]
    cmp eax, AST_LIT_STR
    je .c_str
    cmp eax, AST_VAR_REF
    je .c_var
    cmp eax, AST_LIT_INT
    je .c_int
    ; AST_LIT_BOOL / AST_LIT_CHAR
    mov ecx, IR_PRINT_INT
    mov edx, r13d
    mov r8d, [r14 + 0x0C]
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    jmp .next

.c_str:
    mov rax, [rel slot_count]
    mov edx, eax
    inc rax
    mov [rel slot_count], rax
    push rdx
    sub rsp, 0x28
    mov ecx, IR_CONST_STR
    mov r8, [r14 + 0x10]
    mov r9d, [r14 + 0x0C]
    call ir_emit
    add rsp, 0x28
    pop rdx
    test eax, eax
    jz .fail
    mov ecx, IR_CALL_PRINT
    mov r8d, edx
    xor edx, edx
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    jmp .next

.c_int:
    mov r8, [r14 + 0x10]                ; mag_u64
    cmp dword [r14 + 0x0C], 0
    je .ci_pos
    neg r8
.ci_pos:
    mov ecx, IR_PRINT_INT
    mov edx, r13d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    jmp .next

.c_var:
    mov ecx, [r14 + 0x18]               ; sym_id
    call sym_ptr
    mov r8d, [rax + 0x1C]               ; local_id
    mov ecx, IR_PRINT_LOCAL
    mov edx, r13d                       ; type_id
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail

.next:
    inc rsi
    jmp .loop

.after_stmts:
    mov ecx, IR_RET
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov ecx, IR_FN_END
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

; emit_ir() — prints post-optimization A-IR stream
emit_ir:
    push rbx
    push rsi
    push r12
    sub rsp, 0x20
    lea rcx, [rel s_ir_hdr]
    call print_out_cstr
    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
.loop:
    cmp rsi, [rel ir_count]
    jae .pool_section
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, IR_FN_BEGIN
    je .p_begin
    cmp eax, IR_CONST_STR
    je .p_const
    cmp eax, IR_CALL_PRINT
    je .p_print
    cmp eax, IR_RET
    je .p_ret
    cmp eax, IR_FN_END
    je .p_end
    cmp eax, IR_ALLOCA
    je .p_alloca
    cmp eax, IR_STORE_INT
    je .p_st_int
    cmp eax, IR_STORE_STR
    je .p_st_str
    cmp eax, IR_COPY_LOCAL
    je .p_copy
    cmp eax, IR_PRINT_LOCAL
    je .p_ploc
    cmp eax, IR_PRINT_INT
    je .p_pint
    lea rcx, [rel s_ir_nop]
    call print_out_cstr
    jmp .next
.p_begin:
    lea rcx, [rel s_ir_begin]
    call print_out_cstr
    jmp .next
.p_const:
    lea rcx, [rel s_ir_const]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_ir_const_mid]
    call print_out_cstr
    mov rcx, [rel ptr_str_raw_buf]
    add rcx, [rbx + 0x08]
    mov rdx, [rbx + 0x10]
    call print_escaped_bytes
    lea rcx, [rel s_quote_nl]
    call print_out_cstr
    jmp .next
.p_print:
    lea rcx, [rel s_ir_print]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_alloca:
    lea rcx, [rel s_ir_alloca]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_colon_sp]
    call print_out_cstr
    mov ecx, [rbx + 0x08]
    call type_name_cstr
    mov rcx, rax
    call print_out_cstr
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_st_int:
    lea rcx, [rel s_ir_st_int]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_ir_eq]
    call print_out_cstr
    mov rcx, [rbx + 0x10]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_st_str:
    lea rcx, [rel s_ir_st_str]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_ir_pool]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_copy:
    lea rcx, [rel s_ir_copy]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_ir_from]
    call print_out_cstr
    mov rcx, [rbx + 0x10]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_ploc:
    lea rcx, [rel s_ir_ploc]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_colon_sp]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call type_name_cstr
    mov rcx, rax
    call print_out_cstr
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_pint:
    lea rcx, [rel s_ir_pint]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_colon_sp]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call type_name_cstr
    mov rcx, rax
    call print_out_cstr
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_ret:
    lea rcx, [rel s_ir_ret]
    call print_out_cstr
    jmp .next
.p_end:
    lea rcx, [rel s_ir_end]
    call print_out_cstr
.next:
    inc rsi
    jmp .loop
.pool_section:
    lea rcx, [rel s_pool_hdr]
    call print_out_cstr
    mov rcx, [rel pool_count]
    call print_u64_out
    lea rcx, [rel s_pool_dedup]
    call print_out_cstr
    mov rcx, [rel opt_dedup_count]
    call print_u64_out
    lea rcx, [rel s_pool_end]
    call print_out_cstr
    add rsp, 0x20
    pop r12
    pop rsi
    pop rbx
    ret

section .rdata
    msg_ir_ovf:      db "A-IR buffer capacity exceeded", 0
    s_ir_hdr:        db "=== A-IR (post-opt) ===\n", 0
    s_ir_begin:      db "  FN_BEGIN main\n", 0
    s_ir_const:      db "  CONST_STR s", 0
    s_ir_const_mid:  db " = \"", 0
    s_ir_print:      db "  CALL_PRINT pool#", 0
    s_ir_alloca:     db "  ALLOCA l", 0
    s_ir_st_int:     db "  STORE_INT l", 0
    s_ir_eq:         db " = ", 0
    s_ir_st_str:     db "  STORE_STR l", 0
    s_ir_pool:       db " = pool#", 0
    s_ir_copy:       db "  COPY_LOCAL l", 0
    s_ir_from:       db " <- l", 0
    s_ir_ploc:       db "  PRINT_LOCAL l", 0
    s_ir_pint:       db "  PRINT_INT ", 0
    s_colon_sp:      db ": ", 0
    s_ir_ret:        db "  RET 0\n", 0
    s_ir_end:        db "  FN_END\n", 0
    s_ir_nop:        db "  NOP (deduped)\n", 0
    s_quote_nl:      db "\"\n", 0
    s_pool_hdr:      db "  [pool unique=", 0
    s_pool_dedup:    db " deduped=", 0
    s_pool_end:      db "]\n", 0
