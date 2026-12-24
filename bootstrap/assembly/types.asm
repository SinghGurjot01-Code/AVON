; ============================================================================
; types.asm — AVON v0.0.2 Primitive Type System Helpers
; Rules:
;   - Default unconstrained integer literal: i32 (must fit in [-2^31, 2^31-1])
;   - Safe lossless same-signedness widening ONLY:
;       i8 -> i16 -> i32 -> i64
;       u8 -> u16 -> u32 -> u64
;   - isize/usize are distinct nominal widths (require explicit 'as')
;   - No implicit signed<->unsigned, narrowing, or int<->bool/char/str
; ============================================================================

section .text

; lookup_type_name(rcx = ptr, edx = len) -> eax = TY_* (or TY_UNKNOWN=0)
lookup_type_name:
    push rbx
    push rsi
    push rdi
    sub rsp, 0x20
    mov rbx, rcx
    mov esi, edx

    ; Scan table entries: (cstr_ptr, len, type_id)
    cmp esi, 2
    je .len2
    cmp esi, 3
    je .len3
    cmp esi, 4
    je .len4
    cmp esi, 5
    je .len5
    jmp .unknown

.len2:
    movzx eax, word [rbx]
    cmp ax, 0x3869                      ; "i8"
    je .r_i8
    cmp ax, 0x3875                      ; "u8"
    je .r_u8
    jmp .unknown

.len3:
    mov rcx, rbx
    lea rdx, [rel tn_i16]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_i16
    mov rcx, rbx
    lea rdx, [rel tn_i32]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_i32
    mov rcx, rbx
    lea rdx, [rel tn_i64]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_i64
    mov rcx, rbx
    lea rdx, [rel tn_u16]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_u16
    mov rcx, rbx
    lea rdx, [rel tn_u32]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_u32
    mov rcx, rbx
    lea rdx, [rel tn_u64]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_u64
    mov rcx, rbx
    lea rdx, [rel tn_str]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_str
    mov rcx, rbx
    lea rdx, [rel tn_f32]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_f32
    mov rcx, rbx
    lea rdx, [rel tn_f64]
    mov r8d, 3
    call mem_eq
    test eax, eax
    jnz .r_f64
    jmp .unknown

.len4:
    mov rcx, rbx
    lea rdx, [rel tn_bool]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jnz .r_bool
    mov rcx, rbx
    lea rdx, [rel tn_char]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jnz .r_char
    mov rcx, rbx
    lea rdx, [rel tn_void]
    mov r8d, 4
    call mem_eq
    test eax, eax
    jnz .r_void
    jmp .unknown

.len5:
    mov rcx, rbx
    lea rdx, [rel tn_isize]
    mov r8d, 5
    call mem_eq
    test eax, eax
    jnz .r_isize
    mov rcx, rbx
    lea rdx, [rel tn_usize]
    mov r8d, 5
    call mem_eq
    test eax, eax
    jnz .r_usize
    jmp .unknown

.r_i8:    mov eax, TY_I8    ; jmp .ret
    jmp .ret
.r_i16:   mov eax, TY_I16
    jmp .ret
.r_i32:   mov eax, TY_I32
    jmp .ret
.r_i64:   mov eax, TY_I64
    jmp .ret
.r_isize: mov eax, TY_ISIZE
    jmp .ret
.r_u8:    mov eax, TY_U8
    jmp .ret
.r_u16:   mov eax, TY_U16
    jmp .ret
.r_u32:   mov eax, TY_U32
    jmp .ret
.r_u64:   mov eax, TY_U64
    jmp .ret
.r_usize: mov eax, TY_USIZE
    jmp .ret
.r_bool:  mov eax, TY_BOOL
    jmp .ret
.r_char:  mov eax, TY_CHAR
    jmp .ret
.r_str:   mov eax, TY_STR
    jmp .ret
.r_void:  mov eax, TY_VOID
    jmp .ret
.r_f32:   mov eax, TY_F32_UNIMPL
    jmp .ret
.r_f64:   mov eax, TY_F64_UNIMPL
    jmp .ret
.unknown: xor eax, eax
.ret:
    add rsp, 0x20
    pop rdi
    pop rsi
    pop rbx
    ret

; type_is_signed_int(ecx = ty) -> eax (1/0)
type_is_signed_int:
    cmp ecx, TY_I8
    jb .no
    cmp ecx, TY_ISIZE
    ja .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; type_is_unsigned_int(ecx = ty) -> eax (1/0)
type_is_unsigned_int:
    cmp ecx, TY_U8
    jb .no
    cmp ecx, TY_USIZE
    ja .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; type_is_int(ecx = ty) -> eax (1/0)
type_is_int:
    cmp ecx, TY_I8
    jb .no
    cmp ecx, TY_USIZE
    ja .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; type_can_widen(ecx = src_ty, edx = dst_ty) -> eax (1 if compatible, 0 else)
type_can_widen:
    cmp ecx, edx
    je .yes
    ; Fixed-width signed widening: i8(2) -> i16(3) -> i32(4) -> i64(5)
    cmp ecx, TY_I8
    jb .no
    cmp ecx, TY_I64
    ja .chk_unsigned
    cmp edx, TY_I8
    jb .no
    cmp edx, TY_I64
    ja .no
    cmp ecx, edx
    jb .yes
    jmp .no
.chk_unsigned:
    ; Fixed-width unsigned widening: u8(7) -> u16(8) -> u32(9) -> u64(10)
    cmp ecx, TY_U8
    jb .no
    cmp ecx, TY_U64
    ja .no
    cmp edx, TY_U8
    jb .no
    cmp edx, TY_U64
    ja .no
    cmp ecx, edx
    jb .yes
.no:
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; int_fits_in_type(rcx = mag_u64, edx = is_neg, r8d = ty) -> eax (1/0)
int_fits_in_type:
    cmp r8d, TY_I8
    je .i8
    cmp r8d, TY_I16
    je .i16
    cmp r8d, TY_I32
    je .i32
    cmp r8d, TY_I64
    je .i64
    cmp r8d, TY_ISIZE
    je .i64
    cmp r8d, TY_U8
    je .u8
    cmp r8d, TY_U16
    je .u16
    cmp r8d, TY_U32
    je .u32
    cmp r8d, TY_U64
    je .u64
    cmp r8d, TY_USIZE
    je .u64
    xor eax, eax
    ret

.i8:
    mov eax, 127
    test edx, edx
    jz .chk_u64
    mov eax, 128
    jmp .chk_u64
.i16:
    mov eax, 32767
    test edx, edx
    jz .chk_u64
    mov eax, 32768
    jmp .chk_u64
.i32:
    mov eax, 2147483647
    test edx, edx
    jz .chk_u64
    mov eax, 2147483648
    jmp .chk_u64
.i64:
    mov rax, 0x7FFFFFFFFFFFFFFF
    test edx, edx
    jz .chk_u64
    mov rax, 0x8000000000000000
    jmp .chk_u64
.u8:
    test edx, edx
    jnz .no
    mov eax, 255
    jmp .chk_u64
.u16:
    test edx, edx
    jnz .no
    mov eax, 65535
    jmp .chk_u64
.u32:
    test edx, edx
    jnz .no
    mov eax, 0xFFFFFFFF
    jmp .chk_u64
.u64:
    test edx, edx
    jnz .no
    mov eax, 1
    ret

.chk_u64:
    cmp rcx, rax
    jbe .yes
.no:
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; type_name_cstr(ecx = ty) -> rax = cstr
type_name_cstr:
    cmp ecx, TY_VOID
    je .v
    cmp ecx, TY_I8
    je .i8
    cmp ecx, TY_I16
    je .i16
    cmp ecx, TY_I32
    je .i32
    cmp ecx, TY_I64
    je .i64
    cmp ecx, TY_ISIZE
    je .is
    cmp ecx, TY_U8
    je .u8
    cmp ecx, TY_U16
    je .u16
    cmp ecx, TY_U32
    je .u32
    cmp ecx, TY_U64
    je .u64
    cmp ecx, TY_USIZE
    je .us
    cmp ecx, TY_BOOL
    je .b
    cmp ecx, TY_CHAR
    je .c
    cmp ecx, TY_STR
    je .s
    lea rax, [rel tn_unk]
    ret
.v:   lea rax, [rel tn_void]
    ret
.i8:  lea rax, [rel tn_i8]
    ret
.i16: lea rax, [rel tn_i16]
    ret
.i32: lea rax, [rel tn_i32]
    ret
.i64: lea rax, [rel tn_i64]
    ret
.is:  lea rax, [rel tn_isize]
    ret
.u8:  lea rax, [rel tn_u8]
    ret
.u16: lea rax, [rel tn_u16]
    ret
.u32: lea rax, [rel tn_u32]
    ret
.u64: lea rax, [rel tn_u64]
    ret
.us:  lea rax, [rel tn_usize]
    ret
.b:   lea rax, [rel tn_bool]
    ret
.c:   lea rax, [rel tn_char]
    ret
.s:   lea rax, [rel tn_str]
    ret

section .rdata
    tn_i8:    db "i8", 0
    tn_i16:   db "i16", 0
    tn_i32:   db "i32", 0
    tn_i64:   db "i64", 0
    tn_isize: db "isize", 0
    tn_u8:    db "u8", 0
    tn_u16:   db "u16", 0
    tn_u32:   db "u32", 0
    tn_u64:   db "u64", 0
    tn_usize: db "usize", 0
    tn_bool:  db "bool", 0
    tn_char:  db "char", 0
    tn_str:   db "str", 0
    tn_void:  db "void", 0
    tn_f32:   db "f32", 0
    tn_f64:   db "f64", 0
    tn_unk:   db "unknown", 0
