; ============================================================================
; ir.asm — AVON v0.0.4 Target-Independent A-IR Generator
; Lowers nested blocks, if/else if/else, while, loop, for .. / ..= (overflow-
; safe at MAX!), break, continue, and scoped shadowing via stamped sym_ids.
; ============================================================================

section .text

ir_emit:
    sub rsp, 0x28
    mov rax, [rel ir_count]
    cmp rax, IR_CAP
    jae .overflow
    mov r10, rax
    shl r10, 5
    add r10, [rel ptr_ir_buf]
    mov dword [r10 + 0x00], ecx
    mov dword [r10 + 0x04], edx
    mov qword [r10 + 0x08], r8
    mov qword [r10 + 0x10], r9
    mov qword [r10 + 0x18], 0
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

alloc_temp:
    mov rax, [rel temp_count]
    inc rax
    mov [rel temp_count], rax
    dec rax
    add rax, [rel local_count]
    ret

alloc_label:
    mov rax, [rel label_count]
    inc rax
    mov [rel label_count], rax
    dec rax
    ret

lower_expr:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x30
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LIT_INT
    je .le_int
    cmp eax, AST_LIT_BOOL
    je .le_bc
    cmp eax, AST_LIT_CHAR
    je .le_bc
    cmp eax, AST_VAR_REF
    je .le_var
    cmp eax, AST_UNARY
    je .le_un
    cmp eax, AST_CAST
    je .le_cast
    cmp eax, AST_BINARY
    je .le_bin
    mov eax, -1
    jmp .ret
.le_int:
    mov r9, [rbx + 0x10]
    cmp dword [rbx + 0x0C], 0
    je .li_pos
    neg r9
.li_pos:
    call alloc_temp
    mov r12d, eax
    mov ecx, IR_LOAD_CONST
    mov edx, r12d
    mov r8d, [rbx + 0x18]
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_bc:
    call alloc_temp
    mov r12d, eax
    mov ecx, IR_LOAD_CONST
    mov edx, r12d
    mov r8d, [rbx + 0x18]
    mov r9d, [rbx + 0x0C]
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_var:
    mov ecx, [rbx + 0x18]
    call sym_ptr
    mov r13d, [rax + 0x1C]
    mov r14d, [rax + 0x0C]
    call alloc_temp
    mov r12d, eax
    mov ecx, IR_LOAD_LOCAL
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_un:
    mov ecx, [rbx + 0x10]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r13d, eax
    call alloc_temp
    mov r12d, eax
    mov r8d, [rbx + 0x0C]
    shl r8, 32
    mov eax, [rbx + 0x18]
    or r8, rax
    mov ecx, IR_UNOP
    mov edx, r12d
    mov r9d, r13d
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_cast:
    mov ecx, [rbx + 0x10]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r13d, eax
    call alloc_temp
    mov r12d, eax
    mov r8d, [rbx + 0x0C]
    shl r8, 32
    mov eax, [rbx + 0x14]
    or r8, rax
    mov ecx, IR_CAST
    mov edx, r12d
    mov r9d, r13d
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_bin:
    mov r14d, [rbx + 0x0C]
    cmp r14d, BIN_AND
    je .le_and
    cmp r14d, BIN_OR
    je .le_or
    mov ecx, [rbx + 0x10]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r13d, eax
    mov ecx, [rbx + 0x14]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r15d, eax
    call alloc_temp
    mov r12d, eax
    mov r8d, r14d
    shl r8, 32
    mov eax, [rbx + 0x1C]
    or r8, rax
    mov r9d, r13d
    shl r9, 32
    mov eax, r15d
    or r9, rax
    mov ecx, IR_BINOP
    mov edx, r12d
    call ir_emit
    test eax, eax
    jz .fail
    mov eax, r12d
    jmp .ret
.le_and:
    call alloc_temp
    mov r12d, eax
    call alloc_label
    mov r14d, eax
    call alloc_label
    mov r15d, eax
    mov ecx, [rbx + 0x10]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r8d, eax
    mov ecx, IR_JZ
    mov edx, r14d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov ecx, [rbx + 0x14]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r8d, eax
    mov ecx, IR_MOV_TMP
    mov edx, r12d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov ecx, IR_JMP
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LOAD_CONST
    mov edx, r12d
    mov r8d, TY_BOOL
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov eax, r12d
    jmp .ret
.le_or:
    call alloc_temp
    mov r12d, eax
    call alloc_label
    mov r14d, eax
    call alloc_label
    mov r15d, eax
    mov ecx, [rbx + 0x10]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r8d, eax
    mov ecx, IR_JNZ
    mov edx, r14d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov ecx, [rbx + 0x14]
    call lower_expr
    cmp eax, -1
    je .ret
    mov r8d, eax
    mov ecx, IR_MOV_TMP
    mov edx, r12d
    xor r9, r9
    call ir_emit
    mov ecx, IR_JMP
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LOAD_CONST
    mov edx, r12d
    mov r8d, TY_BOOL
    mov r9d, 1
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov eax, r12d
    jmp .ret
.fail:
    mov eax, -1
.ret:
    add rsp, 0x30
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

emit_store_expr:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov ecx, r8d
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LIT_STR
    je .st_str
    cmp eax, AST_LIT_INT
    je .st_int
    cmp eax, AST_LIT_BOOL
    je .st_bc
    cmp eax, AST_LIT_CHAR
    je .st_bc
    cmp eax, AST_VAR_REF
    je .st_var
    mov ecx, r14d
    call lower_expr
    cmp eax, -1
    je .fail
    mov r9d, eax
    mov ecx, IR_STORE_TMP
    mov edx, r13d
    mov r8d, r12d
    call ir_emit
    jmp .ret
.st_var:
    mov ecx, [rbx + 0x18]
    call sym_ptr
    mov r14d, [rax + 0x1C]
    mov r9d, [rax + 0x0C]
    mov edx, r13d
    shl edx, 8
    or edx, r9d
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
    mov r8, [rbx + 0x10]
    mov r9d, [rbx + 0x0C]
    call ir_emit
    test eax, eax
    jz .ret
    mov ecx, IR_STORE_STR
    mov edx, r12d
    mov r8d, r14d
    xor r9, r9
    call ir_emit
    jmp .ret
.st_int:
    mov r9, [rbx + 0x10]
    cmp dword [rbx + 0x0C], 0
    je .si_pos
    neg r9
.si_pos:
    mov ecx, IR_STORE_INT
    mov edx, r13d
    mov r8d, r12d
    call ir_emit
    jmp .ret
.st_bc:
    mov r9d, [rbx + 0x0C]
    mov ecx, IR_STORE_INT
    mov edx, r13d
    mov r8d, r12d
    call ir_emit
    jmp .ret
.fail:
    xor eax, eax
.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; lower_if(ecx = AST_IF node_idx) -> eax (1/0)
lower_if:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x28
    call ast_at
    mov rbx, rax
    mov ecx, [rbx + 0x0C]               ; cond
    call lower_expr
    cmp eax, -1
    je .fail
    mov r12d, eax                       ; cond_tmp
    call alloc_label
    mov r13d, eax                       ; L_else
    call alloc_label
    mov r14d, eax                       ; L_end

    cmp dword [rbx + 0x14], -1
    je .no_else
    ; Has else
    mov ecx, IR_JZ
    mov edx, r13d
    mov r8d, r12d
    xor r9, r9
    call ir_emit
    mov ecx, [rbx + 0x10]               ; then_blk
    call lower_block
    test eax, eax
    jz .fail
    mov ecx, IR_JMP
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r13d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, [rbx + 0x14]               ; else_node
    call ast_at
    cmp dword [rax + 0x00], AST_IF
    je .e_if
    mov ecx, [rbx + 0x14]
    call lower_block
    test eax, eax
    jz .fail
    jmp .end_lbl
.e_if:
    mov ecx, [rbx + 0x14]
    call lower_if
    test eax, eax
    jz .fail
.end_lbl:
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov eax, 1
    jmp .ret
.no_else:
    mov ecx, IR_JZ
    mov edx, r14d
    mov r8d, r12d
    xor r9, r9
    call ir_emit
    mov ecx, [rbx + 0x10]
    call lower_block
    test eax, eax
    jz .fail
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    add rsp, 0x28
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; lower_block(ecx = AST_BLOCK node_idx) -> eax (1/0)
lower_block:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 0x40
    call ast_at
    mov r12d, [rax + 0x0C]              ; count
    mov r13d, [rax + 0x10]              ; start
    xor rsi, rsi
.loop:
    cmp esi, r12d
    jae .ok
    lea rax, [r13 + rsi]
    mov rcx, [rel ptr_stmt_list_buf]
    mov ecx, [rcx + rax*4]
    mov [rsp + 0x20], ecx               ; save stmt idx
    call ast_at
    mov rbx, rax
    mov eax, [rbx + 0x00]
    cmp eax, AST_LET_DECL
    je .l_let
    cmp eax, AST_ASSIGN
    je .l_assign
    cmp eax, AST_CALL_STMT
    je .l_call
    cmp eax, AST_IF
    je .l_if
    cmp eax, AST_WHILE
    je .l_while
    cmp eax, AST_LOOP
    je .l_loop
    cmp eax, AST_FOR
    je .l_for
    cmp eax, AST_BREAK
    je .l_brk
    cmp eax, AST_CONTINUE
    je .l_cont
    cmp eax, AST_BLOCK
    je .l_blk
    jmp .next

.l_let:
    mov ecx, [rbx + 0x14]               ; stamped sym_id!
    call sym_ptr
    mov r14d, [rax + 0x1C]              ; local_id
    mov r15d, [rax + 0x0C]              ; type_id
    mov ecx, IR_ALLOCA
    mov edx, r14d
    mov r8d, r15d
    xor r9, r9
    call ir_emit
    test eax, eax
    jz .fail
    mov ecx, r14d
    mov edx, r15d
    mov r8d, [rbx + 0x1C]
    call emit_store_expr
    test eax, eax
    jz .fail
    jmp .next

.l_assign:
    mov ecx, [rbx + 0x18]
    call sym_ptr
    mov ecx, [rax + 0x1C]
    mov edx, [rax + 0x0C]
    mov r8d, [rbx + 0x1C]
    call emit_store_expr
    test eax, eax
    jz .fail
    jmp .next

.l_call:
    mov r14d, [rbx + 0x1C]              ; resolved arg type
    mov ecx, [rbx + 0x18]
    call ast_at
    mov r15, rax
    mov eax, [r15 + 0x00]
    cmp eax, AST_LIT_STR
    je .c_str
    cmp eax, AST_VAR_REF
    je .c_var
    cmp eax, AST_LIT_INT
    je .c_int
    cmp eax, AST_LIT_BOOL
    je .c_bc
    cmp eax, AST_LIT_CHAR
    je .c_bc
    mov ecx, [rbx + 0x18]
    call lower_expr
    cmp eax, -1
    je .fail
    mov r8d, eax
    mov ecx, IR_PRINT_TMP
    mov edx, r14d
    xor r9, r9
    call ir_emit
    jmp .next
.c_bc:
    mov ecx, IR_PRINT_INT
    mov edx, r14d
    mov r8d, [r15 + 0x0C]
    xor r9, r9
    call ir_emit
    jmp .next
.c_str:
    mov rax, [rel slot_count]
    mov edx, eax
    inc rax
    mov [rel slot_count], rax
    push rdx
    sub rsp, 0x28
    mov ecx, IR_CONST_STR
    mov r8, [r15 + 0x10]
    mov r9d, [r15 + 0x0C]
    call ir_emit
    add rsp, 0x28
    pop rdx
    mov ecx, IR_CALL_PRINT
    mov r8d, edx
    xor edx, edx
    xor r9, r9
    call ir_emit
    jmp .next
.c_int:
    mov r8, [r15 + 0x10]
    cmp dword [r15 + 0x0C], 0
    je .ci_pos
    neg r8
.ci_pos:
    mov ecx, IR_PRINT_INT
    mov edx, r14d
    xor r9, r9
    call ir_emit
    jmp .next
.c_var:
    mov ecx, [r15 + 0x18]
    call sym_ptr
    mov r8d, [rax + 0x1C]
    mov ecx, IR_PRINT_LOCAL
    mov edx, r14d
    xor r9, r9
    call ir_emit
    jmp .next

.l_if:
    mov ecx, [rsp + 0x20]
    call lower_if
    test eax, eax
    jz .fail
    jmp .next

.l_while:
    call alloc_label
    mov r14d, eax                       ; L_cond / continue
    call alloc_label
    mov r15d, eax                       ; L_end / break
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, [rbx + 0x0C]               ; cond
    call lower_expr
    cmp eax, -1
    je .fail
    mov r8d, eax
    mov ecx, IR_JZ
    mov edx, r15d
    xor r9, r9
    call ir_emit
    ; Push loop labels
    mov edi, [rel loop_depth]
    lea rcx, [rel loop_break_lbls]
    mov [rcx + rdi*4], r15d
    lea rcx, [rel loop_cont_lbls]
    mov [rcx + rdi*4], r14d
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x10]
    call lower_block
    dec dword [rel loop_depth]
    test eax, eax
    jz .fail
    mov ecx, IR_JMP
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    jmp .next

.l_loop:
    call alloc_label
    mov r14d, eax                       ; L_top / continue
    call alloc_label
    mov r15d, eax                       ; L_end / break
    mov ecx, IR_LABEL
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov edi, [rel loop_depth]
    lea rcx, [rel loop_break_lbls]
    mov [rcx + rdi*4], r15d
    lea rcx, [rel loop_cont_lbls]
    mov [rcx + rdi*4], r14d
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x10]
    call lower_block
    dec dword [rel loop_depth]
    test eax, eax
    jz .fail
    mov ecx, IR_JMP
    mov edx, r14d
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, r15d
    xor r8, r8
    xor r9, r9
    call ir_emit
    jmp .next

.l_for:
    mov ecx, [rbx + 0x1C]               ; meta_idx
    call ast_at
    mov r14, rax                        ; AST_FOR_META
    mov ecx, [r14 + 0x10]               ; sym_id
    call sym_ptr
    mov edi, [rax + 0x1C]               ; i_local_id
    mov r15d, [r14 + 0x14]              ; elem_ty
    mov [rsp + 0x24], edi               ; i_local
    mov [rsp + 0x28], r15d              ; elem_ty
    mov eax, [r14 + 0x04]
    mov [rsp + 0x2C], eax               ; inclusive

    ; alloca i_local
    mov ecx, IR_ALLOCA
    mov edx, edi
    mov r8d, r15d
    xor r9, r9
    call ir_emit

    ; i_local = start_expr
    mov ecx, edi
    mov edx, r15d
    mov r8d, [r14 + 0x08]
    call emit_store_expr
    test eax, eax
    jz .fail

    ; end_tmp = eval(end_expr) evaluated ONCE before loop
    mov ecx, [r14 + 0x0C]
    call lower_expr
    cmp eax, -1
    je .fail
    mov [rsp + 0x30], eax               ; end_tmp

    call alloc_label
    mov [rsp + 0x34], eax               ; L_cond
    call alloc_label
    mov [rsp + 0x38], eax               ; L_cont
    call alloc_label
    mov [rsp + 0x3C], eax               ; L_end

    ; L_cond:
    mov ecx, IR_LABEL
    mov edx, [rsp + 0x34]
    xor r8, r8
    xor r9, r9
    call ir_emit

    ; t_cur = load i_local ; t_cmp = (t_cur < or <= end_tmp)
    call alloc_temp
    mov r14d, eax
    mov ecx, IR_LOAD_LOCAL
    mov edx, r14d
    mov r8d, [rsp + 0x24]
    mov r9d, [rsp + 0x28]
    call ir_emit
    call alloc_temp
    mov r15d, eax
    mov r8d, BIN_LT
    cmp dword [rsp + 0x2C], 0
    je .for_cmp_go
    mov r8d, BIN_LE
.for_cmp_go:
    shl r8, 32
    mov eax, [rsp + 0x28]
    or r8, rax
    mov r9d, r14d
    shl r9, 32
    mov eax, [rsp + 0x30]
    or r9, rax
    mov ecx, IR_BINOP
    mov edx, r15d
    call ir_emit
    mov ecx, IR_JZ
    mov edx, [rsp + 0x3C]               ; L_end
    mov r8d, r15d
    xor r9, r9
    call ir_emit

    ; Push break=L_end, cont=L_cont
    mov edi, [rel loop_depth]
    lea rcx, [rel loop_break_lbls]
    mov eax, [rsp + 0x3C]
    mov [rcx + rdi*4], eax
    lea rcx, [rel loop_cont_lbls]
    mov eax, [rsp + 0x38]
    mov [rcx + rdi*4], eax
    inc dword [rel loop_depth]
    mov ecx, [rbx + 0x18]               ; body_blk_idx
    call lower_block
    dec dword [rel loop_depth]
    test eax, eax
    jz .fail

    ; L_cont:
    mov ecx, IR_LABEL
    mov edx, [rsp + 0x38]
    xor r8, r8
    xor r9, r9
    call ir_emit

    ; Reload i_local
    call alloc_temp
    mov r14d, eax
    mov ecx, IR_LOAD_LOCAL
    mov edx, r14d
    mov r8d, [rsp + 0x24]
    mov r9d, [rsp + 0x28]
    call ir_emit

    ; If inclusive, check (i_local == end_tmp) -> exit BEFORE increment! (Zero overflow at MAX!)
    cmp dword [rsp + 0x2C], 0
    je .for_inc
    call alloc_temp
    mov r15d, eax
    mov r8d, BIN_EQ
    shl r8, 32
    mov eax, [rsp + 0x28]
    or r8, rax
    mov r9d, r14d
    shl r9, 32
    mov eax, [rsp + 0x30]
    or r9, rax
    mov ecx, IR_BINOP
    mov edx, r15d
    call ir_emit
    mov ecx, IR_JNZ
    mov edx, [rsp + 0x3C]               ; L_end
    mov r8d, r15d
    xor r9, r9
    call ir_emit

.for_inc:
    call alloc_temp
    mov r15d, eax
    mov ecx, IR_LOAD_CONST
    mov edx, r15d
    mov r8d, [rsp + 0x28]
    mov r9d, 1
    call ir_emit
    call alloc_temp
    mov edi, eax                        ; next_val
    mov r8d, BIN_ADD
    shl r8, 32
    mov eax, [rsp + 0x28]
    or r8, rax
    mov r9d, r14d
    shl r9, 32
    mov eax, r15d
    or r9, rax
    mov ecx, IR_BINOP
    mov edx, edi
    call ir_emit
    mov ecx, IR_STORE_TMP
    mov edx, [rsp + 0x28]
    mov r8d, [rsp + 0x24]
    mov r9d, edi
    call ir_emit
    mov ecx, IR_JMP
    mov edx, [rsp + 0x34]               ; L_cond
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_LABEL
    mov edx, [rsp + 0x3C]               ; L_end
    xor r8, r8
    xor r9, r9
    call ir_emit
    jmp .next

.l_brk:
    mov edi, [rel loop_depth]
    dec edi
    lea rcx, [rel loop_break_lbls]
    mov edx, [rcx + rdi*4]
    mov ecx, IR_JMP
    xor r8, r8
    xor r9, r9
    call ir_emit
    jmp .next

.l_cont:
    mov edi, [rel loop_depth]
    dec edi
    lea rcx, [rel loop_cont_lbls]
    mov edx, [rcx + rdi*4]
    mov ecx, IR_JMP
    xor r8, r8
    xor r9, r9
    call ir_emit
    jmp .next

.l_blk:
    mov ecx, [rsp + 0x20]
    call lower_block
    test eax, eax
    jz .fail

.next:
    inc esi
    jmp .loop
.ok:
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

ir_lower:
    push rbx
    push rsi
    push r12
    sub rsp, 0x20
    mov qword [rel ir_count], 0
    mov qword [rel slot_count], 0
    mov qword [rel temp_count], 0
    mov qword [rel label_count], 0
    mov dword [rel loop_depth], 0

    mov ecx, IR_FN_BEGIN
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov rax, [rel main_fn_idx]
    shl rax, 5
    add rax, [rel ptr_ast_buf]
    mov ecx, [rax + 0x18]               ; main body_blk_idx
    call lower_block
    test eax, eax
    jz .fail
    mov ecx, IR_RET
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov ecx, IR_FN_END
    xor edx, edx
    xor r8, r8
    xor r9, r9
    call ir_emit
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    add rsp, 0x20
    pop r12
    pop rsi
    pop rbx
    ret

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
    cmp eax, IR_LOAD_CONST
    je .p_lc
    cmp eax, IR_LOAD_LOCAL
    je .p_ll
    cmp eax, IR_STORE_TMP
    je .p_stmp
    cmp eax, IR_PRINT_TMP
    je .p_ptmp
    cmp eax, IR_BINOP
    je .p_bin
    cmp eax, IR_UNOP
    je .p_un
    cmp eax, IR_CAST
    je .p_cast
    cmp eax, IR_LABEL
    je .p_lbl
    cmp eax, IR_JMP
    je .p_jmp
    cmp eax, IR_JZ
    je .p_jz
    cmp eax, IR_JNZ
    je .p_jnz
    cmp eax, IR_MOV_TMP
    je .p_movt
    lea rcx, [rel s_ir_nop]
    call print_out_cstr
    jmp .next
.p_begin: lea rcx, [rel s_ir_begin]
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
.p_lc:
    lea rcx, [rel s_ir_lc]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_ir_eq]
    call print_out_cstr
    mov rcx, [rbx + 0x10]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_ll:
    lea rcx, [rel s_ir_ll]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_ir_from]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_stmp:
    lea rcx, [rel s_ir_stmp]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    call print_u64_out
    lea rcx, [rel s_ir_eq_t]
    call print_out_cstr
    mov rcx, [rbx + 0x10]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_ptmp:
    lea rcx, [rel s_ir_ptmp]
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
.p_bin:
    lea rcx, [rel s_ir_bin]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_ir_eq_op]
    call print_out_cstr
    mov rcx, [rbx + 0x08]
    shr rcx, 32
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_un:
    lea rcx, [rel s_ir_un]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_cast:
    lea rcx, [rel s_ir_cast]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_lbl:
    lea rcx, [rel s_ir_lbl]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_jmp:
    lea rcx, [rel s_ir_jmp]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_jz:
    lea rcx, [rel s_ir_jz]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_jnz:
    lea rcx, [rel s_ir_jnz]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
    lea rcx, [rel s_nl]
    call print_out_cstr
    jmp .next
.p_movt:
    lea rcx, [rel s_ir_movt]
    call print_out_cstr
    mov ecx, [rbx + 0x04]
    call print_u64_out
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
    lea rcx, [rel s_pool_fold]
    call print_out_cstr
    mov rcx, [rel opt_fold_count]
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
    s_ir_eq_t:       db " = t", 0
    s_ir_eq_op:      db " = op#", 0
    s_ir_st_str:     db "  STORE_STR l", 0
    s_ir_pool:       db " = pool#", 0
    s_ir_copy:       db "  COPY_LOCAL l", 0
    s_ir_from:       db " <- ", 0
    s_ir_ploc:       db "  PRINT_LOCAL l", 0
    s_ir_pint:       db "  PRINT_INT ", 0
    s_ir_lc:         db "  LOAD_CONST t", 0
    s_ir_ll:         db "  LOAD_LOCAL t", 0
    s_ir_stmp:       db "  STORE_TMP l", 0
    s_ir_ptmp:       db "  PRINT_TMP t", 0
    s_ir_bin:        db "  BINOP t", 0
    s_ir_un:         db "  UNOP t", 0
    s_ir_cast:       db "  CAST t", 0
    s_ir_lbl:        db "  LABEL L", 0
    s_ir_jmp:        db "  JMP L", 0
    s_ir_jz:         db "  JZ L", 0
    s_ir_jnz:        db "  JNZ L", 0
    s_ir_movt:       db "  MOV_TMP t", 0
    s_colon_sp:      db ": ", 0
    s_ir_ret:        db "  RET 0\n", 0
    s_ir_end:        db "  FN_END\n", 0
    s_ir_nop:        db "  NOP (deduped)\n", 0
    s_quote_nl:      db "\"\n", 0
    s_pool_hdr:      db "  [pool unique=", 0
    s_pool_dedup:    db " deduped=", 0
    s_pool_fold:     db " folded=", 0
    s_pool_end:      db "]\n", 0
