; ============================================================================
; win32.asm — Win32 Console/File I/O, VirtualAlloc Arenas & Byte Utilities
; Imports: kernel32.dll only
; ============================================================================

section .text

; io_init() — caches stdout and stderr handles
io_init:
    sub rsp, 0x28
    mov ecx, STD_OUTPUT_HANDLE
    call qword [rel imp_GetStdHandle]
    mov [rel h_stdout], rax
    mov ecx, STD_ERROR_HANDLE
    call qword [rel imp_GetStdHandle]
    mov [rel h_stderr], rax
    add rsp, 0x28
    ret

; arena_alloc(rcx = size_bytes) -> rax = ptr (or 0 on failure)
arena_alloc:
    sub rsp, 0x28
    mov rdx, rcx
    xor rcx, rcx
    mov r8d, MEM_COMMIT_RESERVE
    mov r9d, PAGE_READWRITE
    call qword [rel imp_VirtualAlloc]
    add rsp, 0x28
    ret

; arenas_init() -> eax (1 ok, 0 err)
arenas_init:
    sub rsp, 0x28
    mov ecx, SRC_BUF_CAP
    mov [rel src_cap], rcx
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_src_buf], rax

    mov ecx, TOK_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_tok_buf], rax

    mov ecx, STR_RAW_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_str_raw_buf], rax

    mov ecx, AST_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_ast_buf], rax

    mov ecx, STMT_LIST_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_stmt_list_buf], rax

    mov ecx, FN_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_fn_buf], rax

    mov ecx, PARAM_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_param_buf], rax

    mov ecx, CALL_ARG_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_call_arg_buf], rax

    mov ecx, IR_ARG_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_ir_arg_buf], rax

    mov ecx, 4096                       ; 1024 fn code offsets (u32)
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_fn_code_offs], rax

    mov ecx, SYM_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_sym_buf], rax

    mov ecx, SCOPE_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_scope_buf], rax

    mov ecx, IR_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_ir_buf], rax

    mov ecx, SLOT_MAP_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_slot_to_pool], rax

    mov ecx, POOL_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_pool_buf], rax

    mov ecx, POOL_META_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_pool_meta_buf], rax

    mov ecx, LOCAL_META_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_local_meta_buf], rax

    mov ecx, LABEL_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_label_offs], rax

    mov ecx, LOCAL_META_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_opt_is_const], rax

    mov ecx, 524288                     ; 65536 * 8 bytes
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_opt_const_val], rax

    mov ecx, FIXUP_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_fixup_buf], rax

    mov ecx, CODE_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_code_buf], rax

    mov ecx, PE_BUF_CAP
    call arena_alloc
    test rax, rax
    jz .fail
    mov [rel ptr_pe_buf], rax

    mov eax, 1
    add rsp, 0x28
    ret
.fail:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_arena_fail]
    call diag_err
    xor eax, eax
    add rsp, 0x28
    ret

; str_len(rcx = cstr) -> rax = length (excluding NUL)
str_len:
    xor rax, rax
.loop:
    cmp byte [rcx + rax], 0
    je .done
    inc rax
    jmp .loop
.done:
    ret

; write_buf(rcx = handle, rdx = ptr, r8d = len)
write_buf:
    sub rsp, 0x38
    test r8d, r8d
    jz .done
    cmp rcx, 0
    je .done
    cmp rcx, INVALID_HANDLE_VALUE
    je .done
    lea r9, [rel io_written]
    mov qword [rsp + 0x20], 0
    call qword [rel imp_WriteFile]
.done:
    add rsp, 0x38
    ret

; print_out_str(rcx = ptr, rdx = len)
print_out_str:
    sub rsp, 0x28
    mov r8d, edx
    mov rdx, rcx
    mov rcx, [rel h_stdout]
    call write_buf
    add rsp, 0x28
    ret

; print_err_str(rcx = ptr, rdx = len)
print_err_str:
    sub rsp, 0x28
    mov r8d, edx
    mov rdx, rcx
    mov rcx, [rel h_stderr]
    call write_buf
    add rsp, 0x28
    ret

; print_out_cstr(rcx = cstr)
print_out_cstr:
    push rbx
    sub rsp, 0x20
    mov rbx, rcx
    call str_len
    mov rdx, rbx
    mov r8d, eax
    mov rcx, [rel h_stdout]
    call write_buf
    add rsp, 0x20
    pop rbx
    ret

; print_err_cstr(rcx = cstr)
print_err_cstr:
    push rbx
    sub rsp, 0x20
    mov rbx, rcx
    call str_len
    mov rdx, rbx
    mov r8d, eax
    mov rcx, [rel h_stderr]
    call write_buf
    add rsp, 0x20
    pop rbx
    ret

; format_u64(rcx = val) -> rdx = ptr, r8 = len (in num_tmp_buf)
format_u64:
    lea r9, [rel num_tmp_buf + 31]
    mov r11, r9
    mov rax, rcx
    mov r10d, 10
    test rax, rax
    jnz .digits
    mov byte [r9], '0'
    dec r9
    jmp .done
.digits:
    test rax, rax
    jz .done
    xor rdx, rdx
    div r10
    add dl, '0'
    mov [r9], dl
    dec r9
    jmp .digits
.done:
    lea rdx, [r9 + 1]
    mov r8, r11
    sub r8, r9
    ret

; print_u64_out(rcx = val)
print_u64_out:
    sub rsp, 0x28
    call format_u64
    mov rcx, [rel h_stdout]
    call write_buf
    add rsp, 0x28
    ret

; print_u64_err(rcx = val)
print_u64_err:
    sub rsp, 0x28
    call format_u64
    mov rcx, [rel h_stderr]
    call write_buf
    add rsp, 0x28
    ret

; mem_eq(rcx = p1, rdx = p2, r8 = len) -> eax (1 equal, 0 not equal)
mem_eq:
    xor rax, rax
.loop:
    cmp rax, r8
    je .yes
    mov r9b, [rcx + rax]
    cmp r9b, [rdx + rax]
    jne .no
    inc rax
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; mem_copy(rcx = dst, rdx = src, r8 = len)
mem_copy:
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rcx, r8
    rep movsb
    pop rdi
    pop rsi
    ret

; cstr_eq(rcx = a, rdx = b) -> eax (1 equal, 0 not)
cstr_eq:
    xor rax, rax
.loop:
    mov r8b, [rcx + rax]
    mov r9b, [rdx + rax]
    cmp r8b, r9b
    jne .no
    test r8b, r8b
    jz .yes
    inc rax
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; read_source_file(rcx = path_cstr) -> eax (1 ok, 0 err)
read_source_file:
    push rbx
    push r12
    sub rsp, 0x48
    mov rdx, GENERIC_READ
    mov r8d, FILE_SHARE_READ
    xor r9, r9
    mov qword [rsp + 0x20], OPEN_EXISTING
    mov qword [rsp + 0x28], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 0x30], 0
    call qword [rel imp_CreateFileA]
    cmp rax, INVALID_HANDLE_VALUE
    je .fail_open
    mov rbx, rax

    mov rcx, rbx
    xor rdx, rdx
    call qword [rel imp_GetFileSize]
    cmp eax, -1
    je .fail_close
    mov r12d, eax

    ; Grow src arena if file exceeds default 1 MiB capacity
    cmp r12, [rel src_cap]
    jbe .cap_ok
    lea rcx, [r12 + 4096]
    call arena_alloc
    test rax, rax
    jz .fail_big
    mov [rel ptr_src_buf], rax
    lea rcx, [r12 + 4096]
    mov [rel src_cap], rcx

.cap_ok:
    mov [rel src_len], r12
    test r12d, r12d
    jz .read_ok
    mov rcx, rbx
    mov rdx, [rel ptr_src_buf]
    mov r8d, r12d
    lea r9, [rel io_read]
    mov qword [rsp + 0x20], 0
    call qword [rel imp_ReadFile]
    test eax, eax
    jz .fail_close
    mov eax, [rel io_read]
    cmp eax, r12d
    jne .fail_close

.read_ok:
    mov rcx, rbx
    call qword [rel imp_CloseHandle]
    mov eax, 1
    jmp .ret

.fail_big:
    mov rcx, rbx
    call qword [rel imp_CloseHandle]
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_arena_fail]
    call diag_err
    xor eax, eax
    jmp .ret

.fail_close:
    mov rcx, rbx
    call qword [rel imp_CloseHandle]
.fail_open:
    lea rcx, [rel e009_code]
    lea rdx, [rel msg_read_fail]
    call diag_err
    xor eax, eax
.ret:
    add rsp, 0x48
    pop r12
    pop rbx
    ret

; write_output_file(rcx = path_cstr, rdx = buf, r8d = len) -> eax (1 ok, 0 err)
write_output_file:
    push rbx
    push r12
    push r13
    sub rsp, 0x40
    mov r12, rdx
    mov r13d, r8d

    mov rdx, GENERIC_WRITE
    xor r8d, r8d
    xor r9, r9
    mov qword [rsp + 0x20], CREATE_ALWAYS
    mov qword [rsp + 0x28], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 0x30], 0
    call qword [rel imp_CreateFileA]
    cmp rax, INVALID_HANDLE_VALUE
    je .fail_open
    mov rbx, rax

    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    lea r9, [rel io_written]
    mov qword [rsp + 0x20], 0
    call qword [rel imp_WriteFile]
    test eax, eax
    jz .fail_close
    mov eax, [rel io_written]
    cmp eax, r13d
    jne .fail_close

    mov rcx, rbx
    call qword [rel imp_CloseHandle]
    mov eax, 1
    jmp .ret

.fail_close:
    mov rcx, rbx
    call qword [rel imp_CloseHandle]
.fail_open:
    lea rcx, [rel e009_code]
    lea rdx, [rel msg_write_fail]
    call diag_err
    xor eax, eax
.ret:
    add rsp, 0x40
    pop r13
    pop r12
    pop rbx
    ret

section .rdata
    msg_arena_fail:  db "VirtualAlloc arena allocation failed", 0
    msg_read_fail:   db "unable to read input source file", 0
    msg_write_fail:  db "unable to write output executable", 0
    s_nl:            db "\n", 0
