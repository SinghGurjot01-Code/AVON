; ============================================================================
; main.asm — AVON Stage 1 CLI Driver (v0.0.2)
; Implemented commands ONLY:
;   av build <input.av> [-o <output.exe>] [--emit-tokens] [--emit-ast] [--emit-ir]
;   av --version | version
;   av --help    | help
; ============================================================================

section .text

parse_cmdline:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 0x20

    call qword [rel imp_GetCommandLineA]
    mov rsi, rax
    lea rdi, [rel argv_buf]
    xor r12, r12
    xor r13, r13

.skip_ws:
    movzx eax, byte [rsi]
    cmp al, ' '
    je .ws_inc
    cmp al, 9
    je .ws_inc
    test al, al
    jz .done
    cmp r12, ARGV_MAX
    jae .done
    lea rbx, [rdi + r13]
    lea rcx, [rel argv_ptrs]
    mov [rcx + r12*8], rbx
    inc r12
    xor ebx, ebx
.tok_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .tok_end
    cmp al, '"'
    je .toggle_q
    test ebx, ebx
    jnz .store
    cmp al, ' '
    je .tok_end
    cmp al, 9
    je .tok_end
.store:
    lea rcx, [r13 + 1]
    cmp rcx, ARGV_BUF_CAP
    jae .done
    mov [rdi + r13], al
    inc r13
    inc rsi
    jmp .tok_loop
.toggle_q:
    xor ebx, 1
    inc rsi
    jmp .tok_loop
.tok_end:
    mov byte [rdi + r13], 0
    inc r13
    jmp .skip_ws
.ws_inc:
    inc rsi
    jmp .skip_ws
.done:
    mov [rel argv_count], r12
    add rsp, 0x20
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

has_av_ext:
    push rbx
    sub rsp, 0x20
    mov rbx, rcx
    call str_len
    cmp rax, 3
    jb .no
    cmp byte [rbx + rax - 3], '.'
    jne .no
    movzx ecx, byte [rbx + rax - 2]
    or cl, 0x20
    cmp cl, 'a'
    jne .no
    movzx ecx, byte [rbx + rax - 1]
    or cl, 0x20
    cmp cl, 'v'
    jne .no
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop rbx
    ret

make_default_out_path:
    push rbx
    push rsi
    push rdi
    sub rsp, 0x20
    mov rbx, rcx
    call str_len
    mov rsi, rax
    mov rdi, rsi
.find_sep:
    test rdi, rdi
    jz .got_base
    dec rdi
    movzx eax, byte [rbx + rdi]
    cmp al, '\'
    je .after_sep
    cmp al, '/'
    je .after_sep
    jmp .find_sep
.after_sep:
    inc rdi
.got_base:
    mov r8, rsi
    sub r8, rdi
    sub r8, 3
    cmp r8, PATH_BUF_CAP - 5
    jbe .len_ok
    mov r8, PATH_BUF_CAP - 5
.len_ok:
    lea rcx, [rel out_path_buf]
    lea rdx, [rbx + rdi]
    push r8
    sub rsp, 0x28
    call mem_copy
    add rsp, 0x28
    pop r8
    lea rcx, [rel out_path_buf]
    mov byte [rcx + r8 + 0], '.'
    mov byte [rcx + r8 + 1], 'e'
    mov byte [rcx + r8 + 2], 'x'
    mov byte [rcx + r8 + 3], 'e'
    mov byte [rcx + r8 + 4], 0
    add rsp, 0x20
    pop rdi
    pop rsi
    pop rbx
    ret

av_entry:
    sub rsp, 0x28
    call io_init
    call parse_cmdline

    mov dword [rel had_error], 0
    mov dword [rel flag_emit_tokens], 0
    mov dword [rel flag_emit_ast], 0
    mov dword [rel flag_emit_ir], 0
    mov dword [rel flag_has_out], 0
    mov qword [rel in_path_ptr], 0
    mov qword [rel src_len], 0

    cmp qword [rel argv_count], 2
    jb .show_help_err

    lea r12, [rel argv_ptrs]
    mov r13, [r12 + 8]

    mov rcx, r13
    lea rdx, [rel s_flag_ver]
    call cstr_eq
    test eax, eax
    jnz .cmd_version
    mov rcx, r13
    lea rdx, [rel s_cmd_ver]
    call cstr_eq
    test eax, eax
    jnz .cmd_version

    mov rcx, r13
    lea rdx, [rel s_flag_help]
    call cstr_eq
    test eax, eax
    jnz .cmd_help
    mov rcx, r13
    lea rdx, [rel s_flag_h]
    call cstr_eq
    test eax, eax
    jnz .cmd_help
    mov rcx, r13
    lea rdx, [rel s_cmd_help]
    call cstr_eq
    test eax, eax
    jnz .cmd_help

    mov rcx, r13
    lea rdx, [rel s_cmd_build]
    call cstr_eq
    test eax, eax
    jz .err_unknown_cmd

    mov rsi, 2
.arg_loop:
    cmp rsi, [rel argv_count]
    jae .args_done
    mov rbx, [r12 + rsi*8]

    mov rcx, rbx
    lea rdx, [rel s_opt_o]
    call cstr_eq
    test eax, eax
    jnz .opt_out
    mov rcx, rbx
    lea rdx, [rel s_opt_tok]
    call cstr_eq
    test eax, eax
    jnz .opt_tok
    mov rcx, rbx
    lea rdx, [rel s_opt_ast]
    call cstr_eq
    test eax, eax
    jnz .opt_ast
    mov rcx, rbx
    lea rdx, [rel s_opt_ir]
    call cstr_eq
    test eax, eax
    jnz .opt_ir

    cmp byte [rbx], '-'
    je .err_unknown_flag
    cmp qword [rel in_path_ptr], 0
    jne .err_multi_input
    mov [rel in_path_ptr], rbx
    inc rsi
    jmp .arg_loop

.opt_out:
    inc rsi
    cmp rsi, [rel argv_count]
    jae .err_missing_out
    mov rbx, [r12 + rsi*8]
    mov rcx, rbx
    call str_len
    cmp rax, PATH_BUF_CAP
    jae .err_missing_out
    lea r8, [rax + 1]
    lea rcx, [rel out_path_buf]
    mov rdx, rbx
    call mem_copy
    mov dword [rel flag_has_out], 1
    inc rsi
    jmp .arg_loop

.opt_tok:
    mov dword [rel flag_emit_tokens], 1
    inc rsi
    jmp .arg_loop
.opt_ast:
    mov dword [rel flag_emit_ast], 1
    inc rsi
    jmp .arg_loop
.opt_ir:
    mov dword [rel flag_emit_ir], 1
    inc rsi
    jmp .arg_loop

.args_done:
    mov rcx, [rel in_path_ptr]
    test rcx, rcx
    jz .err_no_input
    call has_av_ext
    test eax, eax
    jz .err_bad_ext

    cmp dword [rel flag_has_out], 0
    jne .init_arenas
    mov rcx, [rel in_path_ptr]
    call make_default_out_path

.init_arenas:
    call arenas_init
    test eax, eax
    jz .exit_fail

    mov rcx, [rel in_path_ptr]
    call read_source_file
    test eax, eax
    jz .exit_fail

    call lex_all
    test eax, eax
    jz .exit_fail
    cmp dword [rel flag_emit_tokens], 0
    je .after_emit_tok
    call emit_tokens
.after_emit_tok:

    call parse_program
    test eax, eax
    jz .exit_fail
    cmp dword [rel flag_emit_ast], 0
    je .after_emit_ast
    call emit_ast
.after_emit_ast:

    call sem_check
    test eax, eax
    jz .exit_fail

    call ir_lower
    test eax, eax
    jz .exit_fail

    call opt_run
    test eax, eax
    jz .exit_fail
    cmp dword [rel flag_emit_ir], 0
    je .after_emit_ir
    call emit_ir
.after_emit_ir:

    call codegen_x64
    test eax, eax
    jz .exit_fail

    call pe_build
    test eax, eax
    jz .exit_fail

    lea rcx, [rel out_path_buf]
    mov rdx, [rel ptr_pe_buf]
    mov r8d, [rel pe_len]
    call write_output_file
    test eax, eax
    jz .exit_fail

    lea rcx, [rel s_ok_compiled]
    call print_out_cstr
    mov rcx, [rel in_path_ptr]
    call print_out_cstr
    lea rcx, [rel s_ok_arrow]
    call print_out_cstr
    lea rcx, [rel out_path_buf]
    call print_out_cstr
    lea rcx, [rel s_ok_lp]
    call print_out_cstr
    mov rcx, [rel pe_len]
    call print_u64_out
    lea rcx, [rel s_ok_bytes]
    call print_out_cstr

    xor ecx, ecx
    call qword [rel imp_ExitProcess]

.cmd_version:
    lea rcx, [rel s_version_line]
    call print_out_cstr
    xor ecx, ecx
    call qword [rel imp_ExitProcess]

.cmd_help:
    lea rcx, [rel s_help_text]
    call print_out_cstr
    xor ecx, ecx
    call qword [rel imp_ExitProcess]

.show_help_err:
    lea rcx, [rel s_help_text]
    call print_err_cstr
    jmp .exit_fail

.err_unknown_cmd:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_bad_cmd]
    call diag_err
    jmp .exit_fail
.err_unknown_flag:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_bad_flag]
    call diag_err
    jmp .exit_fail
.err_missing_out:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_miss_out]
    call diag_err
    jmp .exit_fail
.err_multi_input:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_multi_in]
    call diag_err
    jmp .exit_fail
.err_no_input:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_no_in]
    call diag_err
    jmp .exit_fail
.err_bad_ext:
    lea rcx, [rel e001_code]
    lea rdx, [rel msg_bad_ext]
    call diag_err

.exit_fail:
    mov ecx, 1
    call qword [rel imp_ExitProcess]

section .rdata
    s_version_line:  db "avon 0.0.2 (x86_64-windows-pe32+, stage1-asm)\n", 0
    s_help_text:
        db "AVON Compiler v0.0.2 — Simple to write. Fast to run. Powerful when needed.\n"
        db "Usage:\n"
        db "  av build <file.av> [-o <out.exe>] [--emit-tokens] [--emit-ast] [--emit-ir]\n"
        db "  av --version | version\n"
        db "  av --help    | help\n"
        db "\n"
        db "Note: Only the commands above are implemented in v0.0.2.\n", 0

    s_flag_ver:      db "--version", 0
    s_cmd_ver:       db "version", 0
    s_flag_help:     db "--help", 0
    s_flag_h:        db "-h", 0
    s_cmd_help:      db "help", 0
    s_cmd_build:     db "build", 0
    s_opt_o:         db "-o", 0
    s_opt_tok:       db "--emit-tokens", 0
    s_opt_ast:       db "--emit-ast", 0
    s_opt_ir:        db "--emit-ir", 0

    msg_bad_cmd:     db "unknown command (use 'av build <file.av>' or 'av --help')", 0
    msg_bad_flag:    db "unknown flag passed to 'av build'", 0
    msg_miss_out:    db "missing or invalid path after '-o'", 0
    msg_multi_in:    db "only one input .av file is accepted in v0.0.2", 0
    msg_no_in:       db "missing input .av source file", 0
    msg_bad_ext:     db "input file must have the '.av' extension", 0

    s_ok_compiled:   db "Compiled ", 0
    s_ok_arrow:      db " -> ", 0
    s_ok_lp:         db " (", 0
    s_ok_bytes:      db " bytes)\n", 0
