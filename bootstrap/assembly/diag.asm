; ============================================================================
; diag.asm — Structured Multi-Line Source-Excerpt Diagnostics (v0.0.2)
; Preserves v0.0.1 first-line format:
;   error[E0xx]: <message> at line <L>, col <C>
; And appends source excerpt when source is loaded:
;     --> <file>:<L>:<C>
;     <L> | <line text>
;         | <spaces>^
;   [  = note: <note>]
; ============================================================================

section .text

; diag_err(rcx = code_cstr, rdx = msg_cstr)
diag_err:
    push r12
    push r13
    sub rsp, 0x28
    mov r12, rcx
    mov r13, rdx
    mov dword [rel had_error], 1

    lea rcx, [rel s_err_prefix]
    call print_err_cstr
    mov rcx, r12
    call print_err_cstr
    lea rcx, [rel s_err_mid]
    call print_err_cstr
    mov rcx, r13
    call print_err_cstr
    lea rcx, [rel s_nl]
    call print_err_cstr

    add rsp, 0x28
    pop r13
    pop r12
    ret

; diag_print_excerpt(ecx = line_1based, edx = col_1based)
diag_print_excerpt:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x20

    mov r12d, ecx                       ; target line
    mov r13d, edx                       ; target col
    mov r14, [rel ptr_src_buf]
    mov r15, [rel src_len]
    test r14, r14
    jz .done
    test r15, r15
    jz .done
    test r12d, r12d
    jz .done

    ; Print "  --> <file>:<line>:<col>\n"
    lea rcx, [rel s_arrow_loc]
    call print_err_cstr
    mov rcx, [rel in_path_ptr]
    test rcx, rcx
    jz .no_file
    call print_err_cstr
.no_file:
    lea rcx, [rel s_colon_e]
    call print_err_cstr
    mov ecx, r12d
    call print_u64_err
    lea rcx, [rel s_colon_e]
    call print_err_cstr
    mov ecx, r13d
    call print_u64_err
    lea rcx, [rel s_nl]
    call print_err_cstr

    ; Find byte offset of target line in src_buf
    xor rsi, rsi
    mov ebx, 1                          ; cur_line
.find_line:
    cmp ebx, r12d
    je .found_line
    cmp rsi, r15
    jae .done
    movzx eax, byte [r14 + rsi]
    cmp al, 13
    je .fl_cr
    cmp al, 10
    je .fl_lf
    inc rsi
    jmp .find_line
.fl_cr:
    inc rsi
    cmp rsi, r15
    jae .fl_inc
    cmp byte [r14 + rsi], 10
    jne .fl_inc
    inc rsi
.fl_inc:
    inc ebx
    jmp .find_line
.fl_lf:
    inc rsi
    inc ebx
    jmp .find_line

.found_line:
    ; Measure line length up to CR, LF, or EOF
    mov rdi, rsi
.find_end:
    cmp rdi, r15
    jae .got_end
    movzx eax, byte [r14 + rdi]
    cmp al, 13
    je .got_end
    cmp al, 10
    je .got_end
    inc rdi
    jmp .find_end
.got_end:
    ; Print "  <line> | <source>\n"
    lea rcx, [rel s_gutter_pre]
    call print_err_cstr
    mov ecx, r12d
    call print_u64_err
    lea rcx, [rel s_gutter_mid]
    call print_err_cstr
    lea rcx, [r14 + rsi]
    mov rdx, rdi
    sub rdx, rsi
    call print_err_str
    lea rcx, [rel s_nl]
    call print_err_cstr

    ; Print caret line: "  <spaces> | <spaces>^\n"
    lea rcx, [rel s_gutter_pre]
    call print_err_cstr
    ; Space count = digits(r12d)
    mov ecx, r12d
    call format_u64
    ; r8 = digit count
    xor rbx, rbx
    lea rdi, [rel caret_buf]
.sp_num:
    cmp rbx, r8
    jae .sp_num_done
    mov byte [rdi + rbx], ' '
    inc rbx
    jmp .sp_num
.sp_num_done:
    mov rcx, rdi
    mov rdx, rbx
    call print_err_str
    lea rcx, [rel s_gutter_mid]
    call print_err_cstr

    ; Column padding (clamped to 240)
    mov ecx, r13d
    cmp ecx, 1
    jbe .caret_now
    dec ecx
    cmp ecx, 240
    jbe .pad_ok
    mov ecx, 240
.pad_ok:
    xor rbx, rbx
.sp_col:
    cmp ebx, ecx
    jae .sp_col_done
    mov byte [rdi + rbx], ' '
    inc ebx
    jmp .sp_col
.sp_col_done:
    mov rcx, rdi
    mov rdx, rbx
    call print_err_str
.caret_now:
    lea rcx, [rel s_caret_nl]
    call print_err_cstr

.done:
    add rsp, 0x20
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; diag_err_at(rcx = code_cstr, rdx = msg_cstr, r8d = line, r9d = col)
diag_err_at:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x28
    mov r12, rcx
    mov r13, rdx
    mov r14d, r8d
    mov r15d, r9d
    mov dword [rel had_error], 1

    lea rcx, [rel s_err_prefix]
    call print_err_cstr
    mov rcx, r12
    call print_err_cstr
    lea rcx, [rel s_err_mid]
    call print_err_cstr
    mov rcx, r13
    call print_err_cstr
    lea rcx, [rel s_at_line]
    call print_err_cstr
    mov ecx, r14d
    call print_u64_err
    lea rcx, [rel s_col]
    call print_err_cstr
    mov ecx, r15d
    call print_u64_err
    lea rcx, [rel s_nl]
    call print_err_cstr

    mov ecx, r14d
    mov edx, r15d
    call diag_print_excerpt

    add rsp, 0x28
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; diag_err_at_note(rcx = code, rdx = msg, r8d = line, r9d = col, [rsp+0x28] = note_cstr, [rsp+0x30] = note_line_u32)
diag_err_at_note:
    push r12
    push r13
    sub rsp, 0x28
    ; caller args shifted by 0x38 (push+push+sub+ret = 0x40? push(8)+push(8)+sub(0x28)+ret(8)=0x38!)
    mov r12, [rsp + 0x60]               ; 0x38 + 0x28
    mov r13d, [rsp + 0x68]              ; 0x38 + 0x30
    call diag_err_at
    test r12, r12
    jz .done
    lea rcx, [rel s_note_pre]
    call print_err_cstr
    mov rcx, r12
    call print_err_cstr
    test r13d, r13d
    jz .end_nl
    mov ecx, r13d
    call print_u64_err
.end_nl:
    lea rcx, [rel s_nl]
    call print_err_cstr
.done:
    add rsp, 0x28
    pop r13
    pop r12
    ret

section .rdata
    s_err_prefix:    db "error[", 0
    s_err_mid:       db "]: ", 0
    s_at_line:       db " at line ", 0
    s_col:           db ", col ", 0
    s_arrow_loc:     db "  --> ", 0
    s_colon_e:       db ":", 0
    s_gutter_pre:    db "  ", 0
    s_gutter_mid:    db " | ", 0
    s_caret_nl:      db "^\n", 0
    s_note_pre:      db "  = note: ", 0

    e001_code:       db "E001", 0
    e002_code:       db "E002", 0
    e003_code:       db "E003", 0
    e004_code:       db "E004", 0
    e005_code:       db "E005", 0
    e006_code:       db "E006", 0
    e007_code:       db "E007", 0
    e008_code:       db "E008", 0
    e009_code:       db "E009", 0
    e010_code:       db "E010", 0
    e011_code:       db "E011", 0
    e012_code:       db "E012", 0
    e013_code:       db "E013", 0
    e014_code:       db "E014", 0
    e020_code:       db "E020", 0
    e021_code:       db "E021", 0
    e022_code:       db "E022", 0
    e023_code:       db "E023", 0
    e024_code:       db "E024", 0
    e025_code:       db "E025", 0
    e026_code:       db "E026", 0
    e027_code:       db "E027", 0
    e028_code:       db "E028", 0
    e040_code:       db "E040", 0
    e041_code:       db "E041", 0
    e050_code:       db "E050", 0
    e051_code:       db "E051", 0
    e052_code:       db "E052", 0
    e053_code:       db "E053", 0
    e054_code:       db "E054", 0
    e055_code:       db "E055", 0
