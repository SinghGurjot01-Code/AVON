; ============================================================================
; intrinsics.asm — AVON Stage 1.5 Minimal Bootstrap Intrinsics
; Provides the smallest Win32 substrate needed for Stage 2 (av2.av) to compile
; AVON programs and itself in pure AVON:
;   Memory/Bytes: __mem_alloc, __mem_load_u8, __mem_store_u8, __mem_load_i64,
;                 __mem_store_i64, __mem_copy, __str_ptr, __str_len
;   Bitwise:      __bit_and, __bit_or, __bit_xor, __bit_shl, __bit_shr
;   CLI/OS/IO:    __arg_count, __arg_len, __arg_copy, __file_read, __file_write,
;                 __file_delete, __print_buf, __run_exe, __exit
; Zero LLVM. Zero CRT. Imports ONLY kernel32.dll (extended .idata emitted on
; demand only when at least one OS intrinsic is referenced).
; ============================================================================

section .text

; intr_lookup(rcx = name_off, edx = name_len) -> eax = intr_id (1..22 or 0)
intr_lookup:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20
    mov r12, rcx
    mov r13d, edx
    mov rsi, 1
.loop:
    cmp rsi, INTR_COUNT
    ja .none
    lea rbx, [rel intr_names]
    mov rbx, [rbx + rsi*8]              ; cstr ptr
    mov rcx, rbx
    call str_len
    cmp eax, r13d
    jne .next
    mov rcx, [rel ptr_src_buf]
    add rcx, r12
    mov rdx, rbx
    mov r8d, r13d
    call mem_eq
    test eax, eax
    jnz .found
.next:
    inc rsi
    jmp .loop
.found:
    mov eax, esi
    jmp .ret
.none:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; intr_spec(ecx = intr_id) -> eax = argc, edx = ret_ty, r8d = packed param types (4 bytes)
intr_spec:
    mov eax, ecx
    shl rax, 3
    lea rcx, [rel intr_specs]
    movzx edx, byte [rcx + rax + 1]     ; ret_ty
    mov r8d, [rcx + rax + 4]            ; p0 | p1<<8 | p2<<16 | p3<<24
    movzx eax, byte [rcx + rax + 0]     ; argc
    ret

; intr_is_sys(ecx = intr_id) -> eax (1 if requires extended kernel32.dll imports)
intr_is_sys:
    mov eax, ecx
    shl rax, 3
    lea rcx, [rel intr_specs]
    movzx eax, byte [rcx + rax + 2]
    ret

; intr_needs_arg_helper(ecx = intr_id) -> eax (1 if arg_count/len/copy)
intr_needs_arg_helper:
    cmp ecx, INTR_ARG_COUNT
    je .yes
    cmp ecx, INTR_ARG_LEN
    je .yes
    cmp ecx, INTR_ARG_COPY
    je .yes
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; intr_copy_stub(rcx = start_lbl, rdx = end_lbl) -> eax = base_off in code_buf
intr_copy_stub:
    push rbx
    sub rsp, 0x20
    mov rbx, [rel code_len]
    sub rdx, rcx
    call emit_bytes
    mov eax, ebx
    add rsp, 0x20
    pop rbx
    ret

; intr_add_rip_fix(ecx = base_off, rdx = disp_lbl, r8 = start_lbl, r9d = fixup_kind)
intr_add_rip_fix:
    sub rdx, r8
    add ecx, edx                        ; fixup offset inside code_buf
    lea rdx, [rcx + 4]                  ; next_ip offset inside code_buf
    mov r8d, r9d
    xor r9d, r9d
    jmp add_fixup

; Emit all used intrinsic stubs into code_buf, recording intr_code_offs[id]
intr_emit_all_needed:
    push rbx
    push rsi
    push rdi
    push r12
    sub rsp, 0x20

    ; Emit shared arg parser helper first if any __arg_* is used
    cmp dword [rel rt_need_arg_helper], 0
    je .scan_ids
    lea rcx, [rel stub_arg_parse]
    lea rdx, [rel stub_arg_parse_end]
    call intr_copy_stub
    mov [rel intr_arg_helper_off], eax
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sap_fix_cmd + 2]
    lea r8, [rel stub_arg_parse]
    mov r9d, FIX_IAT_GETCMDLINE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sap_fix_bss + 3]
    lea r8, [rel stub_arg_parse]
    mov r9d, FIX_BSS_BASE
    call intr_add_rip_fix

.scan_ids:
    mov rsi, 1
.id_loop:
    cmp rsi, INTR_COUNT
    ja .done
    lea rax, [rel intr_need]
    cmp byte [rax + rsi], 0
    je .id_next

    cmp esi, INTR_MEM_ALLOC
    je .e_mem_alloc
    cmp esi, INTR_MEM_LOAD_U8
    je .e_load_u8
    cmp esi, INTR_MEM_STORE_U8
    je .e_store_u8
    cmp esi, INTR_MEM_LOAD_I64
    je .e_load_i64
    cmp esi, INTR_MEM_STORE_I64
    je .e_store_i64
    cmp esi, INTR_MEM_COPY
    je .e_mem_copy
    cmp esi, INTR_STR_PTR
    je .e_str_ptr
    cmp esi, INTR_STR_LEN
    je .e_str_len
    cmp esi, INTR_BIT_AND
    je .e_bit_and
    cmp esi, INTR_BIT_OR
    je .e_bit_or
    cmp esi, INTR_BIT_XOR
    je .e_bit_xor
    cmp esi, INTR_BIT_SHL
    je .e_bit_shl
    cmp esi, INTR_BIT_SHR
    je .e_bit_shr
    cmp esi, INTR_ARG_COUNT
    je .e_arg_count
    cmp esi, INTR_ARG_LEN
    je .e_arg_len
    cmp esi, INTR_ARG_COPY
    je .e_arg_copy
    cmp esi, INTR_FILE_READ
    je .e_file_read
    cmp esi, INTR_FILE_WRITE
    je .e_file_write
    cmp esi, INTR_FILE_DELETE
    je .e_file_delete
    cmp esi, INTR_PRINT_BUF
    je .e_print_buf
    cmp esi, INTR_RUN_EXE
    je .e_run_exe
    cmp esi, INTR_EXIT
    je .e_exit
    cmp esi, INTR_DIR_CREATE
    je .e_dir_create
    cmp esi, INTR_DIR_REMOVE
    je .e_dir_remove
    cmp esi, INTR_FILE_ATTRS
    je .e_file_attrs
    cmp esi, INTR_DIR_LIST
    je .e_dir_list
    cmp esi, INTR_FILE_SIZE
    je .e_file_size
    jmp .id_next

.e_mem_alloc:
    lea rcx, [rel stub_mem_alloc]
    lea rdx, [rel stub_mem_alloc_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sma_fix_va + 2]
    lea r8, [rel stub_mem_alloc]
    mov r9d, FIX_IAT_VIRTUALALLOC
    call intr_add_rip_fix
    jmp .rec_off

.e_load_u8:
    lea rcx, [rel stub_load_u8]
    lea rdx, [rel stub_load_u8_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_store_u8:
    lea rcx, [rel stub_store_u8]
    lea rdx, [rel stub_store_u8_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_load_i64:
    lea rcx, [rel stub_load_i64]
    lea rdx, [rel stub_load_i64_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_store_i64:
    lea rcx, [rel stub_store_i64]
    lea rdx, [rel stub_store_i64_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_mem_copy:
    lea rcx, [rel stub_mem_copy]
    lea rdx, [rel stub_mem_copy_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_str_ptr:
    lea rcx, [rel stub_str_ptr]
    lea rdx, [rel stub_str_ptr_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_str_len:
    lea rcx, [rel stub_str_len]
    lea rdx, [rel stub_str_len_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_bit_and:
    lea rcx, [rel stub_bit_and]
    lea rdx, [rel stub_bit_and_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_bit_or:
    lea rcx, [rel stub_bit_or]
    lea rdx, [rel stub_bit_or_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_bit_xor:
    lea rcx, [rel stub_bit_xor]
    lea rdx, [rel stub_bit_xor_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_bit_shl:
    lea rcx, [rel stub_bit_shl]
    lea rdx, [rel stub_bit_shl_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_bit_shr:
    lea rcx, [rel stub_bit_shr]
    lea rdx, [rel stub_bit_shr_end]
    call intr_copy_stub
    mov ebx, eax
    jmp .rec_off

.e_arg_count:
    lea rcx, [rel stub_arg_count]
    lea rdx, [rel stub_arg_count_end]
    call intr_copy_stub
    mov ebx, eax
    ; Patch relative call to stub_arg_parse directly inside code_buf!
    lea rdx, [rel sac_fix_parse + 1]
    lea r8, [rel stub_arg_count]
    sub rdx, r8
    add edx, ebx
    mov eax, [rel intr_arg_helper_off]
    lea rcx, [rdx + 4]
    sub eax, ecx
    mov rcx, [rel ptr_code_buf]
    mov [rcx + rdx], eax
    mov ecx, ebx
    lea rdx, [rel sac_fix_bss + 3]
    lea r8, [rel stub_arg_count]
    mov r9d, FIX_BSS_BASE
    call intr_add_rip_fix
    jmp .rec_off

.e_arg_len:
    lea rcx, [rel stub_arg_len]
    lea rdx, [rel stub_arg_len_end]
    call intr_copy_stub
    mov ebx, eax
    lea rdx, [rel sal_fix_parse + 1]
    lea r8, [rel stub_arg_len]
    sub rdx, r8
    add edx, ebx
    mov eax, [rel intr_arg_helper_off]
    lea rcx, [rdx + 4]
    sub eax, ecx
    mov rcx, [rel ptr_code_buf]
    mov [rcx + rdx], eax
    mov ecx, ebx
    lea rdx, [rel sal_fix_bss + 3]
    lea r8, [rel stub_arg_len]
    mov r9d, FIX_BSS_BASE
    call intr_add_rip_fix
    jmp .rec_off

.e_arg_copy:
    lea rcx, [rel stub_arg_copy]
    lea rdx, [rel stub_arg_copy_end]
    call intr_copy_stub
    mov ebx, eax
    lea rdx, [rel sacp_fix_parse + 1]
    lea r8, [rel stub_arg_copy]
    sub rdx, r8
    add edx, ebx
    mov eax, [rel intr_arg_helper_off]
    lea rcx, [rdx + 4]
    sub eax, ecx
    mov rcx, [rel ptr_code_buf]
    mov [rcx + rdx], eax
    mov ecx, ebx
    lea rdx, [rel sacp_fix_bss + 3]
    lea r8, [rel stub_arg_copy]
    mov r9d, FIX_BSS_BASE
    call intr_add_rip_fix
    jmp .rec_off

.e_file_read:
    lea rcx, [rel stub_file_read]
    lea rdx, [rel stub_file_read_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sfr_fix_cf + 2]
    lea r8, [rel stub_file_read]
    mov r9d, FIX_IAT_CREATEFILE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfr_fix_gfs + 2]
    lea r8, [rel stub_file_read]
    mov r9d, FIX_IAT_GETFILESIZE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfr_fix_rf + 2]
    lea r8, [rel stub_file_read]
    mov r9d, FIX_IAT_READFILE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfr_fix_ch1 + 2]
    lea r8, [rel stub_file_read]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfr_fix_ch2 + 2]
    lea r8, [rel stub_file_read]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix
    jmp .rec_off

.e_file_write:
    lea rcx, [rel stub_file_write]
    lea rdx, [rel stub_file_write_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sfw_fix_cf + 2]
    lea r8, [rel stub_file_write]
    mov r9d, FIX_IAT_CREATEFILE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfw_fix_wf + 2]
    lea r8, [rel stub_file_write]
    mov r9d, FIX_IAT_WRITEFILE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfw_fix_ch + 2]
    lea r8, [rel stub_file_write]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix
    jmp .rec_off

.e_file_delete:
    lea rcx, [rel stub_file_delete]
    lea rdx, [rel stub_file_delete_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sfd_fix_del + 2]
    lea r8, [rel stub_file_delete]
    mov r9d, FIX_IAT_DELETEFILE
    call intr_add_rip_fix
    jmp .rec_off

.e_print_buf:
    lea rcx, [rel stub_print_buf]
    lea rdx, [rel stub_print_buf_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel spb_fix_gsh + 2]
    lea r8, [rel stub_print_buf]
    mov r9d, FIX_IAT_GETSTDHANDLE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel spb_fix_wf + 2]
    lea r8, [rel stub_print_buf]
    mov r9d, FIX_IAT_WRITEFILE
    call intr_add_rip_fix
    jmp .rec_off

.e_run_exe:
    lea rcx, [rel stub_run_exe]
    lea rdx, [rel stub_run_exe_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sre_fix_cp + 2]
    lea r8, [rel stub_run_exe]
    mov r9d, FIX_IAT_CREATEPROC
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sre_fix_wait + 2]
    lea r8, [rel stub_run_exe]
    mov r9d, FIX_IAT_WAITOBJ
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sre_fix_gec + 2]
    lea r8, [rel stub_run_exe]
    mov r9d, FIX_IAT_GETEXITCODE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sre_fix_ch1 + 2]
    lea r8, [rel stub_run_exe]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sre_fix_ch2 + 2]
    lea r8, [rel stub_run_exe]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix
    jmp .rec_off

.e_exit:
    lea rcx, [rel stub_exit]
    lea rdx, [rel stub_exit_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sex_fix_ep + 2]
    lea r8, [rel stub_exit]
    mov r9d, FIX_IAT_EXITPROCESS
    call intr_add_rip_fix
    jmp .rec_off

.e_dir_create:
    lea rcx, [rel stub_dir_create]
    lea rdx, [rel stub_dir_create_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sdc_fix_cd + 2]
    lea r8, [rel stub_dir_create]
    mov r9d, FIX_IAT_CREATEDIR
    call intr_add_rip_fix
    jmp .rec_off

.e_dir_remove:
    lea rcx, [rel stub_dir_remove]
    lea rdx, [rel stub_dir_remove_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sdr_fix_rd + 2]
    lea r8, [rel stub_dir_remove]
    mov r9d, FIX_IAT_REMOVEDIR
    call intr_add_rip_fix
    jmp .rec_off

.e_file_attrs:
    lea rcx, [rel stub_file_attrs]
    lea rdx, [rel stub_file_attrs_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sfa_fix_gfa + 2]
    lea r8, [rel stub_file_attrs]
    mov r9d, FIX_IAT_GETFILEATTRS
    call intr_add_rip_fix
    jmp .rec_off

.e_dir_list:
    lea rcx, [rel stub_dir_list]
    lea rdx, [rel stub_dir_list_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sdl_fix_ff + 2]
    lea r8, [rel stub_dir_list]
    mov r9d, FIX_IAT_FINDFIRST
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sdl_fix_fn + 2]
    lea r8, [rel stub_dir_list]
    mov r9d, FIX_IAT_FINDNEXT
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sdl_fix_fc + 2]
    lea r8, [rel stub_dir_list]
    mov r9d, FIX_IAT_FINDCLOSE
    call intr_add_rip_fix
    jmp .rec_off

.e_file_size:
    lea rcx, [rel stub_file_size]
    lea rdx, [rel stub_file_size_end]
    call intr_copy_stub
    mov ebx, eax
    mov ecx, ebx
    lea rdx, [rel sfs_fix_cf + 2]
    lea r8, [rel stub_file_size]
    mov r9d, FIX_IAT_CREATEFILE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfs_fix_gfs + 2]
    lea r8, [rel stub_file_size]
    mov r9d, FIX_IAT_GETFILESIZE
    call intr_add_rip_fix
    mov ecx, ebx
    lea rdx, [rel sfs_fix_ch + 2]
    lea r8, [rel stub_file_size]
    mov r9d, FIX_IAT_CLOSEHANDLE
    call intr_add_rip_fix

.rec_off:
    lea rax, [rel intr_code_offs]
    mov [rax + rsi*4], ebx
.id_next:
    inc rsi
    jmp .id_loop

.done:
    add rsp, 0x20
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; ============================================================================
; Relocatable PIC intrinsic templates (assembled directly by asm64.py!)
; Never executed by av.exe itself — copied verbatim into emitted executables.
; Any RIP-relative IAT/BSS load uses raw `FF 15 00 00 00 00` or `48 8D 1D ...`
; with a label patched by intr_emit_all_needed.
; ============================================================================

stub_load_u8:
    movzx rax, byte [rcx + rdx]
    ret
stub_load_u8_end:

stub_store_u8:
    mov byte [rcx + rdx], r8b
    ret
stub_store_u8_end:

stub_load_i64:
    mov rax, [rcx + rdx]
    ret
stub_load_i64_end:

stub_store_i64:
    mov [rcx + rdx], r8
    ret
stub_store_i64_end:

stub_mem_copy:
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rcx, r8
    rep movsb
    pop rdi
    pop rsi
    ret
stub_mem_copy_end:

stub_str_ptr:
    mov rax, [rcx]
    ret
stub_str_ptr_end:

stub_str_len:
    mov rax, [rcx + 8]
    ret
stub_str_len_end:

stub_bit_and:
    mov rax, rcx
    and rax, rdx
    ret
stub_bit_and_end:

stub_bit_or:
    mov rax, rcx
    or rax, rdx
    ret
stub_bit_or_end:

stub_bit_xor:
    mov rax, rcx
    xor rax, rdx
    ret
stub_bit_xor_end:

stub_bit_shl:
    mov rax, rcx
    mov rcx, rdx
    shl rax, cl
    ret
stub_bit_shl_end:

stub_bit_shr:
    mov rax, rcx
    mov rcx, rdx
    shr rax, cl
    ret
stub_bit_shr_end:

stub_mem_alloc:
    sub rsp, 0x28
    mov rdx, rcx
    xor rcx, rcx
    mov r8d, MEM_COMMIT_RESERVE
    mov r9d, PAGE_READWRITE
sma_fix_va:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [VirtualAlloc]
    add rsp, 0x28
    ret
stub_mem_alloc_end:

stub_exit:
    sub rsp, 0x28
sex_fix_ep:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [ExitProcess]
    int3
stub_exit_end:

stub_print_buf:
    push rbx
    push r12
    sub rsp, 0x38
    mov rbx, rdx
    mov r12, r8
    mov eax, STD_OUTPUT_HANDLE
    test rcx, rcx
    jz spb_go
    mov eax, STD_ERROR_HANDLE
spb_go:
    mov ecx, eax
spb_fix_gsh:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [GetStdHandle]
    mov rcx, rax
    mov rdx, rbx
    mov r8, r12
    lea r9, [rsp + 0x28]
    mov qword [rsp + 0x20], 0
spb_fix_wf:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [WriteFile]
    add rsp, 0x38
    pop r12
    pop rbx
    ret
stub_print_buf_end:

; Shared command-line parser writing into .bss layout:
;   [bss+0x08] parsed flag, [bss+0x10] argc, [bss+0x18] offs[16], [bss+0x58] lens[16], [bss+0xA0] buf[4096]
stub_arg_parse:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x28
sap_fix_bss:
    db 0x48, 0x8D, 0x1D, 0, 0, 0, 0     ; lea rbx, [rip + bss_base]
    cmp qword [rbx + 0x08], 0
    jne sap_done
    mov qword [rbx + 0x08], 1
sap_fix_cmd:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [GetCommandLineA]
    mov rsi, rax
    lea rdi, [rbx + 0xA0]
    xor r12, r12                        ; argc
    xor r13, r13                        ; buf_pos
sap_ws:
    movzx eax, byte [rsi]
    cmp al, ' '
    je sap_ws_inc
    cmp al, 9
    je sap_ws_inc
    test al, al
    jz sap_store_cnt
    cmp r12, 16
    jae sap_store_cnt
    mov r14, r13                        ; arg_start
    mov [rbx + 0x18 + r12*4], r13d
    xor ecx, ecx                        ; in_quote
sap_tok:
    movzx eax, byte [rsi]
    test al, al
    jz sap_tok_end
    cmp al, '"'
    je sap_q
    test ecx, ecx
    jnz sap_ch
    cmp al, ' '
    je sap_tok_end
    cmp al, 9
    je sap_tok_end
sap_ch:
    cmp r13, 4095
    jae sap_tok_end
    mov [rdi + r13], al
    inc r13
    inc rsi
    jmp sap_tok
sap_q:
    xor ecx, 1
    inc rsi
    jmp sap_tok
sap_tok_end:
    mov rax, r13
    sub rax, r14
    mov [rbx + 0x58 + r12*4], eax
    inc r12
    jmp sap_ws
sap_ws_inc:
    inc rsi
    jmp sap_ws
sap_store_cnt:
    mov [rbx + 0x10], r12
sap_done:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
stub_arg_parse_end:

stub_arg_count:
    sub rsp, 0x28
sac_fix_parse:
    db 0xE8, 0, 0, 0, 0                 ; call stub_arg_parse
sac_fix_bss:
    db 0x48, 0x8D, 0x05, 0, 0, 0, 0     ; lea rax, [rip + bss_base]
    mov rax, [rax + 0x10]
    add rsp, 0x28
    ret
stub_arg_count_end:

stub_arg_len:
    push rbx
    sub rsp, 0x20
    mov rbx, rcx
sal_fix_parse:
    db 0xE8, 0, 0, 0, 0                 ; call stub_arg_parse
sac_sal_nop:
sal_fix_bss:
    db 0x48, 0x8D, 0x05, 0, 0, 0, 0     ; lea rax, [rip + bss_base]
    cmp rbx, 0
    jl sal_zero
    cmp rbx, [rax + 0x10]
    jae sal_zero
    mov eax, [rax + 0x58 + rbx*4]
    jmp sal_ret
sal_zero:
    xor eax, eax
sal_ret:
    add rsp, 0x20
    pop rbx
    ret
stub_arg_len_end:

stub_arg_copy:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20
    mov rbx, rcx                        ; idx
    mov r12, rdx                        ; dst
    mov r13, r8                         ; cap
sacp_fix_parse:
    db 0xE8, 0, 0, 0, 0                 ; call stub_arg_parse
sacp_fix_bss:
    db 0x48, 0x8D, 0x05, 0, 0, 0, 0     ; lea rax, [rip + bss_base]
    cmp rbx, 0
    jl sacp_zero
    cmp rbx, [rax + 0x10]
    jae sacp_zero
    mov ecx, [rax + 0x58 + rbx*4]       ; len
    cmp rcx, r13
    jbe sacp_ok
    mov rcx, r13
sacp_ok:
    mov edx, [rax + 0x18 + rbx*4]       ; off
    lea rsi, [rax + 0xA0]
    add rsi, rdx
    mov rdi, r12
    mov rax, rcx
    rep movsb
    jmp sacp_ret
sacp_zero:
    xor eax, eax
sacp_ret:
    add rsp, 0x20
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
stub_arg_copy_end:

; __file_read(rcx=path_ptr, rdx=path_len, r8=dst, r9=cap) -> rax = bytes read (or -1)
stub_file_read:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x258                      ; 6 pushes(48)+0x258(600)+ret(8)=656 (%16==0)
                                        ; [rsp+0x48..0x24F] = 520B NUL-terminated path
    mov r12, r8                         ; dst
    mov r13, r9                         ; cap
    cmp rdx, 511
    ja sfr_err
    lea rdi, [rsp + 0x48]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0

    lea rcx, [rsp + 0x48]
    mov edx, GENERIC_READ
    mov r8d, FILE_SHARE_READ
    xor r9, r9
    mov qword [rsp + 0x20], OPEN_EXISTING
    mov qword [rsp + 0x28], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 0x30], 0
sfr_fix_cf:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CreateFileA]
    cmp rax, INVALID_HANDLE_VALUE
    je sfr_err
    mov rbx, rax

    mov rcx, rbx
    xor rdx, rdx
sfr_fix_gfs:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [GetFileSize]
    cmp eax, -1
    je sfr_fail_close
    mov r14d, eax
    cmp r14, r13
    ja sfr_fail_close
    test r14d, r14d
    jz sfr_done_close

    mov dword [rsp + 0x38], 0
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r14d
    lea r9, [rsp + 0x38]
    mov qword [rsp + 0x20], 0
sfr_fix_rf:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [ReadFile]
    test eax, eax
    jz sfr_fail_close
    mov r14d, [rsp + 0x38]
sfr_done_close:
    mov rcx, rbx
sfr_fix_ch1:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CloseHandle]
    mov eax, r14d
    jmp sfr_ret
sfr_fail_close:
    mov rcx, rbx
sfr_fix_ch2:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CloseHandle]
sfr_err:
    mov rax, -1
sfr_ret:
    add rsp, 0x258
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
stub_file_read_end:

; __file_write(rcx=path_ptr, rdx=path_len, r8=src, r9=len) -> rax = 0 ok, -1 err
stub_file_write:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x258
    mov r12, r8
    mov r13, r9
    cmp rdx, 511
    ja sfw_err
    lea rdi, [rsp + 0x48]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0

    lea rcx, [rsp + 0x48]
    mov edx, GENERIC_WRITE
    xor r8d, r8d
    xor r9, r9
    mov qword [rsp + 0x20], CREATE_ALWAYS
    mov qword [rsp + 0x28], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 0x30], 0
sfw_fix_cf:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CreateFileA]
    cmp rax, INVALID_HANDLE_VALUE
    je sfw_err
    mov rbx, rax

    mov r14d, 0                         ; result = 0
    test r13d, r13d
    jz sfw_close
    mov dword [rsp + 0x38], 0
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    lea r9, [rsp + 0x38]
    mov qword [rsp + 0x20], 0
sfw_fix_wf:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [WriteFile]
    test eax, eax
    jz sfw_bad
    cmp [rsp + 0x38], r13d
    je sfw_close
sfw_bad:
    mov r14, -1
sfw_close:
    mov rcx, rbx
sfw_fix_ch:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CloseHandle]
    mov rax, r14
    jmp sfw_ret
sfw_err:
    mov rax, -1
sfw_ret:
    add rsp, 0x258
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
stub_file_write_end:

; __file_delete(rcx=path_ptr, rdx=path_len) -> rax = 0 ok, -1 err
stub_file_delete:
    push rsi
    push rdi
    sub rsp, 0x238                      ; 2 pushes(16)+0x238(568)+ret(8)=592 (%16==0)
    cmp rdx, 511
    ja sfd_err
    lea rdi, [rsp + 0x28]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x28]
sfd_fix_del:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [DeleteFileA]
    test eax, eax
    jz sfd_err
    xor eax, eax
    jmp sfd_ret
sfd_err:
    mov rax, -1
sfd_ret:
    add rsp, 0x238
    pop rdi
    pop rsi
    ret
stub_file_delete_end:

; __run_exe(rcx=path_ptr, rdx=path_len) -> rax = exit code (or -1 on launch error)
stub_run_exe:
    push rsi
    push rdi
    push rbx
    sub rsp, 0x2E0                      ; 3 pushes(24)+0x2E0(736)+ret(8)=768 (%16==0)
                                        ; [rsp+0x50..0xB7] = STARTUPINFOA (104B)
                                        ; [rsp+0xB8..0xCF] = PROCESS_INFORMATION (24B)
                                        ; [rsp+0xD0..0xD3] = exit_code (4B)
                                        ; [rsp+0xD8..0x2DF] = 520B path
    cmp rdx, 511
    ja sre_err
    lea rdi, [rsp + 0xD8]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0

    lea rdi, [rsp + 0x50]
    xor eax, eax
    mov ecx, 128
    rep stosb
    mov dword [rsp + 0x50], 104

    xor rcx, rcx
    lea rdx, [rsp + 0xD8]
    xor r8, r8
    xor r9, r9
    mov qword [rsp + 0x20], 1
    mov qword [rsp + 0x28], 0
    mov qword [rsp + 0x30], 0
    mov qword [rsp + 0x38], 0
    lea rax, [rsp + 0x50]
    mov [rsp + 0x40], rax
    lea rax, [rsp + 0xB8]
    mov [rsp + 0x48], rax
sre_fix_cp:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CreateProcessA]
    test eax, eax
    jz sre_err

    mov rcx, [rsp + 0xB8]
    mov edx, 0xFFFFFFFF
sre_fix_wait:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [WaitForSingleObject]

    mov dword [rsp + 0xD0], 1
    mov rcx, [rsp + 0xB8]
    lea rdx, [rsp + 0xD0]
sre_fix_gec:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [GetExitCodeProcess]

    mov rcx, [rsp + 0xC0]
sre_fix_ch1:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CloseHandle]
    mov rcx, [rsp + 0xB8]
sre_fix_ch2:
    db 0xFF, 0x15, 0, 0, 0, 0           ; call [CloseHandle]

    mov eax, [rsp + 0xD0]
    jmp sre_ret
sre_err:
    mov rax, -1
sre_ret:
    add rsp, 0x2E0
    pop rbx
    pop rdi
    pop rsi
    ret
stub_run_exe_end:

; __dir_create(rcx=path_ptr, rdx=path_len) -> rax = 0 on ok, -1 on err
stub_dir_create:
    push rsi
    push rdi
    sub rsp, 0x238
    cmp rdx, 511
    ja sdc_err
    lea rdi, [rsp + 0x28]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x28]
    xor edx, edx
sdc_fix_cd:
    db 0xFF, 0x15, 0, 0, 0, 0
    test eax, eax
    jz sdc_err
    xor eax, eax
    jmp sdc_ret
sdc_err:
    mov rax, -1
sdc_ret:
    add rsp, 0x238
    pop rdi
    pop rsi
    ret
stub_dir_create_end:

; __dir_remove(rcx=path_ptr, rdx=path_len) -> rax = 0 on ok, -1 on err
stub_dir_remove:
    push rsi
    push rdi
    sub rsp, 0x238
    cmp rdx, 511
    ja sdr_err
    lea rdi, [rsp + 0x28]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x28]
sdr_fix_rd:
    db 0xFF, 0x15, 0, 0, 0, 0
    test eax, eax
    jz sdr_err
    xor eax, eax
    jmp sdr_ret
sdr_err:
    mov rax, -1
sdr_ret:
    add rsp, 0x238
    pop rdi
    pop rsi
    ret
stub_dir_remove_end:

; __file_attrs(rcx=path_ptr, rdx=path_len) -> rax = u32 attrs, or -1 if missing
stub_file_attrs:
    push rsi
    push rdi
    sub rsp, 0x238
    cmp rdx, 511
    ja sfa_err
    lea rdi, [rsp + 0x28]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x28]
sfa_fix_gfa:
    db 0xFF, 0x15, 0, 0, 0, 0
    cmp eax, -1
    je sfa_err
    mov eax, eax
    jmp sfa_ret
sfa_err:
    mov rax, -1
sfa_ret:
    add rsp, 0x238
    pop rdi
    pop rsi
    ret
stub_file_attrs_end:

; __dir_list(rcx=pat_ptr, rdx=pat_len, r8=out_buf, r9=out_cap) -> rax = bytes written or -1
stub_dir_list:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 0x3A8
    mov r12, r8
    mov r13, r9
    xor r14, r14
    cmp rdx, 511
    ja sdl_err
    lea rdi, [rsp + 0x168]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x168]
    lea rdx, [rsp + 0x20]
sdl_fix_ff:
    db 0xFF, 0x15, 0, 0, 0, 0
    cmp rax, -1
    je sdl_err
    mov rbx, rax
sdl_loop:
    lea rsi, [rsp + 0x4C]
    cmp byte [rsi], 46
    jne sdl_measure
    cmp byte [rsi + 1], 0
    je sdl_next
    cmp byte [rsi + 1], 46
    jne sdl_measure
    cmp byte [rsi + 2], 0
    je sdl_next
sdl_measure:
    xor ecx, ecx
sdl_len_loop:
    cmp byte [rsi + rcx], 0
    je sdl_len_done
    inc rcx
    jmp sdl_len_loop
sdl_len_done:
    lea rax, [r14 + rcx + 1]
    cmp rax, r13
    ja sdl_next
    lea rdi, [r12 + r14]
    add r14, rcx
    rep movsb
    mov byte [r12 + r14], 10
    inc r14
sdl_next:
    mov rcx, rbx
    lea rdx, [rsp + 0x20]
sdl_fix_fn:
    db 0xFF, 0x15, 0, 0, 0, 0
    test eax, eax
    jnz sdl_loop
    mov rcx, rbx
sdl_fix_fc:
    db 0xFF, 0x15, 0, 0, 0, 0
    mov rax, r14
    jmp sdl_ret
sdl_err:
    mov rax, -1
sdl_ret:
    add rsp, 0x3A8
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
stub_dir_list_end:

; __file_size(rcx=path_ptr, rdx=path_len) -> rax = byte size or -1
stub_file_size:
    push rbx
    push rsi
    push rdi
    sub rsp, 0x250
    cmp rdx, 511
    ja sfs_err
    lea rdi, [rsp + 0x48]
    mov rsi, rcx
    mov rcx, rdx
    rep movsb
    mov byte [rdi], 0
    lea rcx, [rsp + 0x48]
    mov edx, 0x80000000
    mov r8d, 1
    xor r9, r9
    mov qword [rsp + 0x20], 3
    mov qword [rsp + 0x28], 0x80
    mov qword [rsp + 0x30], 0
sfs_fix_cf:
    db 0xFF, 0x15, 0, 0, 0, 0
    cmp rax, -1
    je sfs_err
    mov rbx, rax
    mov rcx, rbx
    xor edx, edx
sfs_fix_gfs:
    db 0xFF, 0x15, 0, 0, 0, 0
    mov esi, eax
    mov rcx, rbx
sfs_fix_ch:
    db 0xFF, 0x15, 0, 0, 0, 0
    cmp esi, -1
    je sfs_err
    mov eax, esi
    jmp sfs_ret
sfs_err:
    mov rax, -1
sfs_ret:
    add rsp, 0x250
    pop rdi
    pop rsi
    pop rbx
    ret
stub_file_size_end:

section .rdata
    intr_n0:  db "", 0
    intr_n1:  db "__mem_alloc", 0
    intr_n2:  db "__mem_load_u8", 0
    intr_n3:  db "__mem_store_u8", 0
    intr_n4:  db "__mem_load_i64", 0
    intr_n5:  db "__mem_store_i64", 0
    intr_n6:  db "__mem_copy", 0
    intr_n7:  db "__str_ptr", 0
    intr_n8:  db "__str_len", 0
    intr_n9:  db "__bit_and", 0
    intr_n10: db "__bit_or", 0
    intr_n11: db "__bit_xor", 0
    intr_n12: db "__bit_shl", 0
    intr_n13: db "__bit_shr", 0
    intr_n14: db "__arg_count", 0
    intr_n15: db "__arg_len", 0
    intr_n16: db "__arg_copy", 0
    intr_n17: db "__file_read", 0
    intr_n18: db "__file_write", 0
    intr_n19: db "__file_delete", 0
    intr_n20: db "__print_buf", 0
    intr_n21: db "__run_exe", 0
    intr_n22: db "__exit", 0
    intr_n23: db "__dir_create", 0
    intr_n24: db "__dir_remove", 0
    intr_n25: db "__file_attrs", 0
    intr_n26: db "__dir_list", 0
    intr_n27: db "__file_size", 0

    align 8
    intr_names:
        dq intr_n0, intr_n1, intr_n2, intr_n3, intr_n4, intr_n5, intr_n6, intr_n7
        dq intr_n8, intr_n9, intr_n10, intr_n11, intr_n12, intr_n13, intr_n14, intr_n15
        dq intr_n16, intr_n17, intr_n18, intr_n19, intr_n20, intr_n21, intr_n22
        dq intr_n23, intr_n24, intr_n25, intr_n26, intr_n27

    ; 8 bytes per entry: argc, ret_ty, is_sys, 0, p0, p1, p2, p3
    ; Type IDs (from defs.inc): TY_VOID=1, TY_I64=5, TY_STR=14
    intr_specs:
        db 0, 0, 0, 0,   0, 0, 0, 0        ; 0 (unused)
        db 1, 5, 1, 0,   5, 0, 0, 0        ; 1 __mem_alloc
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 2 __mem_load_u8
        db 3, 1, 0, 0,   5, 5, 5, 0        ; 3 __mem_store_u8
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 4 __mem_load_i64
        db 3, 1, 0, 0,   5, 5, 5, 0        ; 5 __mem_store_i64
        db 3, 1, 0, 0,   5, 5, 5, 0        ; 6 __mem_copy
        db 1, 5, 0, 0,  14, 0, 0, 0        ; 7 __str_ptr
        db 1, 5, 0, 0,  14, 0, 0, 0        ; 8 __str_len
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 9 __bit_and
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 10 __bit_or
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 11 __bit_xor
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 12 __bit_shl
        db 2, 5, 0, 0,   5, 5, 0, 0        ; 13 __bit_shr
        db 0, 5, 1, 0,   0, 0, 0, 0        ; 14 __arg_count
        db 1, 5, 1, 0,   5, 0, 0, 0        ; 15 __arg_len
        db 3, 5, 1, 0,   5, 5, 5, 0        ; 16 __arg_copy
        db 4, 5, 1, 0,   5, 5, 5, 5        ; 17 __file_read
        db 4, 5, 1, 0,   5, 5, 5, 5        ; 18 __file_write
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 19 __file_delete
        db 3, 1, 1, 0,   5, 5, 5, 0        ; 20 __print_buf
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 21 __run_exe
        db 1, 1, 1, 0,   5, 0, 0, 0        ; 22 __exit
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 23 __dir_create
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 24 __dir_remove
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 25 __file_attrs
        db 4, 5, 1, 0,   5, 5, 5, 5        ; 26 __dir_list
        db 2, 5, 1, 0,   5, 5, 0, 0        ; 27 __file_size
