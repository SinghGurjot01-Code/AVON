; ============================================================================
; optimizer.asm — AVON v0.0.2 A-IR Optimizer
; Pass 1: Constant string-pool deduplication across IR_CALL_PRINT and IR_STORE_STR.
; ============================================================================

section .text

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

    xor rsi, rsi
    mov r12, [rel ptr_ir_buf]
    mov r13, [rel ptr_pool_meta_buf]

.scan_loop:
    cmp rsi, [rel ir_count]
    jae .rewrite_refs
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    cmp dword [rbx + 0x00], IR_CONST_STR
    jne .scan_next

    mov r14, [rbx + 0x08]               ; raw_off
    mov r15, [rbx + 0x10]               ; raw_len

    xor rdi, rdi
.search_pool:
    cmp rdi, [rel pool_count]
    jae .add_new
    mov rax, rdi
    shl rax, 5
    add rax, r13
    mov ecx, [rax + 0x08]               ; raw_len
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
    mov eax, [rbx + 0x04]               ; dst slot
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

; Rewrite str_slot -> pool_id in BOTH IR_CALL_PRINT and IR_STORE_STR
.rewrite_refs:
    xor rsi, rsi
    mov r14, [rel ptr_slot_to_pool]
.rw_loop:
    cmp rsi, [rel ir_count]
    jae .done_ok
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
