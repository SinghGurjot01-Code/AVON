#!/usr/bin/env python3
"""
Assemble AVON v0.7.0 intrinsic stubs (#35..#53) for Windows x64 and Linux x64
using bootstrap/stage0/asm64.py and emit verified hex strings + fixup offsets.
"""
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "bootstrap", "stage0"))
import asm64  # noqa: E402

FIX_MAP = {
    "WaitForSingleObject": 25,
    "CloseHandle": 22,
    "CreateThread": 60,
    "LoadLibraryA": 61,
    "GetProcAddress": 62,
}


def assemble_stub(name: str, body_asm: str):
    """Assemble a standalone PIC stub with optional Win32 IAT calls."""
    imports = []
    for sym in FIX_MAP:
        if sym in body_asm:
            imports.append(sym)
    body_asm = (
        body_asm.replace("\nsyscall\n", "\ndb 0x0F, 0x05\n")
        .replace("\nxchg al, ah\n", "\ndb 0x86, 0xC4\n")
        .replace("\nxchg cl, ch\n", "\ndb 0x86, 0xCD\n")
        .replace("\nxchg dl, dh\n", "\ndb 0x86, 0xD6\n")
        .replace("\nxchg [rbx+16], rax\n", "\ndb 0x48, 0x87, 0x43, 0x10\n")
        .replace("\nmovsxd rax, eax\n", "\ndb 0x48, 0x63, 0xC0\n")
    )
    rdata_lines = "\n".join(f"{sym}: dq 0" for sym in imports)
    src = f"entry _s\nsection .rdata\n{rdata_lines}\nsection .text\n_s:\n{body_asm}\n"
    tmp_asm = os.path.join(ROOT, "build", f"_stub_{name}.asm")
    os.makedirs(os.path.dirname(tmp_asm), exist_ok=True)
    with open(tmp_asm, "w", encoding="utf-8") as f:
        f.write(src)
    a = asm64.Assembler()
    a.assemble(tmp_asm)
    os.remove(tmp_asm)
    code = bytearray(a.sect_data[".text"])
    # Find IAT fixups by inspecting a.listing for FF15... calling imported symbols
    # Even more exact: re-parse listing for `call [rel <sym>]`
    fixups = []
    for ln in a.listing:
        for sym, fk in FIX_MAP.items():
            if f"call [rel {sym}]" in ln:
                rva_hex = ln.strip().split()[0]
                off = int(rva_hex, 16) - 0x1000
                # FF 15 <disp32> -> disp32 is at off+2..off+6
                assert code[off] == 0xFF and code[off + 1] == 0x15, f"Unexpected bytes at {off} in {name}"
                code[off + 2 : off + 6] = b"\x00\x00\x00\x00"
                fixups.append((off + 2, off + 6, fk))
    return code.hex().upper(), fixups


# ============================================================================
# WINDOWS x64 STUBS
# ============================================================================
WIN_STUBS = {}

WIN_STUBS[39] = """
sub rsp, 56
mov r8, rcx
mov r9, rdx
xor ecx, ecx
xor edx, edx
mov qword [rsp+32], 0
mov qword [rsp+40], 0
call [rel CreateThread]
add rsp, 56
ret
"""

WIN_STUBS[40] = """
push rbx
sub rsp, 32
mov rbx, rcx
test rbx, rbx
jz .err
mov edx, -1
call [rel WaitForSingleObject]
mov rcx, rbx
call [rel CloseHandle]
xor eax, eax
add rsp, 32
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop rbx
ret
"""

# 41: __net_tcp_listen(rcx=ip_u32, rdx=port) -> fd or -1
WIN_STUBS[41] = """
push rbx
push rsi
push rdi
push r12
push r13
sub rsp, 512
mov r12, rcx
mov r13, rdx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rbx, rax
mov rcx, rbx
lea rdx, [rel s_wsa]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 0x0202
lea rdx, [rsp+64]
call rax
mov rcx, rbx
lea rdx, [rel s_sock]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 2
mov edx, 1
xor r8d, r8d
call rax
cmp rax, -1
je .err
mov rsi, rax
mov rcx, rbx
lea rdx, [rel s_sopt]
call [rel GetProcAddress]
test rax, rax
jz .skip_sopt
mov dword [rsp+48], 1
mov rcx, rsi
mov edx, 0xFFFF
mov r8d, 4
lea r9, [rsp+48]
mov qword [rsp+32], 4
call rax
.skip_sopt:
mov qword [rsp+48], 0
mov qword [rsp+56], 0
mov word [rsp+48], 2
mov eax, r13d
xchg al, ah
mov word [rsp+50], ax
mov dword [rsp+52], r12d
mov rcx, rbx
lea rdx, [rel s_bind]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, rsi
lea rdx, [rsp+48]
mov r8d, 16
call rax
test eax, eax
jnz .close_err
mov rcx, rbx
lea rdx, [rel s_list]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, rsi
mov edx, 64
call rax
test eax, eax
jnz .close_err
mov rax, rsi
add rsp, 512
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.close_err:
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rsi
call rax
.err:
mov rax, -1
add rsp, 512
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_wsa: db "WSAStartup", 0
s_sock: db "socket", 0
s_sopt: db "setsockopt", 0
s_bind: db "bind", 0
s_list: db "listen", 0
s_cls: db "closesocket", 0
"""

# 42: __net_tcp_accept(rcx=listen_fd) -> client_fd or -1
WIN_STUBS[42] = """
push rbx
sub rsp, 32
mov rbx, rcx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_acc]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rbx
xor edx, edx
xor r8d, r8d
call rax
add rsp, 32
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_acc: db "accept", 0
"""

# 43: __net_tcp_connect(rcx=ip_u32, rdx=port) -> fd or -1
WIN_STUBS[43] = """
push rbx
push rsi
push r12
push r13
sub rsp, 504
mov r12, rcx
mov r13, rdx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rbx, rax
mov rcx, rbx
lea rdx, [rel s_wsa]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 0x0202
lea rdx, [rsp+64]
call rax
mov rcx, rbx
lea rdx, [rel s_sock]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 2
mov edx, 1
xor r8d, r8d
call rax
cmp rax, -1
je .err
mov rsi, rax
mov qword [rsp+48], 0
mov qword [rsp+56], 0
mov word [rsp+48], 2
mov eax, r13d
xchg al, ah
mov word [rsp+50], ax
mov dword [rsp+52], r12d
mov rcx, rbx
lea rdx, [rel s_conn]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, rsi
lea rdx, [rsp+48]
mov r8d, 16
call rax
test eax, eax
jnz .close_err
mov rax, rsi
add rsp, 504
pop r13
pop r12
pop rsi
pop rbx
ret
.close_err:
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rsi
call rax
.err:
mov rax, -1
add rsp, 504
pop r13
pop r12
pop rsi
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_wsa: db "WSAStartup", 0
s_sock: db "socket", 0
s_conn: db "connect", 0
s_cls: db "closesocket", 0
"""

# 44: __net_send(rcx=fd, rdx=buf, r8=len) -> n or -1
WIN_STUBS[44] = """
push rbx
push r12
push r13
sub rsp, 32
mov rbx, rcx
mov r12, rdx
mov r13, r8
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rbx
mov rdx, r12
mov r8d, r13d
xor r9d, r9d
call rax
movsxd rax, eax
add rsp, 32
pop r13
pop r12
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "send", 0
"""

# 45: __net_recv(rcx=fd, rdx=buf, r8=cap) -> n or -1
WIN_STUBS[45] = """
push rbx
push r12
push r13
sub rsp, 32
mov rbx, rcx
mov r12, rdx
mov r13, r8
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rbx
mov rdx, r12
mov r8d, r13d
xor r9d, r9d
call rax
movsxd rax, eax
add rsp, 32
pop r13
pop r12
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "recv", 0
"""

# 46: __net_close(rcx=fd) -> 0 or -1
WIN_STUBS[46] = """
push rbx
sub rsp, 32
mov rbx, rcx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rbx
call rax
movsxd rax, eax
add rsp, 32
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "closesocket", 0
"""

# 47: __net_udp_bind(rcx=ip_u32, rdx=port) -> fd or -1
WIN_STUBS[47] = """
push rbx
push rsi
push r12
push r13
sub rsp, 504
mov r12, rcx
mov r13, rdx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rbx, rax
mov rcx, rbx
lea rdx, [rel s_wsa]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 0x0202
lea rdx, [rsp+64]
call rax
mov rcx, rbx
lea rdx, [rel s_sock]
call [rel GetProcAddress]
test rax, rax
jz .err
mov ecx, 2
mov edx, 2
xor r8d, r8d
call rax
cmp rax, -1
je .err
mov rsi, rax
mov qword [rsp+48], 0
mov qword [rsp+56], 0
mov word [rsp+48], 2
mov eax, r13d
xchg al, ah
mov word [rsp+50], ax
mov dword [rsp+52], r12d
mov rcx, rbx
lea rdx, [rel s_bind]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, rsi
lea rdx, [rsp+48]
mov r8d, 16
call rax
test eax, eax
jnz .close_err
mov rax, rsi
add rsp, 504
pop r13
pop r12
pop rsi
pop rbx
ret
.close_err:
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, rsi
call rax
.err:
mov rax, -1
add rsp, 504
pop r13
pop r12
pop rsi
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_wsa: db "WSAStartup", 0
s_sock: db "socket", 0
s_bind: db "bind", 0
s_cls: db "closesocket", 0
"""

# 48: __net_udp_sendto(rcx=fd, rdx=buf, r8=len, r9=ip_port) -> n or -1
WIN_STUBS[48] = """
push rbx
push r12
push r13
push r14
sub rsp, 88
mov rbx, rcx
mov r12, rdx
mov r13, r8
mov r14, r9
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov qword [rsp+48], 0
mov qword [rsp+56], 0
mov word [rsp+48], 2
mov ecx, r14d
and ecx, 0xFFFF
xchg cl, ch
mov word [rsp+50], cx
mov rcx, r14
shr rcx, 16
mov dword [rsp+52], ecx
mov rcx, rbx
mov rdx, r12
mov r8d, r13d
xor r9d, r9d
lea r10, [rsp+48]
mov [rsp+32], r10
mov qword [rsp+40], 16
call rax
movsxd rax, eax
add rsp, 88
pop r14
pop r13
pop r12
pop rbx
ret
.err:
mov rax, -1
add rsp, 88
pop r14
pop r13
pop r12
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "sendto", 0
"""

# 49: __net_udp_recvfrom(rcx=fd, rdx=buf, r8=cap, r9=out_addr) -> n or -1
WIN_STUBS[49] = """
push rbx
push r12
push r13
push r14
sub rsp, 88
mov rbx, rcx
mov r12, rdx
mov r13, r8
mov r14, r9
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov qword [rsp+48], 0
mov qword [rsp+56], 0
mov dword [rsp+64], 16
mov rcx, rbx
mov rdx, r12
mov r8d, r13d
xor r9d, r9d
lea r10, [rsp+48]
mov [rsp+32], r10
lea r10, [rsp+64]
mov [rsp+40], r10
call rax
movsxd rax, eax
test rax, rax
js .done
test r14, r14
jz .done
mov ecx, dword [rsp+52]
shl rcx, 16
movzx edx, word [rsp+50]
xchg dl, dh
or rcx, rdx
mov [r14], rcx
.done:
add rsp, 88
pop r14
pop r13
pop r12
pop rbx
ret
.err:
mov rax, -1
add rsp, 88
pop r14
pop r13
pop r12
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "recvfrom", 0
"""

# 50: __net_sock_port(rcx=fd) -> port or -1
WIN_STUBS[50] = """
push rbx
sub rsp, 64
mov rbx, rcx
lea rcx, [rel s_ws2]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
mov qword [rsp+32], 0
mov qword [rsp+40], 0
mov dword [rsp+48], 16
mov rcx, rbx
lea rdx, [rsp+32]
lea r8, [rsp+48]
call rax
test eax, eax
jnz .err
movzx eax, word [rsp+34]
xchg al, ah
add rsp, 64
pop rbx
ret
.err:
mov rax, -1
add rsp, 64
pop rbx
ret
s_ws2: db "ws2_32.dll", 0
s_fn: db "getsockname", 0
"""

# 51: __crypto_random(rcx=buf, rdx=len) -> 0 or -1
WIN_STUBS[51] = """
push rbx
push r12
push r13
sub rsp, 32
mov r12, rcx
mov r13, rdx
lea rcx, [rel s_bcr]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rcx, rax
lea rdx, [rel s_fn]
call [rel GetProcAddress]
test rax, rax
jz .err
xor ecx, ecx
mov rdx, r12
mov r8d, r13d
mov r9d, 2
call rax
test eax, eax
jnz .err
xor eax, eax
add rsp, 32
pop r13
pop r12
pop rbx
ret
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rbx
ret
s_bcr: db "bcrypt.dll", 0
s_fn: db "BCryptGenRandom", 0
"""

# 52: __crypto_sha256(rcx=data, rdx=len, r8=out32) -> 0 or -1
WIN_STUBS[52] = """
push rbx
push rsi
push r12
push r13
push r14
sub rsp, 80
mov r12, rcx
mov r13, rdx
mov r14, r8
lea rcx, [rel s_bcr]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rbx, rax
mov rcx, rbx
lea rdx, [rel s_open]
call [rel GetProcAddress]
test rax, rax
jz .err
mov qword [rsp+64], 0
lea rcx, [rsp+64]
lea rdx, [rel w_sha]
xor r8d, r8d
xor r9d, r9d
call rax
test eax, eax
jnz .err
mov rcx, rbx
lea rdx, [rel s_hash]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, [rsp+64]
xor edx, edx
xor r8d, r8d
mov r9, r12
mov [rsp+32], r13
mov [rsp+40], r14
mov qword [rsp+48], 32
call rax
mov esi, eax
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .chk
mov rcx, [rsp+64]
xor edx, edx
call rax
.chk:
test esi, esi
jnz .err
xor eax, eax
add rsp, 80
pop r14
pop r13
pop r12
pop rsi
pop rbx
ret
.close_err:
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, [rsp+64]
xor edx, edx
call rax
.err:
mov rax, -1
add rsp, 80
pop r14
pop r13
pop r12
pop rsi
pop rbx
ret
s_bcr: db "bcrypt.dll", 0
s_open: db "BCryptOpenAlgorithmProvider", 0
s_hash: db "BCryptHash", 0
s_cls: db "BCryptCloseAlgorithmProvider", 0
w_sha: db 83, 0, 72, 0, 65, 0, 50, 0, 53, 0, 54, 0, 0, 0
"""

# 53: __crypto_hmac_sha256(rcx=args_ptr: [key_ptr, key_len, data_ptr, data_len, out32_ptr]) -> 0 or -1
WIN_STUBS[53] = """
push rbx
push rsi
push r12
sub rsp, 80
mov r12, rcx
lea rcx, [rel s_bcr]
call [rel LoadLibraryA]
test rax, rax
jz .err
mov rbx, rax
mov rcx, rbx
lea rdx, [rel s_open]
call [rel GetProcAddress]
test rax, rax
jz .err
mov qword [rsp+64], 0
lea rcx, [rsp+64]
lea rdx, [rel w_sha]
xor r8d, r8d
mov r9d, 8
call rax
test eax, eax
jnz .err
mov rcx, rbx
lea rdx, [rel s_hash]
call [rel GetProcAddress]
test rax, rax
jz .close_err
mov rcx, [rsp+64]
mov rdx, [r12]
mov r8d, dword [r12+8]
mov r9, [r12+16]
mov r10, [r12+24]
mov [rsp+32], r10
mov r10, [r12+32]
mov [rsp+40], r10
mov qword [rsp+48], 32
call rax
mov esi, eax
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .chk
mov rcx, [rsp+64]
xor edx, edx
call rax
.chk:
test esi, esi
jnz .err
xor eax, eax
add rsp, 80
pop r12
pop rsi
pop rbx
ret
.close_err:
mov rcx, rbx
lea rdx, [rel s_cls]
call [rel GetProcAddress]
test rax, rax
jz .err
mov rcx, [rsp+64]
xor edx, edx
call rax
.err:
mov rax, -1
add rsp, 80
pop r12
pop rsi
pop rbx
ret
s_bcr: db "bcrypt.dll", 0
s_open: db "BCryptOpenAlgorithmProvider", 0
s_hash: db "BCryptHash", 0
s_cls: db "BCryptCloseAlgorithmProvider", 0
w_sha: db 83, 0, 72, 0, 65, 0, 50, 0, 53, 0, 54, 0, 0, 0
"""

# ============================================================================
# LINUX x64 SYSCALL STUBS (called with AVON Win64 ABI: rcx, rdx, r8, r9)
# ============================================================================
LIN_STUBS = {}

LIN_STUBS[39] = """
push rbx
push rsi
push rdi
push r12
push r13
mov r12, rcx
mov r13, rdx
xor edi, edi
mov esi, 65536
mov edx, 3
mov r10d, 0x22
mov r8, -1
xor r9d, r9d
mov eax, 9
syscall
cmp rax, -4096
jae .fail
mov rbx, rax
mov qword [rbx+16], 0
lea rsi, [rbx+65504]
mov [rsi], r12
mov [rsi+8], r13
mov [rsi+16], rbx
mov edi, 0x10F00
xor edx, edx
xor r10d, r10d
xor r8d, r8d
mov eax, 56
syscall
test rax, rax
jz .child
js .fail_unmap
mov rax, rbx
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.child:
mov rax, [rsp]
mov rcx, [rsp+8]
mov rbx, [rsp+16]
sub rsp, 32
call rax
mov rax, 1
xchg [rbx+16], rax
lea rdi, [rbx+16]
mov esi, 1
mov edx, 1
mov eax, 202
syscall
xor edi, edi
mov eax, 60
syscall
.fail_unmap:
mov rdi, rbx
mov esi, 65536
mov eax, 11
syscall
.fail:
xor eax, eax
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

LIN_STUBS[40] = """
push rbx
push rsi
push rdi
mov rbx, rcx
test rbx, rbx
jz .err
.wait:
mov eax, dword [rbx+16]
test eax, eax
jnz .done
lea rdi, [rbx+16]
xor esi, esi
xor edx, edx
xor r10d, r10d
mov eax, 202
syscall
jmp .wait
.done:
mov rdi, rbx
mov esi, 65536
mov eax, 11
syscall
xor eax, eax
pop rdi
pop rsi
pop rbx
ret
.err:
mov rax, -1
pop rdi
pop rsi
pop rbx
ret
"""

# 41: Linux __net_tcp_listen(rcx=ip_u32, rdx=port)
LIN_STUBS[41] = """
push rbx
push rsi
push rdi
push r12
push r13
sub rsp, 32
mov r12, rcx
mov r13, rdx
mov edi, 2
mov esi, 1
xor edx, edx
mov eax, 41
syscall
test rax, rax
js .err
mov rbx, rax
mov dword [rsp], 1
mov rdi, rbx
mov esi, 1
mov edx, 2
mov r10, rsp
mov r8d, 4
mov eax, 54
syscall
mov qword [rsp], 0
mov qword [rsp+8], 0
mov word [rsp], 2
mov eax, r13d
xchg al, ah
mov word [rsp+2], ax
mov dword [rsp+4], r12d
mov rdi, rbx
mov rsi, rsp
mov edx, 16
mov eax, 49
syscall
test rax, rax
js .close_err
mov rdi, rbx
mov esi, 64
mov eax, 50
syscall
test rax, rax
js .close_err
mov rax, rbx
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.close_err:
mov rdi, rbx
mov eax, 3
syscall
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 42: Linux __net_tcp_accept(rcx=listen_fd)
LIN_STUBS[42] = """
push rsi
push rdi
mov rdi, rcx
xor esi, esi
xor edx, edx
mov eax, 43
syscall
test rax, rax
jns .ok
mov rax, -1
.ok:
pop rdi
pop rsi
ret
"""

# 43: Linux __net_tcp_connect(rcx=ip_u32, rdx=port)
LIN_STUBS[43] = """
push rbx
push rsi
push rdi
push r12
push r13
sub rsp, 32
mov r12, rcx
mov r13, rdx
mov edi, 2
mov esi, 1
xor edx, edx
mov eax, 41
syscall
test rax, rax
js .err
mov rbx, rax
mov qword [rsp], 0
mov qword [rsp+8], 0
mov word [rsp], 2
mov eax, r13d
xchg al, ah
mov word [rsp+2], ax
mov dword [rsp+4], r12d
mov rdi, rbx
mov rsi, rsp
mov edx, 16
mov eax, 42
syscall
test rax, rax
js .close_err
mov rax, rbx
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.close_err:
mov rdi, rbx
mov eax, 3
syscall
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 44: Linux __net_send(rcx=fd, rdx=buf, r8=len)
LIN_STUBS[44] = """
push rsi
push rdi
mov rdi, rcx
mov rsi, rdx
mov rdx, r8
xor r10d, r10d
xor r8d, r8d
xor r9d, r9d
mov eax, 44
syscall
test rax, rax
jns .ok
mov rax, -1
.ok:
pop rdi
pop rsi
ret
"""

# 45: Linux __net_recv(rcx=fd, rdx=buf, r8=cap)
LIN_STUBS[45] = """
push rsi
push rdi
mov rdi, rcx
mov rsi, rdx
mov rdx, r8
xor r10d, r10d
xor r8d, r8d
xor r9d, r9d
mov eax, 45
syscall
test rax, rax
jns .ok
mov rax, -1
.ok:
pop rdi
pop rsi
ret
"""

# 46: Linux __net_close(rcx=fd)
LIN_STUBS[46] = """
push rdi
mov rdi, rcx
mov eax, 3
syscall
test rax, rax
jns .ok
mov rax, -1
.ok:
pop rdi
ret
"""

# 47: Linux __net_udp_bind(rcx=ip_u32, rdx=port)
LIN_STUBS[47] = """
push rbx
push rsi
push rdi
push r12
push r13
sub rsp, 32
mov r12, rcx
mov r13, rdx
mov edi, 2
mov esi, 2
xor edx, edx
mov eax, 41
syscall
test rax, rax
js .err
mov rbx, rax
mov qword [rsp], 0
mov qword [rsp+8], 0
mov word [rsp], 2
mov eax, r13d
xchg al, ah
mov word [rsp+2], ax
mov dword [rsp+4], r12d
mov rdi, rbx
mov rsi, rsp
mov edx, 16
mov eax, 49
syscall
test rax, rax
js .close_err
mov rax, rbx
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.close_err:
mov rdi, rbx
mov eax, 3
syscall
.err:
mov rax, -1
add rsp, 32
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 48: Linux __net_udp_sendto(rcx=fd, rdx=buf, r8=len, r9=ip_port)
LIN_STUBS[48] = """
push rsi
push rdi
sub rsp, 24
mov qword [rsp], 0
mov qword [rsp+8], 0
mov word [rsp], 2
mov eax, r9d
and eax, 0xFFFF
xchg al, ah
mov word [rsp+2], ax
mov rax, r9
shr rax, 16
mov dword [rsp+4], eax
mov rdi, rcx
mov rsi, rdx
mov rdx, r8
xor r10d, r10d
mov r8, rsp
mov r9d, 16
mov eax, 44
syscall
test rax, rax
jns .ok
mov rax, -1
.ok:
add rsp, 24
pop rdi
pop rsi
ret
"""

# 49: Linux __net_udp_recvfrom(rcx=fd, rdx=buf, r8=cap, r9=out_addr)
LIN_STUBS[49] = """
push rsi
push rdi
push r14
sub rsp, 32
mov r14, r9
mov qword [rsp], 0
mov qword [rsp+8], 0
mov dword [rsp+16], 16
mov rdi, rcx
mov rsi, rdx
mov rdx, r8
xor r10d, r10d
mov r8, rsp
lea r9, [rsp+16]
mov eax, 45
syscall
test rax, rax
js .err
test r14, r14
jz .done
mov ecx, dword [rsp+4]
shl rcx, 16
movzx edx, word [rsp+2]
xchg dl, dh
or rcx, rdx
mov [r14], rcx
jmp .done
.err:
mov rax, -1
.done:
add rsp, 32
pop r14
pop rdi
pop rsi
ret
"""

# 50: Linux __net_sock_port(rcx=fd)
LIN_STUBS[50] = """
push rsi
push rdi
sub rsp, 24
mov qword [rsp], 0
mov qword [rsp+8], 0
mov dword [rsp+16], 16
mov rdi, rcx
mov rsi, rsp
lea rdx, [rsp+16]
mov eax, 51
syscall
test rax, rax
js .err
movzx eax, word [rsp+2]
xchg al, ah
add rsp, 24
pop rdi
pop rsi
ret
.err:
mov rax, -1
add rsp, 24
pop rdi
pop rsi
ret
"""

# 51: Linux __crypto_random(rcx=buf, rdx=len) -> 0 or -1
LIN_STUBS[51] = """
push rbx
push rsi
push rdi
push r12
mov rbx, rcx
mov r12, rdx
.lp:
test r12, r12
jle .ok
mov rdi, rbx
mov rsi, r12
xor edx, edx
mov eax, 318
syscall
test rax, rax
jle .err
add rbx, rax
sub r12, rax
jmp .lp
.ok:
xor eax, eax
pop r12
pop rdi
pop rsi
pop rbx
ret
.err:
mov rax, -1
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 52: Linux __crypto_sha256(rcx=data, rdx=len, r8=out32) -> 0 or -1 via AF_ALG (falls back in std.crypto if -1)
LIN_STUBS[52] = """
push rbx
push rsi
push rdi
push r12
push r13
push r14
push r15
sub rsp, 96
mov r12, rcx
mov r13, rdx
mov r14, r8
mov edi, 38
mov esi, 5
xor edx, edx
mov eax, 41
syscall
test rax, rax
js .err
mov rbx, rax
mov rdi, rsp
xor eax, eax
mov ecx, 88
rep stosb
mov word [rsp], 38
mov dword [rsp+2], 0x68736168
mov dword [rsp+24], 0x32616873
mov word [rsp+28], 0x3635
mov rdi, rbx
mov rsi, rsp
mov edx, 88
mov eax, 49
syscall
test rax, rax
js .cls1
mov rdi, rbx
xor esi, esi
xor edx, edx
mov eax, 43
syscall
test rax, rax
js .cls1
mov r15, rax
test r13, r13
jz .rd
mov rdi, r15
mov rsi, r12
mov rdx, r13
mov eax, 1
syscall
cmp rax, r13
jne .cls2
.rd:
mov rdi, r15
mov rsi, r14
mov edx, 32
xor eax, eax
syscall
cmp rax, 32
jne .cls2
mov rdi, r15
mov eax, 3
syscall
mov rdi, rbx
mov eax, 3
syscall
xor eax, eax
add rsp, 96
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
.cls2:
mov rdi, r15
mov eax, 3
syscall
.cls1:
mov rdi, rbx
mov eax, 3
syscall
.err:
mov rax, -1
add rsp, 96
pop r15
pop r14
pop r13
pop r12
pop rdi
pop rsi
pop rbx
ret
"""

# 53: Linux __crypto_hmac_sha256(rcx=args_ptr) -> 0 or -1 via AF_ALG hmac(sha256)
LIN_STUBS[53] = """
push rbx
push rsi
push rdi
push r12
push r15
sub rsp, 96
mov r12, rcx
mov edi, 38
mov esi, 5
xor edx, edx
mov eax, 41
syscall
test rax, rax
js .err
mov rbx, rax
mov rdi, rsp
xor eax, eax
mov ecx, 88
rep stosb
mov word [rsp], 38
mov dword [rsp+2], 0x68736168
mov dword [rsp+24], 0x63616D68
mov dword [rsp+28], 0x61687328
mov dword [rsp+32], 0x29363532
mov rdi, rbx
mov rsi, rsp
mov edx, 88
mov eax, 49
syscall
test rax, rax
js .cls1
mov rdi, rbx
mov esi, 279
mov edx, 1
mov r10, [r12]
mov r8d, dword [r12+8]
mov eax, 54
syscall
test rax, rax
js .cls1
mov rdi, rbx
xor esi, esi
xor edx, edx
mov eax, 43
syscall
test rax, rax
js .cls1
mov r15, rax
mov rdx, [r12+24]
test rdx, rdx
jz .rd
mov rdi, r15
mov rsi, [r12+16]
mov eax, 1
syscall
cmp rax, [r12+24]
jne .cls2
.rd:
mov rdi, r15
mov rsi, [r12+32]
mov edx, 32
xor eax, eax
syscall
cmp rax, 32
jne .cls2
mov rdi, r15
mov eax, 3
syscall
mov rdi, rbx
mov eax, 3
syscall
xor eax, eax
add rsp, 96
pop r15
pop r12
pop rdi
pop rsi
pop rbx
ret
.cls2:
mov rdi, r15
mov eax, 3
syscall
.cls1:
mov rdi, rbx
mov eax, 3
syscall
.err:
mov rax, -1
add rsp, 96
pop r15
pop r12
pop rdi
pop rsi
pop rbx
ret
"""


def main():
    print("// === AUTO-GENERATED BY tools/scripts/gen_v070_stubs.py ===")
    for sid in sorted(WIN_STUBS):
        whex, wfix = assemble_stub(f"win_{sid}", WIN_STUBS[sid])
        lhex, lfix = assemble_stub(f"lin_{sid}", LIN_STUBS[sid])
        assert not lfix, f"Linux stub {sid} should have no IAT fixups"
        print(f"            }} else if id == {sid} {{")
        print(f"                if gget(s, 1536) == 1 {{")
        print(f'                    b = ehex(s, "{lhex}")')
        print(f"                }} else {{")
        print(f'                    b = ehex(s, "{whex}")')
        for o1, o2, fk in wfix:
            print(f"                    add_fix(s, b + {o1}, b + {o2}, {fk}, 0)")
        print(f"                }}")


if __name__ == "__main__":
    main()
