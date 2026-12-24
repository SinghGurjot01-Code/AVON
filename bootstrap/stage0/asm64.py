#!/usr/bin/env python3
"""
AVON Bootstrap Stage 0 — Minimal Intel-syntax x86-64 Assembler & PE32+ Emitter.

TEMPORARY BOOTSTRAP TOOL ONLY:
  Used solely to assemble bootstrap/assembly/*.asm into build/bootstrap/av.exe
  because no standalone assembler (nasm/fasm/ml64) or linker (link/ld) is
  installed on the initial Windows host, and LLVM/Zig are strictly prohibited.

  This tool contains ZERO knowledge of the AVON language (.av).
  It is NEVER invoked when compiling .av source files with av.exe.
"""

from __future__ import annotations

import os
import re
import struct
import sys
from dataclasses import dataclass
from typing import Dict, List, Optional, Tuple

# ---------------------------------------------------------------------------
# Register tables (Intel SDM encoding order)
# ---------------------------------------------------------------------------
REG64 = {
    "rax": 0, "rcx": 1, "rdx": 2, "rbx": 3,
    "rsp": 4, "rbp": 5, "rsi": 6, "rdi": 7,
    "r8": 8, "r9": 9, "r10": 10, "r11": 11,
    "r12": 12, "r13": 13, "r14": 14, "r15": 15,
}
REG32 = {
    "eax": 0, "ecx": 1, "edx": 2, "ebx": 3,
    "esp": 4, "ebp": 5, "esi": 6, "edi": 7,
    "r8d": 8, "r9d": 9, "r10d": 10, "r11d": 11,
    "r12d": 12, "r13d": 13, "r14d": 14, "r15d": 15,
}
REG16 = {
    "ax": 0, "cx": 1, "dx": 2, "bx": 3,
    "sp": 4, "bp": 5, "si": 6, "di": 7,
    "r8w": 8, "r9w": 9, "r10w": 10, "r11w": 11,
    "r12w": 12, "r13w": 13, "r14w": 14, "r15w": 15,
}
REG8 = {
    "al": 0, "cl": 1, "dl": 2, "bl": 3,
    "spl": 4, "bpl": 5, "sil": 6, "dil": 7,
    "r8b": 8, "r9b": 9, "r10b": 10, "r11b": 11,
    "r12b": 12, "r13b": 13, "r14b": 14, "r15b": 15,
}

REG_INFO: Dict[str, Tuple[int, int]] = {}
for _name, _idx in REG64.items():
    REG_INFO[_name] = (_idx, 64)
for _name, _idx in REG32.items():
    REG_INFO[_name] = (_idx, 32)
for _name, _idx in REG16.items():
    REG_INFO[_name] = (_idx, 16)
for _name, _idx in REG8.items():
    REG_INFO[_name] = (_idx, 8)

JCC_MAP = {
    "jo": 0x80, "jno": 0x81,
    "jb": 0x82, "jc": 0x82, "jnae": 0x82,
    "jnb": 0x83, "jnc": 0x83, "jae": 0x83,
    "je": 0x84, "jz": 0x84,
    "jne": 0x85, "jnz": 0x85,
    "jbe": 0x86, "jna": 0x86,
    "ja": 0x87, "jnbe": 0x87,
    "js": 0x88, "jns": 0x89,
    "jl": 0x8C, "jnge": 0x8C,
    "jge": 0x8D, "jnl": 0x8D,
    "jle": 0x8E, "jng": 0x8E,
    "jg": 0x8F, "jnle": 0x8F,
}

ALU_EXT = {
    "add": 0, "or": 1, "adc": 2, "sbb": 3,
    "and": 4, "sub": 5, "xor": 6, "cmp": 7,
}

SHIFT_EXT = {
    "rol": 0, "ror": 1, "shl": 4, "sal": 4, "shr": 5, "sar": 7,
}

SIZE_WORDS = {"byte": 8, "word": 16, "dword": 32, "qword": 64}

IMAGE_BASE = 0x0000000140000000
FILE_ALIGN = 0x200
SECT_ALIGN = 0x1000


class AsmError(Exception):
    pass


def align_up(val: int, align: int) -> int:
    return (val + align - 1) & ~(align - 1)


def rex(w: int = 0, r: int = 0, x: int = 0, b: int = 0, force: bool = False) -> bytes:
    val = 0x40 | (w << 3) | (r << 2) | (x << 1) | b
    if force or val != 0x40:
        return bytes([val])
    return b""


def needs_rex_for_reg8(name: Optional[str]) -> bool:
    return name in ("spl", "bpl", "sil", "dil")


def modrm(mod: int, reg: int, rm: int) -> int:
    return ((mod & 3) << 6) | ((reg & 7) << 3) | (rm & 7)


def sib(scale: int, idx: int, base: int) -> int:
    sc = {1: 0, 2: 1, 4: 2, 8: 3}[scale]
    return (sc << 6) | ((idx & 7) << 3) | (base & 7)


# ---------------------------------------------------------------------------
# Source preprocessing (%include + comments + line tracking)
# ---------------------------------------------------------------------------
@dataclass
class SrcLine:
    filename: str
    lineno: int
    text: str


def strip_comment(line: str) -> str:
    in_str = None
    i = 0
    while i < len(line):
        ch = line[i]
        if in_str is not None:
            if ch == "\\" and in_str == '"' and i + 1 < len(line):
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch in ('"', "'"):
                in_str = ch
            elif ch == ";":
                return line[:i]
        i += 1
    return line


def load_source(path: str, included: Optional[set] = None) -> List[SrcLine]:
    abs_path = os.path.abspath(path)
    if included is None:
        included = set()
    lines: List[SrcLine] = []
    base_dir = os.path.dirname(abs_path)
    with open(abs_path, "r", encoding="utf-8") as f:
        for lineno, raw in enumerate(f, 1):
            stripped = strip_comment(raw).strip()
            if not stripped:
                continue
            m = re.match(r'^%include\s+"([^"]+)"$', stripped)
            if m:
                inc_path = os.path.join(base_dir, m.group(1))
                norm = os.path.normcase(os.path.abspath(inc_path))
                if norm not in included:
                    included.add(norm)
                    lines.extend(load_source(inc_path, included))
                continue
            lines.append(SrcLine(os.path.basename(abs_path), lineno, stripped))
    return lines


# ---------------------------------------------------------------------------
# Operand & expression parsing
# ---------------------------------------------------------------------------
@dataclass
class Operand:
    kind: str  # "reg", "mem", "imm"
    size: Optional[int] = None
    reg: Optional[str] = None
    reg_idx: int = 0
    # mem fields
    rip_rel: bool = False
    base: Optional[str] = None
    index: Optional[str] = None
    scale: int = 1
    disp_expr: Optional[str] = None
    # imm / sym fields
    expr: Optional[str] = None


def split_top_level(s: str, sep: str = ",") -> List[str]:
    parts: List[str] = []
    buf: List[str] = []
    in_str = None
    depth = 0
    i = 0
    while i < len(s):
        ch = s[i]
        if in_str is not None:
            buf.append(ch)
            if ch == "\\" and in_str == '"' and i + 1 < len(s):
                i += 1
                buf.append(s[i])
            elif ch == in_str:
                in_str = None
        else:
            if ch in ('"', "'"):
                in_str = ch
                buf.append(ch)
            elif ch in "([":
                depth += 1
                buf.append(ch)
            elif ch in ")]":
                depth -= 1
                buf.append(ch)
            elif ch == sep and depth == 0:
                parts.append("".join(buf).strip())
                buf = []
                i += 1
                continue
            else:
                buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail or parts:
        parts.append(tail)
    return parts


def tokenize_expr(expr: str) -> List[Tuple[str, str]]:
    tokens: List[Tuple[str, str]] = []
    i = 0
    n = len(expr)
    while i < n:
        ch = expr[i]
        if ch.isspace():
            i += 1
        elif ch in "+-*()":
            tokens.append((ch, ch))
            i += 1
        elif ch == "'":
            if i + 2 >= n or expr[i + 2] != "'":
                if i + 3 < n and expr[i + 1] == "\\" and expr[i + 3] == "'":
                    esc = {"n": 10, "r": 13, "t": 9, "\\": 92, "'": 39, "0": 0}
                    if expr[i + 2] not in esc:
                        raise AsmError(f"Unknown char escape in expression: {expr}")
                    tokens.append(("NUM", str(esc[expr[i + 2]])))
                    i += 4
                    continue
                raise AsmError(f"Malformed char literal in expression: {expr}")
            tokens.append(("NUM", str(ord(expr[i + 1]))))
            i += 3
        elif ch.isdigit():
            j = i
            while j < n and (expr[j].isalnum() or expr[j] == "_"):
                j += 1
            tokens.append(("NUM", expr[i:j]))
            i = j
        elif ch.isalpha() or ch in "_.":
            j = i
            while j < n and (expr[j].isalnum() or expr[j] in "_."):
                j += 1
            tokens.append(("ID", expr[i:j]))
            i = j
        else:
            raise AsmError(f"Unexpected char '{ch}' in expression: {expr}")
    return tokens


def eval_expr(
    expr: str,
    equs: Dict[str, int],
    syms: Dict[str, Tuple[str, int]],
    scope: str,
    sect_rvas: Dict[str, int],
    allow_unresolved: bool = False,
) -> Tuple[int, Optional[str]]:
    """
    Returns (value, symbol_section_or_None).
    If allow_unresolved is True, unknown symbols resolve to (0, "UNRESOLVED").
    """
    toks = tokenize_expr(expr)
    pos = [0]

    def resolve_name(name: str) -> Tuple[int, Optional[str]]:
        full = (scope + name) if name.startswith(".") else name
        if full in equs:
            return equs[full], None
        if name in equs:
            return equs[name], None
        if full in syms:
            sec, off = syms[full]
            return sect_rvas.get(sec, 0) + off, sec
        if name in syms:
            sec, off = syms[name]
            return sect_rvas.get(sec, 0) + off, sec
        if allow_unresolved:
            return 0, "UNRESOLVED"
        raise AsmError(f"Undefined symbol: '{full}' (in expr '{expr}')")

    def parse_add() -> Tuple[int, Optional[str]]:
        val, kind = parse_mul()
        while pos[0] < len(toks) and toks[pos[0]][0] in ("+", "-"):
            op = toks[pos[0]][0]
            pos[0] += 1
            rval, rkind = parse_mul()
            if op == "+":
                val = val + rval
                kind = kind or rkind
            else:
                val = val - rval
                if kind == rkind and kind not in (None, "UNRESOLVED"):
                    kind = None
                elif kind == "UNRESOLVED" or rkind == "UNRESOLVED":
                    kind = "UNRESOLVED"
                else:
                    kind = kind or rkind
        return val, kind

    def parse_mul() -> Tuple[int, Optional[str]]:
        val, kind = parse_unary()
        while pos[0] < len(toks) and toks[pos[0]][0] == "*":
            pos[0] += 1
            rval, rkind = parse_unary()
            val *= rval
            kind = kind or rkind
        return val, kind

    def parse_unary() -> Tuple[int, Optional[str]]:
        if pos[0] >= len(toks):
            raise AsmError(f"Unexpected end of expression: {expr}")
        t, v = toks[pos[0]]
        if t == "+":
            pos[0] += 1
            return parse_unary()
        if t == "-":
            pos[0] += 1
            val, kind = parse_unary()
            return -val, kind
        if t == "(":
            pos[0] += 1
            val, kind = parse_add()
            if pos[0] >= len(toks) or toks[pos[0]][0] != ")":
                raise AsmError(f"Missing ')' in expression: {expr}")
            pos[0] += 1
            return val, kind
        if t == "NUM":
            pos[0] += 1
            if v.lower().startswith("0x"):
                return int(v, 16), None
            if v.lower().startswith("0b"):
                return int(v, 2), None
            return int(v, 10), None
        if t == "ID":
            pos[0] += 1
            return resolve_name(v)
        raise AsmError(f"Bad token '{v}' in expression: {expr}")

    res = parse_add()
    if pos[0] != len(toks):
        raise AsmError(f"Trailing tokens in expression: {expr}")
    return res


def parse_operand(text: str) -> Operand:
    t = text.strip()
    size = None
    m_sz = re.match(r"^(byte|word|dword|qword)(?:\s+ptr)?\s+(.+)$", t, re.IGNORECASE)
    if m_sz:
        size = SIZE_WORDS[m_sz.group(1).lower()]
        t = m_sz.group(2).strip()

    low = t.lower()
    if low in REG_INFO:
        idx, rsz = REG_INFO[low]
        return Operand(kind="reg", size=size or rsz, reg=low, reg_idx=idx)

    if t.startswith("[") and t.endswith("]"):
        inner = t[1:-1].strip()
        m_rel = re.match(r"^rel\s+(.+)$", inner, re.IGNORECASE)
        if m_rel:
            return Operand(kind="mem", size=size, rip_rel=True, disp_expr=m_rel.group(1).strip())
        # Split into signed terms
        terms: List[Tuple[int, str]] = []
        sign = 1
        buf: List[str] = []
        depth = 0
        for ch in inner:
            if ch == "(":
                depth += 1
                buf.append(ch)
            elif ch == ")":
                depth -= 1
                buf.append(ch)
            elif ch in "+-" and depth == 0:
                part = "".join(buf).strip()
                if part:
                    terms.append((sign, part))
                sign = 1 if ch == "+" else -1
                buf = []
            else:
                buf.append(ch)
        tail = "".join(buf).strip()
        if tail:
            terms.append((sign, tail))

        base = None
        index = None
        scale = 1
        disp_parts: List[str] = []
        for sgn, part in terms:
            plow = part.lower()
            if sgn == 1 and plow in REG64:
                if base is None:
                    base = plow
                elif index is None:
                    index = plow
                    scale = 1
                else:
                    raise AsmError(f"Too many registers in memory operand: {text}")
            elif sgn == 1 and "*" in part:
                a, b = [p.strip() for p in part.split("*", 1)]
                if a.lower() in REG64 and b in ("1", "2", "4", "8"):
                    if index is not None:
                        raise AsmError(f"Multiple index registers: {text}")
                    index, scale = a.lower(), int(b)
                elif b.lower() in REG64 and a in ("1", "2", "4", "8"):
                    if index is not None:
                        raise AsmError(f"Multiple index registers: {text}")
                    index, scale = b.lower(), int(a)
                else:
                    disp_parts.append(("+" if sgn == 1 else "-") + part)
            else:
                disp_parts.append(("+" if sgn == 1 else "-") + part)
        disp_expr = "".join(disp_parts) if disp_parts else None
        return Operand(kind="mem", size=size, base=base, index=index, scale=scale, disp_expr=disp_expr)

    return Operand(kind="imm", size=size, expr=t)


def parse_db_items(args_str: str) -> bytes:
    out = bytearray()
    for item in split_top_level(args_str, ","):
        if not item:
            continue
        if item.startswith('"') and item.endswith('"'):
            inner = item[1:-1]
            i = 0
            while i < len(inner):
                ch = inner[i]
                if ch == "\\" and i + 1 < len(inner):
                    esc = {"n": 10, "r": 13, "t": 9, "\\": 92, '"': 34, "0": 0}
                    nxt = inner[i + 1]
                    if nxt in esc:
                        out.append(esc[nxt])
                        i += 2
                        continue
                    raise AsmError(f"Unknown escape \\{nxt} in db string")
                out.extend(ch.encode("utf-8"))
                i += 1
        elif item.startswith("'") and item.endswith("'"):
            out.extend(item[1:-1].encode("utf-8"))
        else:
            if item.lower().startswith("0x"):
                val = int(item, 16)
            elif item.lower().startswith("0b"):
                val = int(item, 2)
            else:
                val = int(item, 10)
            out.append(val & 0xFF)
    return bytes(out)


# ---------------------------------------------------------------------------
# ModR/M + SIB + Displacement helper
# ---------------------------------------------------------------------------
def encode_modrm_mem(
    mem: Operand,
    reg_field: int,
    ctx: "Assembler",
    instr_rva: int,
    tail_imm_len: int,
    pass_num: int,
) -> Tuple[int, int, bytes]:
    """Returns (rex_x, rex_b, modrm_sib_disp_bytes)."""
    reg_low = reg_field & 7
    if mem.rip_rel:
        b = bytes([modrm(0, reg_low, 5)])
        if pass_num == 1:
            return 0, 0, b + b"\x00\x00\x00\x00"
        target_rva, _ = ctx.eval_sym(mem.disp_expr or "0")
        next_rip = instr_rva + ctx._prefix_len_hack + len(b) + 4 + tail_imm_len
        disp = target_rva - next_rip
        if not (-0x80000000 <= disp <= 0x7FFFFFFF):
            raise AsmError(f"RIP-relative displacement out of range: {disp}")
        return 0, 0, b + struct.pack("<i", disp)

    # Non-RIP-relative memory
    base_idx = REG64[mem.base] if mem.base is not None else None
    idx_idx = REG64[mem.index] if mem.index is not None else None

    if base_idx is None and idx_idx is None:
        # Absolute disp32 [disp32] via SIB (0x25)
        disp = 0
        if mem.disp_expr is not None:
            disp, _ = ctx.eval_sym(mem.disp_expr, allow_unresolved=(pass_num == 1))
        return 0, 0, bytes([modrm(0, reg_low, 4), sib(1, 4, 5)]) + struct.pack("<i", disp)

    # Evaluate displacement (pass 1 always uses stable size based on expression text)
    disp = 0
    has_disp = mem.disp_expr is not None
    if has_disp:
        disp, kind = ctx.eval_sym(mem.disp_expr, allow_unresolved=(pass_num == 1))
        if pass_num == 1 and kind == "UNRESOLVED":
            # Force disp32 for unresolved symbols in pass 1 and pass 2?
            # Track per-instruction force_disp32 in ctx!
            ctx.cur_force_disp32 = True

    force32 = ctx.cur_force_disp32
    if not has_disp and base_idx not in (5, 13):
        mod = 0
        disp_bytes = b""
    elif not force32 and -128 <= disp <= 127:
        mod = 1
        disp_bytes = struct.pack("<b", disp)
    else:
        mod = 2
        disp_bytes = struct.pack("<i", disp)

    if idx_idx == 4:
        raise AsmError("RSP cannot be used as an index register")

    rex_x = (idx_idx >> 3) if idx_idx is not None else 0
    rex_b = (base_idx >> 3) if base_idx is not None else 0

    if idx_idx is not None or base_idx in (4, 12) or base_idx is None:
        # Need SIB
        if base_idx is None:
            return rex_x, 0, bytes([modrm(0, reg_low, 4), sib(mem.scale, idx_idx, 5)]) + struct.pack("<i", disp)
        s_idx = idx_idx if idx_idx is not None else 4
        return rex_x, rex_b, bytes([modrm(mod, reg_low, 4), sib(mem.scale, s_idx, base_idx)]) + disp_bytes

    return 0, rex_b, bytes([modrm(mod, reg_low, base_idx)]) + disp_bytes


# ---------------------------------------------------------------------------
# Assembler
# ---------------------------------------------------------------------------
class Assembler:
    def __init__(self) -> None:
        self.equs: Dict[str, int] = {}
        self.syms: Dict[str, Tuple[str, int]] = {}
        self.imports: List[Tuple[str, List[str]]] = []
        self.imp_order: List[Tuple[str, str]] = []
        self.entry_sym: Optional[str] = None
        self.sect_data: Dict[str, bytearray] = {
            ".text": bytearray(),
            ".rdata": bytearray(),
            ".data": bytearray(),
            ".idata": bytearray(),
        }
        self.bss_size: int = 0
        self.sect_rvas: Dict[str, int] = {
            ".text": 0x1000,
            ".rdata": 0x2000,
            ".data": 0x3000,
            ".idata": 0x4000,
            ".bss": 0x5000,
        }
        self.scope: str = ""
        self.force_disp32_map: Dict[int, bool] = {}
        self.cur_force_disp32: bool = False
        self._prefix_len_hack: int = 0
        self.listing: List[str] = []

    def eval_sym(self, expr: str, allow_unresolved: bool = False) -> Tuple[int, Optional[str]]:
        return eval_expr(expr, self.equs, self.syms, self.scope, self.sect_rvas, allow_unresolved)

    def _build_idata_layout(self) -> Tuple[bytes, Dict[str, int], int, int]:
        """Build .idata section bytes. Returns (bytes, imp_rva_map, idt_size, iat_off)."""
        if not self.imports:
            return b"", {}, 0, 0
        base_rva = self.sect_rvas[".idata"]
        n_dll = len(self.imports)
        idt_size = (n_dll + 1) * 20
        cur = idt_size

        ilt_offs: List[int] = []
        for _, funcs in self.imports:
            ilt_offs.append(cur)
            cur += (len(funcs) + 1) * 8

        iat_start = cur
        iat_offs: List[int] = []
        imp_rva_map: Dict[str, int] = {}
        for dll, funcs in self.imports:
            iat_offs.append(cur)
            for idx, fn in enumerate(funcs):
                imp_rva_map[f"imp_{fn}"] = base_rva + cur + idx * 8
            cur += (len(funcs) + 1) * 8
        iat_size = cur - iat_start

        hn_offs: Dict[Tuple[str, str], int] = {}
        hn_blob = bytearray()
        for dll, funcs in self.imports:
            for fn in funcs:
                if cur % 2 != 0:
                    cur += 1
                    hn_blob.append(0)
                hn_offs[(dll, fn)] = cur
                entry = b"\x00\x00" + fn.encode("ascii") + b"\x00"
                hn_blob.extend(entry)
                cur += len(entry)

        dll_offs: List[int] = []
        dll_blob = bytearray()
        for dll, _ in self.imports:
            dll_offs.append(cur)
            entry = dll.encode("ascii") + b"\x00"
            dll_blob.extend(entry)
            cur += len(entry)

        buf = bytearray(cur)
        for i, (dll, funcs) in enumerate(self.imports):
            struct.pack_into(
                "<IIIII",
                buf,
                i * 20,
                base_rva + ilt_offs[i],
                0,
                0,
                base_rva + dll_offs[i],
                base_rva + iat_offs[i],
            )
            for j, fn in enumerate(funcs):
                thunk_rva = base_rva + hn_offs[(dll, fn)]
                struct.pack_into("<Q", buf, ilt_offs[i] + j * 8, thunk_rva)
                struct.pack_into("<Q", buf, iat_offs[i] + j * 8, thunk_rva)

        hn_start = iat_start + iat_size
        buf[hn_start : hn_start + len(hn_blob)] = hn_blob
        dll_start = hn_start + len(hn_blob)
        buf[dll_start : dll_start + len(dll_blob)] = dll_blob
        return bytes(buf), imp_rva_map, idt_size, iat_start

    def _encode_instr(self, mnem: str, ops: List[Operand], instr_rva: int, pass_num: int) -> bytes:
        m = mnem.lower()

        def imm_val(op: Operand) -> int:
            v, _ = self.eval_sym(op.expr or "0", allow_unresolved=(pass_num == 1))
            return v

        def pack_signed_or_unsigned(v: int, bits: int) -> bytes:
            if bits == 8:
                if not (-128 <= v <= 255):
                    raise AsmError(f"imm8 out of range: {v}")
                return struct.pack("<B", v & 0xFF)
            if bits == 16:
                if not (-32768 <= v <= 65535):
                    raise AsmError(f"imm16 out of range: {v}")
                return struct.pack("<H", v & 0xFFFF)
            if bits == 32:
                if not (-0x80000000 <= v <= 0xFFFFFFFF):
                    raise AsmError(f"imm32 out of range: {v}")
                return struct.pack("<I", v & 0xFFFFFFFF)
            if bits == 64:
                return struct.pack("<Q", v & 0xFFFFFFFFFFFFFFFF)
            raise AsmError(f"Unsupported imm size: {bits}")

        def emit_mem_op(
            prefix: bytes,
            rex_w: int,
            reg_field: int,
            opcode: bytes,
            mem: Operand,
            tail_imm: bytes = b"",
            force_rex: bool = False,
        ) -> bytes:
            # Compute rex prefix length first to tell encode_modrm_mem exact RIP distance
            # For RIP-rel, rx=0, rb=0
            if mem.rip_rel:
                r_bytes = rex(w=rex_w, r=(reg_field >> 3), force=force_rex)
                self._prefix_len_hack = len(prefix) + len(r_bytes) + len(opcode)
                _, _, mod_bytes = encode_modrm_mem(mem, reg_field, self, instr_rva, len(tail_imm), pass_num)
                return prefix + r_bytes + opcode + mod_bytes + tail_imm
            self._prefix_len_hack = 0
            rx, rb, mod_bytes = encode_modrm_mem(mem, reg_field, self, instr_rva, len(tail_imm), pass_num)
            r_bytes = rex(w=rex_w, r=(reg_field >> 3), x=rx, b=rb, force=force_rex)
            return prefix + r_bytes + opcode + mod_bytes + tail_imm

        # Zero-operand instructions
        if m == "nop" and not ops:
            return b"\x90"
        if m == "ret" and not ops:
            return b"\xC3"
        if m == "int3" and not ops:
            return b"\xCC"
        if m == "cld" and not ops:
            return b"\xFC"
        if m == "std" and not ops:
            return b"\xFD"
        if m == "cqo" and not ops:
            return b"\x48\x99"
        if m == "cdq" and not ops:
            return b"\x99"
        if m == "movsb" and not ops:
            return b"\xA4"
        if m == "stosb" and not ops:
            return b"\xAA"
        if m == "rep movsb" and not ops:
            return b"\xF3\xA4"
        if m == "rep stosb" and not ops:
            return b"\xF3\xAA"
        if m == "repne scasb" and not ops:
            return b"\xF2\xAE"

        # Jumps / Calls
        if m == "jmp" and len(ops) == 1:
            op = ops[0]
            if op.kind == "imm":
                target, _ = self.eval_sym(op.expr or "0", allow_unresolved=(pass_num == 1))
                rel = 0 if pass_num == 1 else target - (instr_rva + 5)
                return b"\xE9" + struct.pack("<i", rel)
            if op.kind == "reg" and op.size == 64:
                return rex(b=(op.reg_idx >> 3)) + bytes([0xFF, modrm(3, 4, op.reg_idx)])
            if op.kind == "mem":
                return emit_mem_op(b"", 0, 4, b"\xFF", op)
            raise AsmError(f"Unsupported jmp operand")

        if m == "call" and len(ops) == 1:
            op = ops[0]
            if op.kind == "imm":
                target, _ = self.eval_sym(op.expr or "0", allow_unresolved=(pass_num == 1))
                rel = 0 if pass_num == 1 else target - (instr_rva + 5)
                return b"\xE8" + struct.pack("<i", rel)
            if op.kind == "reg" and op.size == 64:
                return rex(b=(op.reg_idx >> 3)) + bytes([0xFF, modrm(3, 2, op.reg_idx)])
            if op.kind == "mem":
                return emit_mem_op(b"", 0, 2, b"\xFF", op)
            raise AsmError(f"Unsupported call operand")

        if m in JCC_MAP and len(ops) == 1 and ops[0].kind == "imm":
            target, _ = self.eval_sym(ops[0].expr or "0", allow_unresolved=(pass_num == 1))
            rel = 0 if pass_num == 1 else target - (instr_rva + 6)
            return bytes([0x0F, JCC_MAP[m]]) + struct.pack("<i", rel)

        # Push / Pop
        if m == "push" and len(ops) == 1:
            op = ops[0]
            if op.kind == "reg" and op.size == 64:
                return rex(b=(op.reg_idx >> 3)) + bytes([0x50 + (op.reg_idx & 7)])
            if op.kind == "imm":
                v = imm_val(op)
                if -128 <= v <= 127:
                    return bytes([0x6A]) + struct.pack("<b", v)
                return bytes([0x68]) + struct.pack("<i", v)
            raise AsmError("Unsupported push operand")

        if m == "pop" and len(ops) == 1:
            op = ops[0]
            if op.kind == "reg" and op.size == 64:
                return rex(b=(op.reg_idx >> 3)) + bytes([0x58 + (op.reg_idx & 7)])
            raise AsmError("Unsupported pop operand")

        # inc / dec / neg / not / mul / div / idiv (1-operand)
        if m in ("inc", "dec", "neg", "not", "mul", "div", "idiv") and len(ops) == 1:
            op = ops[0]
            sz = op.size
            if sz is None:
                raise AsmError(f"Operand size required for '{m}'")
            ext_map = {"inc": 0, "dec": 1, "not": 2, "neg": 3, "mul": 4, "div": 6, "idiv": 7}
            ext = ext_map[m]
            pref = b"\x66" if sz == 16 else b""
            op_byte = (0xFE if sz == 8 else 0xFF) if m in ("inc", "dec") else (0xF6 if sz == 8 else 0xF7)
            rw = 1 if sz == 64 else 0
            if op.kind == "reg":
                fr = sz == 8 and needs_rex_for_reg8(op.reg)
                return pref + rex(w=rw, b=(op.reg_idx >> 3), force=fr) + bytes([op_byte, modrm(3, ext, op.reg_idx)])
            if op.kind == "mem":
                return emit_mem_op(pref, rw, ext, bytes([op_byte]), op)

        # lea
        if m == "lea" and len(ops) == 2:
            dst, src = ops
            if dst.kind != "reg" or dst.size != 64 or src.kind != "mem":
                raise AsmError("lea requires reg64, [mem]")
            return emit_mem_op(b"", 1, dst.reg_idx, b"\x8D", src)

        # movzx / movsx
        if m in ("movzx", "movsx") and len(ops) == 2:
            dst, src = ops
            if dst.kind != "reg" or dst.size not in (32, 64):
                raise AsmError(f"{m} destination must be reg32/reg64")
            src_sz = src.size
            if src_sz not in (8, 16):
                raise AsmError(f"{m} requires explicit byte/word source size")
            op2 = (0xB6 if src_sz == 8 else 0xB7) if m == "movzx" else (0xBE if src_sz == 8 else 0xBF)
            rw = 1 if dst.size == 64 else 0
            opcode = bytes([0x0F, op2])
            if src.kind == "reg":
                fr = src_sz == 8 and needs_rex_for_reg8(src.reg)
                return rex(w=rw, r=(dst.reg_idx >> 3), b=(src.reg_idx >> 3), force=fr) + opcode + bytes([modrm(3, dst.reg_idx, src.reg_idx)])
            if src.kind == "mem":
                return emit_mem_op(b"", rw, dst.reg_idx, opcode, src)

        # mov
        if m == "mov" and len(ops) == 2:
            dst, src = ops
            if dst.kind == "reg" and src.kind == "reg":
                if dst.size != src.size:
                    raise AsmError(f"mov register size mismatch: {dst.reg} ({dst.size}) vs {src.reg} ({src.size})")
                sz = dst.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = 0x88 if sz == 8 else 0x89
                fr = sz == 8 and (needs_rex_for_reg8(dst.reg) or needs_rex_for_reg8(src.reg))
                return pref + rex(w=rw, r=(src.reg_idx >> 3), b=(dst.reg_idx >> 3), force=fr) + bytes([opc, modrm(3, src.reg_idx, dst.reg_idx)])
            if dst.kind == "reg" and src.kind == "mem":
                sz = dst.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = 0x8A if sz == 8 else 0x8B
                fr = sz == 8 and needs_rex_for_reg8(dst.reg)
                return emit_mem_op(pref, rw, dst.reg_idx, bytes([opc]), src, force_rex=fr)
            if dst.kind == "mem" and src.kind == "reg":
                sz = src.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = 0x88 if sz == 8 else 0x89
                fr = sz == 8 and needs_rex_for_reg8(src.reg)
                return emit_mem_op(pref, rw, src.reg_idx, bytes([opc]), dst, force_rex=fr)
            if dst.kind == "reg" and src.kind == "imm":
                sz = dst.size
                v = imm_val(src)
                if sz == 8:
                    fr = needs_rex_for_reg8(dst.reg)
                    return rex(b=(dst.reg_idx >> 3), force=fr) + bytes([0xB0 + (dst.reg_idx & 7)]) + pack_signed_or_unsigned(v, 8)
                if sz == 16:
                    return b"\x66" + rex(b=(dst.reg_idx >> 3)) + bytes([0xB8 + (dst.reg_idx & 7)]) + pack_signed_or_unsigned(v, 16)
                if sz == 32:
                    return rex(b=(dst.reg_idx >> 3)) + bytes([0xB8 + (dst.reg_idx & 7)]) + pack_signed_or_unsigned(v, 32)
                if sz == 64:
                    # Use sign-extended C7 /0 imm32 when fitting, else full B8+rd imm64
                    # Note: for unresolved symbols in pass 1, always use imm64 (10 bytes) for stability
                    if pass_num == 1:
                        _, k = self.eval_sym(src.expr or "0", allow_unresolved=True)
                        if k == "UNRESOLVED":
                            return rex(w=1, b=(dst.reg_idx >> 3)) + bytes([0xB8 + (dst.reg_idx & 7)]) + struct.pack("<Q", 0)
                    # Fixed 64-bit move if outside signed imm32 or symbol-bearing
                    if not (-0x80000000 <= v <= 0x7FFFFFFF) or self.force_disp32_map.get(id(self), False):
                        return rex(w=1, b=(dst.reg_idx >> 3)) + bytes([0xB8 + (dst.reg_idx & 7)]) + pack_signed_or_unsigned(v, 64)
                    return rex(w=1, b=(dst.reg_idx >> 3)) + bytes([0xB8 + (dst.reg_idx & 7)]) + pack_signed_or_unsigned(v, 64)
            if dst.kind == "mem" and src.kind == "imm":
                sz = dst.size
                if sz is None:
                    raise AsmError("Explicit size (byte/word/dword/qword) required for mov [mem], imm")
                v = imm_val(src)
                if sz == 8:
                    return emit_mem_op(b"", 0, 0, b"\xC6", dst, pack_signed_or_unsigned(v, 8))
                if sz == 16:
                    return emit_mem_op(b"\x66", 0, 0, b"\xC7", dst, pack_signed_or_unsigned(v, 16))
                if sz == 32:
                    return emit_mem_op(b"", 0, 0, b"\xC7", dst, pack_signed_or_unsigned(v, 32))
                if sz == 64:
                    if not (-0x80000000 <= v <= 0x7FFFFFFF):
                        raise AsmError(f"mov qword [mem], imm only accepts sign-extended imm32 (got {v})")
                    return emit_mem_op(b"", 1, 0, b"\xC7", dst, struct.pack("<i", v))

        # ALU: add, or, adc, sbb, and, sub, xor, cmp
        if m in ALU_EXT and len(ops) == 2:
            dst, src = ops
            ext = ALU_EXT[m]
            if dst.kind == "reg" and src.kind == "reg":
                if dst.size != src.size:
                    raise AsmError(f"{m} register size mismatch")
                sz = dst.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = ext * 8 + (0 if sz == 8 else 1)
                fr = sz == 8 and (needs_rex_for_reg8(dst.reg) or needs_rex_for_reg8(src.reg))
                return pref + rex(w=rw, r=(src.reg_idx >> 3), b=(dst.reg_idx >> 3), force=fr) + bytes([opc, modrm(3, src.reg_idx, dst.reg_idx)])
            if dst.kind == "reg" and src.kind == "mem":
                sz = dst.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = ext * 8 + (2 if sz == 8 else 3)
                fr = sz == 8 and needs_rex_for_reg8(dst.reg)
                return emit_mem_op(pref, rw, dst.reg_idx, bytes([opc]), src, force_rex=fr)
            if dst.kind == "mem" and src.kind == "reg":
                sz = src.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = ext * 8 + (0 if sz == 8 else 1)
                fr = sz == 8 and needs_rex_for_reg8(src.reg)
                return emit_mem_op(pref, rw, src.reg_idx, bytes([opc]), dst, force_rex=fr)
            if dst.kind in ("reg", "mem") and src.kind == "imm":
                sz = dst.size
                if sz is None:
                    raise AsmError(f"Explicit size required for {m} [mem], imm")
                v = imm_val(src)
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                if sz == 8:
                    tail = pack_signed_or_unsigned(v, 8)
                    opc = b"\x80"
                elif not self.cur_force_disp32 and -128 <= v <= 127:
                    # Wait: check unresolved expr stability in pass 1
                    _, k = self.eval_sym(src.expr or "0", allow_unresolved=(pass_num == 1))
                    if k == "UNRESOLVED":
                        tail = struct.pack("<i", 0)
                        opc = b"\x81"
                    else:
                        tail = struct.pack("<b", v)
                        opc = b"\x83"
                else:
                    tail = pack_signed_or_unsigned(v, 16 if sz == 16 else 32)
                    opc = b"\x81"
                if dst.kind == "reg":
                    fr = sz == 8 and needs_rex_for_reg8(dst.reg)
                    return pref + rex(w=rw, b=(dst.reg_idx >> 3), force=fr) + opc + bytes([modrm(3, ext, dst.reg_idx)]) + tail
                return emit_mem_op(pref, rw, ext, opc, dst, tail)

        # test
        if m == "test" and len(ops) == 2:
            dst, src = ops
            if dst.kind == "reg" and src.kind == "reg":
                if dst.size != src.size:
                    raise AsmError("test register size mismatch")
                sz = dst.size
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = 0x84 if sz == 8 else 0x85
                fr = sz == 8 and (needs_rex_for_reg8(dst.reg) or needs_rex_for_reg8(src.reg))
                return pref + rex(w=rw, r=(src.reg_idx >> 3), b=(dst.reg_idx >> 3), force=fr) + bytes([opc, modrm(3, src.reg_idx, dst.reg_idx)])
            if dst.kind in ("reg", "mem") and src.kind == "imm":
                sz = dst.size
                if sz is None:
                    raise AsmError("Explicit size required for test [mem], imm")
                v = imm_val(src)
                pref = b"\x66" if sz == 16 else b""
                rw = 1 if sz == 64 else 0
                opc = b"\xF6" if sz == 8 else b"\xF7"
                tail = pack_signed_or_unsigned(v, 8 if sz == 8 else (16 if sz == 16 else 32))
                if dst.kind == "reg":
                    fr = sz == 8 and needs_rex_for_reg8(dst.reg)
                    return pref + rex(w=rw, b=(dst.reg_idx >> 3), force=fr) + opc + bytes([modrm(3, 0, dst.reg_idx)]) + tail
                return emit_mem_op(pref, rw, 0, opc, dst, tail)

        # imul (2-op reg, reg/mem)
        if m == "imul" and len(ops) == 2:
            dst, src = ops
            if dst.kind == "reg" and dst.size in (32, 64) and src.kind == "reg" and src.size == dst.size:
                rw = 1 if dst.size == 64 else 0
                return rex(w=rw, r=(dst.reg_idx >> 3), b=(src.reg_idx >> 3)) + bytes([0x0F, 0xAF, modrm(3, dst.reg_idx, src.reg_idx)])
            if dst.kind == "reg" and dst.size in (32, 64) and src.kind == "imm":
                rw = 1 if dst.size == 64 else 0
                v = imm_val(src)
                if -128 <= v <= 127:
                    return rex(w=rw, r=(dst.reg_idx >> 3), b=(dst.reg_idx >> 3)) + bytes([0x6B, modrm(3, dst.reg_idx, dst.reg_idx)]) + struct.pack("<b", v)
                return rex(w=rw, r=(dst.reg_idx >> 3), b=(dst.reg_idx >> 3)) + bytes([0x69, modrm(3, dst.reg_idx, dst.reg_idx)]) + struct.pack("<i", v)

        # shifts: shl, shr, sar, rol, ror
        if m in SHIFT_EXT and len(ops) == 2:
            dst, src = ops
            ext = SHIFT_EXT[m]
            sz = dst.size
            if sz is None:
                raise AsmError(f"Explicit size required for {m}")
            pref = b"\x66" if sz == 16 else b""
            rw = 1 if sz == 64 else 0
            if src.kind == "imm":
                v = imm_val(src)
                if v == 1:
                    opc = b"\xD0" if sz == 8 else b"\xD1"
                    tail = b""
                else:
                    opc = b"\xC0" if sz == 8 else b"\xC1"
                    tail = pack_signed_or_unsigned(v, 8)
            elif src.kind == "reg" and src.reg == "cl":
                opc = b"\xD2" if sz == 8 else b"\xD3"
                tail = b""
            else:
                raise AsmError(f"Unsupported shift count operand for {m}")
            if dst.kind == "reg":
                fr = sz == 8 and needs_rex_for_reg8(dst.reg)
                return pref + rex(w=rw, b=(dst.reg_idx >> 3), force=fr) + opc + bytes([modrm(3, ext, dst.reg_idx)]) + tail
            return emit_mem_op(pref, rw, ext, opc, dst, tail)

        raise AsmError(f"Unsupported instruction: {mnem} {[o.kind for o in ops]}")

    def assemble(self, entry_asm_path: str) -> Tuple[bytes, str]:
        lines = load_source(entry_asm_path)

        # Pre-pass: collect equs, imports, entry
        for sl in lines:
            text = sl.text
            if re.match(r"^[A-Za-z_][A-Za-z0-9_]*\s+equ\s+", text, re.IGNORECASE):
                m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s+equ\s+(.+)$", text, re.IGNORECASE)
                assert m
                val, _ = eval_expr(m.group(2), self.equs, {}, "", {}, allow_unresolved=False)
                self.equs[m.group(1)] = val
            elif text.lower().startswith("import "):
                m = re.match(r"^import\s+([A-Za-z0-9_.-]+)\s*:\s*(.+)$", text, re.IGNORECASE)
                if not m:
                    raise AsmError(f"{sl.filename}:{sl.lineno}: bad import directive: {text}")
                dll = m.group(1)
                funcs = [fn.strip() for fn in m.group(2).split(",") if fn.strip()]
                self.imports.append((dll, funcs))
            elif text.lower().startswith("entry "):
                self.entry_sym = text.split(None, 1)[1].strip()

        if not self.entry_sym:
            raise AsmError("Missing 'entry <label>' directive")

        # Two-pass assembly (pass 1 determines exact sizes and symbol offsets; pass 2 encodes)
        for pass_num in (1, 2):
            cur_sect = ".text"
            self.scope = ""
            self.sect_data = {".text": bytearray(), ".rdata": bytearray(), ".data": bytearray(), ".idata": bytearray()}
            self.bss_size = 0
            if pass_num == 2:
                self.listing = []
            # On pass 2, first compute final section RVAs from pass 1 sizes!
            if pass_num == 2:
                rva = 0x1000
                for sname in (".text", ".rdata", ".data"):
                    self.sect_rvas[sname] = rva
                    if sname == ".text" or self._pass1_sizes[sname] > 0:
                        s_len = max(1, self._pass1_sizes[sname])
                        rva = align_up(rva + s_len, SECT_ALIGN)
                self.sect_rvas[".idata"] = rva
                idata_bytes, imp_rva_map, idt_size, iat_off = self._build_idata_layout()
                self.sect_data[".idata"] = bytearray(idata_bytes)
                for k, v in imp_rva_map.items():
                    self.syms[k] = (".idata", v - self.sect_rvas[".idata"])
                if idata_bytes:
                    rva = align_up(rva + len(idata_bytes), SECT_ALIGN)
                self.sect_rvas[".bss"] = rva
                self._idt_size = idt_size
                self._iat_off = iat_off

            for idx_line, sl in enumerate(lines):
                text = sl.text
                low = text.lower()
                if (
                    low.startswith("import ")
                    or low.startswith("entry ")
                    or re.match(r"^[A-Za-z_][A-Za-z0-9_]*\s+equ\s+", text, re.IGNORECASE)
                ):
                    continue

                if low.startswith("section "):
                    cur_sect = text.split(None, 1)[1].strip().lower()
                    if cur_sect not in (".text", ".rdata", ".data", ".bss"):
                        raise AsmError(f"{sl.filename}:{sl.lineno}: unknown section {cur_sect}")
                    continue

                # Label handling (label: possibly followed by rest of line)
                if ":" in text:
                    m_lbl = re.match(r"^(\.?[A-Za-z_][A-Za-z0-9_]*):(.*)$", text)
                    if m_lbl:
                        lbl, rest = m_lbl.group(1), m_lbl.group(2).strip()
                        if lbl.startswith("."):
                            full = self.scope + lbl
                        else:
                            self.scope = lbl
                            full = lbl
                        off = self.bss_size if cur_sect == ".bss" else len(self.sect_data[cur_sect])
                        if pass_num == 1:
                            if full in self.syms:
                                raise AsmError(f"{sl.filename}:{sl.lineno}: duplicate label '{full}'")
                            self.syms[full] = (cur_sect, off)
                        else:
                            expected_sec, expected_off = self.syms[full]
                            if expected_sec != cur_sect or expected_off != off:
                                raise AsmError(
                                    f"Phase error on label '{full}': pass1=({expected_sec},{expected_off}) pass2=({cur_sect},{off})"
                                )
                            rva_now = self.sect_rvas[cur_sect] + off
                            self.listing.append(f"          {rva_now:08X}  {full}:")
                        if not rest:
                            continue
                        text = rest
                        low = text.lower()

                # Directives
                parts = text.split(None, 1)
                head = parts[0].lower()
                args_str = parts[1].strip() if len(parts) > 1 else ""

                if head == "align":
                    al, _ = self.eval_sym(args_str)
                    if cur_sect == ".bss":
                        self.bss_size = align_up(self.bss_size, al)
                    else:
                        buf = self.sect_data[cur_sect]
                        pad = align_up(len(buf), al) - len(buf)
                        fill = b"\x90" if cur_sect == ".text" else b"\x00"
                        buf.extend(fill * pad)
                    continue

                if cur_sect == ".bss":
                    if head in ("resb", "resw", "resd", "resq"):
                        mult = {"resb": 1, "resw": 2, "resd": 4, "resq": 8}[head]
                        cnt, _ = self.eval_sym(args_str)
                        self.bss_size += cnt * mult
                        continue
                    raise AsmError(f"{sl.filename}:{sl.lineno}: invalid directive in .bss: {text}")

                if head == "db":
                    data = parse_db_items(args_str)
                    off = len(self.sect_data[cur_sect])
                    self.sect_data[cur_sect].extend(data)
                    if pass_num == 2:
                        rva_now = self.sect_rvas[cur_sect] + off
                        self.listing.append(f"          {rva_now:08X}  {data[:16].hex().upper():<32}  {sl.filename}:{sl.lineno}  {text}")
                    continue

                if head in ("dw", "dd", "dq"):
                    fmt = {"dw": "<H", "dd": "<I", "dq": "<Q"}[head]
                    mask = {"dw": 0xFFFF, "dd": 0xFFFFFFFF, "dq": 0xFFFFFFFFFFFFFFFF}[head]
                    data = bytearray()
                    for item in split_top_level(args_str, ","):
                        v, k = self.eval_sym(item, allow_unresolved=(pass_num == 1))
                        if head == "dq" and k not in (None, "UNRESOLVED"):
                            v += IMAGE_BASE
                        data.extend(struct.pack(fmt, v & mask))
                    self.sect_data[cur_sect].extend(data)
                    continue

                if head == "times":
                    m_t = re.match(r"^([^\s]+)\s+(db|dw|dd|dq)\s+(.+)$", args_str, re.IGNORECASE)
                    if not m_t:
                        raise AsmError(f"{sl.filename}:{sl.lineno}: malformed times directive: {text}")
                    cnt, _ = self.eval_sym(m_t.group(1))
                    unit_dir = m_t.group(2).lower()
                    if unit_dir == "db":
                        unit = parse_db_items(m_t.group(3))
                        self.sect_data[cur_sect].extend(unit * cnt)
                    else:
                        raise AsmError(f"times only supports db right now")
                    continue

                # Instruction
                if cur_sect != ".text":
                    raise AsmError(f"{sl.filename}:{sl.lineno}: instruction outside .text: {text}")
                # Handle two-word instructions like "rep movsb", "rep stosb"
                if low in ("rep movsb", "rep stosb", "repne scasb"):
                    mnem = low
                    ops = []
                else:
                    mnem = head
                    ops = [parse_operand(a) for a in split_top_level(args_str, ",")] if args_str else []

                off = len(self.sect_data[cur_sect])
                instr_rva = self.sect_rvas[cur_sect] + off
                if pass_num == 1:
                    self.cur_force_disp32 = False
                else:
                    self.cur_force_disp32 = self.force_disp32_map.get(idx_line, False)
                try:
                    encoded = self._encode_instr(mnem, ops, instr_rva, pass_num)
                except AsmError as exc:
                    raise AsmError(f"{sl.filename}:{sl.lineno}: {exc}  [src: {text}]") from exc
                if pass_num == 1 and self.cur_force_disp32:
                    self.force_disp32_map[idx_line] = True
                self.sect_data[cur_sect].extend(encoded)
                if pass_num == 2:
                    self.listing.append(
                        f"          {instr_rva:08X}  {encoded.hex().upper():<32}  {sl.filename}:{sl.lineno}  {text}"
                    )

            if pass_num == 1:
                self._pass1_sizes = {
                    ".text": len(self.sect_data[".text"]),
                    ".rdata": len(self.sect_data[".rdata"]),
                    ".data": len(self.sect_data[".data"]),
                }
                self._pass1_bss = self.bss_size

        # Sanity check exact section sizes between pass 1 and pass 2
        for s in (".text", ".rdata", ".data"):
            if len(self.sect_data[s]) != self._pass1_sizes[s]:
                raise AsmError(f"Phase size mismatch in {s}: pass1={self._pass1_sizes[s]} pass2={len(self.sect_data[s])}")

        return self._emit_pe32plus(), "\n".join(self.listing) + "\n"

    def _emit_pe32plus(self) -> bytes:
        # Active sections in order
        sections: List[Tuple[str, bytes, int, int]] = []
        sections.append((".text", bytes(self.sect_data[".text"]), 0x60000020, 0))
        if self.sect_data[".rdata"]:
            sections.append((".rdata", bytes(self.sect_data[".rdata"]), 0x40000040, 0))
        if self.sect_data[".data"]:
            sections.append((".data", bytes(self.sect_data[".data"]), 0xC0000040, 0))
        if self.sect_data[".idata"]:
            sections.append((".idata", bytes(self.sect_data[".idata"]), 0xC0000040, 0))
        if self.bss_size > 0:
            sections.append((".bss", b"", 0xC0000080, self.bss_size))

        num_sects = len(sections)
        pe_offset = 0x80
        opt_size = 0xF0  # 240 bytes (PE32+)
        headers_raw_end = pe_offset + 4 + 20 + opt_size + num_sects * 40
        size_of_headers = align_up(headers_raw_end, FILE_ALIGN)

        # Assign file offsets and compute sizes
        file_cur = size_of_headers
        sect_headers = bytearray()
        sect_payloads = bytearray()
        size_of_code = 0
        size_of_init = 0
        size_of_uninit = 0

        for name, data, chars, uninit_vsize in sections:
            rva = self.sect_rvas[name]
            if uninit_vsize > 0:
                vsize = uninit_vsize
                raw_size = 0
                raw_ptr = 0
                size_of_uninit += align_up(vsize, SECT_ALIGN)
            else:
                vsize = max(1, len(data))
                raw_size = align_up(len(data), FILE_ALIGN)
                raw_ptr = file_cur
                file_cur += raw_size
                padded = data + b"\x00" * (raw_size - len(data))
                sect_payloads.extend(padded)
                if chars & 0x20:
                    size_of_code += raw_size
                else:
                    size_of_init += raw_size

            name_bytes = name.encode("ascii")[:8].ljust(8, b"\x00")
            sect_headers.extend(
                name_bytes
                + struct.pack("<IIIIIIHHI", vsize, rva, raw_size, raw_ptr, 0, 0, 0, 0, chars)
            )

        last_name, last_data, _, last_uninit = sections[-1]
        last_vsize = last_uninit if last_uninit > 0 else max(1, len(last_data))
        size_of_image = align_up(self.sect_rvas[last_name] + last_vsize, SECT_ALIGN)

        if self.entry_sym not in self.syms:
            raise AsmError(f"Entry symbol not found: {self.entry_sym}")
        e_sec, e_off = self.syms[self.entry_sym]
        entry_rva = self.sect_rvas[e_sec] + e_off

        # Build DOS header + minimal 16-bit DOS stub printing message and exiting
        dos = bytearray(pe_offset)
        dos[0:2] = b"MZ"
        struct.pack_into("<H", dos, 0x04, 0x0001)  # pages
        struct.pack_into("<H", dos, 0x08, 0x0004)  # header paragraphs (64 bytes)
        struct.pack_into("<H", dos, 0x0C, 0xFFFF)  # maxalloc
        struct.pack_into("<H", dos, 0x10, 0x00B8)  # sp
        struct.pack_into("<H", dos, 0x18, 0x0040)  # reloc table offset
        struct.pack_into("<I", dos, 0x3C, pe_offset)  # e_lfanew
        stub = (
            b"\x0E\x1F\xBA\x0E\x00\xB4\x09\xCD\x21\xB8\x01\x4C\xCD\x21"
            b"This program cannot be run in DOS mode.\r\n$"
        )
        dos[0x40 : 0x40 + len(stub)] = stub

        # COFF header
        coff = struct.pack(
            "<4sHHIIIHH",
            b"PE\x00\x00",
            0x8664,      # IMAGE_FILE_MACHINE_AMD64
            num_sects,
            0,           # TimeDateStamp = 0 for deterministic reproducible builds
            0,
            0,
            opt_size,
            0x0022,      # EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE
        )

        # PE32+ Optional Header
        opt = bytearray(opt_size)
        struct.pack_into("<H", opt, 0x00, 0x020B)  # PE32+ magic
        opt[0x02] = 1  # MajorLinkerVersion
        opt[0x03] = 0  # MinorLinkerVersion
        struct.pack_into("<I", opt, 0x04, size_of_code)
        struct.pack_into("<I", opt, 0x08, size_of_init)
        struct.pack_into("<I", opt, 0x0C, size_of_uninit)
        struct.pack_into("<I", opt, 0x10, entry_rva)
        struct.pack_into("<I", opt, 0x14, self.sect_rvas[".text"])
        struct.pack_into("<Q", opt, 0x18, IMAGE_BASE)
        struct.pack_into("<I", opt, 0x20, SECT_ALIGN)
        struct.pack_into("<I", opt, 0x24, FILE_ALIGN)
        struct.pack_into("<HH", opt, 0x28, 6, 0)  # OS version 6.0
        struct.pack_into("<HH", opt, 0x2C, 0, 1)  # Image version 0.1
        struct.pack_into("<HH", opt, 0x30, 6, 0)  # Subsystem version 6.0
        struct.pack_into("<I", opt, 0x38, size_of_image)
        struct.pack_into("<I", opt, 0x3C, size_of_headers)
        struct.pack_into("<H", opt, 0x44, 3)       # IMAGE_SUBSYSTEM_WINDOWS_CUI
        struct.pack_into("<H", opt, 0x46, 0x0100)  # NX_COMPAT (fixed ImageBase, no relocs needed)
        struct.pack_into("<Q", opt, 0x48, 0x00100000)  # SizeOfStackReserve (1 MiB)
        struct.pack_into("<Q", opt, 0x50, 0x00010000)  # SizeOfStackCommit (64 KiB)
        struct.pack_into("<Q", opt, 0x58, 0x00100000)  # SizeOfHeapReserve (1 MiB)
        struct.pack_into("<Q", opt, 0x60, 0x00001000)  # SizeOfHeapCommit (4 KiB)
        struct.pack_into("<I", opt, 0x6C, 16)          # NumberOfRvaAndSizes

        if self.sect_data[".idata"]:
            idata_rva = self.sect_rvas[".idata"]
            # DataDirectory[1] = Import Table
            struct.pack_into("<II", opt, 0x70 + 1 * 8, idata_rva, self._idt_size)
            # DataDirectory[12] = IAT
            iat_size = sum((len(fns) + 1) * 8 for _, fns in self.imports)
            struct.pack_into("<II", opt, 0x70 + 12 * 8, idata_rva + self._iat_off, iat_size)

        header = bytes(dos) + coff + bytes(opt) + bytes(sect_headers)
        header += b"\x00" * (size_of_headers - len(header))
        return header + bytes(sect_payloads)


def main(argv: List[str]) -> int:
    if len(argv) < 2:
        print("Usage: asm64.py <input.asm> -o <output.exe> [--lst <listing.lst>]", file=sys.stderr)
        return 1
    in_path = argv[1]
    out_path = None
    lst_path = None
    i = 2
    while i < len(argv):
        if argv[i] == "-o" and i + 1 < len(argv):
            out_path = argv[i + 1]
            i += 2
        elif argv[i] == "--lst" and i + 1 < len(argv):
            lst_path = argv[i + 1]
            i += 2
        else:
            print(f"Unknown argument: {argv[i]}", file=sys.stderr)
            return 1
    if not out_path:
        print("Missing -o <output.exe>", file=sys.stderr)
        return 1

    asm = Assembler()
    try:
        pe_bytes, lst_text = asm.assemble(in_path)
    except AsmError as exc:
        print(f"asm64 error: {exc}", file=sys.stderr)
        return 1

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(pe_bytes)
    if lst_path:
        os.makedirs(os.path.dirname(os.path.abspath(lst_path)), exist_ok=True)
        with open(lst_path, "w", encoding="utf-8") as f:
            f.write(lst_text)

    print(f"Assembled {in_path} -> {out_path} ({len(pe_bytes)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
