; ============================================================================
; lexer.asm — AVON v0.0.2 Lexer
; Supports all v0.0.1 tokens plus:
;   keywords: let, mut, true, false
;   literals: integer (dec, 0x hex, 0b bin, '_' separators), char ('a', '\n')
;   punctuation: ':', '=', '-'
; ============================================================================

section .text

; lex_push_tok(ecx = kind, edx = line, r8d = col, r9d = len, [rsp+0x28] = val)
lex_push_tok:
    push r12
    sub rsp, 0x20
    mov rax, [rel tok_count]
    cmp rax, TOK_CAP
    jae .overflow
    mov r10, rax
    shl r10, 5
    mov r11, [rel ptr_tok_buf]
    add r11, r10
    mov dword [r11 + 0x00], ecx
    mov dword [r11 + 0x04], edx
    mov dword [r11 + 0x08], r8d
    mov dword [r11 + 0x0C], r9d
    mov r12, [rsp + 0x50]
    mov qword [r11 + 0x10], r12
    mov qword [r11 + 0x18], 0
    inc rax
    mov [rel tok_count], rax
    mov eax, 1
    add rsp, 0x20
    pop r12
    ret
.overflow:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_tok_ovf]
    call diag_err
    xor eax, eax
    add rsp, 0x20
    pop r12
    ret

; lex_all() -> eax (1 ok, 0 err)
lex_all:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x40                       ; 7 pushes + 0x40 + ret = 128 (%16==0)

    mov qword [rel tok_count], 0
    mov qword [rel str_raw_len], 0
    xor rsi, rsi
    mov rdi, [rel src_len]
    mov r12, [rel ptr_src_buf]
    mov r13d, 1                         ; line
    mov r14d, 1                         ; col

.loop:
    cmp rsi, rdi
    jae .eof

    movzx eax, byte [r12 + rsi]

    cmp al, ' '
    je .skip_ws
    cmp al, 9
    je .skip_ws
    cmp al, 13
    je .handle_cr
    cmp al, 10
    je .handle_lf
    cmp al, '/'
    je .handle_slash

    cmp al, '('
    je .tok_lparen
    cmp al, ')'
    je .tok_rparen
    cmp al, '{'
    je .tok_lbrace
    cmp al, '}'
    je .tok_rbrace
    cmp al, ';'
    je .tok_semi
    cmp al, ':'
    je .tok_colon
    cmp al, ','
    je .tok_comma
    cmp al, '='
    je .handle_eq
    cmp al, '-'
    je .handle_minus
    cmp al, '+'
    je .tok_plus
    cmp al, '*'
    je .tok_star
    cmp al, '%'
    je .tok_percent
    cmp al, '!'
    je .handle_bang
    cmp al, '<'
    je .handle_lt
    cmp al, '>'
    je .handle_gt
    cmp al, '&'
    je .handle_amp
    cmp al, '|'
    je .handle_pipe
    cmp al, '.'
    je .handle_dot

    cmp al, '"'
    je .handle_string
    cmp al, 0x27                        ; single quote '\''
    je .handle_char

    ; Integer literal [0-9]
    cmp al, '0'
    jb .chk_alpha
    cmp al, '9'
    jbe .handle_int

.chk_alpha:
    cmp al, '_'
    je .handle_ident
    cmp al, 'A'
    jb .bad_char
    cmp al, 'Z'
    jbe .handle_ident
    cmp al, 'a'
    jb .bad_char
    cmp al, 'z'
    jbe .handle_ident
    jmp .bad_char

.skip_ws:
    inc rsi
    inc r14d
    jmp .loop

.handle_cr:
    mov ebx, r13d
    mov r15d, r14d
    inc rsi
    cmp rsi, rdi
    jae .emit_nl
    cmp byte [r12 + rsi], 10
    jne .emit_nl
    inc rsi
.emit_nl:
    mov ecx, TOK_NEWLINE
    mov edx, ebx
    mov r8d, r15d
    xor r9d, r9d
    mov qword [rsp + 0x20], 0
    call lex_push_tok
    test eax, eax
    jz .fail
    inc r13d
    mov r14d, 1
    jmp .loop

.handle_lf:
    mov ebx, r13d
    mov r15d, r14d
    inc rsi
    jmp .emit_nl

.handle_slash:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .tok_slash
    movzx ebx, byte [r12 + rax]
    cmp bl, '/'
    je .line_comment
    cmp bl, '*'
    je .block_comment
    jmp .tok_slash

.line_comment:
    add rsi, 2
    add r14d, 2
.lc_loop:
    cmp rsi, rdi
    jae .loop
    movzx eax, byte [r12 + rsi]
    cmp al, 10
    je .loop
    cmp al, 13
    je .loop
    inc rsi
    inc r14d
    jmp .lc_loop

.block_comment:
    mov ebx, r13d
    mov r15d, r14d
    add rsi, 2
    add r14d, 2
.bc_loop:
    cmp rsi, rdi
    jae .bc_unterm
    movzx eax, byte [r12 + rsi]
    cmp al, '*'
    je .bc_maybe_end
    cmp al, 13
    je .bc_cr
    cmp al, 10
    je .bc_lf
    inc rsi
    inc r14d
    jmp .bc_loop
.bc_maybe_end:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .bc_unterm
    cmp byte [r12 + rax], '/'
    jne .bc_not_end
    add rsi, 2
    add r14d, 2
    jmp .loop
.bc_not_end:
    inc rsi
    inc r14d
    jmp .bc_loop
.bc_cr:
    inc rsi
    cmp rsi, rdi
    jae .bc_inc_line
    cmp byte [r12 + rsi], 10
    jne .bc_inc_line
    inc rsi
.bc_inc_line:
    inc r13d
    mov r14d, 1
    jmp .bc_loop
.bc_lf:
    inc rsi
    inc r13d
    mov r14d, 1
    jmp .bc_loop
.bc_unterm:
    lea rcx, [rel e014_code]
    lea rdx, [rel msg_unterm_cmt]
    mov r8d, ebx
    mov r9d, r15d
    call diag_err_at
    jmp .fail

.tok_lparen:  mov ecx, TOK_LPAREN
    jmp .emit_single
.tok_rparen:  mov ecx, TOK_RPAREN
    jmp .emit_single
.tok_lbrace:  mov ecx, TOK_LBRACE
    jmp .emit_single
.tok_rbrace:  mov ecx, TOK_RBRACE
    jmp .emit_single
.tok_semi:    mov ecx, TOK_SEMI
    jmp .emit_single
.tok_colon:   mov ecx, TOK_COLON
    jmp .emit_single
.tok_comma:   mov ecx, TOK_COMMA
    jmp .emit_single
.handle_minus:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .minus_one
    cmp byte [r12 + rax], '>'
    jne .minus_one
    mov ecx, TOK_ARROW
    jmp .emit_double
.minus_one:
    mov ecx, TOK_MINUS
    jmp .emit_single
.tok_plus:    mov ecx, TOK_PLUS
    jmp .emit_single
.tok_star:    mov ecx, TOK_STAR
    jmp .emit_single
.tok_slash:   mov ecx, TOK_SLASH
    jmp .emit_single
.tok_percent: mov ecx, TOK_PERCENT
.emit_single:
    mov edx, r13d
    mov r8d, r14d
    mov r9d, 1
    mov qword [rsp + 0x20], rsi
    call lex_push_tok
    test eax, eax
    jz .fail
    inc rsi
    inc r14d
    jmp .loop

.emit_double:
    mov edx, r13d
    mov r8d, r14d
    mov r9d, 2
    mov qword [rsp + 0x20], rsi
    call lex_push_tok
    test eax, eax
    jz .fail
    add rsi, 2
    add r14d, 2
    jmp .loop

.handle_eq:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .eq_one
    cmp byte [r12 + rax], '='
    jne .eq_one
    mov ecx, TOK_EQEQ
    jmp .emit_double
.eq_one:
    mov ecx, TOK_EQ
    jmp .emit_single

.handle_bang:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .bang_one
    cmp byte [r12 + rax], '='
    jne .bang_one
    mov ecx, TOK_NEQ
    jmp .emit_double
.bang_one:
    mov ecx, TOK_BANG
    jmp .emit_single

.handle_lt:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .lt_one
    cmp byte [r12 + rax], '='
    jne .lt_one
    mov ecx, TOK_LE
    jmp .emit_double
.lt_one:
    mov ecx, TOK_LT
    jmp .emit_single

.handle_gt:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .gt_one
    cmp byte [r12 + rax], '='
    jne .gt_one
    mov ecx, TOK_GE
    jmp .emit_double
.gt_one:
    mov ecx, TOK_GT
    jmp .emit_single

.handle_amp:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .bad_char
    cmp byte [r12 + rax], '&'
    jne .bad_char
    mov ecx, TOK_ANDAND
    jmp .emit_double

.handle_pipe:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .bad_char
    cmp byte [r12 + rax], '|'
    jne .bad_char
    mov ecx, TOK_OROR
    jmp .emit_double

.handle_dot:
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .bad_char
    cmp byte [r12 + rax], '.'
    jne .bad_char
    lea rax, [rsi + 2]
    cmp rax, rdi
    jae .dotdot
    cmp byte [r12 + rax], '='
    jne .dotdot
    mov ecx, TOK_DOTDOTEQ
    mov edx, r13d
    mov r8d, r14d
    mov r9d, 3
    mov qword [rsp + 0x20], rsi
    call lex_push_tok
    test eax, eax
    jz .fail
    add rsi, 3
    add r14d, 3
    jmp .loop
.dotdot:
    mov ecx, TOK_DOTDOT
    jmp .emit_double

; ---- Integer literal (dec, 0x hex, 0b bin, '_' separators) ----
.handle_int:
    mov r15, rsi                        ; start offset
    mov [rsp + 0x28], r14               ; start col
    xor rbx, rbx                        ; accumulated u64 value
    mov dword [rsp + 0x30], 10          ; base = 10
    mov dword [rsp + 0x34], 0           ; digit count

    ; Check 0x / 0b prefix
    cmp al, '0'
    jne .int_loop
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .int_loop
    movzx ecx, byte [r12 + rax]
    or cl, 0x20
    cmp cl, 'x'
    je .int_hex
    cmp cl, 'b'
    je .int_bin
    jmp .int_loop

.int_hex:
    mov dword [rsp + 0x30], 16
    add rsi, 2
    add r14d, 2
    jmp .int_loop
.int_bin:
    mov dword [rsp + 0x30], 2
    add rsi, 2
    add r14d, 2

.int_loop:
    cmp rsi, rdi
    jae .int_done
    movzx eax, byte [r12 + rsi]
    cmp al, '_'
    je .int_sep
    mov ecx, [rsp + 0x30]
    cmp ecx, 16
    je .int_chk_hex
    cmp ecx, 2
    je .int_chk_bin
    ; base 10
    cmp al, '0'
    jb .int_done
    cmp al, '9'
    ja .int_done
    sub eax, '0'
    jmp .int_accum
.int_chk_bin:
    cmp al, '0'
    je .int_bin_ok
    cmp al, '1'
    je .int_bin_ok
    jmp .int_done
.int_bin_ok:
    sub eax, '0'
    jmp .int_accum
.int_chk_hex:
    cmp al, '0'
    jb .int_done
    cmp al, '9'
    jbe .int_hex_d
    mov ecx, eax
    or ecx, 0x20
    cmp ecx, 'a'
    jb .int_done
    cmp ecx, 'f'
    ja .int_done
    sub ecx, 'a'
    add ecx, 10
    mov eax, ecx
    jmp .int_accum
.int_hex_d:
    sub eax, '0'
.int_accum:
    mov r9d, eax                        ; digit value
    mov rax, rbx
    mov r10d, [rsp + 0x30]              ; base
    mul r10                             ; rdx:rax = val * base
    test rdx, rdx
    jnz .int_ovf
    add rax, r9
    jc .int_ovf
    mov rbx, rax
    inc dword [rsp + 0x34]
    inc rsi
    inc r14d
    jmp .int_loop
.int_sep:
    inc rsi
    inc r14d
    jmp .int_loop

.int_done:
    cmp dword [rsp + 0x34], 0
    je .bad_char                        ; e.g. bare "0x" or "0b"
    ; Reject single trailing '.' (float not yet implemented in Stage 1),
    ; but allow '..' / '..=' range operators immediately after integer literals!
    cmp rsi, rdi
    jae .int_push
    cmp byte [r12 + rsi], '.'
    jne .int_push
    lea rax, [rsi + 1]
    cmp rax, rdi
    jae .err_float_unimpl
    cmp byte [r12 + rax], '.'
    jne .err_float_unimpl
.int_push:
    mov r9, rsi
    sub r9, r15                         ; lexeme len
    mov ecx, TOK_INT
    mov edx, r13d
    mov r8, [rsp + 0x28]
    mov [rsp + 0x20], rbx               ; u64 value
    call lex_push_tok
    test eax, eax
    jz .fail
    jmp .loop

.int_ovf:
    lea rcx, [rel e024_code]
    lea rdx, [rel msg_int_lit_ovf]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail

.err_float_unimpl:
    lea rcx, [rel e025_code]
    lea rdx, [rel msg_float_unimpl]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail

; ---- Identifiers & Keywords ----
.handle_ident:
    mov r15, rsi
    mov ebx, r14d
.id_loop:
    inc rsi
    inc r14d
    cmp rsi, rdi
    jae .id_done
    movzx eax, byte [r12 + rsi]
    cmp al, '_'
    je .id_loop
    cmp al, '0'
    jb .id_done
    cmp al, '9'
    jbe .id_loop
    cmp al, 'A'
    jb .id_done
    cmp al, 'Z'
    jbe .id_loop
    cmp al, 'a'
    jb .id_done
    cmp al, 'z'
    jbe .id_loop
.id_done:
    mov r9, rsi
    sub r9, r15                         ; length
    mov ecx, TOK_IDENT
    cmp r9, 2
    je .kw_len2
    cmp r9, 3
    je .kw_len3
    cmp r9, 4
    je .kw_len4
    cmp r9, 5
    je .kw_len5
    cmp r9, 6
    je .kw_len6
    cmp r9, 8
    je .kw_len8
    jmp .id_push

.kw_len2:
    cmp word [r12 + r15], 0x6E66        ; "fn"
    je .kw_fn
    cmp word [r12 + r15], 0x7361        ; "as"
    je .kw_as
    cmp word [r12 + r15], 0x6669        ; "if"
    je .kw_if
    cmp word [r12 + r15], 0x6E69        ; "in"
    je .kw_in
    jmp .id_push
.kw_fn:
    mov ecx, TOK_KW_FN
    jmp .id_push
.kw_as:
    mov ecx, TOK_KW_AS
    jmp .id_push
.kw_if:
    mov ecx, TOK_KW_IF
    jmp .id_push
.kw_in:
    mov ecx, TOK_KW_IN
    jmp .id_push

.kw_len3:
    cmp byte [r12 + r15], 'l'
    jne .kw3_mut
    cmp byte [r12 + r15 + 1], 'e'
    jne .id_push
    cmp byte [r12 + r15 + 2], 't'
    jne .id_push
    mov ecx, TOK_KW_LET
    jmp .id_push
.kw3_mut:
    cmp byte [r12 + r15], 'm'
    jne .kw3_for
    cmp byte [r12 + r15 + 1], 'u'
    jne .id_push
    cmp byte [r12 + r15 + 2], 't'
    jne .id_push
    mov ecx, TOK_KW_MUT
    jmp .id_push
.kw3_for:
    cmp byte [r12 + r15], 'f'
    jne .id_push
    cmp byte [r12 + r15 + 1], 'o'
    jne .id_push
    cmp byte [r12 + r15 + 2], 'r'
    jne .id_push
    mov ecx, TOK_KW_FOR
    jmp .id_push

.kw_len4:
    cmp dword [r12 + r15], 0x65757274   ; "true"
    je .kw_true
    cmp dword [r12 + r15], 0x65736C65   ; "else"
    je .kw_else
    cmp dword [r12 + r15], 0x706F6F6C   ; "loop"
    je .kw_loop
    jmp .id_push
.kw_true:
    mov ecx, TOK_KW_TRUE
    jmp .id_push
.kw_else:
    mov ecx, TOK_KW_ELSE
    jmp .id_push
.kw_loop:
    mov ecx, TOK_KW_LOOP
    jmp .id_push

.kw_len5:
    cmp dword [r12 + r15], 0x736C6166   ; "fals"
    jne .kw5_while
    cmp byte [r12 + r15 + 4], 'e'
    jne .id_push
    mov ecx, TOK_KW_FALSE
    jmp .id_push
.kw5_while:
    cmp dword [r12 + r15], 0x6C696877   ; "whil"
    jne .kw5_break
    cmp byte [r12 + r15 + 4], 'e'
    jne .id_push
    mov ecx, TOK_KW_WHILE
    jmp .id_push
.kw5_break:
    cmp dword [r12 + r15], 0x61657262   ; "brea"
    jne .id_push
    cmp byte [r12 + r15 + 4], 'k'
    jne .id_push
    mov ecx, TOK_KW_BREAK
    jmp .id_push

.kw_len6:
    cmp dword [r12 + r15], 0x75746572   ; "retu"
    jne .id_push
    cmp word [r12 + r15 + 4], 0x6E72    ; "rn"
    jne .id_push
    mov ecx, TOK_KW_RETURN
    jmp .id_push

.kw_len8:
    cmp dword [r12 + r15], 0x746E6F63   ; "cont"
    jne .id_push
    cmp dword [r12 + r15 + 4], 0x65756E69 ; "inue"
    jne .id_push
    mov ecx, TOK_KW_CONTINUE

.id_push:
    mov edx, r13d
    mov r8d, ebx
    mov qword [rsp + 0x20], r15
    call lex_push_tok
    test eax, eax
    jz .fail
    jmp .loop

; ---- Char Literal ('a', '\n', '\'', '\\', '\0') ----
.handle_char:
    mov [rsp + 0x28], r14               ; start col
    inc rsi                             ; consume opening '\''
    inc r14d
    cmp rsi, rdi
    jae .ch_unterm
    movzx eax, byte [r12 + rsi]
    cmp al, 0x27                        ; empty ''
    je .ch_bad
    cmp al, 10
    je .ch_unterm
    cmp al, 13
    je .ch_unterm
    cmp al, '\'
    je .ch_esc
    mov ebx, eax
    inc rsi
    inc r14d
    jmp .ch_close
.ch_esc:
    inc rsi
    inc r14d
    cmp rsi, rdi
    jae .ch_unterm
    movzx eax, byte [r12 + rsi]
    cmp al, 'n'
    je .ce_n
    cmp al, 'r'
    je .ce_r
    cmp al, 't'
    je .ce_t
    cmp al, '\'
    je .ce_bs
    cmp al, 0x27
    je .ce_sq
    cmp al, '"'
    je .ce_dq
    cmp al, '0'
    je .ce_0
    jmp .ch_bad_esc
.ce_n:  mov ebx, 10
    jmp .ce_adv
.ce_r:  mov ebx, 13
    jmp .ce_adv
.ce_t:  mov ebx, 9
    jmp .ce_adv
.ce_bs: mov ebx, '\'
    jmp .ce_adv
.ce_sq: mov ebx, 0x27
    jmp .ce_adv
.ce_dq: mov ebx, '"'
    jmp .ce_adv
.ce_0:  xor ebx, ebx
.ce_adv:
    inc rsi
    inc r14d
.ch_close:
    cmp rsi, rdi
    jae .ch_unterm
    cmp byte [r12 + rsi], 0x27
    jne .ch_bad
    inc rsi
    inc r14d
    mov ecx, TOK_CHAR
    mov edx, r13d
    mov r8, [rsp + 0x28]
    mov r9d, 1
    mov qword [rsp + 0x20], rbx
    call lex_push_tok
    test eax, eax
    jz .fail
    jmp .loop
.ch_unterm:
    lea rcx, [rel e002_code]
    lea rdx, [rel msg_unterm_chr]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail
.ch_bad_esc:
    lea rcx, [rel e003_code]
    lea rdx, [rel msg_bad_esc]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail
.ch_bad:
    lea rcx, [rel e003_code]
    lea rdx, [rel msg_bad_chr]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail

; ---- String Literal ("...") ----
.handle_string:
    mov [rsp + 0x28], r14
    mov r15, [rel str_raw_len]
    inc rsi
    inc r14d
.str_loop:
    cmp rsi, rdi
    jae .str_unterm
    movzx eax, byte [r12 + rsi]
    cmp al, '"'
    je .str_close
    cmp al, 10
    je .str_unterm
    cmp al, 13
    je .str_unterm
    cmp al, '\'
    je .str_escape
    mov rbx, [rel str_raw_len]
    cmp rbx, STR_RAW_CAP
    jae .str_ovf
    mov rcx, [rel ptr_str_raw_buf]
    mov [rcx + rbx], al
    inc rbx
    mov [rel str_raw_len], rbx
    inc rsi
    inc r14d
    jmp .str_loop

.str_escape:
    mov ebx, r14d
    inc rsi
    inc r14d
    cmp rsi, rdi
    jae .str_unterm
    movzx eax, byte [r12 + rsi]
    cmp al, 'n'
    je .esc_n
    cmp al, 'r'
    je .esc_r
    cmp al, 't'
    je .esc_t
    cmp al, '\'
    je .esc_bs
    cmp al, '"'
    je .esc_q
    cmp al, '0'
    je .esc_0
    lea rcx, [rel e003_code]
    lea rdx, [rel msg_bad_esc]
    mov r8d, r13d
    mov r9d, ebx
    call diag_err_at
    jmp .fail
.esc_n:  mov al, 10
    jmp .esc_store
.esc_r:  mov al, 13
    jmp .esc_store
.esc_t:  mov al, 9
    jmp .esc_store
.esc_bs: mov al, '\'
    jmp .esc_store
.esc_q:  mov al, '"'
    jmp .esc_store
.esc_0:  xor eax, eax
.esc_store:
    mov rbx, [rel str_raw_len]
    cmp rbx, STR_RAW_CAP
    jae .str_ovf
    mov rcx, [rel ptr_str_raw_buf]
    mov [rcx + rbx], al
    inc rbx
    mov [rel str_raw_len], rbx
    inc rsi
    inc r14d
    jmp .str_loop

.str_close:
    inc rsi
    inc r14d
    mov r9, [rel str_raw_len]
    sub r9, r15
    mov ecx, TOK_STRING
    mov edx, r13d
    mov r8, [rsp + 0x28]
    mov qword [rsp + 0x20], r15
    call lex_push_tok
    test eax, eax
    jz .fail
    jmp .loop

.str_unterm:
    lea rcx, [rel e002_code]
    lea rdx, [rel msg_unterm_str]
    mov r8d, r13d
    mov r9, [rsp + 0x28]
    call diag_err_at
    jmp .fail

.str_ovf:
    lea rcx, [rel e013_code]
    lea rdx, [rel msg_str_ovf]
    call diag_err
    jmp .fail

.bad_char:
    lea rcx, [rel e004_code]
    lea rdx, [rel msg_bad_char]
    mov r8d, r13d
    mov r9d, r14d
    call diag_err_at
    jmp .fail

.eof:
    mov ecx, TOK_EOF
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    mov qword [rsp + 0x20], 0
    call lex_push_tok
    test eax, eax
    jz .fail
    mov eax, 1
    jmp .ret

.fail:
    xor eax, eax
.ret:
    add rsp, 0x40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; print_escaped_bytes(rcx = ptr, rdx = len)
print_escaped_bytes:
    push rbx
    push rsi
    push r12
    push r13
    sub rsp, 0x28
    mov r12, rcx
    mov r13, rdx
    xor rsi, rsi
.loop:
    cmp rsi, r13
    jae .done
    movzx eax, byte [r12 + rsi]
    cmp al, 10
    je .p_n
    cmp al, 13
    je .p_r
    cmp al, 9
    je .p_t
    cmp al, '\'
    je .p_bs
    cmp al, '"'
    je .p_q
    cmp al, 0
    je .p_0
    lea rcx, [r12 + rsi]
    mov edx, 1
    call print_out_str
    jmp .next
.p_n:  lea rcx, [rel esc_n_s]
    call print_out_cstr
    jmp .next
.p_r:  lea rcx, [rel esc_r_s]
    call print_out_cstr
    jmp .next
.p_t:  lea rcx, [rel esc_t_s]
    call print_out_cstr
    jmp .next
.p_bs: lea rcx, [rel esc_bs_s]
    call print_out_cstr
    jmp .next
.p_q:  lea rcx, [rel esc_q_s]
    call print_out_cstr
    jmp .next
.p_0:  lea rcx, [rel esc_0_s]
    call print_out_cstr
.next:
    inc rsi
    jmp .loop
.done:
    add rsp, 0x28
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

; emit_tokens() — prints token table for --emit-tokens
emit_tokens:
    push rbx
    push rsi
    push r12
    sub rsp, 0x20
    lea rcx, [rel s_tok_hdr]
    call print_out_cstr
    xor rsi, rsi
    mov r12, [rel ptr_tok_buf]
.loop:
    cmp rsi, [rel tok_count]
    jae .done
    mov rbx, rsi
    shl rbx, 5
    add rbx, r12
    mov eax, [rbx + 0x00]
    cmp eax, TOK_EOF
    je .k_eof
    cmp eax, TOK_IDENT
    je .k_ident
    cmp eax, TOK_KW_FN
    je .k_fn
    cmp eax, TOK_STRING
    je .k_str
    cmp eax, TOK_LPAREN
    je .k_lp
    cmp eax, TOK_RPAREN
    je .k_rp
    cmp eax, TOK_LBRACE
    je .k_lb
    cmp eax, TOK_RBRACE
    je .k_rb
    cmp eax, TOK_SEMI
    je .k_semi
    cmp eax, TOK_NEWLINE
    je .k_nl
    cmp eax, TOK_KW_LET
    je .k_let
    cmp eax, TOK_KW_MUT
    je .k_mut
    cmp eax, TOK_KW_TRUE
    je .k_true
    cmp eax, TOK_KW_FALSE
    je .k_false
    cmp eax, TOK_INT
    je .k_int
    cmp eax, TOK_CHAR
    je .k_char
    cmp eax, TOK_COLON
    je .k_col
    cmp eax, TOK_EQ
    je .k_eq
    cmp eax, TOK_MINUS
    je .k_minus
    cmp eax, TOK_PLUS
    je .k_plus
    cmp eax, TOK_STAR
    je .k_star
    cmp eax, TOK_SLASH
    je .k_slash
    cmp eax, TOK_PERCENT
    je .k_pct
    cmp eax, TOK_EQEQ
    je .k_eqeq
    cmp eax, TOK_NEQ
    je .k_neq
    cmp eax, TOK_LT
    je .k_lt
    cmp eax, TOK_LE
    je .k_le
    cmp eax, TOK_GT
    je .k_gt
    cmp eax, TOK_GE
    je .k_ge
    cmp eax, TOK_ANDAND
    je .k_and
    cmp eax, TOK_OROR
    je .k_or
    cmp eax, TOK_BANG
    je .k_bang
    cmp eax, TOK_KW_AS
    je .k_as
    cmp eax, TOK_KW_IF
    je .k_if
    cmp eax, TOK_KW_ELSE
    je .k_else
    cmp eax, TOK_KW_WHILE
    je .k_while
    cmp eax, TOK_KW_FOR
    je .k_for
    cmp eax, TOK_KW_IN
    je .k_in
    cmp eax, TOK_KW_LOOP
    je .k_loop
    cmp eax, TOK_KW_BREAK
    je .k_break
    cmp eax, TOK_KW_CONTINUE
    je .k_cont
    cmp eax, TOK_DOTDOT
    je .k_dd
    cmp eax, TOK_DOTDOTEQ
    je .k_ddeq
    cmp eax, TOK_COMMA
    je .k_comma
    cmp eax, TOK_ARROW
    je .k_arrow
    lea rcx, [rel tk_ret]
    jmp .print_kind
.k_ddeq:  lea rcx, [rel tk_ddeq]
    jmp .print_kind
.k_comma: lea rcx, [rel tk_comma]
    jmp .print_kind
.k_arrow: lea rcx, [rel tk_arrow]
    jmp .print_kind
.k_as:    lea rcx, [rel tk_as]
    jmp .print_kind
.k_if:    lea rcx, [rel tk_if]
    jmp .print_kind
.k_else:  lea rcx, [rel tk_else]
    jmp .print_kind
.k_while: lea rcx, [rel tk_while]
    jmp .print_kind
.k_for:   lea rcx, [rel tk_for]
    jmp .print_kind
.k_in:    lea rcx, [rel tk_in]
    jmp .print_kind
.k_loop:  lea rcx, [rel tk_loop]
    jmp .print_kind
.k_break: lea rcx, [rel tk_break]
    jmp .print_kind
.k_cont:  lea rcx, [rel tk_cont]
    jmp .print_kind
.k_dd:    lea rcx, [rel tk_dd]
    jmp .print_kind
.k_minus: lea rcx, [rel tk_minus]
    jmp .print_kind
.k_plus:  lea rcx, [rel tk_plus]
    jmp .print_kind
.k_star:  lea rcx, [rel tk_star]
    jmp .print_kind
.k_slash: lea rcx, [rel tk_slash]
    jmp .print_kind
.k_pct:   lea rcx, [rel tk_pct]
    jmp .print_kind
.k_eqeq:  lea rcx, [rel tk_eqeq]
    jmp .print_kind
.k_neq:   lea rcx, [rel tk_neq]
    jmp .print_kind
.k_lt:    lea rcx, [rel tk_lt]
    jmp .print_kind
.k_le:    lea rcx, [rel tk_le]
    jmp .print_kind
.k_gt:    lea rcx, [rel tk_gt]
    jmp .print_kind
.k_ge:    lea rcx, [rel tk_ge]
    jmp .print_kind
.k_and:   lea rcx, [rel tk_and]
    jmp .print_kind
.k_or:    lea rcx, [rel tk_or]
    jmp .print_kind
.k_bang:  lea rcx, [rel tk_bang]
    jmp .print_kind
.k_eof:   lea rcx, [rel tk_eof]
    jmp .print_kind
.k_ident: lea rcx, [rel tk_ident]
    jmp .print_kind
.k_fn:    lea rcx, [rel tk_fn]
    jmp .print_kind
.k_str:   lea rcx, [rel tk_str]
    jmp .print_kind
.k_lp:    lea rcx, [rel tk_lp]
    jmp .print_kind
.k_rp:    lea rcx, [rel tk_rp]
    jmp .print_kind
.k_lb:    lea rcx, [rel tk_lb]
    jmp .print_kind
.k_rb:    lea rcx, [rel tk_rb]
    jmp .print_kind
.k_semi:  lea rcx, [rel tk_semi]
    jmp .print_kind
.k_nl:    lea rcx, [rel tk_nl]
    jmp .print_kind
.k_let:   lea rcx, [rel tk_let]
    jmp .print_kind
.k_mut:   lea rcx, [rel tk_mut]
    jmp .print_kind
.k_true:  lea rcx, [rel tk_true]
    jmp .print_kind
.k_false: lea rcx, [rel tk_false]
    jmp .print_kind
.k_int:   lea rcx, [rel tk_int]
    jmp .print_kind
.k_char:  lea rcx, [rel tk_char]
    jmp .print_kind
.k_col:   lea rcx, [rel tk_col]
    jmp .print_kind
.k_eq:    lea rcx, [rel tk_eq]
.print_kind:
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_colon]
    call print_out_cstr
    mov ecx, [rbx + 0x08]
    call print_u64_out

    mov eax, [rbx + 0x00]
    cmp eax, TOK_IDENT
    je .p_ident
    cmp eax, TOK_KW_FN
    je .p_ident
    cmp eax, TOK_KW_LET
    je .p_ident
    cmp eax, TOK_KW_MUT
    je .p_ident
    cmp eax, TOK_KW_TRUE
    je .p_ident
    cmp eax, TOK_KW_FALSE
    je .p_ident
    cmp eax, TOK_STRING
    je .p_str
    cmp eax, TOK_INT
    je .p_int
    cmp eax, TOK_CHAR
    je .p_int
    jmp .eol

.p_ident:
    lea rcx, [rel s_space]
    call print_out_cstr
    mov rcx, [rel ptr_src_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_out_str
    jmp .eol

.p_str:
    lea rcx, [rel s_sp_quote]
    call print_out_cstr
    mov rcx, [rel ptr_str_raw_buf]
    add rcx, [rbx + 0x10]
    mov edx, [rbx + 0x0C]
    call print_escaped_bytes
    lea rcx, [rel s_quote]
    call print_out_cstr
    jmp .eol

.p_int:
    lea rcx, [rel s_space]
    call print_out_cstr
    mov rcx, [rbx + 0x10]
    call print_u64_out

.eol:
    lea rcx, [rel s_nl]
    call print_out_cstr
    inc rsi
    jmp .loop
.done:
    add rsp, 0x20
    pop r12
    pop rsi
    pop rbx
    ret

section .rdata
    msg_tok_ovf:      db "token buffer capacity exceeded", 0
    msg_str_ovf:      db "string buffer capacity exceeded", 0
    msg_unterm_str:   db "unterminated string literal", 0
    msg_unterm_chr:   db "unterminated character literal", 0
    msg_unterm_cmt:   db "unterminated block comment", 0
    msg_bad_esc:      db "invalid escape sequence in literal", 0
    msg_bad_chr:      db "invalid character literal (expected exactly one character)", 0
    msg_bad_char:     db "unexpected character in source file", 0
    msg_int_lit_ovf:  db "integer literal exceeds maximum u64 range", 0
    msg_float_unimpl: db "floating-point literals are scheduled for Stage 2 / v0.0.6", 0

    esc_n_s:         db "\\n", 0
    esc_r_s:         db "\\r", 0
    esc_t_s:         db "\\t", 0
    esc_bs_s:        db "\\\\", 0
    esc_q_s:         db "\\\"", 0
    esc_0_s:         db "\\0", 0

    s_tok_hdr:       db "=== TOKENS ===\n", 0
    tk_eof:          db "EOF     ", 0
    tk_ident:        db "IDENT   ", 0
    tk_fn:           db "KW_FN   ", 0
    tk_let:          db "KW_LET  ", 0
    tk_mut:          db "KW_MUT  ", 0
    tk_true:         db "KW_TRUE ", 0
    tk_false:        db "KW_FALS ", 0
    tk_str:          db "STRING  ", 0
    tk_int:          db "INT     ", 0
    tk_char:         db "CHAR    ", 0
    tk_lp:           db "LPAREN  ", 0
    tk_rp:           db "RPAREN  ", 0
    tk_lb:           db "LBRACE  ", 0
    tk_rb:           db "RBRACE  ", 0
    tk_semi:         db "SEMI    ", 0
    tk_col:          db "COLON   ", 0
    tk_eq:           db "EQ      ", 0
    tk_minus:        db "MINUS   ", 0
    tk_plus:         db "PLUS    ", 0
    tk_star:         db "STAR    ", 0
    tk_slash:        db "SLASH   ", 0
    tk_pct:          db "PERCENT ", 0
    tk_eqeq:         db "EQEQ    ", 0
    tk_neq:          db "NEQ     ", 0
    tk_lt:           db "LT      ", 0
    tk_le:           db "LE      ", 0
    tk_gt:           db "GT      ", 0
    tk_ge:           db "GE      ", 0
    tk_and:          db "ANDAND  ", 0
    tk_or:           db "OROR    ", 0
    tk_bang:         db "BANG    ", 0
    tk_as:           db "KW_AS   ", 0
    tk_if:           db "KW_IF   ", 0
    tk_else:         db "KW_ELSE ", 0
    tk_while:        db "KW_WHIL ", 0
    tk_for:          db "KW_FOR  ", 0
    tk_in:           db "KW_IN   ", 0
    tk_loop:         db "KW_LOOP ", 0
    tk_break:        db "KW_BRK  ", 0
    tk_cont:         db "KW_CONT ", 0
    tk_dd:           db "DOTDOT  ", 0
    tk_ddeq:         db "DOTDOTE ", 0
    tk_comma:        db "COMMA   ", 0
    tk_arrow:        db "ARROW   ", 0
    tk_ret:          db "KW_RET  ", 0
    tk_nl:           db "NEWLINE ", 0
    s_colon:         db ":", 0
    s_space:         db " ", 0
    s_sp_quote:      db " \"", 0
    s_quote:         db "\"", 0
