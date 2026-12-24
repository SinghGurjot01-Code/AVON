; ============================================================================
; pe_writer.asm — Direct Windows PE32+ Native Executable Emitter (v0.0.3)
; Uses VirtualAlloc ptr_pe_buf / ptr_code_buf / ptr_pool_buf.
; Zero external linker. Deterministic output (TimeDateStamp = 0).
; ============================================================================

section .text

align_up_eax:
    dec ecx
    add eax, ecx
    not ecx
    and eax, ecx
    ret

pe_build:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20

    mov eax, [rel code_len]
    test eax, eax
    jnz .t_nz
    mov eax, 1
.t_nz:
    mov ecx, PE_FILE_ALIGN
    call align_up_eax
    mov r12d, eax

    mov eax, [rel code_len]
    test eax, eax
    jnz .t_vsz_ok
    mov eax, 1
.t_vsz_ok:
    add eax, PE_TEXT_RVA
    mov ecx, PE_SECT_ALIGN
    call align_up_eax
    mov r14d, eax

    mov eax, [rel pool_len]
    test eax, eax
    jnz .r_nz
    mov eax, 1
.r_nz:
    mov ecx, PE_FILE_ALIGN
    call align_up_eax
    mov r13d, eax

    mov eax, [rel pool_len]
    test eax, eax
    jnz .r_vsz_ok
    mov eax, 1
.r_vsz_ok:
    add eax, r14d
    mov ecx, PE_SECT_ALIGN
    call align_up_eax
    mov r15d, eax

    mov ebx, PE_HEADERS_SIZE
    add ebx, r12d
    add ebx, r13d
    add ebx, PE_FILE_ALIGN
    cmp ebx, PE_BUF_CAP
    ja .ovf
    mov [rel pe_len], rbx

    mov ecx, r14d
    mov edx, r15d
    call codegen_apply_fixups

    mov rdi, [rel ptr_pe_buf]
    xor eax, eax
    mov ecx, ebx
    rep stosb

    mov rbx, [rel ptr_pe_buf]

    mov byte [rbx + 0x00], 'M'
    mov byte [rbx + 0x01], 'Z'
    mov word [rbx + 0x04], 1
    mov word [rbx + 0x08], 4
    mov word [rbx + 0x0C], 0xFFFF
    mov word [rbx + 0x10], 0x00B8
    mov word [rbx + 0x18], 0x0040
    mov dword [rbx + 0x3C], 0x80

    lea rcx, [rbx + 0x40]
    lea rdx, [rel pe_dos_stub]
    mov r8d, 56
    call mem_copy

    mov dword [rbx + 0x80], 0x00004550
    mov word [rbx + 0x84], 0x8664
    mov word [rbx + 0x86], 3
    mov dword [rbx + 0x88], 0
    mov dword [rbx + 0x8C], 0
    mov dword [rbx + 0x90], 0
    mov word [rbx + 0x94], 0xF0
    mov word [rbx + 0x96], 0x0022

    mov word [rbx + 0x98 + 0x00], 0x020B
    mov byte [rbx + 0x98 + 0x02], 0
    mov byte [rbx + 0x98 + 0x03], 3
    mov dword [rbx + 0x98 + 0x04], r12d
    mov eax, r13d
    add eax, PE_FILE_ALIGN
    mov dword [rbx + 0x98 + 0x08], eax
    mov dword [rbx + 0x98 + 0x0C], 0
    mov dword [rbx + 0x98 + 0x10], PE_TEXT_RVA
    mov dword [rbx + 0x98 + 0x14], PE_TEXT_RVA
    mov dword [rbx + 0x98 + 0x18], PE_IMAGE_BASE_LO
    mov dword [rbx + 0x98 + 0x1C], PE_IMAGE_BASE_HI
    mov dword [rbx + 0x98 + 0x20], PE_SECT_ALIGN
    mov dword [rbx + 0x98 + 0x24], PE_FILE_ALIGN
    mov word [rbx + 0x98 + 0x28], 6
    mov word [rbx + 0x98 + 0x2A], 0
    mov word [rbx + 0x98 + 0x2C], 0
    mov word [rbx + 0x98 + 0x2E], 3
    mov word [rbx + 0x98 + 0x30], 6
    mov word [rbx + 0x98 + 0x32], 0
    mov eax, r15d
    add eax, PE_SECT_ALIGN
    mov dword [rbx + 0x98 + 0x38], eax
    mov dword [rbx + 0x98 + 0x3C], PE_HEADERS_SIZE
    mov word [rbx + 0x98 + 0x44], 3
    mov word [rbx + 0x98 + 0x46], 0x0100
    mov dword [rbx + 0x98 + 0x48], 0x00100000
    mov dword [rbx + 0x98 + 0x50], 0x00010000
    mov dword [rbx + 0x98 + 0x58], 0x00100000
    mov dword [rbx + 0x98 + 0x60], 0x00001000
    mov dword [rbx + 0x98 + 0x6C], 16
    mov dword [rbx + 0x98 + 0x78], r15d
    mov dword [rbx + 0x98 + 0x7C], EMIT_IDT_SIZE
    mov eax, r15d
    add eax, EMIT_IAT_OFF
    mov dword [rbx + 0x98 + 0xD0], eax
    mov dword [rbx + 0x98 + 0xD4], EMIT_IAT_SIZE

    lea rdi, [rbx + 0x188]
    mov dword [rdi + 0x00], 0x7865742E
    mov byte [rdi + 0x04], 't'
    mov eax, [rel code_len]
    test eax, eax
    jnz .sh_t_v
    mov eax, 1
.sh_t_v:
    mov dword [rdi + 0x08], eax
    mov dword [rdi + 0x0C], PE_TEXT_RVA
    mov dword [rdi + 0x10], r12d
    mov dword [rdi + 0x14], PE_HEADERS_SIZE
    mov dword [rdi + 0x24], 0x60000020

    lea rdi, [rbx + 0x1B0]
    mov dword [rdi + 0x00], 0x6164722E
    mov word [rdi + 0x04], 0x6174
    mov eax, [rel pool_len]
    test eax, eax
    jnz .sh_r_v
    mov eax, 1
.sh_r_v:
    mov dword [rdi + 0x08], eax
    mov dword [rdi + 0x0C], r14d
    mov dword [rdi + 0x10], r13d
    mov esi, r12d
    add esi, PE_HEADERS_SIZE
    mov dword [rdi + 0x14], esi
    mov dword [rdi + 0x24], 0x40000040

    lea rdi, [rbx + 0x1D8]
    mov dword [rdi + 0x00], 0x6164692E
    mov word [rdi + 0x04], 0x6174
    mov dword [rdi + 0x08], EMIT_IDATA_SIZE
    mov dword [rdi + 0x0C], r15d
    mov dword [rdi + 0x10], PE_FILE_ALIGN
    add esi, r13d
    mov dword [rdi + 0x14], esi
    mov dword [rdi + 0x24], 0xC0000040

    mov r8, [rel code_len]
    test r8, r8
    jz .copy_rdata
    lea rcx, [rbx + PE_HEADERS_SIZE]
    mov rdx, [rel ptr_code_buf]
    call mem_copy

.copy_rdata:
    mov r8, [rel pool_len]
    test r8, r8
    jz .build_idata
    lea rcx, [rbx + PE_HEADERS_SIZE]
    add rcx, r12
    mov rdx, [rel ptr_pool_buf]
    call mem_copy

.build_idata:
    lea rdi, [rbx + rsi]
    mov eax, r15d
    add eax, EMIT_ILT_OFF
    mov dword [rdi + 0x00], eax
    mov eax, r15d
    add eax, EMIT_DLL_OFF
    mov dword [rdi + 0x0C], eax
    mov eax, r15d
    add eax, EMIT_IAT_OFF
    mov dword [rdi + 0x10], eax

    mov eax, r15d
    add eax, EMIT_HN0_OFF
    mov dword [rdi + EMIT_ILT_OFF + 0x00], eax
    mov dword [rdi + EMIT_IAT_OFF + 0x00], eax
    mov eax, r15d
    add eax, EMIT_HN1_OFF
    mov dword [rdi + EMIT_ILT_OFF + 0x08], eax
    mov dword [rdi + EMIT_IAT_OFF + 0x08], eax
    mov eax, r15d
    add eax, EMIT_HN2_OFF
    mov dword [rdi + EMIT_ILT_OFF + 0x10], eax
    mov dword [rdi + EMIT_IAT_OFF + 0x10], eax

    lea rcx, [rdi + EMIT_HN0_OFF]
    lea rdx, [rel pe_idata_strings]
    mov r8d, 55
    call mem_copy

    mov eax, 1
    jmp .ret

.ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_pe_ovf]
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
    msg_pe_ovf:      db "PE32+ output buffer capacity exceeded", 0

    pe_dos_stub:
        db 0x0E, 0x1F, 0xBA, 0x0E, 0x00, 0xB4, 0x09, 0xCD, 0x21
        db 0xB8, 0x01, 0x4C, 0xCD, 0x21
        db "This program cannot be run in DOS mode.\r\n$"

    pe_idata_strings:
        db 0, 0, "GetStdHandle", 0, 0
        db 0, 0, "WriteFile", 0
        db 0, 0, "ExitProcess", 0
        db "kernel32.dll", 0
