; ============================================================================
; pe_writer.asm — Direct Windows PE32+ Native Executable Emitter (v0.0.5)
; 4 sections: .text, .rdata, .idata, .bss (g_h_stdout, 0 bytes on disk!)
; SizeOfHeaders = 0x400. Deterministic (TimeDateStamp = 0).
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
    sub rsp, 0x28

    mov eax, [rel code_len]
    test eax, eax
    jnz .t_nz
    mov eax, 1
.t_nz:
    mov ecx, PE_FILE_ALIGN
    call align_up_eax
    mov r12d, eax                       ; text_raw_size

    mov eax, [rel code_len]
    test eax, eax
    jnz .t_vsz_ok
    mov eax, 1
.t_vsz_ok:
    add eax, PE_TEXT_RVA
    mov ecx, PE_SECT_ALIGN
    call align_up_eax
    mov r14d, eax                       ; rdata_rva

    mov eax, [rel pool_len]
    test eax, eax
    jnz .r_nz
    mov eax, 1
.r_nz:
    mov ecx, PE_FILE_ALIGN
    call align_up_eax
    mov r13d, eax                       ; rdata_raw_size

    mov eax, [rel pool_len]
    test eax, eax
    jnz .r_vsz_ok
    mov eax, 1
.r_vsz_ok:
    add eax, r14d
    mov ecx, PE_SECT_ALIGN
    call align_up_eax
    mov r15d, eax                       ; idata_rva

    ; bss_rva = idata_rva + 0x1000
    mov eax, r15d
    add eax, PE_SECT_ALIGN
    mov [rsp + 0x20], rax               ; bss_rva

    ; Set IAT base offset & .idata size depending on rt_need_sys
    cmp dword [rel rt_need_sys], 0
    jne .sys_idata_cfg
    mov dword [rel idata_iat_base_off], EMIT_IAT_OFF
    mov dword [rel idata_actual_size], EMIT_IDATA_SIZE
    mov eax, PE_FILE_ALIGN
    jmp .cfg_done
.sys_idata_cfg:
    mov dword [rel idata_iat_base_off], EMIT_IDATA_SYS_IAT_OFF
    mov dword [rel idata_actual_size], 800 ; 20 kernel32.dll imports (< 0x400 raw)
    mov eax, EMIT_IDATA_SYS_RAW_SIZE
.cfg_done:

    mov ebx, PE_HEADERS_SIZE
    add ebx, r12d
    add ebx, r13d
    add ebx, eax
    cmp ebx, PE_BUF_CAP
    ja .ovf
    mov [rel pe_len], rbx

    ; codegen_apply_fixups(rdata_rva, idata_rva, bss_rva)
    mov ecx, r14d
    mov edx, r15d
    mov r8d, [rsp + 0x20]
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
    mov word [rbx + 0x86], 4            ; 4 sections: .text, .rdata, .idata, .bss
    mov dword [rbx + 0x88], 0
    mov dword [rbx + 0x8C], 0
    mov dword [rbx + 0x90], 0
    mov word [rbx + 0x94], 0xF0
    mov word [rbx + 0x96], 0x0022

    mov word [rbx + 0x98 + 0x00], 0x020B
    mov byte [rbx + 0x98 + 0x02], 0
    mov byte [rbx + 0x98 + 0x03], 5
    mov dword [rbx + 0x98 + 0x04], r12d
    mov eax, r13d
    mov ecx, PE_FILE_ALIGN
    cmp dword [rel rt_need_sys], 0
    je .init_sz_ok
    mov ecx, EMIT_IDATA_SYS_RAW_SIZE
.init_sz_ok:
    add eax, ecx
    mov dword [rbx + 0x98 + 0x08], eax
    mov ecx, PE_SECT_ALIGN
    cmp dword [rel rt_need_arg_helper], 0
    je .bss_hdr_ok
    mov ecx, 0x2000                     ; >= EMIT_BSS_SYS_SIZE (0x1100) aligned to 0x1000
.bss_hdr_ok:
    mov dword [rbx + 0x98 + 0x0C], ecx  ; SizeOfUninitializedData (.bss)
    mov dword [rbx + 0x98 + 0x10], PE_TEXT_RVA
    mov dword [rbx + 0x98 + 0x14], PE_TEXT_RVA
    mov dword [rbx + 0x98 + 0x18], PE_IMAGE_BASE_LO
    mov dword [rbx + 0x98 + 0x1C], PE_IMAGE_BASE_HI
    mov dword [rbx + 0x98 + 0x20], PE_SECT_ALIGN
    mov dword [rbx + 0x98 + 0x24], PE_FILE_ALIGN
    mov word [rbx + 0x98 + 0x28], 6
    mov word [rbx + 0x98 + 0x2A], 0
    mov word [rbx + 0x98 + 0x2C], 0
    mov word [rbx + 0x98 + 0x2E], 5
    mov word [rbx + 0x98 + 0x30], 6
    mov word [rbx + 0x98 + 0x32], 0
    mov eax, [rsp + 0x20]
    add eax, ecx                        ; bss_rva + align(.bss) = SizeOfImage
    mov dword [rbx + 0x98 + 0x38], eax
    mov dword [rbx + 0x98 + 0x3C], PE_HEADERS_SIZE
    mov word [rbx + 0x98 + 0x44], 3
    mov word [rbx + 0x98 + 0x46], 0x0100
    mov dword [rbx + 0x98 + 0x48], 0x00400000
    mov dword [rbx + 0x98 + 0x50], 0x00040000
    mov dword [rbx + 0x98 + 0x58], 0x00100000
    mov dword [rbx + 0x98 + 0x60], 0x00001000
    mov dword [rbx + 0x98 + 0x6C], 16
    mov dword [rbx + 0x98 + 0x78], r15d
    mov dword [rbx + 0x98 + 0x7C], EMIT_IDT_SIZE
    mov eax, r15d
    add eax, [rel idata_iat_base_off]
    mov dword [rbx + 0x98 + 0xD0], eax
    mov eax, EMIT_IAT_SIZE
    cmp dword [rel rt_need_sys], 0
    je .iat_sz_ok
    mov eax, EMIT_IDATA_SYS_IAT_SIZE
.iat_sz_ok:
    mov dword [rbx + 0x98 + 0xD4], eax

    ; .text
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

    ; .rdata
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

    ; .idata
    lea rdi, [rbx + 0x1D8]
    mov dword [rdi + 0x00], 0x6164692E
    mov word [rdi + 0x04], 0x6174
    mov eax, [rel idata_actual_size]
    mov dword [rdi + 0x08], eax
    mov dword [rdi + 0x0C], r15d
    mov eax, PE_FILE_ALIGN
    cmp dword [rel rt_need_sys], 0
    je .id_raw_ok
    mov eax, EMIT_IDATA_SYS_RAW_SIZE
.id_raw_ok:
    mov dword [rdi + 0x10], eax
    add esi, r13d
    mov dword [rdi + 0x14], esi
    mov dword [rdi + 0x24], 0xC0000040

    ; .bss (0 bytes on disk, zero-initialized by Windows loader)
    lea rdi, [rbx + 0x200]
    mov dword [rdi + 0x00], 0x7373622E  ; ".bss"
    mov eax, 16
    cmp dword [rel rt_need_arg_helper], 0
    je .bss_vsz_ok
    mov eax, EMIT_BSS_SYS_SIZE
.bss_vsz_ok:
    mov dword [rdi + 0x08], eax         ; VirtualSize
    mov eax, [rsp + 0x20]
    mov dword [rdi + 0x0C], eax         ; VirtualAddress = bss_rva
    mov dword [rdi + 0x10], 0           ; SizeOfRawData = 0
    mov dword [rdi + 0x14], 0           ; PointerToRawData = 0
    mov dword [rdi + 0x24], 0xC0000080  ; UNINIT_DATA | READ | WRITE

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
    cmp dword [rel rt_need_sys], 0
    jne .build_sys_idata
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

.build_sys_idata:
    ; Extended 20-import kernel32.dll .idata:
    ;   0x00 IDT (40B), 0x28 ILT (168B), 0xD0 IAT (168B), 0x178 Hint/Name + DLL
    mov eax, r15d
    add eax, 0x28
    mov dword [rdi + 0x00], eax         ; OriginalFirstThunk = ILT
    mov eax, r15d
    add eax, EMIT_IDATA_SYS_IAT_OFF
    mov dword [rdi + 0x10], eax         ; FirstThunk = IAT

    mov r12d, 0x178                     ; cursor inside .idata for hint/name table
    xor r13d, r13d                      ; import index 0..19
.si_loop:
    cmp r13d, 20
    jae .si_dll
    ; Write thunk RVA (r15d + r12d) into ILT[i] and IAT[i]
    mov eax, r15d
    add eax, r12d
    mov [rdi + 0x28 + r13*8], eax
    mov [rdi + EMIT_IDATA_SYS_IAT_OFF + r13*8], eax
    ; Write 2-byte hint = 0
    mov word [rdi + r12], 0
    add r12d, 2
    ; Copy ASCII name + NUL
    lea rax, [rel pe_sys_imp_names]
    mov rdx, [rax + r13*8]
    push rdx
    sub rsp, 0x28
    mov rcx, rdx
    call str_len
    add rsp, 0x28
    pop rdx
    lea r8, [rax + 1]                   ; include NUL
    lea rcx, [rdi + r12]
    push r8
    sub rsp, 0x28
    call mem_copy
    add rsp, 0x28
    pop r8
    add r12d, r8d
    ; 2-byte align next hint/name entry
    test r12d, 1
    jz .si_next
    inc r12d
.si_next:
    inc r13d
    jmp .si_loop
.si_dll:
    mov eax, r15d
    add eax, r12d
    mov dword [rdi + 0x0C], eax         ; Name RVA = "kernel32.dll"
    lea rcx, [rdi + r12]
    lea rdx, [rel pe_sys_dll_name]
    mov r8d, 13
    call mem_copy
    add r12d, 13
    ; Record exact .idata VirtualSize in section header [rbx + 0x1D8 + 0x08]
    mov dword [rbx + 0x1D8 + 0x08], r12d
    mov eax, 1
    jmp .ret

.ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_pe_ovf]
    call diag_err
    xor eax, eax

.ret:
    add rsp, 0x28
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

    pe_sys_dll_name: db "kernel32.dll", 0
    pe_sn0:  db "GetStdHandle", 0
    pe_sn1:  db "WriteFile", 0
    pe_sn2:  db "ExitProcess", 0
    pe_sn3:  db "VirtualAlloc", 0
    pe_sn4:  db "GetCommandLineA", 0
    pe_sn5:  db "CreateFileA", 0
    pe_sn6:  db "ReadFile", 0
    pe_sn7:  db "CloseHandle", 0
    pe_sn8:  db "DeleteFileA", 0
    pe_sn9:  db "CreateProcessA", 0
    pe_sn10: db "WaitForSingleObject", 0
    pe_sn11: db "GetExitCodeProcess", 0
    pe_sn12: db "GetFileSize", 0
    pe_sn13: db "VirtualFree", 0
    pe_sn14: db "CreateDirectoryA", 0
    pe_sn15: db "RemoveDirectoryA", 0
    pe_sn16: db "GetFileAttributesA", 0
    pe_sn17: db "FindFirstFileA", 0
    pe_sn18: db "FindNextFileA", 0
    pe_sn19: db "FindClose", 0

    align 8
    pe_sys_imp_names:
        dq pe_sn0, pe_sn1, pe_sn2, pe_sn3, pe_sn4, pe_sn5, pe_sn6
        dq pe_sn7, pe_sn8, pe_sn9, pe_sn10, pe_sn11, pe_sn12, pe_sn13
        dq pe_sn14, pe_sn15, pe_sn16, pe_sn17, pe_sn18, pe_sn19
