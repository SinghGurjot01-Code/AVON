#!/usr/bin/env python3
"""
Assemble AVON v0.8.0 Linux x86-64 intrinsic stubs (#14, #15, #16, #21, #26, #30)
using bootstrap/stage0/asm64.py and emit verified hex strings + BSS fixup offsets.
"""
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "bootstrap", "stage0"))
import asm64  # noqa: E402


def assemble_linux_stub(name: str, body_asm: str):
    """Assemble a PIC Linux x86-64 stub, returning (hex_str, [(off, nxt, fix_kind)])."""
    uses_bss = "rel bss" in body_asm
    body_asm = body_asm.replace("\nsyscall\n", "\ndb 0x0F, 0x05\n")
    rdata = "bss: dq 0\n" if uses_bss else ""
    src = f"entry _s\nsection .rdata\n{rdata}section .text\n_s:\n{body_asm}\n"
    tmp_asm = os.path.join(ROOT, "build", f"_v080_stub_{name}.asm")
    os.makedirs(os.path.dirname(tmp_asm), exist_ok=True)
    with open(tmp_asm, "w", encoding="utf-8") as f:
        f.write(src)
    a = asm64.Assembler()
    a.assemble(tmp_asm)
    os.remove(tmp_asm)
    code = bytearray(a.sect_data[".text"])
    fixups = []
    for ln in a.listing:
        if "[rel bss]" in ln:
            rva_hex = ln.strip().split()[0]
            off = int(rva_hex, 16) - 0x1000
            # lea rax, [rel bss] -> 48 8D 05 <disp32> (disp32 at off+3..off+7)
            assert code[off] in (0x48, 0x4C) and code[off + 1] == 0x8D, f"Unexpected bytes at {off} in {name}: {code[off:off+7].hex()}"
            code[off + 3 : off + 7] = b"\x00\x00\x00\x00"
            fixups.append((off + 3, off + 7, 17))
    return code.hex().upper(), fixups


LINUX_STUBS = {}

# 14: __arg_count() -> i64
LINUX_STUBS[14] = """
lea rax, [rel bss]
mov rax, [rax+8]
test rax, rax
jz .zero
mov rax, [rax]
ret
.zero:
xor eax, eax
ret
"""

# 15: __arg_len(rcx=idx) -> i64
LINUX_STUBS[15] = """
lea rax, [rel bss]
mov rdx, [rax+8]
test rdx, rdx
jz .zero
test rcx, rcx
js .zero
cmp rcx, [rdx]
jae .zero
shl rcx, 3
add rdx, rcx
mov rdx, [rdx+8]
test rdx, rdx
jz .zero
xor eax, eax
.lp:
cmp byte [rdx+rax], 0
je .done
inc rax
jmp .lp
.done:
ret
.zero:
xor eax, eax
ret
"""

# 16: __arg_copy(rcx=idx, rdx=dst, r8=cap) -> i64
LINUX_STUBS[16] = """
push rsi
push rdi
lea rax, [rel bss]
mov r9, [rax+8]
test r9, r9
jz .zero
test rcx, rcx
js .zero
cmp rcx, [r9]
jae .zero
shl rcx, 3
add r9, rcx
mov rsi, [r9+8]
test rsi, rsi
jz .zero
xor eax, eax
.lp:
cmp byte [rsi+rax], 0
je .gotlen
inc rax
jmp .lp
.gotlen:
cmp rax, r8
jbe .copy
mov rax, r8
.copy:
mov rcx, rax
mov rdi, rdx
rep movsb
pop rdi
pop rsi
ret
.zero:
xor eax, eax
pop rdi
pop rsi
ret
"""

# 30: __env_get(rcx=name_p, rdx=name_len, r8=out_buf, r9=cap) -> i64
LINUX_STUBS[30] = """
push rbx
push rsi
push rdi
push r12
push r13
push r14
push r15
mov r12, rcx
mov r13, rdx
mov r14, r8
mov r15, r9
lea rax, [rel bss]
mov rbx, [rax+8]
test rbx, rbx
jz .notfound
mov rax, [rbx]
shl rax, 3
add rbx, rax
add rbx, 16
.next_env:
mov rsi, [rbx]
test rsi, rsi
jz .notfound
add rbx, 8
xor ecx, ecx
.cmp_lp:
cmp rcx, r13
je .cmp_eq
mov al, [rsi+rcx]
cmp al, [r12+rcx]
jne .next_env
inc rcx
jmp .cmp_lp
.cmp_eq:
cmp byte [rsi+r13], 0x3D
jne .next_env
add rsi, r13
inc rsi
xor eax, eax
.vlen_lp:
cmp byte [rsi+rax], 0
je .got_vlen
inc rax
jmp .vlen_lp
.got_vlen:
cmp rax, r15
jae .notfound
mov rcx, rax
mov rdi, r14
rep movsb
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.notfound:
mov rax, -1
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 26: __dir_list(rcx=pat_p, rdx=pat_len, r8=out_buf, r9=cap) -> i64
LINUX_STUBS[26] = """
push rbx
push rsi
push rdi
push r12
push r13
push r14
push r15
sub rsp, 2608
mov r12, r8
mov r13, r9
xor r14d, r14d
cmp rdx, 510
ja .err
xor eax, eax
.copy_pat:
cmp rax, rdx
jae .pat_copied
mov r10b, [rcx+rax]
cmp r10b, 0x5C
jne .store_ch
mov r10b, 0x2F
.store_ch:
mov [rsp+rax], r10b
inc rax
jmp .copy_pat
.pat_copied:
mov r15, rdx
test r15, r15
jz .set_dot
cmp byte [rsp+r15-1], 0x2A
jne .chk_slash
dec r15
.chk_slash:
cmp r15, 1
jbe .chk_empty
cmp byte [rsp+r15-1], 0x2F
jne .chk_empty
dec r15
.chk_empty:
test r15, r15
jnz .nul_term
.set_dot:
mov byte [rsp], 0x2E
mov r15, 1
.nul_term:
mov byte [rsp+r15], 0
mov rdi, rsp
mov esi, 0x10000
xor edx, edx
mov eax, 2
syscall
test rax, rax
js .err
mov rbx, rax
.dent_loop:
mov rdi, rbx
lea rsi, [rsp+512]
mov edx, 2048
mov eax, 217
syscall
test rax, rax
jle .close_done
mov r15, rax
xor r8d, r8d
.entry_loop:
cmp r8, r15
jge .dent_loop
lea rsi, [rsp+512]
add rsi, r8
movzx r9d, word [rsi+16]
test r9, r9
jz .dent_loop
lea rdx, [rsi+19]
cmp byte [rdx], 0x2E
jne .not_dot
cmp byte [rdx+1], 0
je .next_entry
cmp byte [rdx+1], 0x2E
jne .not_dot
cmp byte [rdx+2], 0
je .next_entry
.not_dot:
xor ecx, ecx
.nlen_lp:
cmp byte [rdx+rcx], 0
je .got_nlen
inc rcx
jmp .nlen_lp
.got_nlen:
lea rax, [r14+rcx]
inc rax
cmp rax, r13
ja .next_entry
mov rdi, r12
add rdi, r14
mov rsi, rdx
add r14, rcx
rep movsb
mov byte [r12+r14], 10
inc r14
.next_entry:
add r8, r9
jmp .entry_loop
.close_done:
mov rdi, rbx
mov eax, 3
syscall
mov rax, r14
add rsp, 2608
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.err:
mov rax, -1
add rsp, 2608
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 21: __run_exe(rcx=cmd_p, rdx=cmd_len) -> i64
LINUX_STUBS[21] = """
push rbx
push rsi
push rdi
push r12
sub rsp, 576
cmp rdx, 510
ja .err
mov rsi, rcx
lea rdi, [rsp+48]
mov rcx, rdx
rep movsb
mov byte [rsp+rdx+48], 0
mov eax, 57
syscall
test rax, rax
js .err
jz .child
mov rbx, rax
mov dword [rsp+32], 0
mov rdi, rbx
lea rsi, [rsp+32]
xor edx, edx
xor r10d, r10d
mov eax, 61
syscall
test rax, rax
js .err
mov eax, dword [rsp+32]
mov ecx, eax
and ecx, 0x7F
jnz .signaled
shr eax, 8
and eax, 0xFF
jmp .done
.signaled:
lea rax, [rcx+128]
jmp .done
.child:
lea rax, [rel s_sh]
mov [rsp], rax
lea rax, [rel s_c]
mov [rsp+8], rax
lea rax, [rsp+48]
mov [rsp+16], rax
mov qword [rsp+24], 0
mov qword [rsp+40], 0
lea rdx, [rsp+40]
lea rax, [rel bss]
mov rax, [rax+8]
test rax, rax
jz .do_exec
mov rcx, [rax]
shl rcx, 3
add rax, rcx
add rax, 16
mov rdx, rax
.do_exec:
lea rdi, [rel s_sh]
mov rsi, rsp
mov eax, 59
syscall
mov edi, 127
mov eax, 231
syscall
.err:
mov rax, -1
.done:
add rsp, 576
pop r12
pop rdi
pop rsi
pop rbx
ret
s_sh:
db 0x2F, 0x62, 0x69, 0x6E, 0x2F, 0x73, 0x68, 0
s_c:
db 0x2D, 0x63, 0
"""

if __name__ == "__main__":
    for iid in sorted(LINUX_STUBS):
        hx, fxs = assemble_linux_stub(f"lin_{iid}", LINUX_STUBS[iid])
        print(f"=== LINUX STUB #{iid} ({len(hx)//2} bytes) ===")
        print(f'b = ehex(s, "{hx}")')
        for off, nxt, fk in fxs:
            print(f"add_fix(s, b + {off}, b + {nxt}, {fk}, 0)")
