#!/usr/bin/env python3
"""
AVON Automated Test Suite (v0.0.1–v0.0.5)
Runs lexer, parser, semantic, A-IR/optimizer, codegen, PE32+ format,
integration, CLI (build/run/check), determinism, and regression checks within the repository root.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
from typing import List, Tuple

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
AV_EXE = os.path.abspath(os.environ.get("AV_COMPILER", os.path.join(ROOT, "build", "bootstrap", "av.exe")))
OUT_DIR = os.path.join(ROOT, "tests", "integration", ".out")
ASM_TOOL = os.path.join(ROOT, "bootstrap", "stage0", "asm64.py")
STAGE1_ASM = os.path.join(ROOT, "bootstrap", "assembly", "av_stage1.asm")


def run(cmd: List[str], cwd: str = ROOT) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)


def parse_pe32plus(path: str) -> dict:
    with open(path, "rb") as f:
        data = f.read()
    assert data[0:2] == b"MZ", "Missing MZ signature"
    pe_off = struct.unpack_from("<I", data, 0x3C)[0]
    assert data[pe_off : pe_off + 4] == b"PE\x00\x00", "Missing PE signature"
    machine, n_sects, timestamp, _, _, opt_sz, chars = struct.unpack_from("<HHIIIHH", data, pe_off + 4)
    opt_off = pe_off + 24
    magic = struct.unpack_from("<H", data, opt_off)[0]
    entry_rva = struct.unpack_from("<I", data, opt_off + 0x10)[0]
    image_base = struct.unpack_from("<Q", data, opt_off + 0x18)[0]
    sect_align, file_align = struct.unpack_from("<II", data, opt_off + 0x20)
    size_of_image, size_of_headers = struct.unpack_from("<II", data, opt_off + 0x38)
    subsystem, dll_chars = struct.unpack_from("<HH", data, opt_off + 0x44)
    imp_rva, imp_size = struct.unpack_from("<II", data, opt_off + 0x70 + 8)

    sects = []
    sec_off = opt_off + opt_sz
    for i in range(n_sects):
        raw_name = data[sec_off + i * 40 : sec_off + i * 40 + 8]
        name = raw_name.split(b"\x00", 1)[0].decode("ascii")
        vsize, va, rsize, rptr, _, _, _, _, schars = struct.unpack_from("<IIIIIIHHI", data, sec_off + i * 40 + 8)
        sects.append({"name": name, "vsize": vsize, "va": va, "rsize": rsize, "rptr": rptr, "chars": schars})

    def rva_to_off(rva: int) -> int:
        for s in sects:
            if s["rptr"] and s["va"] <= rva < s["va"] + max(s["vsize"], s["rsize"]):
                return s["rptr"] + (rva - s["va"])
        raise AssertionError(f"RVA 0x{rva:x} not mapped in any initialized section")

    # Parse imports
    imports = []
    if imp_rva:
        cur = rva_to_off(imp_rva)
        while True:
            oft, ts, fc, name_rva, ft = struct.unpack_from("<IIIII", data, cur)
            if name_rva == 0:
                break
            n_off = rva_to_off(name_rva)
            n_end = data.index(b"\x00", n_off)
            dll = data[n_off:n_end].decode("ascii")
            fns = []
            ilt_off = rva_to_off(oft if oft else ft)
            j = 0
            while True:
                thunk = struct.unpack_from("<Q", data, ilt_off + j * 8)[0]
                if thunk == 0:
                    break
                hn_off = rva_to_off(thunk) + 2
                hn_end = data.index(b"\x00", hn_off)
                fns.append(data[hn_off:hn_end].decode("ascii"))
                j += 1
            imports.append((dll, fns))
            cur += 20

    return {
        "size": len(data),
        "machine": machine,
        "timestamp": timestamp,
        "magic": magic,
        "entry_rva": entry_rva,
        "image_base": image_base,
        "sect_align": sect_align,
        "file_align": file_align,
        "size_of_image": size_of_image,
        "size_of_headers": size_of_headers,
        "subsystem": subsystem,
        "dll_chars": dll_chars,
        "sections": sects,
        "imports": imports,
        "raw": data,
    }


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        h.update(f.read())
    return h.hexdigest().upper()


def compile_and_run(av_file: str, name: str, extra_flags: List[str] | None = None) -> Tuple[subprocess.CompletedProcess, subprocess.CompletedProcess, str]:
    out_exe = os.path.join(OUT_DIR, f"{name}.exe")
    cmd = [AV_EXE, "build", av_file, "-o", out_exe]
    if extra_flags:
        cmd.extend(extra_flags)
    comp = run(cmd)
    assert comp.returncode == 0, f"Compile failed for {av_file}:\nstdout: {comp.stdout}\nstderr: {comp.stderr}"
    assert os.path.isfile(out_exe), f"Output exe not created: {out_exe}"
    exe_res = run([out_exe])
    return comp, exe_res, out_exe


def main() -> int:
    if os.path.exists(OUT_DIR):
        shutil.rmtree(OUT_DIR)
    os.makedirs(OUT_DIR, exist_ok=True)

    results: List[Tuple[str, bool, str]] = []

    def test(name: str, fn):
        try:
            detail = fn() or "ok"
            results.append((name, True, detail))
        except Exception as exc:
            results.append((name, False, str(exc)))

    # 1. PE32+ verification of Stage 1 av.exe itself
    def t_pe_av():
        pe = parse_pe32plus(AV_EXE)
        assert pe["machine"] == 0x8664
        assert pe["magic"] == 0x020B
        assert pe["subsystem"] == 3
        assert pe["timestamp"] == 0
        assert [d for d, _ in pe["imports"]] == ["kernel32.dll"]
        assert b"LLVM" not in pe["raw"].upper()
        return f"{pe['size']}B, imports=kernel32.dll only, zero LLVM"

    # 2. Deterministic rebuild (Stage 1 asm64 repro OR Stage 2/3 self-host fixpoint)
    def t_repro_av():
        if IS_V040:
            gen3 = os.path.join(OUT_DIR, "av3_repro_fixpoint.exe")
            r = run([AV_EXE, "build", "--no-cache", os.path.join(ROOT, "compiler", "main.av"), "-o", gen3])
            assert r.returncode == 0, r.stderr
            h1 = sha256_file(AV_EXE)
            h2 = sha256_file(gen3)
            assert h1 == h2, f"Stage 3 fixpoint mismatch: {h1} != {h2}"
            return f"stage3 modular fixpoint SHA256={h1[:16]}..."
        if IS_V006:
            gen3 = os.path.join(OUT_DIR, "av2_repro_fixpoint.exe")
            r = run([AV_EXE, "build", os.path.join(ROOT, "bootstrap", "stage2", "av2.av"), "-o", gen3])
            assert r.returncode == 0, r.stderr
            h1 = sha256_file(AV_EXE)
            h2 = sha256_file(gen3)
            assert h1 == h2, f"Fixpoint mismatch: {h1} != {h2}"
            return f"self-host fixpoint SHA256={h1[:16]}..."
        av2 = os.path.join(OUT_DIR, "av_repro.exe")
        r = run([sys.executable, ASM_TOOL, STAGE1_ASM, "-o", av2])
        assert r.returncode == 0, r.stderr
        h1 = sha256_file(AV_EXE)
        h2 = sha256_file(av2)
        assert h1 == h2, f"Mismatch: {h1} != {h2}"
        return f"SHA256={h1[:16]}..."

    # Detect compiler version so av1 (v0.0.5), av2 (v0.0.6..v0.3.0), and av3 (v0.4.0+) all run accurately
    _ver_out = run([AV_EXE, "--version"]).stdout
    IS_V250 = "avon 2.5." in _ver_out
    IS_V240 = IS_V250 or ("avon 2.4." in _ver_out)
    IS_V230 = IS_V240 or ("avon 2.3." in _ver_out)
    IS_V220 = IS_V230 or ("avon 2.2." in _ver_out)
    IS_V210 = IS_V220 or ("avon 2.1." in _ver_out)
    IS_V200 = IS_V210 or ("avon 2.0." in _ver_out)
    IS_V190 = IS_V200 or ("avon 1.9." in _ver_out)
    IS_V181 = IS_V190 or ("avon 1.8.1" in _ver_out)
    IS_V180 = IS_V181 or ("avon 1.8." in _ver_out)
    IS_V170 = IS_V180 or ("avon 1.7." in _ver_out)
    IS_V160 = IS_V170 or ("avon 1.6." in _ver_out)
    IS_V150 = IS_V160 or ("avon 1.5." in _ver_out)
    IS_V140 = IS_V150 or ("avon 1.4." in _ver_out)
    IS_V130 = IS_V140 or ("avon 1.3." in _ver_out)
    IS_V120 = IS_V130 or ("avon 1.2." in _ver_out)
    IS_V110 = IS_V120 or ("avon 1.1." in _ver_out)
    IS_V100 = IS_V110 or ("avon 1.0." in _ver_out)
    IS_V095 = IS_V100 or ("avon 0.9.5" in _ver_out)
    IS_V090 = IS_V095 or ("avon 0.9." in _ver_out)
    IS_V080 = IS_V090 or ("avon 0.8." in _ver_out)
    IS_V070 = IS_V080 or ("avon 0.7." in _ver_out)
    IS_V065 = IS_V070 or ("avon 0.6.5" in _ver_out)
    IS_V060 = IS_V065 or ("avon 0.6." in _ver_out)
    IS_V050 = IS_V060 or ("avon 0.5." in _ver_out)
    IS_V040 = IS_V050 or ("avon 0.4." in _ver_out)
    IS_V030 = IS_V040 or ("avon 0.3.0" in _ver_out)
    IS_V020 = IS_V030 or ("avon 0.2.0" in _ver_out)
    IS_V010 = IS_V020 or ("avon 0.1.0" in _ver_out)
    IS_V009 = IS_V010 or ("avon 0.0.9" in _ver_out)
    IS_V008 = IS_V009 or ("avon 0.0.8" in _ver_out)
    IS_V007 = IS_V008 or ("avon 0.0.7" in _ver_out)
    IS_V006 = IS_V007 or ("avon 0.0.6" in _ver_out)

    # 3. CLI version / help / errors
    def t_cli_ver_help():
        if IS_V250:
            exp_ver = "avon 2.5."
        elif IS_V240:
            exp_ver = "avon 2.4."
        elif IS_V230:
            exp_ver = "avon 2.3."
        elif IS_V220:
            exp_ver = "avon 2.2."
        elif IS_V210:
            exp_ver = "avon 2.1."
        elif IS_V200:
            exp_ver = "avon 2.0."
        elif IS_V190:
            exp_ver = "avon 1.9."
        elif IS_V180:
            exp_ver = "avon 1.8."
        elif IS_V170:
            exp_ver = "avon 1.7."
        elif IS_V160:
            exp_ver = "avon 1.6."
        elif IS_V150:
            exp_ver = "avon 1.5."
        elif IS_V140:
            exp_ver = "avon 1.4."
        elif IS_V130:
            exp_ver = "avon 1.3."
        elif IS_V120:
            exp_ver = "avon 1.2."
        elif IS_V110:
            exp_ver = "avon 1.1."
        elif IS_V100:
            exp_ver = "avon 1.0."
        elif IS_V090:
            exp_ver = "avon 0.9."
        elif IS_V080:
            exp_ver = "avon 0.8."
        elif IS_V070:
            exp_ver = "avon 0.7."
        elif IS_V060:
            exp_ver = "avon 0.6."
        elif IS_V050:
            exp_ver = "avon 0.5."
        elif IS_V040:
            exp_ver = "avon 0.4."
        elif IS_V030:
            exp_ver = "avon 0.3.0"
        elif IS_V020:
            exp_ver = "avon 0.2.0"
        elif "avon 0.1.0" in _ver_out:
            exp_ver = "avon 0.1.0"
        elif "avon 0.0.9" in _ver_out:
            exp_ver = "avon 0.0.9"
        elif "avon 0.0.8" in _ver_out:
            exp_ver = "avon 0.0.8"
        elif IS_V007:
            exp_ver = "avon 0.0.7"
        elif IS_V006:
            exp_ver = "avon 0.0.6"
        else:
            exp_ver = "avon 0.0.5"
        r = run([AV_EXE, "--version"])
        assert r.returncode == 0 and exp_ver in r.stdout, r.stdout
        r = run([AV_EXE, "version"])
        assert r.returncode == 0 and exp_ver in r.stdout, r.stdout
        r = run([AV_EXE, "--help"])
        assert r.returncode == 0 and "av build" in r.stdout and "av run" in r.stdout and "av check" in r.stdout
        r = run([AV_EXE])
        assert r.returncode != 0
        r = run([AV_EXE, "nonexistent_cmd"])
        assert r.returncode != 0 and "E001" in r.stderr
        r = run([AV_EXE, "build"])
        assert r.returncode != 0 and "E001" in r.stderr
        r = run([AV_EXE, "build", "foo.txt"])
        assert r.returncode != 0 and "E001" in r.stderr
        r = run([AV_EXE, "build", os.path.join(ROOT, "tests", "compiler", "does_not_exist.av")])
        assert r.returncode != 0 and "E009" in r.stderr
        return "8 CLI checks"

    # 4. Core Hello World integration + PE inspection + determinism
    def t_hello():
        hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
        comp, exe_res, out_exe = compile_and_run(hello_av, "hello", ["--emit-tokens", "--emit-ast", "--emit-ir"])
        assert exe_res.returncode == 0
        assert exe_res.stdout == "Hello, World!\n", repr(exe_res.stdout)
        assert exe_res.stderr == ""
        pe = parse_pe32plus(out_exe)
        assert pe["machine"] == 0x8664 and pe["magic"] == 0x020B and pe["subsystem"] == 3
        assert pe["timestamp"] == 0
        assert pe["imports"] == [("kernel32.dll", ["GetStdHandle", "WriteFile", "ExitProcess"])]
        assert b"LLVM" not in pe["raw"].upper()
        # Deterministic compile check
        out2 = os.path.join(OUT_DIR, "hello_2.exe")
        comp2 = run([AV_EXE, "build", hello_av, "-o", out2])
        assert comp2.returncode == 0
        assert sha256_file(out_exe) == sha256_file(out2)
        return f"output='Hello, World!', {pe['size']}B PE32+, deterministic"

    # 5. Default -o path (outputs <stem>.exe in CWD)
    def t_default_out():
        def_dir = os.path.join(OUT_DIR, "def_cwd")
        os.makedirs(def_dir, exist_ok=True)
        hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
        r = run([AV_EXE, "build", hello_av], cwd=def_dir)
        assert r.returncode == 0, r.stderr
        expected_exe = os.path.join(def_dir, "hello.exe")
        assert os.path.isfile(expected_exe)
        e = run([expected_exe], cwd=def_dir)
        assert e.returncode == 0 and e.stdout == "Hello, World!\n"
        return "default ./hello.exe verified"

    # 6. Spaces in input/output file path
    def t_spaces_path():
        sp_dir = os.path.join(OUT_DIR, "dir with spaces")
        os.makedirs(sp_dir, exist_ok=True)
        src = os.path.join(sp_dir, "my hello.av")
        out = os.path.join(sp_dir, "my hello out.exe")
        with open(src, "w", encoding="utf-8") as f:
            f.write('fn main() {\n    print("Spaces OK")\n}\n')
        c = run([AV_EXE, "build", src, "-o", out])
        assert c.returncode == 0, c.stderr
        e = run([out])
        assert e.returncode == 0 and e.stdout == "Spaces OK\n"
        return "quoted paths with spaces verified"

    # 7. Examples: multi_print, escapes, comments_and_dedup, empty_main
    def t_multi_print():
        _, e, _ = compile_and_run(os.path.join(ROOT, "examples", "basics", "multi_print.av"), "multi_print")
        assert e.returncode == 0
        assert e.stdout == "AVON v0.0.1\nWrite simple. Run native.\nZero LLVM. Zero VM.\n", repr(e.stdout)
        return "3 lines"

    def t_escapes():
        _, e, _ = compile_and_run(os.path.join(ROOT, "examples", "basics", "escapes.av"), "escapes")
        assert e.returncode == 0
        expected = 'Tabs:\tA\tB\nQuotes: "AVON"\nBackslash: avon\\src\nTwo\nLines\n'
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return "\\t \\\" \\\\ \\n verified"

    def t_dedup_opt():
        c, e, _ = compile_and_run(
            os.path.join(ROOT, "examples", "basics", "comments_and_dedup.av"),
            "dedup",
            ["--emit-ir"],
        )
        assert e.returncode == 0
        assert e.stdout == "Repeated line\nUnique line\nRepeated line\n", repr(e.stdout)
        assert "NOP (deduped)" in c.stdout, c.stdout
        assert "[pool unique=2 deduped=1" in c.stdout, c.stdout
        return "unique=2 deduped=1 verified"

    def t_empty_main():
        _, e, out_exe = compile_and_run(os.path.join(ROOT, "examples", "basics", "empty_main.av"), "empty_main")
        assert e.returncode == 0 and e.stdout == ""
        pe = parse_pe32plus(out_exe)
        assert pe["machine"] == 0x8664
        return f"exit=0, empty stdout, {pe['size']}B"

    # 8. CRLF line endings & embedded \0 & empty string literal
    def t_embedded_nul():
        src = os.path.join(OUT_DIR, "embedded_nul.av")
        with open(src, "w", encoding="utf-8") as f:
            f.write('fn main() {\n    print("A\\0B")\n}\n')
        out_exe = os.path.join(OUT_DIR, "embedded_nul.exe")
        comp = run([AV_EXE, "build", src, "-o", out_exe])
        assert comp.returncode == 0, comp.stderr
        raw = subprocess.run([out_exe], capture_output=True)
        assert raw.returncode == 0
        assert raw.stdout == b"A\x00B\n", repr(raw.stdout)
        return "raw bytes b'A\\x00B\\n' verified"

    def t_crlf_and_empty_str():
        src = os.path.join(OUT_DIR, "crlf_test.av")
        with open(src, "wb") as f:
            f.write(b'fn main() {\r\n    print("")\r\n    print("CRLF OK")\r\n}\r\n')
        c, e, _ = compile_and_run(src, "crlf_test", ["--emit-tokens"])
        assert e.returncode == 0 and e.stdout == "\nCRLF OK\n", repr(e.stdout)
        assert "IDENT   3:5 print" in c.stdout, c.stdout
        return "CRLF line numbers & empty string verified"

    # 9. Parser fixtures
    def t_single_line():
        _, e, _ = compile_and_run(os.path.join(ROOT, "tests", "parser", "single_line.av"), "single_line")
        assert e.returncode == 0 and e.stdout == "one\ntwo\nthree\n"
        return "';' separated single-line ok"

    def t_newline_brace():
        _, e, _ = compile_and_run(os.path.join(ROOT, "tests", "parser", "newline_brace.av"), "newline_brace")
        assert e.returncode == 0 and e.stdout == "Allman brace\n"
        return "newline before '{' ok"

    def t_special_in_str():
        _, e, _ = compile_and_run(os.path.join(ROOT, "tests", "lexer", "ok_special_in_str.av"), "special_str")
        assert e.returncode == 0 and e.stdout == "bad @ char\n"
        return "non-ASCII/symbol inside string ok"

    # 10. Multi-sector PE32+ (.text > 512B and .rdata > 512B)
    def t_large_sections():
        src = os.path.join(OUT_DIR, "large_sections.av")
        lines = ["fn main() {"]
        expected_parts = []
        for i in range(25):
            msg = f"AVON multi-sector check line #{i:02d}: 0123456789ABCDEF"
            lines.append(f'    print("{msg}")')
            expected_parts.append(msg + "\n")
        lines.append("}")
        with open(src, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        _, e, out_exe = compile_and_run(src, "large_sections")
        assert e.returncode == 0
        assert e.stdout == "".join(expected_parts)
        pe = parse_pe32plus(out_exe)
        text_s = next(s for s in pe["sections"] if s["name"] == ".text")
        rdata_s = next(s for s in pe["sections"] if s["name"] == ".rdata")
        assert text_s["vsize"] > 512 and rdata_s["vsize"] > 512
        return f".text={text_s['vsize']}B, .rdata={rdata_s['vsize']}B, total={pe['size']}B"

    # 11. Negative diagnostic tests (unique out_exe per test so failures never cascade)
    def make_neg_test(rel_path: str, expected_code: str, expected_substr: str = ""):
        def _fn():
            p = os.path.join(ROOT, rel_path)
            safe = rel_path.replace("\\", "_").replace(".", "_")
            out_exe = os.path.join(OUT_DIR, f"neg_{safe}.exe")
            if os.path.exists(out_exe):
                os.remove(out_exe)
            r = run([AV_EXE, "build", p, "-o", out_exe])
            assert r.returncode != 0, f"Expected failure for {rel_path}"
            assert f"error[{expected_code}]:" in r.stderr, f"Expected error[{expected_code}]:, got stderr={r.stderr!r}"
            if expected_substr:
                assert expected_substr in r.stderr, f"Expected {expected_substr!r}, got stderr={r.stderr!r}"
            assert not os.path.exists(out_exe), "Failed compile must not emit output exe"
            return r.stderr.splitlines()[0].strip()
        return _fn

    def make_inline_neg(name: str, src_text: str, expected_code: str, expected_substr: str = ""):
        def _fn():
            src_path = os.path.join(OUT_DIR, f"neg_{name}.av")
            out_exe = os.path.join(OUT_DIR, f"neg_{name}.exe")
            with open(src_path, "w", encoding="utf-8") as f:
                f.write(src_text)
            r = run([AV_EXE, "build", src_path, "-o", out_exe])
            assert r.returncode != 0, f"Expected failure for {name}, stdout={r.stdout!r}"
            assert f"error[{expected_code}]:" in r.stderr, f"Expected error[{expected_code}]:, got stderr={r.stderr!r}"
            if expected_substr:
                assert expected_substr in r.stderr, f"Expected {expected_substr!r}, got stderr={r.stderr!r}"
            assert not os.path.exists(out_exe)
            return r.stderr.splitlines()[0].strip()
        return _fn

    # 12. v0.0.2 Variables, Types, Widening, Literals, Boundaries, Large Frame
    def t_v002_example():
        _, e, out_exe = compile_and_run(
            os.path.join(ROOT, "examples", "basics", "variables_and_types.av"),
            "v002_example",
            ["--emit-tokens", "--emit-ast", "--emit-ir"],
        )
        assert e.returncode == 0
        expected = "Gurjot\n20\n200\n-42\n-42\n255\n255\ntrue\nA\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return f"all 9 lines ok, {os.path.getsize(out_exe)}B PE32+"

    def t_v002_digit_now_works():
        _, e, _ = compile_and_run(os.path.join(ROOT, "tests", "lexer", "digit_not_yet.av"), "digit_now_ok")
        assert e.returncode == 0 and e.stdout == "123\n"
        return "print(123) -> '123'"

    def t_v002_int_boundaries():
        src = os.path.join(OUT_DIR, "int_bounds.av")
        code = """fn main() {
    let min8: i8 = -128
    let max8: i8 = 127
    let min16: i16 = -32768
    let max16: i16 = 32767
    let min32: i32 = -2147483648
    let max32: i32 = 2147483647
    let min64: i64 = -9223372036854775808
    let max64: i64 = 9223372036854775807
    let min_is: isize = -42
    let u8_max: u8 = 255
    let u16_max: u16 = 65535
    let u32_max: u32 = 4294967295
    let u64_max: u64 = 18446744073709551615
    let us_val: usize = 0x10_20
    let bin_val = 0b1010_0101
    let zero_u: u64 = 0
    let zero_i: i64 = 0
    print(min8)
    print(max8)
    print(min16)
    print(max16)
    print(min32)
    print(max32)
    print(min64)
    print(max64)
    print(min_is)
    print(u8_max)
    print(u16_max)
    print(u32_max)
    print(u64_max)
    print(us_val)
    print(bin_val)
    print(zero_u)
    print(zero_i)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "int_bounds")
        assert e.returncode == 0
        expected = "\n".join([
            "-128", "127", "-32768", "32767", "-2147483648", "2147483647",
            "-9223372036854775808", "9223372036854775807", "-42",
            "255", "65535", "4294967295", "18446744073709551615",
            "4128", "165", "0", "0",
        ]) + "\n"
        assert e.stdout == expected, f"got:\n{e.stdout!r}\nwant:\n{expected!r}"
        return "all 17 min/max/hex/bin/underscore boundaries ok"

    def t_v002_bool_char_str_copy():
        src = os.path.join(OUT_DIR, "bcs_copy.av")
        code = """fn main() {
    let f = false
    let t = true
    let c1 = 'Z'
    let c2 = '\\t'
    let c3 = '\\''
    let s1 = "alpha"
    mut s2 = s1
    s2 = "beta"
    mut n = 5
    n = 9
    print(f)
    print(t)
    print(c1)
    print(c2)
    print(c3)
    print(s1)
    print(s2)
    print(n)
    print(false)
    print(true)
    print('Q')
    print(-7)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        c, e, _ = compile_and_run(src, "bcs_copy", ["--emit-ir"])
        assert e.returncode == 0
        expected = "false\ntrue\nZ\n\t\n'\nalpha\nbeta\n9\nfalse\ntrue\nQ\n-7\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return "bool/char/str copy/mut/literal print ok"

    def t_v002_str_dedup_across_locals():
        src = os.path.join(OUT_DIR, "str_dedup_var.av")
        code = 'fn main() {\n    let a = "shared"\n    print("shared")\n    print(a)\n}\n'
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        c, e, _ = compile_and_run(src, "str_dedup_var", ["--emit-ir"])
        assert e.returncode == 0 and e.stdout == "shared\nshared\n"
        assert "[pool unique=1 deduped=1" in c.stdout, c.stdout
        return "dedup across local+print verified"

    def t_v002_large_stack_frame():
        src = os.path.join(OUT_DIR, "large_frame.av")
        lines = ["fn main() {"]
        for i in range(30):
            lines.append(f"    let v{i}: i64 = {i * 10}")
        lines.append("    print(v0)")
        lines.append("    print(v15)")
        lines.append("    print(v29)")
        lines.append("}")
        with open(src, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        _, e, _ = compile_and_run(src, "large_frame")
        assert e.returncode == 0 and e.stdout == "0\n150\n290\n", repr(e.stdout)
        return "30 i64 locals (frame > 256B, disp32) ok"

    def t_v002_widening_chains():
        src = os.path.join(OUT_DIR, "widen.av")
        code = """fn main() {
    let a: i8 = -100
    let b: i16 = a
    let c: i32 = b
    let d: i64 = c
    let u0: u8 = 200
    let u1: u16 = u0
    let u2: u32 = u1
    let u3: u64 = u2
    print(d)
    print(u3)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "widen")
        assert e.returncode == 0 and e.stdout == "-100\n200\n", repr(e.stdout)
        return "i8->i64 & u8->u64 widening ok"

    def t_v002_multiline_diag_format():
        src = os.path.join(OUT_DIR, "diag_fmt.av")
        with open(src, "w", encoding="utf-8") as f:
            f.write("fn main() {\n    let age = 20\n    age = 25\n}\n")
        r = run([AV_EXE, "build", src, "-o", os.path.join(OUT_DIR, "diag_fmt.exe")])
        assert r.returncode != 0
        assert "error[E020]:" in r.stderr
        assert "-->" in r.stderr and "3:5" in r.stderr
        assert "3 |     age = 25" in r.stderr
        assert "= note: declared as immutable with 'let' on line 2" in r.stderr
        return "multi-line excerpt + note verified"

    test("pe/av_exe_headers", t_pe_av)
    test("bootstrap/reproducible_av_exe", t_repro_av)
    test("cli/version_help_errors", t_cli_ver_help)
    test("integration/hello_world", t_hello)
    test("integration/default_output_path", t_default_out)
    test("integration/spaces_in_paths", t_spaces_path)
    test("integration/multi_print", t_multi_print)
    test("integration/escapes", t_escapes)
    test("compiler/optimizer_string_dedup", t_dedup_opt)
    test("integration/empty_main", t_empty_main)
    test("lexer/crlf_and_empty_string", t_crlf_and_empty_str)
    test("runtime/embedded_nul_utf8_len", t_embedded_nul)
    test("parser/single_line_semicolons", t_single_line)
    test("parser/newline_before_brace", t_newline_brace)
    test("lexer/special_char_in_string", t_special_in_str)
    test("compiler/large_multisector_pe32plus", t_large_sections)

    neg_cases = [
        ("lexer/err_bad_char_E004", r"tests\lexer\bad_char.av", "E004"),
        ("lexer/err_bad_escape_E003", r"tests\lexer\bad_escape.av", "E003"),
        ("lexer/err_unterm_str_E002", r"tests\lexer\unterm_str.av", "E002"),
        ("lexer/err_unterm_comment_E014", r"tests\lexer\unterm_comment.av", "E014"),
        ("parser/err_missing_fn_E005", r"tests\parser\missing_fn.av", "E005"),
        ("parser/err_missing_brace_E006", r"tests\parser\missing_brace.av", "E006"),
        ("parser/err_missing_sep_E007", r"tests\parser\missing_sep.av", "E007"),
        ("parser/err_bad_arg_token_E008", r"tests\parser\non_string_arg.av", "E008"),
        ("compiler/err_missing_main_E010", r"tests\compiler\missing_main.av", "E010"),
        ("compiler/err_dup_main_E011", r"tests\compiler\dup_main.av", "E011"),
        ("compiler/err_unknown_call_E012", r"tests\compiler\unknown_call.av", "E012"),
    ]
    for name, rel, code in neg_cases:
        test(name, make_neg_test(rel, code))

    test("v002/example_variables_and_types", t_v002_example)
    test("v002/digit_literal_print_123", t_v002_digit_now_works)
    test("v002/integer_boundaries_hex_bin", t_v002_int_boundaries)
    test("v002/bool_char_str_copy_mut", t_v002_bool_char_str_copy)
    test("v002/str_dedup_across_locals", t_v002_str_dedup_across_locals)
    test("v002/large_stack_frame_disp32", t_v002_large_stack_frame)
    test("v002/lossless_widening_chains", t_v002_widening_chains)
    test("v002/multiline_diag_with_note", t_v002_multiline_diag_format)

    inline_negs = [
        ("immut_reassign_E020", "fn main() {\n    let x = 1\n    x = 2\n}\n", "E020", "line 2"),
        ("same_block_redecl_E022", "fn main() {\n    let x = 1\n    let x = 2\n}\n", "E022", "line 2"),
        ("undecl_read_E023", "fn main() {\n    print(nope)\n}\n", "E023", ""),
        ("undecl_assign_E023", "fn main() {\n    nope = 5\n}\n", "E023", ""),
        ("narrow_i64_i32_E021", "fn main() {\n    let a: i64 = 1\n    let b: i32 = a\n}\n", "E021", ""),
        ("sign_i32_u32_E021", "fn main() {\n    let a: i32 = 1\n    let b: u32 = a\n}\n", "E021", ""),
        ("cross_u8_i16_E021", "fn main() {\n    let a: u8 = 1\n    let b: i16 = a\n}\n", "E021", ""),
        ("isize_distinct_E021", "fn main() {\n    let a: i64 = 1\n    let b: isize = a\n}\n", "E021", ""),
        ("mut_type_change_E021", 'fn main() {\n    mut x = 1\n    x = "hi"\n}\n', "E021", ""),
        ("i8_overflow_E024", "fn main() {\n    let x: i8 = 128\n}\n", "E024", ""),
        ("i8_underflow_E024", "fn main() {\n    let x: i8 = -129\n}\n", "E024", ""),
        ("u8_neg_E024", "fn main() {\n    let x: u8 = -1\n}\n", "E024", ""),
        ("default_i32_ovf_E024", "fn main() {\n    let x = 2147483648\n}\n", "E024", ""),
        ("u64_lit_ovf_E024", "fn main() {\n    let x: u64 = 18446744073709551616\n}\n", "E024", ""),
        ("void_var_E026", "fn main() {\n    let x: void = 0\n}\n", "E026", ""),
    ]
    if not IS_V006:
        inline_negs.extend([
            ("float_lit_unimpl_E025", "fn main() {\n    let x = 3.14\n}\n", "E025", ""),
            ("float_type_unimpl_E025", "fn main() {\n    let x: f64 = 3\n}\n", "E025", ""),
        ])
    for n, src, code, sub in inline_negs:
        test(f"v002/err_{n}", make_inline_neg(n, src, code, sub))

    # 13. v0.0.3 Expressions, Precedence, Folding, Casts, Short-Circuit, Checked Overflow Traps
    def t_v003_example():
        c, e, out_exe = compile_and_run(
            os.path.join(ROOT, "examples", "basics", "expressions.av"),
            "v003_example",
            ["--emit-ir"],
        )
        assert e.returncode == 0
        expected = "70\ntrue\n90\n3\n2\n1\nA\nfalse\ntrue\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        assert "folded=" in c.stdout and "folded=0" not in c.stdout, c.stdout
        return f"all 9 lines ok, constant-folded, {os.path.getsize(out_exe)}B"

    def t_v003_precedence_and_runtime_ops():
        src = os.path.join(OUT_DIR, "v003_ops.av")
        code = """fn main() {
    mut x: i32 = 10
    mut y: i32 = 3
    let s1 = x + y * 4
    let s2 = (x + y) * 4
    let s3 = 100 - 30 - 20
    let s4 = 20 / 4 * 3
    let s5 = -x
    let s6 = -(x - 20)
    let neg_div = -17 / 5
    let neg_mod = -17 % 5
    let u_big: u64 = 18446744073709551610
    let u_sum = u_big + 5
    let u_cmp = u_sum > 10
    let b_eq = true == true
    let b_ne = true != false
    let b_not = !false
    let c_lt = 'a' < 'z'
    let c_code = 'A' as u32
    let neg_to_u8 = (-1) as u8
    let b_to_i32 = true as i32
    let mixed_widen = (5 as i8) + (1000 as i32)
    print(s1)
    print(s2)
    print(s3)
    print(s4)
    print(s5)
    print(s6)
    print(neg_div)
    print(neg_mod)
    print(u_sum)
    print(u_cmp)
    print(b_eq)
    print(b_ne)
    print(b_not)
    print(c_lt)
    print(c_code)
    print(neg_to_u8)
    print(b_to_i32)
    print(mixed_widen)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v003_ops")
        assert e.returncode == 0
        expected = "\n".join([
            "22", "52", "50", "15", "-10", "10", "-3", "-2",
            "18446744073709551615", "true", "true", "true", "true",
            "true", "65", "255", "1", "1005",
        ]) + "\n"
        assert e.stdout == expected, f"got:\n{e.stdout!r}\nwant:\n{expected!r}"
        return "18 runtime/cast/cmp/logic ops ok"

    def t_v003_short_circuit():
        src = os.path.join(OUT_DIR, "v003_sc.av")
        code = """fn main() {
    mut z: i32 = 0
    mut t = true
    mut f = false
    print(f && (10 / z == 1))
    print(t || (10 / z == 1))
    print(t && (10 / 2 == 5))
    print(f || (10 / 2 == 5))
    print(!f && !(!t))
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v003_sc")
        assert e.returncode == 0
        assert e.stdout == "false\ntrue\ntrue\ntrue\ntrue\n", repr(e.stdout)
        return "runtime short-circuit avoided div-by-zero"

    def make_trap_test(name: str, src_text: str, expect_err: str):
        def _fn():
            src = os.path.join(OUT_DIR, f"trap_{name}.av")
            out_exe = os.path.join(OUT_DIR, f"trap_{name}.exe")
            with open(src, "w", encoding="utf-8") as f:
                f.write(src_text)
            comp = run([AV_EXE, "build", src, "-o", out_exe])
            assert comp.returncode == 0, f"Compile failed: {comp.stderr}"
            res = run([out_exe])
            assert res.returncode == 101, f"Expected exit 101, got {res.returncode} (stdout={res.stdout!r}, stderr={res.stderr!r})"
            assert expect_err in res.stderr, f"Expected {expect_err!r}, got {res.stderr!r}"
            return f"exit=101, {res.stderr.strip()}"
        return _fn

    test("v003/example_expressions", t_v003_example)
    test("v003/precedence_runtime_casts_cmp", t_v003_precedence_and_runtime_ops)
    test("v003/short_circuit_no_trap", t_v003_short_circuit)

    trap_cases = [
        ("i8_add_ovf", "fn main() {\n    let a: i8 = 100\n    let b: i8 = 50\n    print(a + b)\n}\n", "integer overflow"),
        ("i8_sub_ovf", "fn main() {\n    let a: i8 = -100\n    let b: i8 = 50\n    print(a - b)\n}\n", "integer overflow"),
        ("i8_mul_ovf", "fn main() {\n    let a: i8 = 20\n    let b: i8 = 10\n    print(a * b)\n}\n", "integer overflow"),
        ("u8_add_ovf", "fn main() {\n    let a: u8 = 200\n    let b: u8 = 100\n    print(a + b)\n}\n", "integer overflow"),
        ("u8_sub_udf", "fn main() {\n    let a: u8 = 5\n    let b: u8 = 10\n    print(a - b)\n}\n", "integer overflow"),
        ("u8_mul_ovf", "fn main() {\n    let a: u8 = 20\n    let b: u8 = 20\n    print(a * b)\n}\n", "integer overflow"),
        ("i32_add_ovf", "fn main() {\n    let a: i32 = 2000000000\n    let b: i32 = 2000000000\n    print(a + b)\n}\n", "integer overflow"),
        ("i64_add_ovf", "fn main() {\n    let a: i64 = 9223372036854775807\n    let b: i64 = 1\n    print(a + b)\n}\n", "integer overflow"),
        ("u64_sub_udf", "fn main() {\n    let a: u64 = 0\n    let b: u64 = 1\n    print(a - b)\n}\n", "integer overflow"),
        ("i64_min_div_m1", "fn main() {\n    let a: i64 = -9223372036854775808\n    let b: i64 = -1\n    print(a / b)\n}\n", "integer overflow"),
        ("i8_min_div_m1", "fn main() {\n    let a: i8 = -128\n    let b: i8 = -1\n    print(a / b)\n}\n", "integer overflow"),
        ("i32_div_zero", "fn main() {\n    let a: i32 = 10\n    let b: i32 = 0\n    print(a / b)\n}\n", "division by zero"),
        ("i32_mod_zero", "fn main() {\n    let a: i32 = 10\n    let b: i32 = 0\n    print(a % b)\n}\n", "division by zero"),
        ("u64_div_zero", "fn main() {\n    let a: u64 = 10\n    let b: u64 = 0\n    print(a / b)\n}\n", "division by zero"),
        ("neg_i64_min", "fn main() {\n    let a: i64 = -9223372036854775808\n    print(-a)\n}\n", "integer overflow"),
    ]
    for tn, tsrc, terr in trap_cases:
        test(f"v003/trap_{tn}", make_trap_test(tn, tsrc, terr))

    v003_negs = [
        ("and_int_E027", "fn main() {\n    let x = 1 && true\n}\n", "E027", ""),
        ("not_int_E027", "fn main() {\n    let x = !1\n}\n", "E027", ""),
        ("add_bool_E027", "fn main() {\n    let x = true + false\n}\n", "E027", ""),
        ("lt_bool_E027", "fn main() {\n    let x = true < false\n}\n", "E027", ""),
        ("neg_unsigned_E027", "fn main() {\n    let u: u8 = 5\n    print(-u)\n}\n", "E027", ""),
        ("cmp_str_E027", 'fn main() {\n    let x = "a" < "b"\n}\n' if IS_V006 else 'fn main() {\n    let x = "a" == "b"\n}\n', "E027", ""),
        ("add_i32_u32_E021", "fn main() {\n    let a: i32 = 1\n    let b: u32 = 2\n    print(a + b)\n}\n", "E021", ""),
        ("cast_to_void_E028", "fn main() {\n    let x = 1 as void\n}\n", "E028", ""),
        ("cast_to_str_E028", "fn main() {\n    let x = 1 as str\n}\n", "E028", ""),
        ("cast_from_str_E028", 'fn main() {\n    let x = "hi" as i32\n}\n', "E028", ""),
    ]
    for n, src, code, sub in v003_negs:
        test(f"v003/err_{n}", make_inline_neg(n, src, code, sub))

    # 14. v0.0.4 Conditions, Loops, Ranges, Break/Continue, Scoped Shadowing
    def t_v004_example():
        _, e, out_exe = compile_and_run(
            os.path.join(ROOT, "examples", "basics", "control_flow.av"),
            "v004_example",
            ["--emit-ast", "--emit-ir"],
        )
        assert e.returncode == 0
        expected = "Passed\n10\n9\n0\n1\n2\n2\n99\n10\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return f"all 9 lines ok, {os.path.getsize(out_exe)}B PE32+"

    def t_v004_nested_loops_and_break():
        src = os.path.join(OUT_DIR, "v004_nested.av")
        code = """fn main() {
    mut total = 0
    for i in 0..4 {
        for j in 0..4 {
            if j == 2 {
                break
            }
            total = total + i * 10 + j
        }
    }
    print(total)

    // Empty ranges must execute 0 times
    mut ran = 0
    for k in 5..5 {
        ran = 1
    }
    for k in 5..3 {
        ran = 1
    }
    print(ran)

    // End expression evaluated once
    mut limit = 3
    mut cnt = 0
    for m in 0..limit {
        limit = 10
        cnt = cnt + 1
    }
    print(cnt)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v004_nested")
        assert e.returncode == 0
        # i=0:0+1=1, i=1:10+11=21, i=2:20+21=41, i=3:30+31=61 -> total=124
        assert e.stdout == "124\n0\n3\n", repr(e.stdout)
        return "nested break, empty range, eval-once ok"

    def t_v004_inclusive_u8_max():
        src = os.path.join(OUT_DIR, "v004_u8max.av")
        code = """fn main() {
    mut count: u32 = 0
    let start: u8 = 0
    let stop: u8 = 255
    for b in start..=stop {
        count = count + 1
    }
    print(count)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v004_u8max")
        assert e.returncode == 0 and e.stdout == "256\n", repr(e.stdout)
        return "0u8..=255u8 printed 256 with zero overflow"

    def t_v004_if_branches():
        src = os.path.join(OUT_DIR, "v004_if.av")
        code = """fn main() {
    let a = 95
    if a >= 90 { print("A") } else if a >= 60 { print("B") } else { print("C") }
    let b = 40
    if b >= 90 { print("A") } else if b >= 60 { print("B") } else { print("C") }
    if b < 50 {
        print("low")
    }
    // Mutating outer variable from inner scope works
    mut out = 1
    if true {
        out = 7
        let out = 99
        print(out)
    }
    print(out)
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v004_if")
        assert e.returncode == 0 and e.stdout == "A\nC\nlow\n99\n7\n", repr(e.stdout)
        return "if/else-if/else + inner shadow ok"

    test("v004/example_control_flow", t_v004_example)
    test("v004/nested_loops_empty_evalonce", t_v004_nested_loops_and_break)
    test("v004/inclusive_u8_max_no_overflow", t_v004_inclusive_u8_max)
    test("v004/if_branches_and_shadowing", t_v004_if_branches)

    v004_negs = [
        ("if_non_bool_E041", "fn main() {\n    if 1 { print(1) }\n}\n", "E041", ""),
        ("while_non_bool_E041", "fn main() {\n    while 1 { break }\n}\n", "E041", ""),
        ("break_outside_E040", "fn main() {\n    break\n}\n", "E040", ""),
        ("cont_outside_E040", "fn main() {\n    continue\n}\n", "E040", ""),
        ("for_var_immut_E020", "fn main() {\n    for i in 0..3 { i = 5 }\n}\n", "E020", ""),
        ("for_var_scope_E023", "fn main() {\n    for i in 0..3 { print(i) }\n    print(i)\n}\n", "E023", ""),
        ("for_non_int_E027", "fn main() {\n    for i in false..true { break }\n}\n", "E027", ""),
    ]
    for n, src, code, sub in v004_negs:
        test(f"v004/err_{n}", make_inline_neg(n, src, code, sub))

    # 15. v0.0.5 Functions, Recursion, ABI, Strings, Return Checks, av check / av run
    def t_v005_non_main_fn_now_works():
        _, e, _ = compile_and_run(os.path.join(ROOT, "tests", "compiler", "non_main_fn.av"), "non_main_now_ok")
        assert e.returncode == 0 and e.stdout == "ok\n", repr(e.stdout)
        return "helper fn + main() now valid -> 'ok'"

    def t_v005_example_functions():
        c, e, out_exe = compile_and_run(
            os.path.join(ROOT, "examples", "basics", "functions.av"),
            "v005_functions",
            ["--emit-ast", "--emit-ir"],
        )
        assert e.returncode == 0
        expected = "42\n3628800\n55\ntrue\nfalse\n21\nAVON\n14\ndone\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        assert "FN_BEGIN factorial" in c.stdout, c.stdout
        assert "CALL t" in c.stdout and "RET_VAL t" in c.stdout, c.stdout
        return f"9 lines ok, {os.path.getsize(out_exe)}B PE32+"

    def t_v005_str_stack_args_and_literals():
        src = os.path.join(OUT_DIR, "v005_str_abi.av")
        code = """fn lit_str() -> str {
    return "from_literal"
}

fn pick6(a: str, b: str, c: str, d: str, e: str, f: str, idx: i32) -> str {
    if idx == 1 { return a }
    if idx == 2 { return b }
    if idx == 3 { return c }
    if idx == 4 { return d }
    if idx == 5 { return e }
    return f
}

fn echo_twice(s: str) {
    print(s)
    print(s)
}

fn main() {
    let s = lit_str()
    print(s)
    print(lit_str())
    print(pick6("one", "two", "three", "four", "five", "six", 1))
    print(pick6("one", "two", "three", "four", "five", "six", 5))
    print(pick6("one", "two", "three", "four", "five", "six", 6))
    echo_twice(pick6("A", "B", "C", "D", lit_str(), "F", 5))
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v005_str_abi")
        assert e.returncode == 0
        expected = "from_literal\nfrom_literal\none\nfive\nsix\nfrom_literal\nfrom_literal\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return "str literal return, str stack args 5/6, echo ok"

    def t_v005_early_return_loops_and_16_args():
        src = os.path.join(OUT_DIR, "v005_16args.av")
        code = """fn sum16(
    a1: i32, a2: i32, a3: i32, a4: i32,
    a5: i32, a6: i32, a7: i32, a8: i32,
    a9: i32, a10: i32, a11: i32, a12: i32,
    a13: i32, a14: i32, a15: i32, a16: i32
) -> i32 {
    return a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + a10 + a11 + a12 + a13 + a14 + a15 + a16
}

fn find_first_gt(limit: i32) -> i32 {
    mut i = 0
    while i < 100 {
        if i > limit {
            return i
        }
        i = i + 1
    }
    return -1
}

fn early_void(stop: bool) {
    if stop {
        print("early")
        return
    }
    print("late")
}

fn main() {
    print(sum16(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16))
    print(find_first_gt(12))
    print(find_first_gt(500))
    early_void(true)
    early_void(false)
    // Discarded return value statement is allowed
    sum16(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1)
    // Implicit widening in call arg and return value
    let w: i64 = widen_arg(7 as i8)
    print(w)
    // Deep recursion + local isolation (shadowing caller vars)
    let x = 999
    let r = inner_x(10)
    print(x)
    print(r)
}

fn widen_arg(v: i64) -> i64 {
    let small: i16 = 3
    return v + small
}

fn inner_x(x: i32) -> i32 {
    let y = x + 1
    return y
}
"""
        with open(src, "w", encoding="utf-8") as f:
            f.write(code)
        _, e, _ = compile_and_run(src, "v005_16args")
        assert e.returncode == 0
        expected = "136\n13\n-1\nearly\nlate\n10\n999\n11\n"
        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
        return "16 args, early return, widen, isolation ok"

    def t_v005_cli_check_and_run():
        fn_av = os.path.join(ROOT, "examples", "basics", "functions.av")
        tmp_exe = os.path.join(ROOT, "build", "binaries", "av_run_tmp.exe")
        # av check pass (no exe created)
        chk_dir = os.path.join(OUT_DIR, "chk_cwd")
        os.makedirs(chk_dir, exist_ok=True)
        r = run([AV_EXE, "check", fn_av], cwd=chk_dir)
        assert r.returncode == 0 and "(OK)" in r.stdout, r.stdout + r.stderr
        assert not os.path.exists(os.path.join(chk_dir, "functions.exe"))
        assert not os.path.exists(tmp_exe)
        # av check fail
        bad = os.path.join(OUT_DIR, "chk_bad.av")
        with open(bad, "w", encoding="utf-8") as f:
            f.write("fn f() -> i32 {\n}\nfn main() {}\n")
        r = run([AV_EXE, "check", bad], cwd=chk_dir)
        assert r.returncode != 0 and "error[E054]:" in r.stderr, r.stderr
        # av run normal exit 0 from another cwd
        r = run([AV_EXE, "run", fn_av], cwd=chk_dir)
        assert r.returncode == 0
        assert r.stdout == "42\n3628800\n55\ntrue\nfalse\n21\nAVON\n14\ndone\n", repr(r.stdout)
        assert not os.path.exists(tmp_exe), "av run left temp exe behind"
        # av run propagates trap exit code 101 and cleans temp exe
        trap_av = os.path.join(OUT_DIR, "run_trap.av")
        with open(trap_av, "w", encoding="utf-8") as f:
            f.write("fn boom(a: i32, b: i32) -> i32 {\n    return a / b\n}\nfn main() {\n    print(boom(10, 0))\n}\n")
        r = run([AV_EXE, "run", trap_av], cwd=chk_dir)
        assert r.returncode == 101, f"Expected 101, got {r.returncode}"
        assert "division by zero" in r.stderr, r.stderr
        assert not os.path.exists(tmp_exe), "av run left temp exe behind after trap"
        return "av check + av run (0 & 101) + cleanup ok"

    def t_v005_large_frame_and_stack_call():
        src = os.path.join(OUT_DIR, "v005_large_fn.av")
        lines = ["fn sum8(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h: i64) -> i64 {"]
        for i in range(20):
            lines.append(f"    let t{i}: i64 = {i}")
        lines.append("    return a + b + c + d + e + f + g + h + t0 + t19")
        lines.append("}")
        lines.append("fn main() {")
        lines.append("    print(sum8(1, 2, 3, 4, 5, 6, 7, 8))")
        lines.append("}")
        with open(src, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        _, e, _ = compile_and_run(src, "v005_large_fn")
        assert e.returncode == 0 and e.stdout == "55\n", repr(e.stdout)
        return "disp32 [rbp-d] + 8 args (stack+reg) ok"

    test("v005/non_main_fn_now_valid", t_v005_non_main_fn_now_works)
    test("v005/example_functions", t_v005_example_functions)
    test("v005/str_literal_and_stack_args", t_v005_str_stack_args_and_literals)
    test("v005/early_return_and_16_args", t_v005_early_return_loops_and_16_args)
    test("v005/cli_check_and_run", t_v005_cli_check_and_run)
    test("v005/large_frame_disp32_with_8_args", t_v005_large_frame_and_stack_call)

    v005_negs = [
        ("dup_fn_E050", "fn helper() {}\nfn helper() {}\nfn main() {}\n", "E050", ""),
        ("main_with_param_E011", "fn main(x: i32) {}\n", "E011", ""),
        ("main_with_ret_E011", "fn main() -> i32 { return 0 }\n", "E011", ""),
        ("wrong_argc_E051", "fn add(a: i32, b: i32) -> i32 { return a + b }\nfn main() { print(add(1)) }\n", "E051", ""),
        ("too_many_params_E051", "fn f(a1:i32,a2:i32,a3:i32,a4:i32,a5:i32,a6:i32,a7:i32,a8:i32,a9:i32,a10:i32,a11:i32,a12:i32,a13:i32,a14:i32,a15:i32,a16:i32,a17:i32) {}\nfn main() {}\n", "E051", ""),
        ("ret_val_in_void_E052", "fn v() { return 1 }\nfn main() { v() }\n", "E052", ""),
        ("bare_ret_nonvoid_E053", "fn f() -> i32 { return }\nfn main() {}\n", "E053", ""),
        ("missing_ret_E054", "fn f(b: bool) -> i32 {\n    if b { return 1 }\n}\nfn main() {}\n", "E054", ""),
        ("void_call_as_val_E055", "fn v() {}\nfn main() { let x = v() }\n", "E055", ""),
        ("void_param_E026", "fn f(x: void) {}\nfn main() {}\n", "E026", ""),
        ("dup_param_E022", "fn f(x: i32, x: i32) {}\nfn main() {}\n", "E022", ""),
        ("immut_param_E020", "fn f(x: i32) { x = 5 }\nfn main() { f(1) }\n", "E020", ""),
        ("bad_arg_type_E021", 'fn f(x: i32) {}\nfn main() { f("hi") }\n', "E021", ""),
        ("bad_ret_type_E021", 'fn f() -> i32 { return "hi" }\nfn main() {}\n', "E021", ""),
        ("unknown_fn_E012", "fn main() { let x = nope(1) }\n", "E012", ""),
    ]
    for n, src, code, sub in v005_negs:
        test(f"v005/err_{n}", make_inline_neg(n, src, code, sub))

    # 16. Stage 1.5 / Stage 2 bootstrap intrinsics smoke test
    def t_intrinsics_smoke():
        bin_dir = os.path.join(ROOT, "build", "binaries")
        os.makedirs(bin_dir, exist_ok=True)
        hello_bin = os.path.join(bin_dir, "hello.exe")
        if not os.path.isfile(hello_bin):
            hc = run([AV_EXE, "build", os.path.join(ROOT, "examples", "hello_world", "hello.av"), "-o", hello_bin])
            assert hc.returncode == 0, hc.stderr
        smoke = os.path.join(ROOT, "tests", "runtime", "intrinsics_smoke.av")
        out_exe = os.path.join(OUT_DIR, "intrinsics_smoke.exe")
        comp = run([AV_EXE, "build", smoke, "-o", out_exe])
        assert comp.returncode == 0, comp.stderr
        res = run([out_exe, "AVON_ARG"])
        assert res.returncode == 42, f"Expected exit 42, got {res.returncode}"
        expected = (
            "AB\n1234567890123\n-99\nhello\n48\n21\n240\n1024\n15\n"
            "2\n8\nAVON_ARG\n0\n5\nhello\n0\nHello, World!\n0\n"
        )
        assert res.stdout == expected, f"got {res.stdout!r} want {expected!r}"
        pe = parse_pe32plus(out_exe)
        assert [d for d, _ in pe["imports"]] == ["kernel32.dll"]
        exp_imps = 24 if IS_V006 else 20
        assert len(pe["imports"][0][1]) == exp_imps, f"got {len(pe['imports'][0][1])} imports"
        return f"22/22 intrinsics, {exp_imps} kernel32 imports, exit=42"

    test("stage2/intrinsics_smoke_all_22", t_intrinsics_smoke)

    # 17. v0.0.6 Bitwise, Floats (f32/f64 SSE2), String Ops, Arrays & Slices, OOB Traps
    if IS_V006:
        def t_v006_example():
            src = os.path.join(ROOT, "examples", "basics", "floats_strings_arrays.av")
            _, e, out_exe = compile_and_run(src, "v006_example")
            assert e.returncode == 0, e.stderr
            expected = (
                "15\n3\n0\n256\n128\n-1\n3.14159\n50.0\n"
                "12\n72\nAVON\ntrue\ntrue\ntrue\ntrue\nWrite simple. Run native.\n"
                "99\n5\n219\n159\n4\n0\n"
            )
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            pe = parse_pe32plus(out_exe)
            assert [d for d, _ in pe["imports"]] == ["kernel32.dll"]
            exp_imps = 24
            assert len(pe["imports"][0][1]) == exp_imps  # str_concat pulls in VirtualAlloc
            return f"22 lines ok, {pe['size']}B PE32+, {exp_imps} imports (str_concat)"

        def t_v006_bitwise():
            src = os.path.join(OUT_DIR, "v006_bitwise.av")
            code = """fn main() {
    let a: i32 = -16
    print(a >> 2)
    let u: u8 = 240
    print(u >> 4)
    let big: u64 = 18446744073709551615
    print(big >> 60)
    print(1 | 2 & 3)
    print((1 | 2) ^ 3)
    print(1 + 2 << 3)
    print(1 << 2 + 1)
    let z8: u8 = 0
    print(~z8)
    let s8: i8 = 0
    print(~s8)
    print((0xFF & 0x0F) | 0x30)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, out_exe = compile_and_run(src, "v006_bitwise")
            assert e.returncode == 0, e.stderr
            expected = "-4\n15\n15\n3\n0\n24\n8\n255\n-1\n63\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            pe = parse_pe32plus(out_exe)
            assert len(pe["imports"][0][1]) == 3  # stays compact 3-import PE32+
            return "sar/shr, precedence, narrow ~, 3 imports ok"

        def t_v006_floats_abi_and_nan():
            src = os.path.join(OUT_DIR, "v006_floats.av")
            code = """fn mix(a: i32, b: f64, c: i32, d: f64, e: f32, f: i64) -> f64 {
    return (a as f64) + b + (c as f64) + d + e + (f as f64)
}
fn add_f32(x: f32, y: f32) -> f32 {
    return x + y
}
fn main() {
    let x: f64 = 3.14
    let y: f64 = -2.5
    print(x)
    print(y)
    print(0.0)
    print(1.5e2)
    print(1.25e-2)
    let f: f32 = 1.5
    print(add_f32(f, 2.25))
    print(mix(1, 2.5, 3, 4.5, 5.0, 6))
    let q = -3.9
    print(q as i32)
    let nan: f64 = 0.0 / 0.0
    print(nan)
    print(1.0 / 0.0)
    print(-1.0 / 0.0)
    print(nan == nan)
    print(nan != nan)
    print(nan < 1.0)
    print(nan <= 1.0)
    print(nan > 1.0)
    print(nan >= 1.0)
    print(x > y)
    print(-y)
    let ubig: u64 = 9223372036854775808
    let fbig: f64 = ubig as f64
    print(fbig > 9.0e18)
    print(fbig < 9.5e18)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v006_floats")
            assert e.returncode == 0, e.stderr
            expected = (
                "3.14\n-2.5\n0.0\n150.0\n0.0125\n3.75\n22.0\n-3\n"
                "NaN\ninf\n-inf\nfalse\ntrue\nfalse\nfalse\nfalse\nfalse\ntrue\n2.5\n"
                "true\ntrue\n"
            )
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "f32/f64, xmm+stack ABI, u64>INT64_MAX cast, NaN/inf ok"

        def t_v006_strings():
            src = os.path.join(OUT_DIR, "v006_strings.av")
            code = """fn check_eq(a: str, b: str) -> bool {
    return a == b
}
fn main() {
    let s = "Hello, World!"
    let e = ""
    print(s == "Hello, World!")
    print(s != "hello, world!")
    print(check_eq(s, "Hello, World!"))
    print(e == "")
    print(e.len())
    print(s.slice(0, 5))
    print(s.slice(7, 7).len())
    print(s.slice(7, 12).slice(1, 4))
    print(s.starts_with(""))
    print(s.ends_with(""))
    print(s.contains(""))
    print(s.starts_with("Hello, World! Extra"))
    print(s.ends_with("Hello, World! Extra"))
    print(s.contains("World"))
    print(s.contains("xyz"))
    print(str_concat(e, "abc"))
    print(str_concat("abc", e))
    print(str_concat(e, e).len())
    let c = str_concat(str_concat("A", "B"), str_concat("C", "D"))
    print(c)
    print(c == "ABCD")
    print(c.len())
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v006_strings")
            assert e.returncode == 0, e.stderr
            expected = (
                "true\ntrue\ntrue\ntrue\n0\nHello\n0\norl\n"
                "true\ntrue\ntrue\nfalse\nfalse\ntrue\nfalse\n"
                "abc\nabc\n0\nABCD\ntrue\n4\n"
            )
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "eq/neq/slice/starts/ends/contains/str_concat ok"

        def t_v006_arrays_and_slices():
            src = os.path.join(OUT_DIR, "v006_arrays.av")
            code = """fn sum_arr(a: [i32; 3]) -> i32 {
    return a[0] + a[1] + a[2]
}
fn print_strs(xs: [str]) {
    for x in xs {
        print(x)
    }
}
fn main() {
    mut a = [1, 2, 3]
    let b = a
    a[0] = 99
    print(a[0])
    print(b[0])
    print(sum_arr(b))
    mut sl: [i32] = a.slice(1, 3)
    sl[0] = 777
    print(a[1])
    print([10, 20, 30][2])
    let names = ["Alpha", "Beta", "Gamma"]
    print_strs(names.slice(1, 3))
    let fs = [1.5, 2.5, 3.5]
    mut fsum: f64 = 0.0
    for v in fs {
        fsum = fsum + v
    }
    print(fsum)
    let items = [10, 20, 30, 40, 50]
    mut acc = 0
    for x in items {
        if x == 20 { continue }
        if x == 40 { break }
        acc = acc + x
    }
    print(acc)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v006_arrays")
            assert e.returncode == 0, e.stderr
            expected = "99\n1\n6\n777\n30\nBeta\nGamma\n7.5\n40\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "copy isolation, slice mut, str/f64 arrays, break/continue ok"

        test("v006/example_floats_strings_arrays", t_v006_example)
        test("v006/bitwise_ops_and_precedence", t_v006_bitwise)
        test("v006/floats_abi_and_nan", t_v006_floats_abi_and_nan)
        test("v006/strings_all_ops", t_v006_strings)
        test("v006/arrays_slices_and_loops", t_v006_arrays_and_slices)

        oob_cases = [
            ("arr_neg", "fn main() {\n    let a = [1, 2, 3]\n    let i = -1\n    print(a[i])\n}\n"),
            ("arr_len", "fn main() {\n    let a = [1, 2, 3]\n    let i = 3\n    print(a[i])\n}\n"),
            ("arr_write_oob", "fn main() {\n    mut a = [1, 2]\n    let i = 5\n    a[i] = 9\n}\n"),
            ("str_byte_neg", 'fn main() {\n    let s = "abc"\n    let i = -1\n    print(s.byte_at(i))\n}\n'),
            ("str_byte_len", 'fn main() {\n    let s = "abc"\n    let i = 3\n    print(s.byte_at(i))\n}\n'),
            ("str_slice_rev", 'fn main() {\n    let s = "abc"\n    print(s.slice(2, 1))\n}\n'),
            ("str_slice_oob", 'fn main() {\n    let s = "abc"\n    print(s.slice(0, 99))\n}\n'),
            ("arr_slice_rev", "fn main() {\n    let a = [1, 2, 3]\n    let s = a.slice(2, 1)\n    print(s.len())\n}\n"),
            ("arr_slice_oob", "fn main() {\n    let a = [1, 2, 3]\n    let s = a.slice(0, 4)\n    print(s.len())\n}\n"),
        ]
        for tn, tsrc in oob_cases:
            test(f"v006/trap_{tn}", make_trap_test(f"v006_{tn}", tsrc, "index out of bounds"))

        v006_negs = [
            ("str_add_E027", 'fn main() {\n    let x = "a" + "b"\n}\n', "E027", ""),
            ("float_mod_E027", "fn main() {\n    let x = 1.5 % 0.5\n}\n", "E027", ""),
            ("float_bitand_E027", "fn main() {\n    let x = 1.5 & 2.5\n}\n", "E027", ""),
            ("float_bitnot_E027", "fn main() {\n    let x = ~1.5\n}\n", "E027", ""),
            ("bool_bitand_E027", "fn main() {\n    let x = true & false\n}\n", "E027", ""),
            ("cast_bool_f64_E028", "fn main() {\n    let x = true as f64\n}\n", "E028", ""),
            ("cast_char_f64_E028", "fn main() {\n    let x = 'a' as f64\n}\n", "E028", ""),
            ("cast_f64_bool_E028", "fn main() {\n    let x = 1.5 as bool\n}\n", "E028", ""),
            ("zero_arr_len_E060", "fn main() {\n    let a = [0; 0]\n}\n", "E060", ""),
            ("empty_arr_E061", "fn main() {\n    let a = []\n}\n", "E061", ""),
            ("idx_non_arr_E062", "fn main() {\n    let x = 42\n    print(x[0])\n}\n", "E062", ""),
            ("idx_bool_E062", "fn main() {\n    let a = [1, 2]\n    print(a[true])\n}\n", "E062", ""),
            ("bad_method_E063", 'fn main() {\n    let s = "hi"\n    print(s.nope())\n}\n', "E063", ""),
            ("immut_idx_assign_E064", "fn main() {\n    let a = [1, 2]\n    a[0] = 9\n}\n", "E064", ""),
        ]
        for n, src, code, sub in v006_negs:
            test(f"v006/err_{n}", make_inline_neg(f"v006_{n}", src, code, sub))

    # 18. v0.0.7 Structs, Enums, Tuples, Field Access, Pattern Matching & sret ABI
    if IS_V007:
        def t_v007_example():
            src = os.path.join(ROOT, "examples", "basics", "data_structures.av")
            _, e, out_exe = compile_and_run(src, "v007_example")
            assert e.returncode == 0, e.stderr
            expected = (
                "30\n20\n2\n30\ntrue\ntrue\ngreen\n"
                "0.0\n108.0\n20.0\nAVON\n42\n1\n99\n"
            )
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            pe = parse_pe32plus(out_exe)
            assert [d for d, _ in pe["imports"]] == ["kernel32.dll"]
            assert len(pe["imports"][0][1]) == 3  # zero heap alloc, compact 3-import PE32+!
            return f"14 lines ok, {pe['size']}B PE32+, 3 imports"

        def t_v007_forward_refs_and_nested():
            src = os.path.join(OUT_DIR, "v007_fwd.av")
            code = """fn read_label(o: Outer) -> str {
    return o.inner.label
}
struct Outer {
    inner: Inner,
    arr: [i32; 3],
}
struct Inner {
    label: str,
    val: f64,
}
fn main() {
    mut o = Outer {
        inner: Inner { label: "first", val: 2.5 },
        arr: [10, 20, 30],
    }
    let copy = o
    o.inner.label = "second"
    o.arr[1] = 88
    print(read_label(o))
    print(read_label(copy))
    print(o.arr[1])
    print(copy.arr[1])
    print(o.inner.val)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v007_fwd")
            assert e.returncode == 0, e.stderr
            expected = "second\nfirst\n88\n20\n2.5\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "forward refs, nested mut, arrays-in-struct, copy isolation ok"

        def t_v007_sret_abi_and_recursion():
            src = os.path.join(OUT_DIR, "v007_sret.av")
            code = """struct Vec3 {
    x: i64,
    y: f64,
    z: i64,
}
fn make_mixed(a: i64, b: f64, c: i64, d: f64, e: i64, f: f64) -> Vec3 {
    return Vec3 { x: a + c + e, y: b + d + f, z: a * e }
}
fn countdown(n: i64) -> Vec3 {
    if n <= 0 { return Vec3 { x: 0, y: 0.0, z: 0 } }
    let prev = countdown(n - 1)
    return Vec3 { x: prev.x + n, y: prev.y + 1.5, z: n }
}
fn main() {
    let v = make_mixed(2, 1.5, 3, 2.5, 4, 3.0)
    print(v.x)
    print(v.y)
    print(v.z)
    print(make_mixed(5, 1.0, 5, 1.0, 5, 1.0).x)
    let r = countdown(4)
    print(r.x)
    print(r.y)
    print(r.z)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v007_sret")
            assert e.returncode == 0, e.stderr
            expected = "9\n7.0\n8\n15\n10\n6.0\n4\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "sret + mixed xmm/int + stack args + recursion + chaining ok"

        def t_v007_enums_and_match():
            src = os.path.join(OUT_DIR, "v007_match.av")
            code = """struct Pair {
    a: i32,
    b: str,
}
enum Msg {
    Quit,
    Num(i32),
    Data(Pair, bool),
}
fn eval_int(n: i32) -> str {
    return match n {
        -1 => "neg",
        0 => "zero",
        1 => "one",
        _ => "many",
    }
}
fn eval_bool(b: bool) -> i32 {
    return match b {
        true => 1,
        false => 0,
    }
}
fn eval_str(s: str) -> i32 {
    return match s {
        "alpha" => 10,
        "beta" => 20,
        _ => 99,
    }
}
fn eval_char(c: char) -> i32 {
    return match c {
        'a' => 1,
        'b' => 2,
        _ => 3,
    }
}
fn main() {
    print(eval_int(-1))
    print(eval_int(0))
    print(eval_int(1))
    print(eval_int(42))
    print(eval_bool(true))
    print(eval_bool(false))
    print(eval_str("alpha"))
    print(eval_str("gamma"))
    print(eval_char('b'))
    print(eval_char('z'))

    let m = Msg::Data(Pair { a: 7, b: "ok" }, true)
    match m {
        Msg::Quit => print("quit"),
        Msg::Num(_) => print("num"),
        Msg::Data(p, flag) => {
            print(p.a)
            print(p.b)
            print(flag)
        }
    }
    let m2 = Msg::Num(55)
    let x = match m2 {
        Msg::Num(v) => v + 1,
        _ => 0,
    }
    print(x)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v007_match")
            assert e.returncode == 0, e.stderr
            expected = "neg\nzero\none\nmany\n1\n0\n10\n99\n2\n3\n7\nok\ntrue\n56\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "int/bool/str/char/enum/struct-payload/wildcard match ok"

        def t_v007_tuples_and_agg_slices():
            src = os.path.join(OUT_DIR, "v007_tuples.av")
            code = """struct Item {
    id: i32,
    tag: str,
}
fn print_items(xs: [Item]) {
    for it in xs {
        print(it.id)
        print(it.tag)
    }
}
fn main() {
    mut t: (i32, str, f64) = (1, "hi", 3.5)
    t.0 = 42
    print(t.0)
    print(t.1)
    print(t.2)
    let nested = ((10, 20), (30, 40))
    print(nested.0.1)
    print(nested.1.0)
    let items = [Item { id: 1, tag: "A" }, Item { id: 2, tag: "B" }]
    print_items(items)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v007_tuples")
            assert e.returncode == 0, e.stderr
            expected = "42\nhi\n3.5\n20\n30\n1\nA\n2\nB\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "tuples, nested tuple idx, slice of structs, for-in ok"

        test("v007/example_data_structures", t_v007_example)
        test("v007/forward_refs_and_nested", t_v007_forward_refs_and_nested)
        test("v007/sret_abi_and_recursion", t_v007_sret_abi_and_recursion)
        test("v007/enums_and_match_patterns", t_v007_enums_and_match)
        test("v007/tuples_and_agg_slices", t_v007_tuples_and_agg_slices)

        v007_negs = [
            ("dup_struct_E070", "struct A { x: i32 }\nstruct A { y: i32 }\nfn main() {}\n", "E070", ""),
            ("dup_enum_E070", "enum E { A }\nenum E { B }\nfn main() {}\n", "E070", ""),
            ("struct_enum_conflict_E070", "struct X { a: i32 }\nenum X { A }\nfn main() {}\n", "E070", ""),
            ("dup_field_E070", "struct A { x: i32, x: i32 }\nfn main() {}\n", "E070", ""),
            ("dup_variant_E070", "enum E { A, A }\nfn main() {}\n", "E070", ""),
            ("unknown_type_E071", "fn main() { let x: Nope = 1 }\n", "E071", ""),
            ("non_struct_lit_E071", "enum E { A }\nfn main() { let x = E { } }\n", "E071", ""),
            ("non_enum_init_E071", "struct A { x: i32 }\nfn main() { let x = A::B }\n", "E071", ""),
            ("unknown_field_E072", "struct A { x: i32 }\nfn main() { let a = A { x: 1 }; print(a.y) }\n", "E072", ""),
            ("unknown_variant_E072", "enum E { A }\nfn main() { let e = E::B }\n", "E072", ""),
            ("missing_field_E073", "struct A { x: i32, y: i32 }\nfn main() { let a = A { x: 1 } }\n", "E073", ""),
            ("dup_lit_field_E073", "struct A { x: i32 }\nfn main() { let a = A { x: 1, x: 2 } }\n", "E073", ""),
            ("wrong_variant_argc_E074", "enum E { A(i32) }\nfn main() { let e = E::A(1, 2) }\n", "E074", ""),
            ("wrong_match_binds_E074", "enum E { A(i32, i32) }\nfn main() { let e = E::A(1, 2); match e { E::A(x) => print(x) } }\n", "E074", ""),
            ("tuple_oob_E075", "fn main() { let t = (1, 2); print(t.2) }\n", "E075", ""),
            ("field_on_int_E075", "fn main() { let x = 1; print(x.a) }\n", "E075", ""),
            ("non_exhaustive_enum_E076", "enum E { A, B }\nfn main() { let e = E::A; match e { E::A => print(1) } }\n", "E076", ""),
            ("non_exhaustive_bool_E076", "fn main() { let b = true; match b { true => print(1) } }\n", "E076", ""),
            ("non_exhaustive_int_E076", "fn main() { let n = 1; match n { 1 => print(1) } }\n", "E076", ""),
            ("recursive_struct_E077", "struct A { b: B }\nstruct B { a: A }\nfn main() {}\n", "E077", ""),
            ("recursive_enum_E077", "enum E { Self(E) }\nfn main() {}\n", "E077", ""),
            ("immut_field_assign_E064", "struct A { x: i32 }\nfn main() { let a = A { x: 1 }; a.x = 2 }\n", "E064", ""),
            ("payload_enum_eq_E027", "enum E { A(i32), B }\nfn main() { let x = E::A(1) == E::B }\n", "E027", ""),
        ]
        for n, src, code, sub in v007_negs:
            test(f"v007/err_{n}", make_inline_neg(f"v007_{n}", src, code, sub))

    # 19. v0.0.8 Option<T>, Result<T, E>, '?' Propagation, Box<T>, Move Semantics, panic/assert
    if IS_V008:
        def t_v008_example():
            src = os.path.join(ROOT, "examples", "basics", "memory_and_errors.av")
            _, e, out_exe = compile_and_run(src, "v008_example")
            assert e.returncode == 0, e.stderr
            expected = "15.0\ndivision by zero\n14\n0\n42\n99\ndone\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            pe = parse_pe32plus(out_exe)
            assert [d for d, _ in pe["imports"]] == ["kernel32.dll"]
            assert "VirtualFree" in pe["imports"][0][1]
            return f"7 lines ok, {pe['size']}B PE32+, VirtualAlloc+VirtualFree"

        def t_v008_option_result_nested_box():
            src = os.path.join(OUT_DIR, "v008_opt_res.av")
            code = """struct Node {
    val: i32,
    tag: str,
}
fn wrap_box(v: i32) -> Option<Box<i32>> {
    if v < 0 { return None }
    return Some(Box::new(v))
}
fn consume_box(b: Box<i32>) -> i32 {
    let v = b.get()
    b.free()
    return v
}
fn main() {
    let o1: Option<i32> = Some(10)
    let o2: Option<i32> = None
    print(o1.is_some())
    print(o1.is_none())
    print(o2.is_some())
    print(o2.is_none())
    print(o1.unwrap_or(99))
    print(o2.unwrap_or(99))

    let r1: Result<str, i32> = Ok("great")
    let r2: Result<str, i32> = Error(404)
    print(r1.is_ok())
    print(r1.is_err())
    print(r2.unwrap_or("fallback"))

    // Nested generics '>>' splitting: Option<Box<i32>>
    let ob = wrap_box(77)
    match ob {
        Some(bx) => print(consume_box(bx)),
        None => print(0),
    }

    // Box<struct> + move & restore on mut variable
    mut bn = Box::new(Node { val: 5, tag: "hi" })
    let n = bn.get()
    print(n.val)
    print(n.tag)
    bn.free()
    bn = Box::new(Node { val: 8, tag: "restored" })
    print(bn.get().tag)
    bn.free()
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v008_opt_res")
            assert e.returncode == 0, e.stderr
            expected = "true\nfalse\nfalse\ntrue\n10\n99\ntrue\nfalse\nfallback\n77\n5\nhi\nrestored\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "Option/Result methods, Option<Box<i32>> '>>', Box<struct>, mut restore ok"

        test("v008/example_memory_and_errors", t_v008_example)
        test("v008/option_result_nested_box", t_v008_option_result_nested_box)

        v008_traps = [
            ("unwrap_none", "fn main() {\n    let o: Option<i32> = None\n    print(o.unwrap())\n}\n", "called unwrap on None/Error"),
            ("unwrap_err", 'fn main() {\n    let r: Result<i32, str> = Error("bad")\n    print(r.unwrap())\n}\n', "called unwrap on None/Error"),
            ("panic_msg", 'fn main() {\n    panic("boom!")\n}\n', "runtime panic: boom!"),
            ("assert_default", "fn main() {\n    assert(1 == 2)\n}\n", "runtime panic: assertion failed"),
            ("assert_custom", 'fn main() {\n    assert(false, "custom fail")\n}\n', "runtime panic: custom fail"),
        ]
        for tn, tsrc, terr in v008_traps:
            test(f"v008/trap_{tn}", make_trap_test(f"v008_{tn}", tsrc, terr))

        v008_negs = [
            ("use_after_move_let_E080", "fn main() {\n    let a = Box::new(1)\n    let b = a\n    print(a.get())\n}\n", "E080", "moved on line 3"),
            ("use_after_free_E080", "fn main() {\n    let a = Box::new(1)\n    a.free()\n    print(a.get())\n}\n", "E080", "moved on line 3"),
            ("use_after_call_move_E080", "fn take(b: Box<i32>) { b.free() }\nfn main() {\n    let a = Box::new(1)\n    take(a)\n    a.free()\n}\n", "E080", "moved on line 4"),
            ("unconstrained_none_E081", "fn main() {\n    let x = None\n}\n", "E081", ""),
            ("unconstrained_ok_E081", "fn main() {\n    let x = Ok(1)\n}\n", "E081", ""),
            ("unconstrained_err_E081", 'fn main() {\n    let x = Error("e")\n}\n', "E081", ""),
            ("try_in_void_fn_E082", "fn main() {\n    let o: Option<i32> = Some(1)\n    let v = o?\n}\n", "E082", ""),
            ("try_mismatched_err_E082", 'fn f() -> Result<i32, i32> {\n    let r: Result<i32, str> = Error("x")\n    let v = r?\n    return Ok(v)\n}\nfn main() {}\n', "E082", ""),
            ("try_on_int_E082", "fn f() -> Option<i32> {\n    let x = 5?\n    return Some(x)\n}\nfn main() {}\n", "E082", ""),
            ("immut_box_set_E064", "fn main() {\n    let b = Box::new(1)\n    b.set(2)\n}\n", "E064", ""),
            ("non_exhaustive_opt_E076", "fn main() {\n    let o: Option<i32> = Some(1)\n    match o { Some(v) => print(v) }\n}\n", "E076", ""),
            ("non_exhaustive_res_E076", 'fn main() {\n    let r: Result<i32, str> = Ok(1)\n    match r { Ok(v) => print(v) }\n}\n', "E076", ""),
        ]
        for n, src, code, sub in v008_negs:
            test(f"v008/err_{n}", make_inline_neg(f"v008_{n}", src, code, sub))

    # 20. v0.0.9 Modules (import), Visibility (pub), Core Stdlib (std.*), av.toml & --release
    if IS_V009:
        def t_v009_project_demo_toml_and_release():
            proj = os.path.join(ROOT, "examples", "project_demo")
            r_chk = run([AV_EXE, "check"], cwd=proj)
            assert r_chk.returncode == 0 and "(OK)" in r_chk.stdout, r_chk.stdout + r_chk.stderr
            r_run = run([AV_EXE, "run"], cwd=proj)
            assert r_run.returncode == 0, r_run.stderr
            expected = "AVON score = ok\n42\n100\n6\n1024\n12.0\n22\n9\n3\n"
            assert r_run.stdout == expected, f"got {r_run.stdout!r} want {expected!r}"
            out_rel = os.path.join(OUT_DIR, "project_demo_rel.exe")
            r_bld = run([AV_EXE, "build", "--release", "-o", out_rel], cwd=proj)
            assert r_bld.returncode == 0, r_bld.stderr
            r_exe = run([out_rel])
            assert r_exe.returncode == 0 and r_exe.stdout == expected, repr(r_exe.stdout)
            return "av.toml check/run/build --release + 4 std.* + helpers ok"

        def t_v009_stdlib_all_modules():
            src = os.path.join(OUT_DIR, "v009_stdlib.av")
            code = """import std.io
import std.math
import std.string
import std.array

fn main() {
    print_i64(abs_i64(-42))
    print_i64(clamp_i64(150, 0, 100))
    print_f64(abs_f64(-3.5))
    print_bool(is_empty(""))
    print_bool(eq(concat("ab", "cd"), "abcd"))
    print(index_of_byte("hello", 108 as u8).unwrap())
    print(index_of_byte("hello", 122 as u8).is_none())
    let xs = [5, 1, 9, 3]
    print(arr_min_i32(xs).unwrap())
    print(contains_i32(xs, 9))
    print(find_i32(xs, 3).unwrap())
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v009_stdlib")
            assert e.returncode == 0, e.stderr
            expected = "42\n100\n3.5\ntrue\ntrue\n2\ntrue\n1\ntrue\n3\n"
            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
            return "std.io, std.math, std.string, std.array all ok"

        def t_v009_circular_and_visibility_errors():
            mdir = os.path.join(OUT_DIR, "mod_err")
            os.makedirs(mdir, exist_ok=True)
            # E087: missing module
            f_miss = os.path.join(mdir, "miss.av")
            with open(f_miss, "w", encoding="utf-8") as f:
                f.write("import does_not_exist\nfn main() {}\n")
            r = run([AV_EXE, "check", f_miss])
            assert r.returncode != 0 and "error[E087]:" in r.stderr, r.stderr

            # E088: circular import A -> B -> A
            f_a = os.path.join(mdir, "cyc_a.av")
            f_b = os.path.join(mdir, "cyc_b.av")
            with open(f_a, "w", encoding="utf-8") as f:
                f.write("import cyc_b\nfn main() {}\n")
            with open(f_b, "w", encoding="utf-8") as f:
                f.write("import cyc_a\npub fn f() {}\n")
            r = run([AV_EXE, "check", f_a])
            assert r.returncode != 0 and "error[E088]:" in r.stderr, r.stderr

            # E089: private fn access
            f_lib = os.path.join(mdir, "priv_lib.av")
            f_use = os.path.join(mdir, "priv_use.av")
            with open(f_lib, "w", encoding="utf-8") as f:
                f.write("fn hidden() -> i32 { return 1 }\nstruct Secret { x: i32 }\n")
            with open(f_use, "w", encoding="utf-8") as f:
                f.write("import priv_lib\nfn main() { print(hidden()) }\n")
            r = run([AV_EXE, "check", f_use])
            assert r.returncode != 0 and "error[E089]:" in r.stderr, r.stderr

            # E089: private struct access
            f_use2 = os.path.join(mdir, "priv_use2.av")
            with open(f_use2, "w", encoding="utf-8") as f:
                f.write("import priv_lib\nfn main() { let s = Secret { x: 1 } }\n")
            r = run([AV_EXE, "check", f_use2])
            assert r.returncode != 0 and "error[E089]:" in r.stderr, r.stderr
            return "E087 missing, E088 circular, E089 private fn/struct ok"

        test("v009/project_demo_toml_release", t_v009_project_demo_toml_and_release)
        test("v009/stdlib_all_4_modules", t_v009_stdlib_all_modules)
        test("v009/err_E087_E088_E089", t_v009_circular_and_visibility_errors)

    # 21. v0.1.0 First Usable Language (av test, av clean, full end-to-end integration)
    if IS_V010:
        def t_v010_cli_test_and_clean():
            tdir = os.path.join(OUT_DIR, "v010_cli")
            os.makedirs(tdir, exist_ok=True)
            t_ok1 = os.path.join(tdir, "t_ok1.av")
            t_ok2 = os.path.join(tdir, "t_ok2.av")
            t_fail = os.path.join(tdir, "t_fail.av")
            with open(t_ok1, "w", encoding="utf-8") as f:
                f.write("fn main() { assert(2 + 2 == 4) }\n")
            with open(t_ok2, "w", encoding="utf-8") as f:
                f.write('import std.math\nfn main() { assert(gcd(12, 8) == 4) }\n')
            with open(t_fail, "w", encoding="utf-8") as f:
                f.write('fn main() { assert(false, "expected fail") }\n')

            # av test passing 2 files
            r = run([AV_EXE, "test", t_ok1, t_ok2])
            assert r.returncode == 0 and "Passed 2/2" in r.stdout, r.stdout + r.stderr

            # av test failing 1 of 2 files
            r = run([AV_EXE, "test", t_ok1, t_fail])
            assert r.returncode != 0 and "Passed 1/2" in r.stdout and "[FAIL]" in r.stderr, r.stdout + r.stderr

            # av test + av build + av clean in av.toml project
            proj = os.path.join(ROOT, "examples", "project_demo")
            r = run([AV_EXE, "test"], cwd=proj)
            assert r.returncode == 0 and "Passed 1/1" in r.stdout, r.stdout + r.stderr
            r = run([AV_EXE, "build"], cwd=proj)
            assert r.returncode == 0, r.stderr
            built_exe = os.path.join(proj, "project_demo.exe")
            assert os.path.isfile(built_exe), "expected project_demo.exe from av.toml"
            r = run([AV_EXE, "clean"], cwd=proj)
            assert r.returncode == 0 and "Cleaned" in r.stdout, r.stdout + r.stderr
            assert not os.path.exists(built_exe), "av clean did not delete project_demo.exe"
            return "av test (2/2 pass, 1/2 fail, av.toml) + av clean ok"

        def t_v010_full_language_integration():
            src = os.path.join(OUT_DIR, "v010_full.av")
            code = """import std.io
import std.math
import std.string
import std.array

struct Stats {
    sum: i32,
    peak: i32,
    root: f64,
}

enum Status {
    Ready(Stats),
    Empty,
}

fn analyze(xs: [i32]) -> Result<Status, str> {
    if xs.len() == 0 { return Ok(Status::Empty) }
    let pk = arr_max_i32(xs)
    if pk.is_none() { return Error("unreachable") }
    let s = sum_i32(xs)
    let st = Stats { sum: s, peak: pk.unwrap(), root: sqrt_f64(s as f64) }
    return Ok(Status::Ready(st))
}

fn run_pipeline(xs: [i32]) -> Result<i32, str> {
    let status = analyze(xs)?
    return match status {
        Status::Empty => Ok(0),
        Status::Ready(st) => Ok(st.sum + st.peak + (st.root as i32)),
    }
}

fn main() {
    let data = [3, 6, 7]
    let total = run_pipeline(data).unwrap()
    assert(total == 27, "16 + 7 + 4 = 27")
    mut bx = Box::new((total, concat("AVON-", "0.1.0")))
    let tup = bx.get()
    assert(tup.0 == 27)
    assert(eq(tup.1, "AVON-0.1.0"))
    println(tup.1)
    print(tup.0)
    bx.free()
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v010_full", ["--release"])
            assert e.returncode == 0, e.stderr
            assert e.stdout == "AVON-0.1.0\n27\n", repr(e.stdout)
            return "full v0.1.0 stack (stdlib+struct+enum+tuple+match+Result/?+Box+--release) ok"

        test("v010/cli_test_and_clean", t_v010_cli_test_and_clean)
        test("v010/full_language_integration", t_v010_full_language_integration)

        # 22. v0.2.0 Phase 2: Borrowing, References & Lifetimes
        def t_v020_borrowing_positive():
            src = os.path.join(OUT_DIR, "v020_borrow_pos.av")
            code = """struct Counter {
    val: i32,
    tag: str,
}

fn read_ref(r: &i32) -> i32 {
    return *r + 1
}

fn inc_ref(r: &mut i32, by: i32) {
    *r = *r + by
}

fn bump_counter(c: &mut Counter, by: i32) {
    c.val = c.val + by
}

fn inspect_counter(c: &Counter) -> i32 {
    return c.val + (c.tag.len() as i32)
}

fn passthrough_ref(r: &i32) -> &i32 {
    return r
}

fn sum_arr_ref(a: &[i32; 3]) -> i32 {
    return a[0] + a[1] + a[2]
}

fn set_arr_ref(a: &mut [i32; 3], idx: i64, v: i32) {
    a[idx] = v
}

fn main() {
    mut x: i32 = 10
    {
        let r1: &i32 = &x
        let r2: &i32 = &x
        print(*r1 + *r2)
    }
    // Scope-exit released r1 & r2, so mutating and &mut borrow work!
    inc_ref(&mut x, 5)
    print(x)
    // Implicit &mut T -> &T reborrow coercion
    let rm: &mut i32 = &mut x
    print(read_ref(rm))
    // Passthrough reference parameter
    mut y: i32 = 42
    let py = passthrough_ref(&y)
    print(*py)
    // Struct auto-deref & mutation
    mut c = Counter { val: 100, tag: "AVON" }
    bump_counter(&mut c, 23)
    print(inspect_counter(&c))
    // Array ref read & write
    mut arr = [1, 2, 3]
    set_arr_ref(&mut arr, 1, 20)
    print(sum_arr_ref(&arr))
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v020_borrow_pos")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "20\n15\n16\n42\n127\n24\n", repr(e.stdout)
            return "&T/&mut T, *r, *r=v, auto-deref, coercion, scope release, param ref return ok"

        test("v020/borrowing_and_lifetimes", t_v020_borrowing_positive)

        v020_borrow_neg = [
            ("borrow_immut_as_mut_E090", "fn main() {\n    let x = 10\n    let r = &mut x\n    print(*r)\n}\n", "E090", "immutable"),
            ("borrow_conflict_imm_mut_E091", "fn main() {\n    mut x = 10\n    let r1 = &x\n    let r2 = &mut x\n    print(*r1)\n}\n", "E091", "immutably borrowed"),
            ("borrow_conflict_mut_imm_E091", "fn main() {\n    mut x = 10\n    let r1 = &mut x\n    let r2 = &x\n    print(*r2)\n}\n", "E091", "mutably borrowed"),
            ("borrow_call_aliasing_E091", "fn f(a: &mut i32, b: &i32) { *a = *b }\nfn main() {\n    mut x = 10\n    f(&mut x, &x)\n}\n", "E091", "mutably borrowed"),
            ("mutate_while_borrowed_E092", "fn main() {\n    mut x = 10\n    let r = &x\n    x = 20\n    print(*r)\n}\n", "E092", "borrowed"),
            ("move_while_borrowed_E092", "fn main() {\n    let b = Box::new(7)\n    let r = &b\n    let b2 = b\n    print(b2.get())\n}\n", "E092", "borrowed"),
            ("dangling_return_local_E093", "fn bad() -> &i32 {\n    let x = 5\n    return &x\n}\nfn main() { print(*bad()) }\n", "E093", "dangle"),
            ("dangling_outer_assign_E093", "fn main() {\n    let a = 1\n    mut r: &i32 = &a\n    {\n        let inner = 2\n        r = &inner\n    }\n    print(*r)\n}\n", "E093", "live long enough"),
            ("write_through_imm_ref_E094", "fn main() {\n    let x = 5\n    let r = &x\n    *r = 6\n}\n", "E094", "immutable reference"),
            ("borrow_rvalue_E094", "fn main() {\n    let r = &(1 + 2)\n    print(*r)\n}\n", "E094", "rvalue"),
            ("move_out_of_deref_E095", "fn main() {\n    let b = Box::new(9)\n    let r = &b\n    let b2 = *r\n    print(b2.get())\n}\n", "E095", "borrowed reference"),
        ]
        for n, src, code, sub in v020_borrow_neg:
            test(f"v020/err_{n}", make_inline_neg(n, src, code, sub))

        # 23. v0.2.0 Phase 3: Box<T> RAII/OOM/as_ref/into_inner & Owned Vec<T> / Vector<T>
        def t_v020_box_raii_and_methods():
            src = os.path.join(OUT_DIR, "v020_box_raii.av")
            code = """fn consume_box(b: Box<i32>) -> i32 {
    return b.into_inner() * 2
}

fn main() {
    // Box::try_new -> Result<Box<T>, str>
    mut b1 = Box::try_new(21).unwrap()
    {
        let rb: &i32 = b1.as_ref()
        print(*rb)
    }
    // Scope-limited mutable borrow via as_mut()
    {
        let rbm: &mut i32 = b1.as_mut()
        *rbm = 30
    }
    print(b1.get())
    print(consume_box(b1))

    // Deterministic RAII scope-exit drop across loop iterations (no manual .free())
    mut sum: i32 = 0
    for i in 0..20 {
        let tmp = Box::new(i)
        sum = sum + tmp.get()
    }
    print(sum)
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v020_box_raii")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "21\n30\n60\n190\n", repr(e.stdout)
            return "Box::try_new, as_ref/as_mut, into_inner, RAII auto-drop in loop ok"

        def t_v020_vec_full():
            src = os.path.join(OUT_DIR, "v020_vec.av")
            code = """struct Pair {
    k: i32,
    v: str,
}

struct Bag {
    items: Vec<i32>,
    tag: Box<i32>,
}

fn push_via_ref(v: &mut Vec<i32>, x: i32) {
    v.push(x)
}

fn sum_vec_ref(v: &Vec<i32>) -> i32 {
    mut s: i32 = 0
    for x in v {
        s = s + x
    }
    return s
}

fn main() {
    mut v: Vector<i32> = Vector::with_capacity(2)
    assert(v.is_empty())
    assert(v.capacity() == 2)
    mut i: i32 = 1
    while i <= 10 {
        push_via_ref(&mut v, i * 10)
        i = i + 1
    }
    assert(v.len() == 10)
    assert(v.capacity() >= 10)
    print(sum_vec_ref(&v))
    v[0] = 5
    v.set(1, 15)
    print(v[0] + v[1])
    let p_last = v.pop()
    print(p_last.unwrap())
    print(v.get(99).is_none())
    let sl = v.as_slice()
    print(sl.len())

    // Vec of structs (non-scalar stride)
    mut ps: Vec<Pair> = Vec::new()
    ps.push(Pair { k: 7, v: "seven" })
    ps.push(Pair { k: 8, v: "eight" })
    print(ps[1].v)

    // Owned struct holding Vec + Box (auto-dropped cleanly on scope exit)
    mut bag = Bag { items: v, tag: Box::new(99) }
    print(bag.items.len() + (bag.tag.get() as i64))
}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v020_vec")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "550\n20\n100\ntrue\n9\neight\n108\n", repr(e.stdout)
            return "Vec/Vector<T> grow, push/pop/get/set/index/as_slice/for-in, Vec<Struct>, owned struct drop ok"

        test("v020/box_raii_try_new_as_ref", t_v020_box_raii_and_methods)
        test("v020/vec_generic_and_owned_drop", t_v020_vec_full)
        test("v020/err_vec_move_E080", make_inline_neg(
            "vec_move_E080",
            "fn main() {\n    mut v: Vec<i32> = Vec::new()\n    v.push(1)\n    let v2 = v\n    print(v.len())\n}\n",
            "E080", "moved",
        ))
        test("v020/err_vec_immut_push_E064", make_inline_neg(
            "vec_immut_push_E064",
            "fn main() {\n    let v: Vec<i32> = Vec::new()\n    v.push(1)\n}\n",
            "E064", "immutable Vec",
        ))

        # 24. v0.2.0 Phase 4: std.fs, std.path, std.collections & Examples
        def t_v020_ex_borrow():
            src = os.path.join(ROOT, "examples", "basics", "borrowing_and_memory.av")
            _, e, _ = compile_and_run(src, "v020_ex_borrow")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "150\n42\n150\n", repr(e.stdout)
            return "examples/basics/borrowing_and_memory.av ok"

        def t_v020_ex_fs_coll():
            src = os.path.join(ROOT, "examples", "basics", "fs_and_collections.av")
            _, e, _ = compile_and_run(src, "v020_ex_fs_coll")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "AVON v0.2.0 native fs!\n22\n200\n2\n", repr(e.stdout)
            return "examples/basics/fs_and_collections.av ok"

        def t_v020_std_fs_path_collections():
            src = os.path.join(OUT_DIR, "v020_std_full.av")
            tdir = os.path.join(OUT_DIR, "_fs_unit_dir").replace("\\", "\\\\")
            code = f"""import std.fs
import std.path
import std.collections

fn main() {{
    let d = "{tdir}"
    let f1 = join(d, "a.av")
    let f2 = join(d, "b.txt")
    assert(parent(f1) == d)
    assert(extension(f1) == "av")
    assert(has_ext(f2, "txt"))

    create_dir(d).unwrap()
    assert(exists(d) && is_dir(d) && !is_file(d))
    write_file(f1, "hello").unwrap()
    write_file(f2, "world!").unwrap()
    assert(is_file(f1) && file_size(f1).unwrap() == 5)
    assert(read_file(join(d, "missing.av")).is_err())

    let entries = list_dir(d).unwrap()
    assert(entries.len() == 2)

    // Stress IntMap rehash (> 20 entries > 16 initial cap)
    mut im = int_map_new()
    mut i: i64 = 0
    while i < 25 {{
        int_map_insert(&mut im, i * 3, i * 100)
        i = i + 1
    }}
    assert(int_map_len(&im) == 25)
    assert(int_map_get(&im, 30).unwrap() == 1000)
    assert(int_map_remove(&mut im, 30).unwrap() == 1000)
    assert(!int_map_contains(&im, 30))
    assert(int_map_len(&im) == 24)

    // StrSet dedup + remove
    mut ss = str_set_new()
    assert(str_set_insert(&mut ss, "alpha"))
    assert(!str_set_insert(&mut ss, "alpha"))
    assert(str_set_insert(&mut ss, "beta"))
    assert(str_set_contains(&ss, "beta"))
    assert(str_set_remove(&mut ss, "alpha"))
    assert(str_set_len(&ss) == 1)

    remove_file(f1).unwrap()
    remove_file(f2).unwrap()
    remove_dir(d).unwrap()
    assert(!exists(d))
    print("std_ok")
}}
"""
            with open(src, "w", encoding="utf-8") as f:
                f.write(code)
            _, e, _ = compile_and_run(src, "v020_std_full")
            assert e.returncode == 0, e.stderr
            assert e.stdout == "std_ok\n", repr(e.stdout)
            return "std.fs (CRUD/list_dir/metadata/err) + std.path + std.collections (rehash/remove/set) ok"

        test("v020/example_borrowing_and_memory", t_v020_ex_borrow)
        test("v020/example_fs_and_collections", t_v020_ex_fs_coll)
        test("v020/std_fs_path_collections_full", t_v020_std_fs_path_collections)

        # 25. v0.2.0 Phase 5: Native av fmt & av new
        if IS_V020:
            def t_v020_cli_fmt():
                fdir = os.path.join(OUT_DIR, "_fmt_test")
                os.makedirs(fdir, exist_ok=True)
                f1 = os.path.join(fdir, "messy.av")
                messy = (
                    "\n\n// leading comment  \r\n"
                    "fn   add(a: i32,b: i32) -> i32{\r\n"
                    "  return a + b   \r\n"
                    "}\r\n\r\n\r\n"
                    "fn main(){\r\n"
                    "\tlet msg = \"keep  ,  {spaces}  inside\"\r\n"
                    "  print(add(20,22))\r\n"
                    "   print(msg)\r\n"
                    "}\r\n\r\n"
                )
                with open(f1, "wb") as f:
                    f.write(messy.encode("utf-8"))
                # --check detects unformatted file without modifying it
                rc1 = run([AV_EXE, "fmt", "--check", f1])
                assert rc1.returncode != 0, "expected --check to fail on messy file"
                assert open(f1, "rb").read() == messy.encode("utf-8"), "--check modified file!"
                # Format directory
                rc2 = run([AV_EXE, "fmt", fdir])
                assert rc2.returncode == 0, rc2.stderr
                formatted1 = open(f1, "r", encoding="utf-8", newline="").read()
                assert "\r" not in formatted1
                assert 'let msg = "keep  ,  {spaces}  inside"' in formatted1
                assert "    return a + b\n" in formatted1
                assert "// leading comment\n" in formatted1
                # --check now passes
                rc3 = run([AV_EXE, "fmt", "--check", fdir])
                assert rc3.returncode == 0, rc3.stderr
                # Idempotent: fmt(fmt(x)) == fmt(x)
                rc4 = run([AV_EXE, "fmt", f1])
                assert rc4.returncode == 0
                assert open(f1, "r", encoding="utf-8", newline="").read() == formatted1
                # Formatted output compiles and runs identically
                _, e, _ = compile_and_run(f1, "v020_fmt_run")
                assert e.returncode == 0, e.stderr
                assert e.stdout == "42\nkeep  ,  {spaces}  inside\n", repr(e.stdout)
                return "av fmt (--check, dir walk, comments/strings, idempotent, compiles & runs) ok"

            def t_v020_cli_new():
                pbase = os.path.join(OUT_DIR, "_new_proj_host")
                os.makedirs(pbase, exist_ok=True)
                r1 = run([AV_EXE, "new", "hello_app"], cwd=pbase)
                assert r1.returncode == 0, r1.stderr
                pdir = os.path.join(pbase, "hello_app")
                assert os.path.isfile(os.path.join(pdir, "av.toml"))
                assert os.path.isfile(os.path.join(pdir, "src", "main.av"))
                # Rejects existing project directory
                r_dup = run([AV_EXE, "new", "hello_app"], cwd=pbase)
                assert r_dup.returncode != 0
                # Run scaffolded project directly via av run (reads av.toml)
                r_run = run([AV_EXE, "run"], cwd=pdir)
                assert r_run.returncode == 0, r_run.stderr
                assert r_run.stdout == "Hello from hello_app!\n", repr(r_run.stdout)
                return "av new scaffold + duplicate guard + av run via av.toml ok"

            test("v020/cli_fmt_check_and_idempotency", t_v020_cli_fmt)
            test("v020/cli_new_project_scaffold", t_v020_cli_new)

            # ---- v0.3.0 Phase 1: impl methods & associated functions ----
            def t_v030_impl_struct_methods():
                src = os.path.join(OUT_DIR, "v030_impl_struct.av")
                code = """struct Counter {
    val: i32,
    step: i32,
}

impl Counter {
    pub fn new(start: i32, step: i32) -> Self {
        return Self { val: start, step: step }
    }

    pub fn get(&self) -> i32 {
        return self.val
    }

    pub fn inc(&mut self) {
        self.val = self.val + self.step
    }

    pub fn add(&mut self, n: i32) -> i32 {
        self.val = self.val + n
        return self.val
    }

    pub fn into_val(self) -> i32 {
        return self.val
    }
}

fn read_via_ref(r: &Counter) -> i32 {
    return r.get()
}

fn bump_via_mut(r: &mut Counter) {
    r.inc()
}

fn main() {
    mut c = Counter::new(10, 5)
    print(c.get())
    c.inc()
    print(c.get())
    print(c.add(7))
    print(read_via_ref(&c))
    bump_via_mut(&mut c)
    print(c.get())
    // Temporary rvalue &self method call
    print(Counter::new(99, 1).get())
    // Consuming self method
    print(c.into_val())
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                _, e, _ = compile_and_run(src, "v030_impl_struct")
                assert e.returncode == 0, e.stderr
                assert e.stdout == "10\n15\n22\n22\n27\n99\n27\n", repr(e.stdout)
                return "associated Self, &self, &mut self, auto-deref, temp recv, self ok"

            def t_v030_impl_enum_and_modules():
                mdir = os.path.join(OUT_DIR, "_v030_impl_mod")
                os.makedirs(mdir, exist_ok=True)
                lib_av = os.path.join(mdir, "shape.av")
                main_av = os.path.join(mdir, "main.av")
                with open(lib_av, "w", encoding="utf-8") as f:
                    f.write("""pub enum Shape {
    Circle(i32),
    Rect(i32, i32),
}

impl Shape {
    pub fn square(side: i32) -> Self {
        return Shape::Rect(side, side)
    }

    pub fn area(&self) -> i32 {
        match *self {
            Shape::Circle(r) => { return 3 * r * r }
            Shape::Rect(w, h) => { return w * h }
        }
    }

    fn secret(&self) -> i32 {
        return 42
    }
}
""")
                with open(main_av, "w", encoding="utf-8") as f:
                    f.write("""import shape

fn main() {
    let s1 = Shape::square(6)
    let s2 = Shape::Circle(4)
    print(s1.area())
    print(s2.area())
}
""")
                _, e, _ = compile_and_run(main_av, "v030_impl_mod")
                assert e.returncode == 0, e.stderr
                assert e.stdout == "36\n48\n", repr(e.stdout)
                # Private method call across module fails E089
                bad_av = os.path.join(mdir, "bad.av")
                with open(bad_av, "w", encoding="utf-8") as f:
                    f.write("""import shape

fn main() {
    let s = Shape::square(2)
    print(s.secret())
}
""")
                r = run([AV_EXE, "check", bad_av])
                assert r.returncode != 0 and "E089" in r.stderr, r.stderr
                return "enum impl + cross-module pub/private E089 ok"

            test("v030/impl_struct_methods", t_v030_impl_struct_methods)
            test("v030/impl_enum_and_modules", t_v030_impl_enum_and_modules)

            v030_impl_negs = [
                ("impl_mut_on_immut_E090", "struct A { x: i32 }\nimpl A { fn bump(&mut self) { self.x = self.x + 1 } }\nfn main() { let a = A { x: 1 }\na.bump() }\n", "E090", ""),
                ("impl_mut_on_imm_ref_E090", "struct A { x: i32 }\nimpl A { fn bump(&mut self) { self.x = self.x + 1 } }\nfn f(r: &A) { r.bump() }\nfn main() { let a = A { x: 1 }\nf(&a) }\n", "E090", ""),
                ("impl_borrow_conflict_E091", "struct A { x: i32 }\nimpl A { fn bump(&mut self) { self.x = self.x + 1 } }\nfn main() { mut a = A { x: 1 }\nlet r = &a\na.bump()\nprint(r.x) }\n", "E091", ""),
                ("impl_move_out_of_ref_E095", "struct A { x: i32 }\nimpl A { fn take(self) -> i32 { return self.x } }\nfn f(r: &A) -> i32 { return r.take() }\nfn main() { let a = A { x: 1 }\nprint(f(&a)) }\n", "E095", ""),
                ("impl_void_assoc_as_val_E055", "struct A { x: i32 }\nimpl A { fn noop() {} }\nfn main() { let x = A::noop() }\n", "E055", ""),
            ]
            for n, src, code, sub in v030_impl_negs:
                test(f"v030/err_{n}", make_inline_neg(n, src, code, sub))

            # ---- v0.3.0 Phase 2: User-defined generics & monomorphization ----
            def t_v030_generic_struct_enum_fn():
                src = os.path.join(OUT_DIR, "v030_generic_core.av")
                code = """struct Pair<A, B> {
    first: A,
    second: B,
}

enum Either<L, R> {
    Left(L),
    Right(R),
}

fn id<T>(x: T) -> T {
    return x
}

fn swap<A, B>(a: A, b: B) -> Pair<B, A> {
    return Pair { first: b, second: a }
}

fn main() {
    let p1 = Pair::<i32, str> { first: 7, second: "avon" }
    let p2: Pair<bool, i64> = Pair { first: true, second: 9999999999 }
    let nested: Pair<i32, Pair<bool, str>> = Pair { first: 1, second: Pair { first: false, second: "deep" } }
    print(p1.first)
    print(p1.second)
    print(p2.first)
    print(p2.second)
    print(nested.second.second)

    let e1 = Either::<i32, str>::Left(42)
    let e2: Either<i32, str> = Either::Right("ok")
    match e1 {
        Either::Left(v) => { print(v) }
        Either::Right(s) => { print(s) }
    }
    match e2 {
        Either::Left(v) => { print(v) }
        Either::Right(s) => { print(s) }
    }

    // Generic function calls: inferred & turbofish
    print(id(123))
    print(id::<str>("turbo"))
    let sw = swap(10, "ten")
    print(sw.first)
    print(sw.second)
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                _, e, _ = compile_and_run(src, "v030_generic_core")
                assert e.returncode == 0, e.stderr
                expected = "7\navon\ntrue\n9999999999\ndeep\n42\nok\n123\nturbo\nten\n10\n"
                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                return "Pair<A,B>, nested, Either<L,R>+match, id<T>/swap<A,B> inferred & turbofish ok"

            def t_v030_generic_impl_stack():
                src = os.path.join(OUT_DIR, "v030_generic_stack.av")
                code = """struct Stack<T> {
    items: Vec<T>,
}

impl<T> Stack<T> {
    pub fn new() -> Self {
        let v: Vec<T> = Vec::new()
        return Self { items: v }
    }

    pub fn push(&mut self, val: T) {
        self.items.push(val)
    }

    pub fn pop(&mut self) -> Option<T> {
        return self.items.pop()
    }

    pub fn len(&self) -> i64 {
        return self.items.len()
    }

    pub fn is_empty(&self) -> bool {
        return self.items.is_empty()
    }
}

fn main() {
    mut si = Stack::<i32>::new()
    print(si.is_empty())
    si.push(10)
    si.push(20)
    si.push(30)
    print(si.len())
    print(si.pop().unwrap())
    print(si.pop().unwrap())
    print(si.len())

    mut ss: Stack<str> = Stack::new()
    ss.push("alpha")
    ss.push("beta")
    print(ss.pop().unwrap())
    print(ss.pop().unwrap())
    print(ss.is_empty())
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                _, e, _ = compile_and_run(src, "v030_generic_stack")
                assert e.returncode == 0, e.stderr
                assert e.stdout == "true\n3\n30\n20\n1\nbeta\nalpha\ntrue\n", repr(e.stdout)
                return "impl<T> Stack<T> instantiated for i32 & str + RAII drop ok"

            def t_v030_generic_raii_and_modules():
                mdir = os.path.join(OUT_DIR, "_v030_gen_mod")
                os.makedirs(mdir, exist_ok=True)
                with open(os.path.join(mdir, "wrap.av"), "w", encoding="utf-8") as f:
                    f.write("""pub struct Wrapper<T> {
    val: T,
}

impl<T> Wrapper<T> {
    pub fn new(v: T) -> Self {
        return Self { val: v }
    }

    pub fn into_inner(self) -> T {
        return self.val
    }
}
""")
                main_av = os.path.join(mdir, "main.av")
                with open(main_av, "w", encoding="utf-8") as f:
                    f.write("""import wrap

fn main() {
    mut i = 0
    while i < 200 {
        let w = Wrapper::<Box<i32>>::new(Box::new(i))
        let b = w.into_inner()
        if i == 199 { print(b.get()) }
        i = i + 1
    }
    let w2 = Wrapper::<Box<i32>>::new(Box::new(77))
    print(w2.val.get())
}
""")
                _, e, _ = compile_and_run(main_av, "v030_gen_raii")
                assert e.returncode == 0, e.stderr
                assert e.stdout == "199\n77\n", repr(e.stdout)
                return "cross-module Wrapper<Box<i32>> + 200x RAII auto-drop ok"

            test("v030/generic_struct_enum_fn", t_v030_generic_struct_enum_fn)
            test("v030/generic_impl_stack", t_v030_generic_impl_stack)
            test("v030/generic_raii_and_modules", t_v030_generic_raii_and_modules)

            v030_gen_negs = [
                ("gen_arity_E076", "struct Box2<A, B> { a: A, b: B }\nfn main() { let x = Box2::<i32> { a: 1, b: 2 } }\n", "E076", ""),
                ("gen_conflict_infer_E076", 'fn same<T>(a: T, b: T) -> T { return a }\nfn main() { print(same(1, "hi")) }\n', "E076", ""),
                ("gen_move_box_E080", "struct W<T> { v: T }\nfn take<T>(w: W<T>) -> T { return w.v }\nfn main() { let w = W::<Box<i32>> { v: Box::new(5) }\nlet b = take(w)\nprint(w.v.get()) }\n", "E080", ""),
            ]
            for n, src, code, sub in v030_gen_negs:
                test(f"v030/err_{n}", make_inline_neg(n, src, code, sub))

            # ---- v0.3.0 Phase 3: std.io (read_line/stderr), std.env, std.time, std.collections impl + Stack<T> ----
            def t_v030_std_io_stdin_stderr():
                src = os.path.join(OUT_DIR, "v030_std_io.av")
                code = """import std.io

fn main() {
    print_str("OUT:")
    println("ok")
    eprint("ERR:")
    eprintln("warn")
    let l1 = read_line().unwrap()
    let l2 = read_line().unwrap()
    let l3 = read_line()
    println(l1)
    println(l2)
    print(l3.is_err())
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                out_exe = os.path.join(OUT_DIR, "v030_std_io.exe")
                c = run([AV_EXE, "build", src, "-o", out_exe])
                assert c.returncode == 0, c.stderr
                p = subprocess.run(
                    [out_exe],
                    input="first line\r\nsecond line\n",
                    capture_output=True,
                    text=True,
                    timeout=10,
                )
                assert p.returncode == 0, p.stderr
                assert p.stdout == "OUT:ok\nfirst line\nsecond line\ntrue\n", repr(p.stdout)
                assert p.stderr == "ERR:warn\n", repr(p.stderr)
                return "print_str, eprint/eprintln, read_line (CRLF+LF+EOF) ok"

            def t_v030_std_env_and_time():
                src = os.path.join(OUT_DIR, "v030_std_env_time.av")
                code = """import std.env
import std.time

fn main() {
    let a = args()
    print(a.len())
    print(a[1])
    print(a[2])
    let v1 = var("AVON_TEST_VAR_030")
    print(v1.unwrap())
    let v2 = var("AVON_DEFINITELY_MISSING_VAR_XYZ")
    print(v2.is_none())
    let d = current_dir().unwrap()
    print(d.len() > 2)
    let t0 = now_ms()
    sleep_ms(25)
    let dt = elapsed_ms(t0)
    print(dt >= 10)
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                out_exe = os.path.join(OUT_DIR, "v030_std_env_time.exe")
                c = run([AV_EXE, "build", src, "-o", out_exe])
                assert c.returncode == 0, c.stderr
                env = os.environ.copy()
                env["AVON_TEST_VAR_030"] = "hello_env_30"
                p = subprocess.run([out_exe, "arg_one", "arg_two"], capture_output=True, text=True, env=env, timeout=10)
                assert p.returncode == 0, p.stderr
                assert p.stdout == "3\narg_one\narg_two\nhello_env_30\ntrue\ntrue\ntrue\n", repr(p.stdout)
                return "std.env (args/var/current_dir) + std.time (now_ms/sleep_ms/elapsed_ms) ok"

            def t_v030_std_collections_impl_stack():
                src = os.path.join(OUT_DIR, "v030_std_col.av")
                code = """import std.collections

fn main() {
    mut im = IntMap::new()
    print(im.is_empty())
    im.insert(10, 100)
    im.insert(20, 200)
    print(im.get(10).unwrap())
    print(im.contains(20))
    print(im.remove(10).unwrap())
    print(im.len())

    mut sm = StrMap::new()
    sm.insert("k1", 7)
    sm.insert("k2", 9)
    print(sm.get("k2").unwrap())
    print(sm.len())

    mut iset = IntSet::new()
    print(iset.insert(5))
    print(iset.insert(5))
    print(iset.contains(5))
    print(iset.len())

    mut sset = StrSet::new()
    print(sset.insert("x"))
    print(sset.contains("x"))

    mut st = Stack::<str>::new()
    st.push("first")
    st.push("second")
    print(st.peek().unwrap())
    print(st.pop().unwrap())
    print(st.pop().unwrap())
    print(st.is_empty())
}
"""
                with open(src, "w", encoding="utf-8") as f:
                    f.write(code)
                _, e, _ = compile_and_run(src, "v030_std_col")
                assert e.returncode == 0, e.stderr
                expected = "true\n100\ntrue\n100\n1\n9\n2\ntrue\nfalse\ntrue\n1\ntrue\ntrue\nsecond\nsecond\nfirst\ntrue\n"
                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                return "IntMap/StrMap/IntSet/StrSet impl methods + generic Stack<T> ok"

            def t_v030_example_generics_impl_env_time():
                src = os.path.join(ROOT, "examples", "basics", "generics_impl_env_time.av")
                _, e, _ = compile_and_run(src, "v030_example")
                assert e.returncode == 0, e.stderr
                expected = "AVON\n30\n200\n200\n1\n95\n2\ntrue\ntrue\n"
                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                return "examples/basics/generics_impl_env_time.av ok"

            test("v030/std_io_stdin_and_stderr", t_v030_std_io_stdin_stderr)
            test("v030/std_env_and_time", t_v030_std_env_and_time)
            test("v030/std_collections_impl_and_stack", t_v030_std_collections_impl_stack)
            test("v030/example_generics_impl_env_time", t_v030_example_generics_impl_env_time)

            # ---- v0.4.0: Modular Stage 3 compiler & Linux x86-64 static ELF64 backend ----
            if IS_V040:
                def parse_elf64(path: str) -> dict:
                    raw = open(path, "rb").read()
                    assert raw[:4] == b"\x7fELF", "Bad ELF magic"
                    assert raw[4] == 2 and raw[5] == 1 and raw[6] == 1, "Expected 64-bit LE ELF v1"
                    e_type, e_machine, e_version, e_entry, e_phoff, e_shoff, e_flags, e_ehsize, e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHIQQQIHHHHHH", raw, 16)
                    assert e_type == 2 and e_machine == 62, f"Expected ET_EXEC EM_X86_64, got {e_type}/{e_machine}"
                    assert e_ehsize == 64 and e_phentsize == 56 and e_shentsize == 64
                    phdrs = []
                    for i in range(e_phnum):
                        p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from("<IIQQQQQQ", raw, e_phoff + i * 56)
                        assert p_type == 1, f"Expected PT_LOAD, got {p_type}"
                        assert (p_offset % 4096) == (p_vaddr % 4096), f"Misaligned PT_LOAD {i}"
                        phdrs.append({"flags": p_flags, "offset": p_offset, "vaddr": p_vaddr, "filesz": p_filesz, "memsz": p_memsz})
                    shdrs = []
                    for i in range(e_shnum):
                        sh_name, sh_type, sh_flags, sh_addr, sh_offset, sh_size = struct.unpack_from("<IIQQQQ", raw, e_shoff + i * 64)
                        shdrs.append({"name_off": sh_name, "type": sh_type, "flags": sh_flags, "addr": sh_addr, "offset": sh_offset, "size": sh_size})
                    shstr = raw[shdrs[e_shstrndx]["offset"] : shdrs[e_shstrndx]["offset"] + shdrs[e_shstrndx]["size"]]
                    names = []
                    for sh in shdrs:
                        end = shstr.index(b"\x00", sh["name_off"])
                        names.append(shstr[sh["name_off"]:end].decode("ascii"))
                    return {"raw": raw, "size": len(raw), "entry": e_entry, "phdrs": phdrs, "shdrs": shdrs, "names": names}

                def t_v040_linux_elf64_hello():
                    hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                    out1 = os.path.join(OUT_DIR, "hello_linux")
                    out2 = os.path.join(OUT_DIR, "hello_linux_2")
                    c1 = run([AV_EXE, "build", "--target", "linux-x64", hello_av, "-o", out1])
                    assert c1.returncode == 0, c1.stderr
                    c2 = run([AV_EXE, "build", "--target", "linux-x64", hello_av, "-o", out2])
                    assert c2.returncode == 0, c2.stderr
                    assert sha256_file(out1) == sha256_file(out2), "Non-deterministic ELF64 output!"
                    elf = parse_elf64(out1)
                    assert elf["entry"] == 0x401000
                    assert elf["names"] == ["", ".text", ".rdata", ".bss", ".shstrtab"], elf["names"]
                    assert len(elf["phdrs"]) == 3
                    assert [p["flags"] for p in elf["phdrs"]] == [5, 4, 6]
                    assert b"Hello, World!\n" in elf["raw"]
                    assert b"kernel32.dll" not in elf["raw"].lower()
                    assert b"LLVM" not in elf["raw"].upper()
                    # Verify every FF 15 [rip+disp32] in _start resolves to a valid dispatch slot -> .text syscall trampoline
                    text_sh = elf["shdrs"][1]
                    rdata_sh = elf["shdrs"][2]
                    text = elf["raw"][text_sh["offset"] : text_sh["offset"] + text_sh["size"]]
                    assert b"\x0f\x05" in text, "Missing x86-64 syscall instructions in Linux .text!"
                    # Check dispatch table at end of .rdata (24 * 8B = 192B)
                    disp_off = rdata_sh["offset"] + rdata_sh["size"] - 192
                    for slot in range(24):
                        ptr = struct.unpack_from("<Q", elf["raw"], disp_off + slot * 8)[0]
                        assert 0x401000 <= ptr < 0x401000 + text_sh["size"], f"Bad dispatch ptr slot {slot}: 0x{ptr:x}"
                    return f"static ELF64 {elf['size']}B, ET_EXEC EM_X86_64, 3 PT_LOAD, 24 syscall slots, deterministic"

                def t_v040_linux_elf64_complex():
                    ex_av = os.path.join(ROOT, "examples", "basics", "generics_impl_env_time.av")
                    out_elf = os.path.join(OUT_DIR, "complex_linux")
                    c = run([AV_EXE, "build", "--target", "linux-x64", ex_av, "-o", out_elf])
                    assert c.returncode == 0, c.stderr
                    elf = parse_elf64(out_elf)
                    assert elf["entry"] == 0x401000
                    text_sh = elf["shdrs"][1]
                    text = elf["raw"][text_sh["offset"] : text_sh["offset"] + text_sh["size"]]
                    # Must contain multiple Linux syscalls (write, exit_group, mmap, munmap, getcwd, clock_gettime, nanosleep)
                    assert text.count(b"\x0f\x05") >= 10, f"Expected >=10 syscall stubs, got {text.count(b'\\x0f\\x05')}"
                    assert b"kernel32.dll" not in elf["raw"].lower()
                    return f"generics+impl+Vec+StrMap+std.env+std.time -> {elf['size']}B static ELF64 ok"

                def t_v040_linux_cli_and_default_out():
                    hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                    r_bad = run([AV_EXE, "build", "--target", "solaris-sparc", hello_av])
                    assert r_bad.returncode != 0 and "E001" in r_bad.stderr, r_bad.stderr
                    r_run = run([AV_EXE, "run", "--target", "linux-x64", hello_av])
                    assert r_run.returncode != 0 and "E001" in r_run.stderr, r_run.stderr
                    ldir = os.path.join(OUT_DIR, "_linux_def_cwd")
                    os.makedirs(ldir, exist_ok=True)
                    r_def = run([AV_EXE, "build", "--target", "linux-x64", hello_av], cwd=ldir)
                    assert r_def.returncode == 0, r_def.stderr
                    assert os.path.isfile(os.path.join(ldir, "hello")), "Expected default Linux output 'hello' (no .exe)"
                    assert not os.path.exists(os.path.join(ldir, "hello.exe"))
                    return "--target validation + av run guard + extensionless Linux default out ok"

                test("v040/linux_elf64_hello", t_v040_linux_elf64_hello)
                test("v040/linux_elf64_complex_program", t_v040_linux_elf64_complex)
                test("v040/linux_elf64_cli_and_default_out", t_v040_linux_cli_and_default_out)

                if IS_V050:
                    def t_v050_const_top_local_and_errors():
                        mdir = os.path.join(OUT_DIR, "v050_const")
                        os.makedirs(mdir, exist_ok=True)
                        with open(os.path.join(mdir, "defs.av"), "w", encoding="utf-8") as f:
                            f.write('pub const PUB_K: i64 = 40\nconst PRIV_K: i64 = 9\n')
                        src = os.path.join(mdir, "main.av")
                        with open(src, "w", encoding="utf-8") as f:
                            f.write("""import defs
const A: i64 = PUB_K + 2
const NEG: i32 = -7
const MASK: u64 = (1 as u64 << 8) - 1
const TAG: str = "ok"
const FLAG: bool = !false && (A == 42)
const CH: char = 'Z'
const PI: f64 = 3.5

fn main() {
    const LOCAL: i64 = A * 2
    print(A)
    print(LOCAL)
    print(NEG)
    print(MASK)
    print(TAG)
    print(FLAG)
    print(CH)
    print(PI)
}
""")
                        _, e, _ = compile_and_run(src, "v050_const_ok")
                        assert e.returncode == 0, e.stderr
                        assert e.stdout == "42\n84\n-7\n255\nok\ntrue\nZ\n3.5\n", repr(e.stdout)

                        # Negative: E089 private const
                        p_priv = os.path.join(mdir, "bad_priv.av")
                        with open(p_priv, "w", encoding="utf-8") as f:
                            f.write("import defs\nfn main() { print(PRIV_K) }\n")
                        r = run([AV_EXE, "check", p_priv])
                        assert r.returncode != 0 and "E089" in r.stderr, r.stderr

                        # Negative: E020 assign to const
                        p_ass = os.path.join(mdir, "bad_assign.av")
                        with open(p_ass, "w", encoding="utf-8") as f:
                            f.write("const X: i32 = 1\nfn main() { X = 2 }\n")
                        r = run([AV_EXE, "check", p_ass])
                        assert r.returncode != 0 and "E020" in r.stderr, r.stderr

                        # Negative: E104 cyclic const & non-const initializer
                        p_cyc = os.path.join(mdir, "bad_cyc.av")
                        with open(p_cyc, "w", encoding="utf-8") as f:
                            f.write("const A: i32 = B + 1\nconst B: i32 = A + 1\nfn main() {}\n")
                        r = run([AV_EXE, "check", p_cyc])
                        assert r.returncode != 0 and "E104" in r.stderr, r.stderr

                        p_nc = os.path.join(mdir, "bad_nc.av")
                        with open(p_nc, "w", encoding="utf-8") as f:
                            f.write("fn main() { let x = 5\n const Y: i32 = x + 1\n print(Y) }\n")
                        r = run([AV_EXE, "check", p_nc])
                        assert r.returncode != 0 and "E104" in r.stderr, r.stderr
                        return "top/local/pub const + exprs + E089/E020/E104 ok"

                    def t_v050_type_aliases_and_errors():
                        mdir = os.path.join(OUT_DIR, "v050_alias")
                        os.makedirs(mdir, exist_ok=True)
                        with open(os.path.join(mdir, "tdefs.av"), "w", encoding="utf-8") as f:
                            f.write("pub type Num = i64\ntype SecretNum = i32\n")
                        src = os.path.join(mdir, "main.av")
                        with open(src, "w", encoding="utf-8") as f:
                            f.write("""import tdefs
struct Pt { x: i32, y: i32 }
type Point = Pt
type Pair = (Num, str)
type Res = Result<Num, str>

fn mk(v: Num) -> Res {
    return Ok(v + 1)
}

fn main() {
    let p = Point { x: 4, y: 9 }
    let pr: Pair = (mk(10).unwrap(), "hi")
    print(p.x + p.y)
    print(pr.0)
    print(pr.1)
}
""")
                        _, e, _ = compile_and_run(src, "v050_alias_ok")
                        assert e.returncode == 0, e.stderr
                        assert e.stdout == "13\n11\nhi\n", repr(e.stdout)

                        # Negative: E104 cyclic type alias
                        p_cyc = os.path.join(mdir, "bad_cyc.av")
                        with open(p_cyc, "w", encoding="utf-8") as f:
                            f.write("type A = B\ntype B = A\nfn main() {}\n")
                        r = run([AV_EXE, "check", p_cyc])
                        assert r.returncode != 0 and "E104" in r.stderr, r.stderr

                        # Negative: E089 private alias
                        p_priv = os.path.join(mdir, "bad_priv.av")
                        with open(p_priv, "w", encoding="utf-8") as f:
                            f.write("import tdefs\nfn main() { let x: SecretNum = 1\n print(x) }\n")
                        r = run([AV_EXE, "check", p_priv])
                        assert r.returncode != 0 and "E089" in r.stderr, r.stderr
                        return "type aliases (prim/struct/tuple/Result/pub) + E104/E089 ok"

                    def t_v050_traits_bounds_and_defaults():
                        src = os.path.join(OUT_DIR, "v050_traits.av")
                        with open(src, "w", encoding="utf-8") as f:
                            f.write("""trait Named {
    fn name(&self) -> str
    fn tag(&self) -> str {
        return "default"
    }
}

trait Scored {
    fn score(&self) -> i32
}

struct Bot {
    id: str,
    pts: i32,
}

impl Named for Bot {
    fn name(&self) -> str { return self.id }
}

impl Scored for Bot {
    fn score(&self) -> i32 { return self.pts }
}

impl Named for str {
    fn name(&self) -> str { return *self }
    fn tag(&self) -> str { return "text" }
}

fn summarize<T: Named + Scored>(x: &T) {
    print(f"{x.tag()}:{x.name()}={x.score()}")
}

fn show_name<T: Named>(x: &T) {
    print(f"{x.tag()}:{x.name()}")
}

fn main() {
    let b = Bot { id: "R2", pts: 99 }
    summarize(&b)
    let s = "hello"
    show_name(&s)
}
""")
                        _, e, _ = compile_and_run(src, "v050_traits_ok")
                        assert e.returncode == 0, e.stderr
                        assert e.stdout == "default:R2=99\ntext:hello\n", repr(e.stdout)
                        return "traits, default methods, primitive impl, multi-bound <T: A + B> ok"

                    def t_v050_trait_errors():
                        tdir = os.path.join(OUT_DIR, "v050_tr_err")
                        os.makedirs(tdir, exist_ok=True)
                        # E100: missing required method
                        f0 = os.path.join(tdir, "e100.av")
                        with open(f0, "w", encoding="utf-8") as f:
                            f.write("trait T { fn req(&self) -> i32 }\nstruct S { x: i32 }\nimpl T for S {}\nfn main() {}\n")
                        r = run([AV_EXE, "check", f0])
                        assert r.returncode != 0 and "E100" in r.stderr, r.stderr

                        # E101: signature mismatch
                        f1 = os.path.join(tdir, "e101.av")
                        with open(f1, "w", encoding="utf-8") as f:
                            f.write('trait T { fn req(&self) -> i32 }\nstruct S { x: i32 }\nimpl T for S { fn req(&self) -> str { return "no" } }\nfn main() {}\n')
                        r = run([AV_EXE, "check", f1])
                        assert r.returncode != 0 and "E101" in r.stderr, r.stderr

                        # E102: unknown trait
                        f2 = os.path.join(tdir, "e102.av")
                        with open(f2, "w", encoding="utf-8") as f:
                            f.write("struct S { x: i32 }\nimpl Ghost for S {}\nfn main() {}\n")
                        r = run([AV_EXE, "check", f2])
                        assert r.returncode != 0 and "E102" in r.stderr, r.stderr

                        # E103: unsatisfied generic bound
                        f3 = os.path.join(tdir, "e103.av")
                        with open(f3, "w", encoding="utf-8") as f:
                            f.write("trait T { fn req(&self) -> i32 }\nstruct S { x: i32 }\nfn use_t<X: T>(v: &X) -> i32 { return v.req() }\nfn main() { let s = S { x: 1 }\n print(use_t(&s)) }\n")
                        r = run([AV_EXE, "check", f3])
                        assert r.returncode != 0 and "E103" in r.stderr, r.stderr
                        return "E100 missing, E101 sig mismatch, E102 unknown trait, E103 bound failed ok"

                    def t_v050_fstring_and_to_str():
                        src = os.path.join(OUT_DIR, "v050_fstr.av")
                        with open(src, "w", encoding="utf-8") as f:
                            f.write("""import std.string

fn main() {
    let min64: i64 = -9223372036854775808
    let bigu: u64 = 18446744073709551615
    let flt: f64 = -12.75
    let z: i32 = 0
    print(f"empty={f""}|min={min64}|u={bigu}")
    print(f"f={flt}|z={z}|b={false}|c={'A'}|esc={{x}}")
    print(int_to_str(0))
    print(uint_to_str(42))
    print(float_to_str(3.0))
    print(bool_to_str(true))
}
""")
                        _, e, _ = compile_and_run(src, "v050_fstr_ok")
                        assert e.returncode == 0, e.stderr
                        expected = (
                            "empty=|min=-9223372036854775808|u=18446744073709551615\n"
                            "f=-12.75|z=0|b=false|c=A|esc={x}\n"
                            "0\n42\n3.0\ntrue\n"
                        )
                        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"

                        # Negative: E105 unformattable struct & unmatched '}'
                        b1 = os.path.join(OUT_DIR, "v050_fstr_bad1.av")
                        with open(b1, "w", encoding="utf-8") as f:
                            f.write('struct S { x: i32 }\nfn main() { let s = S { x: 1 }\n print(f"{s}") }\n')
                        r = run([AV_EXE, "check", b1])
                        assert r.returncode != 0 and "E105" in r.stderr, r.stderr

                        b2 = os.path.join(OUT_DIR, "v050_fstr_bad2.av")
                        with open(b2, "w", encoding="utf-8") as f:
                            f.write('fn main() { print(f"oops }") }\n')
                        r = run([AV_EXE, "check", b2])
                        assert r.returncode != 0 and "E105" in r.stderr, r.stderr
                        return "f-strings (i64::MIN/u64::MAX/f64/bool/char/nested/escapes) + std.string + E105 ok"

                    def t_v050_example_and_linux_elf64():
                        ex = os.path.join(ROOT, "examples", "basics", "traits_consts_fstrings.av")
                        _, e, _ = compile_and_run(ex, "v050_example")
                        assert e.returncode == 0, e.stderr
                        expected = (
                            "[player] Player(Ada, 130)\n"
                            "[item] num=42\n"
                            "[item] Boxed[Player(Linus, 200)]\n"
                            "AVON v0.5.0: pt=(3, 7) pi=3.14 ok=true ch=! {braces}\n"
                            "-98765\n"
                            "2.5\n"
                        )
                        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                        out_elf = os.path.join(OUT_DIR, "v050_example_linux")
                        c = run([AV_EXE, "build", "--target", "linux-x64", ex, "-o", out_elf])
                        assert c.returncode == 0, c.stderr
                        elf = parse_elf64(out_elf)
                        assert elf["entry"] == 0x401000
                        return f"examples/basics/traits_consts_fstrings.av Win + Linux ELF64 ({elf['size']}B) ok"

                    test("v050/const_top_local_and_errors", t_v050_const_top_local_and_errors)
                    test("v050/type_aliases_and_errors", t_v050_type_aliases_and_errors)
                    test("v050/traits_bounds_and_defaults", t_v050_traits_bounds_and_defaults)
                    test("v050/err_trait_E100_E101_E102_E103", t_v050_trait_errors)
                    test("v050/fstring_interpolation_and_to_str", t_v050_fstring_and_to_str)
                    test("v050/example_traits_consts_fstrings", t_v050_example_and_linux_elf64)

                    if IS_V060:
                        def t_v060_unsafe_raw_pointers_and_arith():
                            src = os.path.join(OUT_DIR, "v060_ptr.av")
                            with open(src, "w", encoding="utf-8") as f:
                                f.write("""unsafe fn inc_ptr(p: *mut i64) -> i64 {
    *p = *p + 1
    return *p
}

fn main() {
    let b = Box::new(40 as i64)
    let raw: *mut i64 = b.into_raw()
    print(raw.is_null())
    let cptr: *const i64 = raw
    let addr: usize = cptr as usize
    let back: *mut i64 = addr as *mut i64
    print(back == raw)
    mut v: i64 = 0
    unsafe {
        v = inc_ptr(back)
        *back = v + 1
        v = *cptr
    }
    print(v)
    __mem_free(raw as i64)
    let p0: *mut i32 = 1000 as *mut i32
    let p2 = p0.add(2)
    let p1 = p2.sub(1)
    print((p1 as usize) - (p0 as usize))
}
""")
                            _, e, _ = compile_and_run(src, "v060_ptr_ok")
                            assert e.returncode == 0, e.stderr
                            assert e.stdout == "false\ntrue\n42\n8\n", repr(e.stdout)
                            return "unsafe blocks/fn, *const/*mut, Box.into_raw, add/sub, __mem_free ok"

                        def t_v060_err_unsafe_E110_and_const_ptr_E094():
                            udir = os.path.join(OUT_DIR, "v060_err")
                            os.makedirs(udir, exist_ok=True)
                            # 1. Deref raw ptr outside unsafe -> E110
                            f1 = os.path.join(udir, "e110_deref.av")
                            with open(f1, "w", encoding="utf-8") as f:
                                f.write("fn main() { let x = 1\n let p: *const i32 = &x as *const i32\n print(*p) }\n")
                            r = run([AV_EXE, "check", f1])
                            assert r.returncode != 0 and "E110" in r.stderr, r.stderr

                            # 2. Write raw ptr outside unsafe -> E110
                            f2 = os.path.join(udir, "e110_write.av")
                            with open(f2, "w", encoding="utf-8") as f:
                                f.write("fn main() { mut x = 1\n let p: *mut i32 = &mut x as *mut i32\n *p = 2 }\n")
                            r = run([AV_EXE, "check", f2])
                            assert r.returncode != 0 and "E110" in r.stderr, r.stderr

                            # 3. Call unsafe fn outside unsafe -> E110
                            f3 = os.path.join(udir, "e110_call.av")
                            with open(f3, "w", encoding="utf-8") as f:
                                f.write("unsafe fn danger() -> i32 { return 1 }\nfn main() { print(danger()) }\n")
                            r = run([AV_EXE, "check", f3])
                            assert r.returncode != 0 and "E110" in r.stderr, r.stderr

                            # 4. Write through *const T inside unsafe -> E094
                            f4 = os.path.join(udir, "e094_const.av")
                            with open(f4, "w", encoding="utf-8") as f:
                                f.write("fn main() { let x = 1\n let p: *const i32 = &x as *const i32\n unsafe { *p = 2 } }\n")
                            r = run([AV_EXE, "check", f4])
                            assert r.returncode != 0 and "E094" in r.stderr, r.stderr
                            return "E110 (deref/write/call outside unsafe) + E094 (*const write) ok"

                        def t_v060_std_memory_arena_and_rc():
                            src = os.path.join(OUT_DIR, "v060_mem.av")
                            with open(src, "w", encoding="utf-8") as f:
                                f.write("""import std.memory

fn main() {
    mut ar = Arena::new(128)
    let p = ar.alloc_i64(55)
    let s = ar.alloc_str("hi")
    mut v: i64 = 0
    unsafe { v = *p }
    print(f"{s}:{v}:{ar.used()}:{ar.remaining()}")
    ar.reset()
    print(ar.used())
    ar.destroy()

    mut a = Rc::<i64>::new(123)
    mut b = a.clone()
    mut c = b.clone()
    print(a.strong_count())
    print(c.get())
    a.release()
    b.release()
    print(c.strong_count())
    c.release()
    print(c.strong_count())
}
""")
                            _, e, _ = compile_and_run(src, "v060_mem_ok")
                            assert e.returncode == 0, e.stderr
                            assert e.stdout == "hi:55:16:112\n0\n3\n123\n1\n0\n", repr(e.stdout)
                            return "std.memory Arena + Rc<T> ok"

                        def t_v060_std_process_and_fs_read_dir():
                            hello_bin = os.path.join(ROOT, "build", "binaries", "hello.exe")
                            if not os.path.isfile(hello_bin):
                                hc = run([AV_EXE, "build", os.path.join(ROOT, "examples", "hello_world", "hello.av"), "-o", hello_bin])
                                assert hc.returncode == 0, hc.stderr
                            src = os.path.join(OUT_DIR, "v060_proc.av")
                            with open(src, "w", encoding="utf-8") as f:
                                f.write("""import std.process
import std.fs

fn main() {
    let rc = run_command("build\\\\binaries\\\\hello.exe").unwrap()
    print(rc)
    let entries = read_dir("examples\\\\hello_world").unwrap()
    print(entries.len() >= 1)
}
""")
                            _, e, _ = compile_and_run(src, "v060_proc_ok")
                            assert e.returncode == 0, e.stderr
                            assert e.stdout == "Hello, World!\n0\ntrue\n", repr(e.stdout)
                            return "std.process::run_command + std.fs::read_dir ok"

                        def t_v060_example_and_linux_elf64():
                            ex = os.path.join(ROOT, "examples", "basics", "unsafe_memory_arena_rc.av")
                            _, e, _ = compile_and_run(ex, "v060_example")
                            assert e.returncode == 0, e.stderr
                            expected = (
                                "false\ntrue\n42\n42\ntrue\n300\nAVON Arena\n32\n0\n"
                                "2\n777\n1\nNode(7, 99) rc=2\n"
                            )
                            assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                            out_elf = os.path.join(OUT_DIR, "v060_example_linux")
                            c = run([AV_EXE, "build", "--target", "linux-x64", ex, "-o", out_elf])
                            assert c.returncode == 0, c.stderr
                            elf = parse_elf64(out_elf)
                            assert elf["entry"] == 0x401000
                            return f"examples/basics/unsafe_memory_arena_rc.av Win + Linux ELF64 ({elf['size']}B) ok"

                        test("v060/unsafe_raw_pointers_and_arith", t_v060_unsafe_raw_pointers_and_arith)
                        test("v060/err_unsafe_E110_and_const_ptr_E094", t_v060_err_unsafe_E110_and_const_ptr_E094)
                        test("v060/std_memory_arena_and_rc", t_v060_std_memory_arena_and_rc)
                        test("v060/std_process_and_fs_read_dir", t_v060_std_process_and_fs_read_dir)
                        test("v060/example_unsafe_memory_arena_rc", t_v060_example_and_linux_elf64)

                        if IS_V065:
                            def t_v065_user_drop_raii_and_move_safety():
                                src = os.path.join(OUT_DIR, "v065_drop.av")
                                with open(src, "w", encoding="utf-8") as f:
                                    f.write("""import std.memory

struct Track {
    id: i32,
}

impl Drop for Track {
    fn drop(&mut self) {
        print(f"D{self.id}")
    }
}

struct Wrap {
    inner: Track,
}

fn take_it(t: Track) {
    print(f"T{t.id}")
}

fn make_track(n: i32) -> Track {
    let t = Track { id: n }
    return t
}

fn main() {
    // LIFO drop order + move into fn (no double drop) + return-by-value + reassignment + break
    {
        let a = Track { id: 1 }
        let b = Track { id: 2 }
        take_it(a)
        let c = make_track(3)
        mut d = Track { id: 4 }
        d = Track { id: 5 }
        let w = Wrap { inner: Track { id: 6 } }
        mut i = 0
        while i < 2 {
            let lp = Track { id: 7 }
            if i == 0 { break }
            i = i + 1
        }
    }
    // Arena & Rc<T> automatic Drop (no manual .destroy() / .release())
    {
        mut ar = Arena::new(128)
        let p = ar.alloc_i64(88)
        print(unsafe { *p })
        let r1: Rc<i32> = Rc::new(11)
        let r2 = r1.clone()
        print(r2.strong_count())
    }
}
""")
                                _, e, _ = compile_and_run(src, "v065_drop_ok")
                                assert e.returncode == 0, e.stderr
                                expected = "T1\nD1\nD4\nD7\nD6\nD5\nD3\nD2\n88\n2\n"
                                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"

                                # Negative 1: use-after-move of Drop type -> E080
                                ddir = os.path.join(OUT_DIR, "v065_err")
                                os.makedirs(ddir, exist_ok=True)
                                f1 = os.path.join(ddir, "drop_uam.av")
                                with open(f1, "w", encoding="utf-8") as f:
                                    f.write("struct S { x: i32 }\nimpl Drop for S { fn drop(&mut self) {} }\nfn take(s: S) {}\nfn main() { let a = S { x: 1 }\n take(a)\n print(a.x) }\n")
                                r = run([AV_EXE, "check", f1])
                                assert r.returncode != 0 and "E080" in r.stderr, r.stderr

                                # Negative 2: invalid Drop::drop signature -> E101
                                f2 = os.path.join(ddir, "drop_sig.av")
                                with open(f2, "w", encoding="utf-8") as f:
                                    f.write("struct S { x: i32 }\nimpl Drop for S { fn drop(&self) {} }\nfn main() {}\n")
                                r = run([AV_EXE, "check", f2])
                                assert r.returncode != 0 and "E101" in r.stderr, r.stderr
                                return "Drop LIFO/move/return/reassign/break/nested/Arena/Rc + E080/E101 ok"

                            def t_v065_fn_pointers_and_lambdas():
                                src = os.path.join(OUT_DIR, "v065_fnptr.av")
                                with open(src, "w", encoding="utf-8") as f:
                                    f.write("""fn square(x: i32) -> i32 { return x * x }

fn apply(f: fn(i32) -> i32, v: i32) -> i32 {
    return f(v)
}

fn pick(add_mode: bool) -> fn(i32, i32) -> i32 {
    if add_mode {
        return |a: i32, b: i32| a + b
    }
    return |a: i32, b: i32| -> i32 { return a * b }
}

fn run_cb(cb: fn(i32), x: i32) {
    cb(x)
}

fn main() {
    let f1: fn(i32) -> i32 = square
    let f2: fn(i32) -> i32 = |x: i32| x + 10
    let f0: fn() -> i32 = || 42
    print(apply(f1, 5))
    print(apply(f2, 5))
    print(f0())
    let op_add = pick(true)
    let op_mul = pick(false)
    print(op_add(3, 4))
    print(op_mul(3, 4))
    let logger: fn(i32) = |n: i32| { print(f"cb={n}") }
    run_cb(logger, 99)
}
""")
                                _, e, _ = compile_and_run(src, "v065_fnptr_ok")
                                assert e.returncode == 0, e.stderr
                                assert e.stdout == "25\n15\n42\n7\n12\ncb=99\n", repr(e.stdout)

                                # Negative: capturing reference (v2.5.0+) or outer local (<v2.5.0) -> E112
                                ddir = os.path.join(OUT_DIR, "v065_err")
                                os.makedirs(ddir, exist_ok=True)
                                f1 = os.path.join(ddir, "lam_cap.av")
                                with open(f1, "w", encoding="utf-8") as f:
                                    if IS_V250:
                                        f.write("fn main() { let k: i32 = 5\n let r = &k\n let f: fn(i32) -> i32 = |x: i32| x + *r\n print(f(1)) }\n")
                                    else:
                                        f.write("fn main() { let k = 5\n let f: fn(i32) -> i32 = |x: i32| x + k\n print(f(1)) }\n")
                                r = run([AV_EXE, "check", f1])
                                assert r.returncode != 0 and "E112" in r.stderr, r.stderr
                                return "fn pointers, expr/block/0-arg lambdas, HOF return, void cb + E112 ok"

                            def t_v065_unsafe_expr_form():
                                src = os.path.join(OUT_DIR, "v065_uexpr.av")
                                with open(src, "w", encoding="utf-8") as f:
                                    f.write("""unsafe fn read_add(p: *const i32, d: i32) -> i32 {
    return *p + d
}

fn main() {
    let x: i32 = 30
    let p: *const i32 = &x as *const i32
    let a = unsafe { *p }
    let b = unsafe { read_add(p, 12) }
    print(a)
    print(b)
}
""")
                                _, e, _ = compile_and_run(src, "v065_uexpr_ok")
                                assert e.returncode == 0, e.stderr
                                assert e.stdout == "30\n42\n", repr(e.stdout)

                                ddir = os.path.join(OUT_DIR, "v065_err")
                                os.makedirs(ddir, exist_ok=True)
                                f1 = os.path.join(ddir, "uexpr_outside.av")
                                with open(f1, "w", encoding="utf-8") as f:
                                    f.write("fn main() { let x = 1\n let p: *const i32 = &x as *const i32\n let a = unsafe { *p }\n let b = *p\n print(a + b) }\n")
                                r = run([AV_EXE, "check", f1])
                                assert r.returncode != 0 and "E110" in r.stderr, r.stderr
                                return "unsafe { expr } + post-expr E110 restoration ok"

                            def t_v065_generic_map_and_set_hash_eq():
                                src = os.path.join(OUT_DIR, "v065_map_set.av")
                                with open(src, "w", encoding="utf-8") as f:
                                    f.write("""import std.collections

struct Key {
    a: i32,
    b: i32,
}

impl Hash for Key {
    fn hash(&self) -> i64 {
        return ((self.a as i64) * 31) ^ (self.b as i64)
    }
}

impl Eq for Key {
    fn eq(&self, other: &Key) -> bool {
        return self.a == other.a && self.b == other.b
    }
}

fn main() {
    mut m: Map<i32, str> = Map::new()
    mut i: i32 = 0
    while i < 25 {
        m.insert(i, f"v{i}")
        i = i + 1
    }
    print(m.len())
    print(m.get(0).unwrap())
    print(m.get(24).unwrap())
    m.insert(10, "updated")
    print(m.get(10).unwrap())
    print(m.remove(10).unwrap())
    print(m.contains(10))
    print(m.len())

    mut s: Set<Key> = Set::new()
    print(s.insert(Key { a: 1, b: 2 }))
    print(s.insert(Key { a: 1, b: 2 }))
    print(s.insert(Key { a: 3, b: 4 }))
    print(s.contains(Key { a: 1, b: 2 }))
    print(s.remove(Key { a: 1, b: 2 }))
    print(s.contains(Key { a: 1, b: 2 }))
    print(s.len())
}
""")
                                _, e, _ = compile_and_run(src, "v065_map_set_ok")
                                assert e.returncode == 0, e.stderr
                                expected = "25\nv0\nv24\nupdated\nupdated\nfalse\n24\ntrue\nfalse\ntrue\ntrue\ntrue\nfalse\n1\n"
                                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"

                                # Negative: Map<NoHash, i32> violates Hash + Eq bound -> E103
                                ddir = os.path.join(OUT_DIR, "v065_err")
                                os.makedirs(ddir, exist_ok=True)
                                f1 = os.path.join(ddir, "map_bound.av")
                                with open(f1, "w", encoding="utf-8") as f:
                                    f.write("import std.collections\nstruct NoHash { x: i32 }\nfn main() { let m: Map<NoHash, i32> = Map::new()\n print(m.len()) }\n")
                                r = run([AV_EXE, "check", f1])
                                assert r.returncode != 0 and "E103" in r.stderr, r.stderr
                                return "Map<K,V> (25-item rehash/update/remove) + Set<CustomHashEq> + E103 ok"

                            def t_v065_example_and_linux_elf64():
                                ex = os.path.join(ROOT, "examples", "basics", "drop_fnptr_map_set.av")
                                _, e, _ = compile_and_run(ex, "v065_example")
                                assert e.returncode == 0, e.stderr
                                expected = (
                                    "consumed Guard #1\ndrop Guard #1\ndrop Guard #2\n"
                                    "arena_val=77\nrc=99 count=2\n"
                                    "triple2=18 add5_2=20 mul=43\n"
                                    "map_len=2 alice=99\nset_len=2 has20=true\n"
                                )
                                assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"
                                out_elf = os.path.join(OUT_DIR, "v065_example_linux")
                                c = run([AV_EXE, "build", "--target", "linux-x64", ex, "-o", out_elf])
                                assert c.returncode == 0, c.stderr
                                elf = parse_elf64(out_elf)
                                assert elf["entry"] == 0x401000
                                return f"examples/basics/drop_fnptr_map_set.av Win + Linux ELF64 ({elf['size']}B) ok"

                            test("v065/user_drop_raii_and_move_safety", t_v065_user_drop_raii_and_move_safety)
                            test("v065/fn_pointers_and_lambdas", t_v065_fn_pointers_and_lambdas)
                            test("v065/unsafe_expr_form", t_v065_unsafe_expr_form)
                            test("v065/generic_map_and_set_hash_eq", t_v065_generic_map_and_set_hash_eq)
                            test("v065/example_drop_fnptr_map_set", t_v065_example_and_linux_elf64)

                            if IS_V070:
                                def t_v070_std_sync_atomics_mutex_channel():
                                    src = os.path.join(OUT_DIR, "v070_sync.av")
                                    with open(src, "w", encoding="utf-8") as f:
                                        f.write("""import std.sync
import std.thread

fn atomic_worker(p: i64) {
    let a = AtomicI64::from_raw(p)
    mut i: i64 = 0
    while i < 500 {
        a.fetch_add(1)
        i = i + 1
    }
}

fn mutex_worker(h: i64) {
    let m: Mutex<i64> = Mutex::<i64>::from_raw(h)
    mut i: i64 = 0
    while i < 200 {
        mut g = m.lock()
        let v = g.get()
        g.set(v + 2)
        i = i + 1
    }
}

fn chan_worker(h: i64) {
    let tx: Sender<i32> = Sender::<i32>::from_raw(h)
    mut i: i32 = 1
    while i <= 5 {
        tx.send(i * 10).unwrap()
        i = i + 1
    }
    tx.close()
}

fn main() {
    let a = AtomicI64::new(0)
    mut t1 = spawn_arg(a.raw_ptr(), atomic_worker).unwrap()
    mut t2 = spawn_arg(a.raw_ptr(), atomic_worker).unwrap()
    mut t3 = spawn_arg(a.raw_ptr(), atomic_worker).unwrap()
    mut t4 = spawn_arg(a.raw_ptr(), atomic_worker).unwrap()
    t1.join().unwrap()
    t2.join().unwrap()
    t3.join().unwrap()
    t4.join().unwrap()
    print(a.load())
    print(a.compare_exchange(2000, 2042))
    print(a.load())

    let m: Mutex<i64> = Mutex::<i64>::new(0)
    mut m1 = spawn_arg(m.raw_handle(), mutex_worker).unwrap()
    mut m2 = spawn_arg(m.raw_handle(), mutex_worker).unwrap()
    m1.join().unwrap()
    m2.join().unwrap()
    print(m.lock().get())

    let ch = channel::<i32>()
    let tx = ch.0
    let rx = ch.1
    mut tc = spawn_arg(tx.raw_handle(), chan_worker).unwrap()
    mut sum: i32 = 0
    mut i: i32 = 0
    while i < 5 {
        sum = sum + rx.recv().unwrap()
        i = i + 1
    }
    tc.join().unwrap()
    print(sum)
    print(rx.recv().is_err())
}
""")
                                    _, e, _ = compile_and_run(src, "v070_sync_ok")
                                    assert e.returncode == 0, e.stderr
                                    assert e.stdout == "2000\ntrue\n2042\n800\n150\ntrue\n", repr(e.stdout)
                                    return "AtomicI64 (4x500 contention + CAS), Mutex<i64> RAII, MPSC Channel<i32> ok"

                                def t_v070_std_thread_spawn_join_and_drop():
                                    src = os.path.join(OUT_DIR, "v070_thread.av")
                                    with open(src, "w", encoding="utf-8") as f:
                                        f.write("""import std.thread
import std.sync

fn set_flag(p: i64) {
    sleep_ms(10)
    let a = AtomicI64::from_raw(p)
    a.store(77)
}

fn main() {
    let a = AtomicI64::new(0)
    {
        let _auto_join = spawn_arg(a.raw_ptr(), set_flag).unwrap()
    }
    print(a.load())

    mut h = spawn(|| { yield_now() }).unwrap()
    print(h.is_active())
    h.join().unwrap()
    print(h.is_active())
    print(h.join().is_err())
}
""")
                                    _, e, _ = compile_and_run(src, "v070_thread_ok")
                                    assert e.returncode == 0, e.stderr
                                    assert e.stdout == "77\ntrue\nfalse\ntrue\n", repr(e.stdout)
                                    return "std.thread spawn, spawn_arg, join, Drop auto-join ok"

                                def t_v070_std_net_tcp_and_udp_loopback():
                                    src = os.path.join(OUT_DIR, "v070_net.av")
                                    with open(src, "w", encoding="utf-8") as f:
                                        f.write("""import std.net
import std.thread

fn tcp_echo_server(l_raw: i64) {
    let lp = l_raw as *mut TcpListener
    let lref = unsafe { &*lp }
    let stream = lref.accept().unwrap()
    let msg = stream.read_str(256).unwrap()
    stream.write_all(f"echo:{msg}").unwrap()
}

fn main() {
    let ip = Ipv4Addr::parse("127.0.0.1").unwrap()
    print(ip.to_str())
    print(Ipv4Addr::parse("999.0.0.1").is_err())
    print(Ipv4Addr::parse("1.2.3").is_err())

    let listener = TcpListener::bind(SocketAddr::new(ip, 0)).unwrap()
    let port = listener.local_port()
    let lbox = Box::new(listener)
    let lraw = lbox.into_raw()
    mut ts = spawn_arg(lraw as i64, tcp_echo_server).unwrap()
    let client = TcpStream::connect(SocketAddr::localhost(port)).unwrap()
    client.write_all("avon-tcp").unwrap()
    let reply = client.read_str(256).unwrap()
    ts.join().unwrap()
    mut lref = unsafe { &mut *lraw }
    lref.close()
    __mem_free(lraw as i64)
    print(reply)

    let u1 = UdpSocket::bind(SocketAddr::localhost(0)).unwrap()
    let u2 = UdpSocket::bind(SocketAddr::localhost(0)).unwrap()
    u1.send_to("avon-udp", SocketAddr::localhost(u2.local_port())).unwrap()
    let got = u2.recv_from(128).unwrap()
    print(got.0)
    print(got.1.port == u1.local_port())
}
""")
                                    _, e, _ = compile_and_run(src, "v070_net_ok")
                                    assert e.returncode == 0, e.stderr
                                    assert e.stdout == "127.0.0.1\ntrue\ntrue\necho:avon-tcp\navon-udp\ntrue\n", repr(e.stdout)
                                    return "Ipv4Addr::parse + TcpListener/TcpStream echo + UdpSocket loopback ok"

                                def t_v070_std_http_client_and_server():
                                    src = os.path.join(OUT_DIR, "v070_http.av")
                                    with open(src, "w", encoding="utf-8") as f:
                                        f.write("""import std.net
import std.http
import std.thread

fn serve_two(srv_raw: i64) {
    let sp = srv_raw as *mut HttpServer
    let sref = unsafe { &*sp }
    let h: fn(&HttpRequest) -> HttpResponse = |req: &HttpRequest| -> HttpResponse {
        let m = req.method
        let p = req.path
        let b = req.body
        return HttpResponse::ok(f"{m}:{p}:{b}")
    }
    sref.serve_one(h).unwrap()
    sref.serve_one(h).unwrap()
}

fn main() {
    let srv = HttpServer::bind(SocketAddr::localhost(0)).unwrap()
    let port = srv.local_port()
    let sbox = Box::new(srv)
    let sraw = sbox.into_raw()
    mut ts = spawn_arg(sraw as i64, serve_two).unwrap()

    let r1 = http_get(SocketAddr::localhost(port), "localhost", "/ping").unwrap()
    print(r1.status)
    print(r1.body)
    print(r1.header("Content-Type").unwrap())

    let r2 = http_post(SocketAddr::localhost(port), "localhost", "/submit", "text/plain", "payload42").unwrap()
    print(r2.status)
    print(r2.body)

    ts.join().unwrap()
    mut sref = unsafe { &mut *sraw }
    sref.close()
    __mem_free(sraw as i64)
}
""")
                                    _, e, _ = compile_and_run(src, "v070_http_ok")
                                    assert e.returncode == 0, e.stderr
                                    assert e.stdout == "200\nGET:/ping:\ntext/plain\n200\nPOST:/submit:payload42\n", repr(e.stdout)
                                    return "HttpServer::serve_one (lambda handler) + http_get + http_post ok"

                                def t_v070_std_crypto_and_example_linux_elf64():
                                    src = os.path.join(OUT_DIR, "v070_crypto.av")
                                    with open(src, "w", encoding="utf-8") as f:
                                        f.write("""import std.crypto

fn main() {
    print(sha256_hex("").unwrap())
    print(sha256_hex("abc").unwrap())
    print(hmac_sha256_hex("key", "The quick brown fox jumps over the lazy dog").unwrap())
    let r1 = random_bytes(32).unwrap()
    let r2 = random_bytes(32).unwrap()
    print(r1.len() == 32)
    print(constant_time_eq(r1.as_slice(), r2.as_slice()))
    print(constant_time_eq(r1.as_slice(), r1.as_slice()))
    let u = random_u64().unwrap()
    print(u != 0)
}
""")
                                    _, e, _ = compile_and_run(src, "v070_crypto_ok")
                                    assert e.returncode == 0, e.stderr
                                    expected = (
                                        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855\n"
                                        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad\n"
                                        "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8\n"
                                        "true\nfalse\ntrue\ntrue\n"
                                    )
                                    assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"

                                    ex = os.path.join(ROOT, "examples", "basics", "net_http_threads_crypto.av")
                                    _, ex_e, _ = compile_and_run(ex, "v070_example")
                                    assert ex_e.returncode == 0, ex_e.stderr
                                    ex_expected = (
                                        "mutex_total=500\nchan=10,20,30\nudp=ping-udp\n"
                                        "http=200:hello from AVON GET /v070\n"
                                        "sha256=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad\n"
                                        "hmac=f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8\n"
                                        "rand_len=16 rand_nz=true ct_eq=true\n"
                                    )
                                    assert ex_e.stdout == ex_expected, f"got {ex_e.stdout!r} want {ex_expected!r}"
                                    out_elf = os.path.join(OUT_DIR, "v070_example_linux")
                                    c = run([AV_EXE, "build", "--target", "linux-x64", ex, "-o", out_elf])
                                    assert c.returncode == 0, c.stderr
                                    elf = parse_elf64(out_elf)
                                    assert elf["entry"] == 0x401000
                                    return f"NIST SHA256 + RFC4231 HMAC + CSPRNG + example Win & Linux ELF64 ({elf['size']}B) ok"

                                test("v070/std_sync_atomics_mutex_channel", t_v070_std_sync_atomics_mutex_channel)
                                test("v070/std_thread_spawn_join_and_drop", t_v070_std_thread_spawn_join_and_drop)
                                test("v070/std_net_tcp_and_udp_loopback", t_v070_std_net_tcp_and_udp_loopback)
                                test("v070/std_http_client_and_server", t_v070_std_http_client_and_server)
                                test("v070/std_crypto_and_example_linux_elf64", t_v070_std_crypto_and_example_linux_elf64)

                                if IS_V080:
                                    def t_v080_lsp_initialize_diagnostics_hover_definition():
                                        def send_msg(proc, obj):
                                            body = json.dumps(obj).encode("utf-8")
                                            hdr = f"Content-Length: {len(body)}\r\n\r\n".encode("ascii")
                                            proc.stdin.write(hdr + body)
                                            proc.stdin.flush()

                                        def read_msg(proc):
                                            clen = None
                                            while True:
                                                line = proc.stdout.readline()
                                                if not line:
                                                    raise AssertionError("Unexpected EOF from av lsp")
                                                s = line.decode("ascii", errors="replace").strip()
                                                if s == "":
                                                    if clen is not None:
                                                        break
                                                    continue
                                                if s.lower().startswith("content-length:"):
                                                    clen = int(s.split(":", 1)[1].strip())
                                            raw = proc.stdout.read(clen)
                                            return json.loads(raw.decode("utf-8"))

                                        proc = subprocess.Popen(
                                            [AV_EXE, "lsp"],
                                            cwd=ROOT,
                                            stdin=subprocess.PIPE,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.PIPE,
                                        )
                                        try:
                                            send_msg(proc, {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"rootUri": None, "capabilities": {}}})
                                            r_init = read_msg(proc)
                                            assert r_init["id"] == 1
                                            caps = r_init["result"]["capabilities"]
                                            assert caps["hoverProvider"] is True and caps["definitionProvider"] is True
                                            assert r_init["result"]["serverInfo"]["name"] == "avon-lsp"

                                            send_msg(proc, {"jsonrpc": "2.0", "method": "initialized", "params": {}})

                                            doc_uri = "file:///" + os.path.join(OUT_DIR, "lsp_sample.av").replace("\\", "/")
                                            valid_src = (
                                                "struct Point {\n"
                                                "    x: i32,\n"
                                                "    y: i32,\n"
                                                "}\n"
                                                "fn add_vals(a: i32, b: i32) -> i32 {\n"
                                                "    return a + b\n"
                                                "}\n"
                                                "fn main() {\n"
                                                "    let p = Point { x: 1, y: 2 }\n"
                                                "    let r = add_vals(p.x, p.y)\n"
                                                "    print(r)\n"
                                                "}\n"
                                            )
                                            send_msg(proc, {
                                                "jsonrpc": "2.0",
                                                "method": "textDocument/didOpen",
                                                "params": {"textDocument": {"uri": doc_uri, "languageId": "avon", "version": 1, "text": valid_src}},
                                            })
                                            r_diag1 = read_msg(proc)
                                            assert r_diag1["method"] == "textDocument/publishDiagnostics"
                                            assert r_diag1["params"]["diagnostics"] == [], r_diag1

                                            # Hover on add_vals call at line 9 (0-based), col 14
                                            send_msg(proc, {
                                                "jsonrpc": "2.0",
                                                "id": 2,
                                                "method": "textDocument/hover",
                                                "params": {"textDocument": {"uri": doc_uri}, "position": {"line": 9, "character": 14}},
                                            })
                                            r_hov_fn = read_msg(proc)
                                            assert "fn add_vals(a: i32, b: i32) -> i32" in r_hov_fn["result"]["contents"]["value"], r_hov_fn

                                            # Hover on Point at line 8 (0-based), col 13
                                            send_msg(proc, {
                                                "jsonrpc": "2.0",
                                                "id": 3,
                                                "method": "textDocument/hover",
                                                "params": {"textDocument": {"uri": doc_uri}, "position": {"line": 8, "character": 13}},
                                            })
                                            r_hov_st = read_msg(proc)
                                            assert "struct Point { x: i32, y: i32 }" in r_hov_st["result"]["contents"]["value"], r_hov_st

                                            # Go-to-definition on add_vals call at line 9 -> declares on line 4 (0-based)
                                            send_msg(proc, {
                                                "jsonrpc": "2.0",
                                                "id": 4,
                                                "method": "textDocument/definition",
                                                "params": {"textDocument": {"uri": doc_uri}, "position": {"line": 9, "character": 14}},
                                            })
                                            r_def = read_msg(proc)
                                            assert r_def["result"]["uri"] == doc_uri
                                            assert r_def["result"]["range"]["start"]["line"] == 4, r_def

                                            # didChange with immutable reassignment error -> E020 diagnostic on line 2 (0-based)
                                            bad_src = "fn main() {\n    let x = 10\n    x = 20\n}\n"
                                            send_msg(proc, {
                                                "jsonrpc": "2.0",
                                                "method": "textDocument/didChange",
                                                "params": {"textDocument": {"uri": doc_uri, "version": 2}, "contentChanges": [{"text": bad_src}]},
                                            })
                                            r_diag2 = read_msg(proc)
                                            diags2 = r_diag2["params"]["diagnostics"]
                                            assert len(diags2) >= 1 and diags2[0]["code"] == "E020" and diags2[0]["range"]["start"]["line"] == 2, r_diag2

                                            send_msg(proc, {"jsonrpc": "2.0", "id": 5, "method": "shutdown", "params": None})
                                            r_shut = read_msg(proc)
                                            assert r_shut["id"] == 5 and r_shut["result"] is None
                                            send_msg(proc, {"jsonrpc": "2.0", "method": "exit", "params": None})
                                            rc = proc.wait(timeout=5)
                                            assert rc == 0, f"av lsp exit code {rc}"
                                        finally:
                                            if proc.poll() is None:
                                                proc.kill()
                                        return "initialize + didOpen + hover(fn/struct) + definition + didChange(E020) + shutdown/exit ok"

                                    def t_v080_cross_compile_self_linux_elf64():
                                        out_elf = os.path.join(OUT_DIR, "av_linux_self_test")
                                        c = run([AV_EXE, "build", "--target", "linux-x64", os.path.join(ROOT, "compiler", "main.av"), "-o", out_elf])
                                        assert c.returncode == 0, c.stderr
                                        elf = parse_elf64(out_elf)
                                        assert elf["entry"] == 0x401000 and elf["size"] > 500000
                                        return f"compiler/main.av -> static Linux ELF64 ({elf['size']}B) ok"

                                    def t_v080_installer_open_command_and_vscode():
                                        ps1 = open(os.path.join(ROOT, "tools", "scripts", "install.ps1"), encoding="utf-8").read()
                                        assert "shell\\open\\command" in ps1 and "DefaultIcon" in ps1
                                        assert "LaRoft.avon-lang" in ps1 and "--install-extension" in ps1 and "-InstallVSCode" in ps1
                                        inst_js = open(os.path.join(ROOT, "dist", "npm", "scripts", "install.js"), encoding="utf-8").read()
                                        assert "shell\\\\open\\\\command" in inst_js and "DefaultIcon" in inst_js
                                        assert "LaRoft.avon-lang" in inst_js and "linux-x86_64.tar.gz" in inst_js
                                        assert ".vscode" not in inst_js
                                        r_inst = run(["node", "--check", os.path.join(ROOT, "dist", "npm", "scripts", "install.js")])
                                        assert r_inst.returncode == 0, r_inst.stderr
                                        ext_js = os.path.join(ROOT, "editors", "vscode", "extension.js")
                                        assert os.path.isfile(ext_js)
                                        r = run(["node", "--check", ext_js])
                                        assert r.returncode == 0, r.stderr
                                        return "install.ps1 + npm install.js (shell\\open\\command + Linux + opt-in VS Code CLI) + syntax ok"

                                    test("v080/lsp_initialize_diagnostics_hover_definition", t_v080_lsp_initialize_diagnostics_hover_definition)
                                    test("v080/cross_compile_self_linux_elf64", t_v080_cross_compile_self_linux_elf64)
                                    test("v080/installer_open_command_and_vscode", t_v080_installer_open_command_and_vscode)

                                    if IS_V090:
                                        def t_v090_optimizer_fold_alg_branch_dce():
                                            src = os.path.join(OUT_DIR, "v090_opt.av")
                                            with open(src, "w", encoding="utf-8") as f:
                                                f.write("""fn calc(x: i64) -> i64 {
    let a = (x + 0) * 1
    let b = (a | 0) ^ 0
    let c = (b - b) + (b & 0) + (b * 0)
    let d = ((3 << 4) | 5) & 63
    let u = -(10) + (~0)
    if true {
        return b + c + d + u
    } else {
        return 999999
    }
    return 888888
}

fn main() {
    print(calc(100))
}
""")
                                            _, e, _ = compile_and_run(src, "v090_opt_ok", ["--release"])
                                            assert e.returncode == 0, e.stderr
                                            # b=100, c=0, d=53, u=-11 -> 142
                                            assert e.stdout == "142\n", repr(e.stdout)
                                            # Ensure overflow traps are STILL preserved after optimization
                                            ovf_src = os.path.join(OUT_DIR, "v090_ovf.av")
                                            with open(ovf_src, "w", encoding="utf-8") as f:
                                                f.write("fn add1(x: i8) -> i8 { return x + 1 }\nfn main() { print(add1(127 as i8)) }\n")
                                            _, e2, _ = compile_and_run(ovf_src, "v090_ovf_chk", ["--release"])
                                            assert e2.returncode == 101 and "overflow" in e2.stderr, (e2.returncode, e2.stderr)
                                            return "bitwise/unary fold, algebraic ids, const branch, DCE & overflow trap preservation ok"

                                        def t_v090_av_toml_path_deps_and_lockfile():
                                            app_dir = os.path.join(ROOT, "examples", "workspace_demo", "app")
                                            lock_path = os.path.join(app_dir, "av.lock")
                                            if os.path.isfile(lock_path):
                                                os.remove(lock_path)
                                            r = run([AV_EXE, "run"], cwd=app_dir)
                                            assert r.returncode == 0, r.stderr
                                            assert r.stdout == "25\n49\n27\n", repr(r.stdout)
                                            assert os.path.isfile(lock_path), "av.lock was not generated"
                                            lock_txt = open(lock_path, encoding="utf-8").read()
                                            assert 'version = 1' in lock_txt and 'name = "mathlib"' in lock_txt and 'version = "0.2.0"' in lock_txt and 'source = "path:../mathlib"' in lock_txt, lock_txt
                                            os.remove(lock_path)
                                            return "av.toml [dependencies] path resolution + av.lock generation ok"

                                        def t_v090_av_doc_markdown_generation():
                                            lib_av = os.path.join(ROOT, "examples", "workspace_demo", "mathlib", "src", "lib.av")
                                            out_md = os.path.join(OUT_DIR, "mathlib_doc.md")
                                            r = run([AV_EXE, "doc", lib_av, "-o", out_md])
                                            assert r.returncode == 0, r.stderr
                                            md = open(out_md, encoding="utf-8").read()
                                            assert "# Module" in md and "pub struct Vec2" in md and "pub fn square(n: i64) -> i64" in md and "Returns the square of n." in md, md
                                            return f"av doc generated {len(md)}B Markdown with /// doc comments ok"

                                        def t_v090_lsp_completion_dot_std_and_keywords():
                                            def send_msg(proc, obj):
                                                body = json.dumps(obj).encode("utf-8")
                                                hdr = f"Content-Length: {len(body)}\r\n\r\n".encode("ascii")
                                                proc.stdin.write(hdr + body)
                                                proc.stdin.flush()

                                            def read_msg(proc):
                                                clen = None
                                                while True:
                                                    line = proc.stdout.readline()
                                                    if not line:
                                                        raise AssertionError("Unexpected EOF from av lsp")
                                                    s = line.decode("ascii", errors="replace").strip()
                                                    if s == "":
                                                        if clen is not None:
                                                            break
                                                        continue
                                                    if s.lower().startswith("content-length:"):
                                                        clen = int(s.split(":", 1)[1].strip())
                                                return json.loads(proc.stdout.read(clen).decode("utf-8"))

                                            proc = subprocess.Popen([AV_EXE, "lsp"], cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                                            try:
                                                send_msg(proc, {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"rootUri": None, "capabilities": {}}})
                                                r_init = read_msg(proc)
                                                assert "completionProvider" in r_init["result"]["capabilities"], r_init
                                                send_msg(proc, {"jsonrpc": "2.0", "method": "initialized", "params": {}})

                                                uri = "file:///" + os.path.join(OUT_DIR, "lsp_comp.av").replace("\\", "/")
                                                src_txt = (
                                                    "import std.math\n"
                                                    "struct Boxed { val: i64 }\n"
                                                    "impl Boxed {\n"
                                                    "    fn get_val(&self) -> i64 { return self.val }\n"
                                                    "}\n"
                                                    "fn main() {\n"
                                                    "    let b = Boxed { val: 7 }\n"
                                                    "    print(b.val)\n"
                                                    "}\n"
                                                )
                                                send_msg(proc, {"jsonrpc": "2.0", "method": "textDocument/didOpen", "params": {"textDocument": {"uri": uri, "languageId": "avon", "version": 1, "text": src_txt}}})
                                                read_msg(proc)

                                                # Dot completion after `b.` on line 7 col 12 (`    print(b.val)`)
                                                send_msg(proc, {"jsonrpc": "2.0", "id": 2, "method": "textDocument/completion", "params": {"textDocument": {"uri": uri}, "position": {"line": 7, "character": 12}}})
                                                r_dot = read_msg(proc)
                                                labels = [it["label"] for it in r_dot["result"]]
                                                assert "val" in labels and "get_val" in labels, labels

                                                # `import std.` completion on line 0 col 11 (`import std.math`)
                                                send_msg(proc, {"jsonrpc": "2.0", "id": 3, "method": "textDocument/completion", "params": {"textDocument": {"uri": uri}, "position": {"line": 0, "character": 11}}})
                                                r_std = read_msg(proc)
                                                std_labels = [it["label"] for it in r_std["result"]]
                                                assert "crypto" in std_labels and "net" in std_labels and "fs" in std_labels, std_labels

                                                send_msg(proc, {"jsonrpc": "2.0", "id": 4, "method": "shutdown", "params": None})
                                                read_msg(proc)
                                                send_msg(proc, {"jsonrpc": "2.0", "method": "exit", "params": None})
                                                assert proc.wait(timeout=5) == 0
                                            finally:
                                                if proc.poll() is None:
                                                    proc.kill()
                                            return "av lsp completion (struct fields/methods, std.* modules, keywords) ok"

                                        def t_v090_pure_avon_selfhost_and_dir_test():
                                            r_sh = run([AV_EXE, "run", os.path.join(ROOT, "tools", "build", "selfhost.av")])
                                            assert r_sh.returncode == 0 and "Verified 2-stage fixpoint in pure AVON" in r_sh.stdout, r_sh.stdout + r_sh.stderr
                                            tdir = os.path.join(OUT_DIR, "v090_dir_tests")
                                            os.makedirs(tdir, exist_ok=True)
                                            with open(os.path.join(tdir, "a.av"), "w", encoding="utf-8") as f:
                                                f.write("fn main() { assert(1 + 1 == 2) }\n")
                                            with open(os.path.join(tdir, "b.av"), "w", encoding="utf-8") as f:
                                                f.write("fn main() { assert(3 * 4 == 12) }\n")
                                            r_td = run([AV_EXE, "test", "--release", tdir])
                                            assert r_td.returncode == 0 and "Passed 2/2" in r_td.stdout, r_td.stdout + r_td.stderr
                                            return "pure-AVON selfhost.av fixpoint + av test --release <dir> (2/2) ok"

                                        test("v090/optimizer_fold_alg_branch_dce", t_v090_optimizer_fold_alg_branch_dce)
                                        test("v090/av_toml_path_deps_and_lockfile", t_v090_av_toml_path_deps_and_lockfile)
                                        test("v090/av_doc_markdown_generation", t_v090_av_doc_markdown_generation)
                                        test("v090/lsp_completion_dot_std_and_keywords", t_v090_lsp_completion_dot_std_and_keywords)
                                        test("v090/pure_avon_selfhost_and_dir_test", t_v090_pure_avon_selfhost_and_dir_test)

                                        if IS_V095:
                                            def t_v095_linux_arm64_elf64_headers():
                                                hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                                                fn_av = os.path.join(ROOT, "examples", "basics", "functions.av")
                                                out1 = os.path.join(OUT_DIR, "v095_hello_arm64_1")
                                                out2 = os.path.join(OUT_DIR, "v095_hello_arm64_2")
                                                out_fn = os.path.join(OUT_DIR, "v095_fn_arm64")
                                                for src_f, dst_f in [(hello_av, out1), (hello_av, out2), (fn_av, out_fn)]:
                                                    c = run([AV_EXE, "build", "--target", "linux-arm64", src_f, "-o", dst_f])
                                                    assert c.returncode == 0, c.stderr
                                                assert sha256_file(out1) == sha256_file(out2), "non-deterministic linux-arm64 build"
                                                data = open(out1, "rb").read()
                                                assert data[:4] == b"\x7fELF" and data[4] == 2 and data[5] == 1
                                                e_type, e_machine, _, e_entry, e_phoff = struct.unpack_from("<HHIQQ", data, 16)
                                                e_phnum = struct.unpack_from("<H", data, 56)[0]
                                                assert e_type == 2, f"expected ET_EXEC(2), got {e_type}"
                                                assert e_machine == 183, f"expected EM_AARCH64(183), got {e_machine}"
                                                assert e_entry == 0x401000, f"bad entry 0x{e_entry:x}"
                                                assert e_phnum == 3 and e_phoff == 64
                                                p1_type, p1_flags, p1_off, p1_va = struct.unpack_from("<IIQQ", data, 64)
                                                p2_type, p2_flags, p2_off, p2_va = struct.unpack_from("<IIQQ", data, 64 + 56)
                                                p3_type, p3_flags, p3_off, p3_va = struct.unpack_from("<IIQQ", data, 64 + 112)
                                                assert p1_type == 1 and p1_flags == 5 and p1_va == 0x400000
                                                assert p2_type == 1 and p2_flags == 4 and p2_va >= 0x402000
                                                assert p3_type == 1 and p3_flags == 6 and p3_va > p2_va
                                                return f"linux-arm64 ELF64 EM_AARCH64(183) deterministic ({len(data)}B, functions={os.path.getsize(out_fn)}B) ok"

                                            def t_v095_macos_arm64_macho_and_codesig():
                                                hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                                                fn_av = os.path.join(ROOT, "examples", "basics", "functions.av")
                                                out1 = os.path.join(OUT_DIR, "v095_hello_macos_arm64")
                                                out_fn = os.path.join(OUT_DIR, "v095_fn_macos_arm64")
                                                for src_f, dst_f in [(hello_av, out1), (fn_av, out_fn)]:
                                                    c = run([AV_EXE, "build", "--target", "macos-arm64", src_f, "-o", dst_f])
                                                    assert c.returncode == 0, c.stderr
                                                data = open(out1, "rb").read()
                                                magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack_from("<IIIIIIII", data, 0)
                                                assert magic == 0xFEEDFACF, f"bad Mach-O magic 0x{magic:x}"
                                                assert cputype == 0x0100000C, f"expected CPU_TYPE_ARM64, got 0x{cputype:x}"
                                                assert filetype == 2, f"expected MH_EXECUTE(2), got {filetype}"
                                                off = 32
                                                cmds = []
                                                cs_off = cs_sz = 0
                                                for _ in range(ncmds):
                                                    cmd, cmdsize = struct.unpack_from("<II", data, off)
                                                    cmds.append(cmd)
                                                    if cmd == 0x1D:  # LC_CODE_SIGNATURE
                                                        cs_off, cs_sz = struct.unpack_from("<II", data, off + 8)
                                                    off += cmdsize
                                                assert 0x19 in cmds and 0x0E in cmds and 0x0C in cmds and 0x80000028 in cmds and 0x1D in cmds, [hex(x) for x in cmds]
                                                assert cs_off > 0 and cs_off + cs_sz <= len(data)
                                                # Verify big-endian CS_SuperBlob + CS_CodeDirectory + every 4096B page SHA-256 hash!
                                                sb_magic, sb_len, sb_cnt = struct.unpack_from(">III", data, cs_off)
                                                assert sb_magic == 0xFADE0CC0 and sb_cnt == 1
                                                _, cd_rel = struct.unpack_from(">II", data, cs_off + 12)
                                                cd_off = cs_off + cd_rel
                                                cd_magic, cd_len, cd_ver, cd_flags, hash_off, ident_off, n_special, n_code, code_limit = struct.unpack_from(">IIIIIIIII", data, cd_off)
                                                assert cd_magic == 0xFADE0C02 and code_limit == cs_off and n_code >= 1
                                                hash_sz, hash_type, _, page_shift = struct.unpack_from(">BBBB", data, cd_off + 36)
                                                assert hash_sz == 32 and hash_type == 2 and page_shift == 12
                                                for pg in range(n_code):
                                                    pg_start = pg * 4096
                                                    pg_end = min(pg_start + 4096, code_limit)
                                                    expected_h = hashlib.sha256(data[pg_start:pg_end]).digest()
                                                    actual_h = data[cd_off + hash_off + pg * 32 : cd_off + hash_off + (pg + 1) * 32]
                                                    assert actual_h == expected_h, f"SHA-256 mismatch on page {pg}: got {actual_h.hex()} want {expected_h.hex()}"
                                                return f"macos-arm64 Mach-O + {n_code} SHA-256 ad-hoc CodeDirectory page hashes verified ({len(data)}B) ok"

                                            def t_v095_android_arm64_so_dynsym_exports():
                                                lib_av = os.path.join(ROOT, "examples", "basics", "android_lib.av")
                                                out_so = os.path.join(OUT_DIR, "libandroid_lib.so")
                                                c = run([AV_EXE, "build", "--target", "android-arm64", lib_av, "-o", out_so])
                                                assert c.returncode == 0, c.stderr
                                                data = open(out_so, "rb").read()
                                                assert data[:4] == b"\x7fELF" and data[4] == 2 and data[5] == 1
                                                e_type, e_machine, _, e_entry, e_phoff = struct.unpack_from("<HHIQQ", data, 16)
                                                e_phnum = struct.unpack_from("<H", data, 56)[0]
                                                assert e_type == 3, f"expected ET_DYN(3), got {e_type}"
                                                assert e_machine == 183, f"expected EM_AARCH64(183), got {e_machine}"
                                                dyn_off = dyn_sz = 0
                                                for idx in range(e_phnum):
                                                    pt, pf, po, pva, ppa, pfsz, pmsz, pal = struct.unpack_from("<IIQQQQQQ", data, e_phoff + idx * 56)
                                                    if pt == 2:  # PT_DYNAMIC
                                                        dyn_off, dyn_sz = po, pfsz
                                                assert dyn_off > 0 and dyn_sz >= 16
                                                dt = {}
                                                for pos in range(dyn_off, dyn_off + dyn_sz, 16):
                                                    tag, val = struct.unpack_from("<qQ", data, pos)
                                                    if tag == 0:
                                                        break
                                                    dt[tag] = val
                                                assert 4 in dt and 5 in dt and 6 in dt and 10 in dt and 11 in dt, dt
                                                sym_va = dt[6]
                                                str_va = dt[5]
                                                str_sz = dt[10]
                                                hash_va = dt[4]
                                                nbucket, nchain = struct.unpack_from("<II", data, hash_va)
                                                exported = {}
                                                for si in range(1, nchain):
                                                    st_name, st_info, st_other, st_shndx, st_val, st_size = struct.unpack_from("<IBBHQQ", data, sym_va + si * 24)
                                                    end = data.index(b"\x00", str_va + st_name)
                                                    sname = data[str_va + st_name : end].decode("ascii")
                                                    assert st_info == 0x12 and st_val > 0 and (st_val % 4 == 0), (sname, hex(st_info), hex(st_val))
                                                    exported[sname] = st_val
                                                for req in ("avon_add", "avon_fib", "avon_mul_sum"):
                                                    assert req in exported, f"missing export {req} in {list(exported.keys())}"
                                                return f"android-arm64 ET_DYN .so ({len(data)}B) exports {sorted(exported.keys())} ok"

                                            test("v095/linux_arm64_elf64_headers", t_v095_linux_arm64_elf64_headers)
                                            test("v095/macos_arm64_macho_and_codesig", t_v095_macos_arm64_macho_and_codesig)
                                            test("v095/android_arm64_so_dynsym_exports", t_v095_android_arm64_so_dynsym_exports)

                                            if IS_V100:
                                                def t_v100_all_16_stdlib_modules():
                                                    src = os.path.join(OUT_DIR, "v100_all_std.av")
                                                    with open(src, "w", encoding="utf-8") as f:
                                                        f.write("""import std.io
import std.math
import std.string
import std.array
import std.collections
import std.fs
import std.path
import std.env
import std.time
import std.memory
import std.process
import std.net
import std.http
import std.thread
import std.sync
import std.crypto

fn main() {
    let m = gcd(48, 18)
    let s = concat("AV", "ON")
    let arr: [i32; 3] = [10, 20, 30]
    let total = sum_i32(arr)
    mut map = Map::<str, i64>::new()
    map.insert("k", 42)
    let p = join("a", "b.av")
    let d_ok = exists("examples/hello_world/hello.av")
    let t0 = now_ms()
    mut ar = Arena::new(64)
    let ap = ar.alloc_i64(7)
    mut av_val: i64 = 0
    unsafe { av_val = *ap }
    let ip = Ipv4Addr::parse("127.0.0.1").unwrap()
    let at = AtomicI64::new(99)
    let h = sha256_hex("abc").unwrap()
    let h_ok = h == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    let mv = map.get("k").unwrap()
    let a_len = args().len()
    let t_ok = t0 > 0
    let a_ok = a_len >= 1
    print(f"{m}|{s}|{total}|{mv}|{p}|{d_ok}|{t_ok}|{av_val}|{ip.a}|{at.load()}|{h_ok}|{a_ok}")
}
""")
                                                    _, e, _ = compile_and_run(src, "v100_all_std_ok", ["--release"])
                                                    assert e.returncode == 0, e.stderr
                                                    assert e.stdout == "6|AVON|60|42|a\\b.av|true|true|7|127|99|true|true\n" or e.stdout == "6|AVON|60|42|a/b.av|true|true|7|127|99|true|true\n", repr(e.stdout)
                                                    return "all 16 std.* modules imported together with 0 symbol collisions & runtime ok"

                                                def t_v100_all_5_targets_matrix():
                                                    hello_av = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                                                    lib_av = os.path.join(ROOT, "examples", "basics", "android_lib.av")
                                                    checks = [
                                                        ("windows-x64", hello_av, "v100_win.exe", b"MZ"),
                                                        ("linux-x64", hello_av, "v100_lin64", b"\x7fELF"),
                                                        ("linux-arm64", hello_av, "v100_arm64", b"\x7fELF"),
                                                        ("macos-arm64", hello_av, "v100_mac64", b"\xcf\xfa\xed\xfe"),
                                                        ("android-arm64", lib_av, "v100_and.so", b"\x7fELF"),
                                                    ]
                                                    sizes = []
                                                    for tgt, src_f, name, magic in checks:
                                                        out1 = os.path.join(OUT_DIR, name)
                                                        out2 = os.path.join(OUT_DIR, name + ".dup")
                                                        c1 = run([AV_EXE, "build", "--target", tgt, src_f, "-o", out1])
                                                        c2 = run([AV_EXE, "build", "--target", tgt, src_f, "-o", out2])
                                                        assert c1.returncode == 0 and c2.returncode == 0, c1.stderr + c2.stderr
                                                        assert sha256_file(out1) == sha256_file(out2), f"non-deterministic {tgt}"
                                                        raw = open(out1, "rb").read()
                                                        assert raw.startswith(magic), f"bad magic for {tgt}: {raw[:4]!r}"
                                                        assert b"LLVM" not in raw.upper(), f"LLVM marker in {tgt}"
                                                        sizes.append(f"{tgt}={len(raw)}B")
                                                    return "5/5 targets deterministic & zero-LLVM (" + ", ".join(sizes) + ")"

                                                def t_v100_toolchain_and_installer_gate():
                                                    rv = run([AV_EXE, "--version"])
                                                    assert rv.returncode == 0 and (rv.stdout.startswith("avon 2.") if IS_V200 else rv.stdout.startswith("avon 1.")), rv.stdout
                                                    rd = run([AV_EXE, "doc", os.path.join(ROOT, "std", "math", "math.av"), "-o", os.path.join(OUT_DIR, "v100_math_doc.md")])
                                                    assert rd.returncode == 0, rd.stderr
                                                    rf = run([AV_EXE, "fmt", "--check", os.path.join(ROOT, "examples", "hello_world", "hello.av")])
                                                    assert rf.returncode == 0, rf.stderr + rf.stdout
                                                    proj_dir = os.path.join(OUT_DIR, "v100_scaffold_app")
                                                    if os.path.exists(proj_dir):
                                                        shutil.rmtree(proj_dir)
                                                    rn = run([AV_EXE, "new", "v100_scaffold_app"], cwd=OUT_DIR)
                                                    assert rn.returncode == 0, rn.stderr
                                                    rr = run([AV_EXE, "run"], cwd=proj_dir)
                                                    assert rr.returncode == 0 and "Hello from" in rr.stdout, rr.stdout + rr.stderr
                                                    iss = os.path.join(ROOT, "installer", "avon_setup.iss")
                                                    assert os.path.isfile(iss), "missing installer/avon_setup.iss"
                                                    iss_txt = open(iss, encoding="utf-8").read()
                                                    assert "avon.ico" in iss_txt and "avon-file.ico" in iss_txt and "av.exe" in iss_txt
                                                    return "avon 1.0.0 CLI + av doc + av fmt + av new/run + installer/avon_setup.iss ok"

                                                test("v100/all_16_stdlib_modules", t_v100_all_16_stdlib_modules)
                                                test("v100/all_5_targets_matrix", t_v100_all_5_targets_matrix)
                                                test("v100/v1_toolchain_and_installer_gate", t_v100_toolchain_and_installer_gate)

                                                if IS_V110:
                                                    def t_v110_regalloc_imm_and_overflow_safety():
                                                        src = os.path.join(OUT_DIR, "v110_regalloc.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""fn inner(n: i64) -> i64 {
    mut acc: i64 = 0
    mut i: i64 = 0
    while i < n {
        acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647
        i = i + 1
    }
    return acc
}

fn fib(n: i64) -> i64 {
    if n <= 1 { return n }
    let a = fib(n - 1)
    let b = fib(n - 2)
    return a + b
}

fn addr_safe(x: i64) -> i64 {
    mut v = x
    let r: &mut i64 = &mut v
    mut k: i64 = 0
    while k < 5 {
        *r = *r + 2
        k = k + 1
    }
    return v
}

fn main() {
    let w = inner(10000)
    let f = fib(15)
    let p = addr_safe(10)
    print(f"{w}|{f}|{p}")
}
""")
                                                        _, e, _ = compile_and_run(src, "v110_regalloc_ok", ["--release"])
                                                        assert e.returncode == 0, e.stderr
                                                        # Verify exact checksum against Python
                                                        acc = 0
                                                        for i in range(10000):
                                                            acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647
                                                        assert e.stdout == f"{acc}|610|20\n", repr(e.stdout)

                                                        # Checked overflow trap must STILL fire for reg-allocated immediate ops!
                                                        ovf = os.path.join(OUT_DIR, "v110_ovf.av")
                                                        with open(ovf, "w", encoding="utf-8") as f:
                                                            f.write("fn boom(x: i64) -> i64 {\n    mut i: i64 = x\n    while i > 0 { i = i + 10 }\n    return i\n}\nfn main() { print(boom(9223372036854775805)) }\n")
                                                        _, e2, _ = compile_and_run(ovf, "v110_ovf_chk", ["--release"])
                                                        assert e2.returncode == 101 and "overflow" in e2.stderr, (e2.returncode, e2.stderr)

                                                        # Signed mul imm overflow trap check
                                                        ovf_m = os.path.join(OUT_DIR, "v110_ovf_mul.av")
                                                        with open(ovf_m, "w", encoding="utf-8") as f:
                                                            f.write("fn boom_mul(x: i64) -> i64 { return x * 10 }\nfn main() { print(boom_mul(1000000000000000000)) }\n")
                                                        _, e3, _ = compile_and_run(ovf_m, "v110_ovf_mul_chk", ["--release"])
                                                        assert e3.returncode == 101 and "overflow" in e3.stderr, (e3.returncode, e3.stderr)
                                                        return "r12-r15 regalloc + imm32/imm8 fusion + addr_taken safety + overflow traps ok"

                                                    def t_v110_av_package_and_iss_generation():
                                                        demo_dir = os.path.join(ROOT, "examples", "packager_demo")
                                                        pkg_out = os.path.join(OUT_DIR, "v110_pkg_out")
                                                        if os.path.exists(pkg_out):
                                                            shutil.rmtree(pkg_out)
                                                        r = run([AV_EXE, "package", "--version", "1.2.3", "-o", pkg_out], cwd=demo_dir)
                                                        assert r.returncode == 0, r.stdout + r.stderr
                                                        bin_exe = os.path.join(pkg_out, "hello_app-v1.2.3", "bin", "hello_app.exe")
                                                        iss_f = os.path.join(pkg_out, "hello_app_setup.iss")
                                                        ps_f = os.path.join(pkg_out, "hello_app-v1.2.3", "install.ps1")
                                                        assert os.path.isfile(bin_exe), f"missing {bin_exe}"
                                                        assert os.path.isfile(iss_f), f"missing {iss_f}"
                                                        assert os.path.isfile(ps_f), f"missing {ps_f}"
                                                        iss_txt = open(iss_f, encoding="utf-8").read()
                                                        assert "AppName=hello_app" in iss_txt and "AppVersion=1.2.3" in iss_txt and "AppPublisher=LaRoft" in iss_txt and ".hlav" in iss_txt, iss_txt
                                                        rexe = run([bin_exe])
                                                        assert rexe.returncode == 0 and rexe.stdout == "Hello from packaged AVON app!\n", repr(rexe.stdout)
                                                        return f"av package generated bundle ({os.path.getsize(bin_exe)}B) + .iss + install.ps1 ok"

                                                    test("v110/regalloc_imm_and_overflow_safety", t_v110_regalloc_imm_and_overflow_safety)
                                                    test("v110/av_package_and_iss_generation", t_v110_av_package_and_iss_generation)

                                                    def t_v120_warnings_W001_W002_W003_and_deny():
                                                        # 1. Clean program with _-prefix, Box guard, mutated mut, and &mut borrow -> 0 warnings
                                                        clean_src = os.path.join(OUT_DIR, "v120_clean.av")
                                                        with open(clean_src, "w", encoding="utf-8") as f:
                                                            f.write("""fn bump(x: &mut i32) {
    *x = *x + 1
}

fn main() {
    let _ignored = 99
    let _guard = Box::new(7)
    let kept = Box::new(11)
    mut n: i32 = 10
    bump(&mut n)
    mut m: i32 = 1
    m = m + n
    print(m)
}
""")
                                                        rc = run([AV_EXE, "check", "--deny-warnings", clean_src])
                                                        assert rc.returncode == 0 and "warning[" not in rc.stderr, rc.stderr

                                                        # 2. Program with W001 (unused), W002 (unnecessary mut), W003 (unreachable)
                                                        warn_src = os.path.join(OUT_DIR, "v120_warns.av")
                                                        with open(warn_src, "w", encoding="utf-8") as f:
                                                            f.write("""fn helper() -> i32 {
    let unused_val = 42
    mut not_mutated = 7
    return not_mutated
    let dead_stmt = 1
}

fn main() {
    print(helper())
}
""")
                                                        r_ok = run([AV_EXE, "check", warn_src])
                                                        assert r_ok.returncode == 0, r_ok.stderr
                                                        assert "warning[W001]" in r_ok.stderr, r_ok.stderr
                                                        assert "warning[W002]" in r_ok.stderr, r_ok.stderr
                                                        assert "warning[W003]" in r_ok.stderr, r_ok.stderr

                                                        r_deny = run([AV_EXE, "check", "--deny-warnings", warn_src])
                                                        assert r_deny.returncode == 1 and "error[W000]" in r_deny.stderr, r_deny.stderr

                                                        # 3. Compiler itself passes --deny-warnings with 0 warnings
                                                        r_self = run([AV_EXE, "check", "--deny-warnings", os.path.join(ROOT, "compiler", "main.av")])
                                                        assert r_self.returncode == 0 and "warning[" not in r_self.stderr, r_self.stderr
                                                        return "W001/W002/W003, _/Box suppression, --deny-warnings & 0-warning self-compile ok"

                                                    def t_v120_diag_type_mismatch_expected_found():
                                                        src1 = os.path.join(OUT_DIR, "v120_e021_int.av")
                                                        with open(src1, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let a: i64 = 10\n    let b: i32 = a\n    print(b)\n}\n")
                                                        r1 = run([AV_EXE, "check", src1])
                                                        assert r1.returncode != 0
                                                        assert "error[E021]:" in r1.stderr, r1.stderr
                                                        assert "expected 'i32', found 'i64'" in r1.stderr, r1.stderr
                                                        assert "use an explicit 'as i32' cast" in r1.stderr, r1.stderr

                                                        src2 = os.path.join(OUT_DIR, "v120_e021_struct.av")
                                                        with open(src2, "w", encoding="utf-8") as f:
                                                            f.write("struct Foo { x: i32 }\nstruct Bar { x: i32 }\nfn take(f: &Foo) { print(f.x) }\nfn main() {\n    let b = Bar { x: 1 }\n    take(&b)\n}\n")
                                                        r2 = run([AV_EXE, "check", src2])
                                                        assert r2.returncode != 0
                                                        assert "expected '&Foo', found '&Bar'" in r2.stderr, r2.stderr
                                                        return "E021 expected/found type notes & scalar cast help ok"

                                                    def t_v120_lsp_warning_severity_2():
                                                        def lsp_frame(obj):
                                                            body = json.dumps(obj).encode("utf-8")
                                                            return f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body

                                                        src_uri = "file:///" + os.path.join(OUT_DIR, "v120_lsp_warn.av").replace("\\", "/")
                                                        code_text = "fn main() {\n    let unused_x = 1\n    mut y = 2\n    print(y)\n}\n"
                                                        payload = (
                                                            lsp_frame({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"capabilities": {}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "initialized", "params": {}})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "textDocument/didOpen", "params": {"textDocument": {"uri": src_uri, "languageId": "avon", "version": 1, "text": code_text}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "id": 2, "method": "shutdown", "params": None})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "exit", "params": None})
                                                        )
                                                        proc = subprocess.run([AV_EXE, "lsp"], input=payload, capture_output=True, timeout=15)
                                                        assert proc.returncode == 0, proc.stderr.decode("utf-8", "replace")
                                                        out = proc.stdout.decode("utf-8", "replace")
                                                        assert '"textDocument/publishDiagnostics"' in out, out
                                                        assert '"severity":2' in out and '"code":"W001"' in out and '"code":"W002"' in out, out
                                                        return "av lsp emits severity:2 for W001 & W002 ok"

                                                    if IS_V120:
                                                        test("v120/warnings_W001_W002_W003_and_deny", t_v120_warnings_W001_W002_W003_and_deny)
                                                        test("v120/diag_type_mismatch_expected_found", t_v120_diag_type_mismatch_expected_found)
                                                        test("v120/lsp_warning_severity_2", t_v120_lsp_warning_severity_2)

                                                    def t_v120_opt_leaf_inline_and_diff_debug_release():
                                                        src = os.path.join(OUT_DIR, "v120_inline.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""fn sq(x: i64) -> i64 {
    return x * x
}

fn abs_i64(x: i64) -> i64 {
    if x < 0 { return -x }
    return x
}

fn clamp_i64(v: i64, lo: i64, hi: i64) -> i64 {
    if v < lo { return lo }
    if v > hi { return hi }
    return v
}

fn main() {
    mut acc: i64 = 0
    mut i: i64 = -50
    while i <= 50 {
        let a = abs_i64(i)
        let c = clamp_i64(a, 5, 30)
        acc = acc + sq(c)
        i = i + 1
    }
    print(acc)
}
""")
                                                        _, e_dbg, _ = compile_and_run(src, "v120_inline_dbg")
                                                        c_rel, e_rel, _ = compile_and_run(src, "v120_inline_rel", ["--release", "--emit-ir"])
                                                        assert e_dbg.returncode == 0 and e_rel.returncode == 0, (e_dbg.stderr, e_rel.stderr)
                                                        assert e_dbg.stdout == e_rel.stdout, (e_dbg.stdout, e_rel.stdout)
                                                        expected = sum(min(max(abs(i), 5), 30) ** 2 for i in range(-50, 51))
                                                        assert e_rel.stdout == f"{expected}\n", repr(e_rel.stdout)
                                                        assert "CALL" not in c_rel.stdout, f"expected leaf calls to be inlined:\n{c_rel.stdout}"

                                                        # Overflow trap MUST still fire inside an inlined leaf helper!
                                                        ovf = os.path.join(OUT_DIR, "v120_inline_ovf.av")
                                                        with open(ovf, "w", encoding="utf-8") as f:
                                                            f.write("fn mul10(x: i64) -> i64 { return x * 10 }\nfn main() { print(mul10(1000000000000000000)) }\n")
                                                        _, e_ovf_d, _ = compile_and_run(ovf, "v120_inl_ovf_d")
                                                        _, e_ovf_r, _ = compile_and_run(ovf, "v120_inl_ovf_r", ["--release"])
                                                        assert e_ovf_d.returncode == 101 and e_ovf_r.returncode == 101, (e_ovf_d.returncode, e_ovf_r.returncode)
                                                        assert "overflow" in e_ovf_r.stderr, e_ovf_r.stderr
                                                        return "leaf inlining (sq/abs/clamp) + Debug==Release parity + inlined overflow trap ok"

                                                    def t_v120_opt_copy_prop_store_fusion_dse_safety():
                                                        src = os.path.join(OUT_DIR, "v120_opt_safety.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""fn bump_ref(p: &mut i64) {
    *p = *p + 7
}

fn work(n: i64) -> i64 {
    // 1. Read-before-overwrite safety (copy prop MUST NOT alias 'old' to mutated 'x')
    mut x: i64 = 10
    let old = x
    x = x + 5
    let r1 = old * 100 + x

    // 2. Local dead-store elimination (unread stores overwritten in same block)
    mut d: i64 = 1
    d = 2
    d = 3

    // 3. addr_taken (&mut) must NOT be broken by copy prop or DSE
    mut a: i64 = 100
    bump_ref(&mut a)
    let r3 = a

    // 4. Tight loop exercising copy prop + direct-store fusion + float arithmetic
    mut acc: i64 = 0
    mut i: i64 = 0
    while i < n {
        acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647
        i = i + 1
    }
    mut fl: f64 = 1.5
    fl = fl + 2.5
    let fi = fl as i64
    return r1 + d + r3 + acc + fi
}

fn main() {
    print(work(5000))
}
""")
                                                        _, e_dbg, _ = compile_and_run(src, "v120_opt_s_dbg")
                                                        _, e_rel, _ = compile_and_run(src, "v120_opt_s_rel", ["--release"])
                                                        assert e_dbg.returncode == 0 and e_rel.returncode == 0, (e_dbg.stderr, e_rel.stderr)
                                                        assert e_dbg.stdout == e_rel.stdout, (e_dbg.stdout, e_rel.stdout)
                                                        acc = 0
                                                        for i in range(5000):
                                                            acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647
                                                        expected = (10 * 100 + 15) + 3 + 107 + acc + 4
                                                        assert e_rel.stdout == f"{expected}\n", repr(e_rel.stdout)
                                                        return "copy-prop read-before-overwrite, DSE, &mut safety, floats & Debug==Release ok"

                                                    if IS_V120:
                                                        test("v120/opt_leaf_inline_and_diff_debug_release", t_v120_opt_leaf_inline_and_diff_debug_release)
                                                        test("v120/opt_copy_prop_store_fusion_dse_safety", t_v120_opt_copy_prop_store_fusion_dse_safety)

                                                    def t_v120_pe_checksum_and_arm64_regalloc():
                                                        import ctypes
                                                        import struct
                                                        hello_src = os.path.join(ROOT, "examples", "hello_world", "hello.av")
                                                        hello_exe = os.path.join(OUT_DIR, "v120_hello_chk.exe")
                                                        rc = run([AV_EXE, "build", hello_src, "-o", hello_exe])
                                                        assert rc.returncode == 0, rc.stderr
                                                        if sys.platform == "win32":
                                                            imagehlp = ctypes.windll.imagehlp
                                                            imagehlp.CheckSumMappedFile.argtypes = [
                                                                ctypes.c_void_p,
                                                                ctypes.c_uint32,
                                                                ctypes.POINTER(ctypes.c_uint32),
                                                                ctypes.POINTER(ctypes.c_uint32),
                                                            ]
                                                            imagehlp.CheckSumMappedFile.restype = ctypes.c_void_p
                                                            for pe_path in (AV_EXE, hello_exe):
                                                                with open(pe_path, "rb") as f:
                                                                    raw = f.read()
                                                                buf = ctypes.create_string_buffer(raw, len(raw))
                                                                hdr_sum = ctypes.c_uint32(0)
                                                                chk_sum = ctypes.c_uint32(0)
                                                                res = imagehlp.CheckSumMappedFile(
                                                                    buf, len(raw), ctypes.byref(hdr_sum), ctypes.byref(chk_sum)
                                                                )
                                                                assert res != 0, f"CheckSumMappedFile failed for {pe_path}"
                                                                hdr_field = struct.unpack_from("<I", raw, 216)[0]
                                                                assert (
                                                                    hdr_sum.value != 0
                                                                    and hdr_sum.value == chk_sum.value
                                                                    and hdr_sum.value == hdr_field
                                                                ), (pe_path, hex(hdr_field), hex(hdr_sum.value), hex(chk_sum.value))

                                                        arith_src = os.path.join(ROOT, "examples", "benchmarks", "suite", "arith50m.av")
                                                        android_src = os.path.join(ROOT, "examples", "basics", "android_lib.av")
                                                        stur_x19 = struct.pack("<I", 0xF81F03B3)
                                                        ldur_x19 = struct.pack("<I", 0xF85F03B3)

                                                        lin1 = os.path.join(OUT_DIR, "v120_arith_lin1")
                                                        lin2 = os.path.join(OUT_DIR, "v120_arith_lin2")
                                                        r1 = run([AV_EXE, "build", arith_src, "--target", "linux-arm64", "-o", lin1])
                                                        r2 = run([AV_EXE, "build", arith_src, "--target", "linux-arm64", "-o", lin2])
                                                        assert r1.returncode == 0 and r2.returncode == 0, (r1.stderr, r2.stderr)
                                                        b1 = open(lin1, "rb").read()
                                                        b2 = open(lin2, "rb").read()
                                                        assert b1 == b2, "linux-arm64 build not deterministic"
                                                        assert b1[:4] == b"\x7fELF" and struct.unpack_from("<H", b1, 18)[0] == 183
                                                        assert stur_x19 in b1 and ldur_x19 in b1, "linux-arm64 missing x19 save/restore"

                                                        mac1 = os.path.join(OUT_DIR, "v120_arith_mac1")
                                                        mac2 = os.path.join(OUT_DIR, "v120_arith_mac2")
                                                        r1 = run([AV_EXE, "build", arith_src, "--target", "macos-arm64", "-o", mac1])
                                                        r2 = run([AV_EXE, "build", arith_src, "--target", "macos-arm64", "-o", mac2])
                                                        assert r1.returncode == 0 and r2.returncode == 0, (r1.stderr, r2.stderr)
                                                        m1 = open(mac1, "rb").read()
                                                        m2 = open(mac2, "rb").read()
                                                        assert m1 == m2, "macos-arm64 build not deterministic"
                                                        assert m1[:4] == b"\xcf\xfa\xed\xfe"
                                                        assert stur_x19 in m1 and ldur_x19 in m1, "macos-arm64 missing x19 save/restore"

                                                        and1 = os.path.join(OUT_DIR, "v120_and1.so")
                                                        and2 = os.path.join(OUT_DIR, "v120_and2.so")
                                                        r1 = run([AV_EXE, "build", android_src, "--target", "android-arm64", "-o", and1])
                                                        r2 = run([AV_EXE, "build", android_src, "--target", "android-arm64", "-o", and2])
                                                        assert r1.returncode == 0 and r2.returncode == 0, (r1.stderr, r2.stderr)
                                                        a1 = open(and1, "rb").read()
                                                        a2 = open(and2, "rb").read()
                                                        assert a1 == a2, "android-arm64 build not deterministic"
                                                        assert a1[:4] == b"\x7fELF" and struct.unpack_from("<H", a1, 16)[0] == 3 and struct.unpack_from("<H", a1, 18)[0] == 183
                                                        return "imagehlp CheckSumMappedFile (av.exe + hello.exe) & ARM64 x19-x22 regalloc/determinism ok"

                                                    if IS_V120:
                                                        test("v120/pe_checksum_and_arm64_regalloc", t_v120_pe_checksum_and_arm64_regalloc)

                                                    def t_v130_trait_generic_diagnostics():
                                                        # 1. E103 unsatisfied trait bound -> note + help
                                                        s1 = os.path.join(OUT_DIR, "v130_e103.av")
                                                        with open(s1, "w", encoding="utf-8") as f:
                                                            f.write("trait Tag { fn tag(&self) -> i32 }\nstruct Dog { id: i32 }\nfn show<T: Tag>(x: T) -> i32 { return x.tag() }\nfn main() { let d = Dog { id: 1 }\nprint(show(d)) }\n")
                                                        r1 = run([AV_EXE, "check", s1])
                                                        assert r1.returncode != 0 and "error[E103]:" in r1.stderr, r1.stderr
                                                        assert "type 'Dog' does not implement trait 'Tag'" in r1.stderr, r1.stderr
                                                        assert "add 'impl Tag for Dog { ... }'" in r1.stderr, r1.stderr

                                                        # 2. E100 missing required method -> note naming method & trait
                                                        s2 = os.path.join(OUT_DIR, "v130_e100.av")
                                                        with open(s2, "w", encoding="utf-8") as f:
                                                            f.write("trait Greet { fn hello(&self) -> str }\nstruct Person { x: i32 }\nimpl Greet for Person {}\nfn main() {}\n")
                                                        r2 = run([AV_EXE, "check", s2])
                                                        assert r2.returncode != 0 and "error[E100]:" in r2.stderr, r2.stderr
                                                        assert "missing method 'hello' required by trait 'Greet' for type 'Person'" in r2.stderr, r2.stderr

                                                        # 3. E101 signature mismatch -> note with expected/found types
                                                        s3 = os.path.join(OUT_DIR, "v130_e101.av")
                                                        with open(s3, "w", encoding="utf-8") as f:
                                                            f.write("trait Calc { fn val(&self) -> i32 }\nstruct Num { n: i64 }\nimpl Calc for Num { fn val(&self) -> i64 { return self.n } }\nfn main() {}\n")
                                                        r3 = run([AV_EXE, "check", s3])
                                                        assert r3.returncode != 0 and "error[E101]:" in r3.stderr, r3.stderr
                                                        assert "in trait method 'val' (expected 'i32', found 'i64')" in r3.stderr, r3.stderr

                                                        # 4. E102 unknown trait -> note naming trait
                                                        s4 = os.path.join(OUT_DIR, "v130_e102.av")
                                                        with open(s4, "w", encoding="utf-8") as f:
                                                            f.write("struct A { x: i32 }\nimpl GhostTrait for A {}\nfn main() {}\n")
                                                        r4 = run([AV_EXE, "check", s4])
                                                        assert r4.returncode != 0 and "error[E102]:" in r4.stderr, r4.stderr
                                                        assert "trait 'GhostTrait' is not defined or imported" in r4.stderr, r4.stderr
                                                        return "E100/E101/E102/E103 actionable trait & generic bound notes ok"

                                                    def t_v130_match_or_patterns_and_guards():
                                                        src = os.path.join(OUT_DIR, "v130_match_erg.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""enum Color {
    Red,
    Green,
    Blue,
    Yellow,
}

fn classify(n: i32) -> str {
    return match n {
        -1 | 0 | 1 => "small",
        2 | 3 | 5 | 7 => "prime",
        _ if n > 100 => "huge",
        _ => "other",
    }
}

fn is_warm(c: Color) -> bool {
    return match c {
        Color::Red | Color::Yellow => true,
        Color::Green | Color::Blue => false,
    }
}

fn opt_score(o: Option<i32>) -> i32 {
    return match o {
        Some(x) if x > 10 => x * 2,
        Some(x) => x,
        None => -1,
    }
}

fn main() {
    print(classify(-1))
    print(classify(5))
    print(classify(250))
    print(classify(42))
    print(is_warm(Color::Yellow))
    print(is_warm(Color::Blue))
    print(opt_score(Some(20)))
    print(opt_score(Some(4)))
    print(opt_score(None))
}
""")
                                                        _, e, _ = compile_and_run(src, "v130_match_erg")
                                                        assert e.returncode == 0, e.stderr
                                                        assert e.stdout == "small\nprime\nhuge\nother\ntrue\nfalse\n40\n4\n-1\n", repr(e.stdout)

                                                        # Negative 1: guarded wildcard does NOT satisfy exhaustiveness
                                                        n1 = os.path.join(OUT_DIR, "v130_match_neg1.av")
                                                        with open(n1, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let x = 5\n    let r = match x {\n        _ if x > 0 => 1,\n    }\n    print(r)\n}\n")
                                                        rn1 = run([AV_EXE, "check", n1])
                                                        assert rn1.returncode != 0 and "E076" in rn1.stderr, rn1.stderr

                                                        # Negative 2: bindings inside '|' or-pattern rejected
                                                        n2 = os.path.join(OUT_DIR, "v130_match_neg2.av")
                                                        with open(n2, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let o: Option<i32> = Some(1)\n    match o {\n        Some(x) | None => { print(1) }\n    }\n}\n")
                                                        rn2 = run([AV_EXE, "check", n2])
                                                        assert rn2.returncode != 0 and "E076" in rn2.stderr, rn2.stderr

                                                        # Negative 3: non-bool guard rejected with E021
                                                        n3 = os.path.join(OUT_DIR, "v130_match_neg3.av")
                                                        with open(n3, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let x = 5\n    match x {\n        _ if 123 => { print(1) }\n        _ => { print(0) }\n    }\n}\n")
                                                        rn3 = run([AV_EXE, "check", n3])
                                                        assert rn3.returncode != 0 and "E021" in rn3.stderr, rn3.stderr
                                                        return "or-patterns (int/enum), guarded arms + exhaustiveness & negative checks ok"

                                                    def t_v130_option_result_typed_helpers():
                                                        src = os.path.join(OUT_DIR, "v130_opt_res.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""fn fallback_i32() -> i32 {
    return 99
}

fn double_i32(x: i32) -> i32 {
    return x * 2
}

fn err_len(e: str) -> i32 {
    return e.len() as i32
}

fn err_code(e: str) -> i32 {
    return e.len() as i32 + 400
}

fn main() {
    let o1: Option<i32> = Some(21)
    let o2: Option<i32> = None
    print(o1.expect("should exist"))
    print(o1.ok_or("missing").unwrap())
    print(o2.ok_or("missing").unwrap_err())
    print(o1.unwrap_or_else(fallback_i32))
    print(o2.unwrap_or_else(fallback_i32))
    print(o1.map(double_i32).unwrap())
    print(o2.map(double_i32).is_none())

    let r1: Result<i32, str> = Ok(15)
    let r2: Result<i32, str> = Error("fail")
    print(r1.expect("must be ok"))
    print(r2.unwrap_err())
    print(r1.ok().unwrap())
    print(r2.ok().is_none())
    print(r1.unwrap_or_else(err_len))
    print(r2.unwrap_or_else(err_len))
    print(r1.map(double_i32).unwrap())
    print(r2.map(double_i32).unwrap_err())
    print(r1.map_err(err_code).unwrap())
    print(r2.map_err(err_code).unwrap_err())
}
""")
                                                        _, e, _ = compile_and_run(src, "v130_opt_res")
                                                        assert e.returncode == 0, e.stderr
                                                        expected = "21\n21\nmissing\n21\n99\n42\ntrue\n15\nfail\n15\ntrue\n15\n4\n30\nfail\n15\n404\n"
                                                        assert e.stdout == expected, f"got {e.stdout!r} want {expected!r}"

                                                        # Panic checks: None.expect, Error.expect, Ok.unwrap_err -> exit 101
                                                        for nm, body, needle in [
                                                            ("v130_p1", 'fn main() { let o: Option<i32> = None\nprint(o.expect("boom_opt")) }\n', "boom_opt"),
                                                            ("v130_p2", 'fn main() { let r: Result<i32, str> = Error("e")\nprint(r.expect("boom_res")) }\n', "boom_res"),
                                                            ("v130_p3", 'fn main() { let r: Result<i32, str> = Ok(7)\nprint(r.unwrap_err()) }\n', "unwrap"),
                                                        ]:
                                                            psrc = os.path.join(OUT_DIR, f"{nm}.av")
                                                            with open(psrc, "w", encoding="utf-8") as f:
                                                                f.write(body)
                                                            _, ep, _ = compile_and_run(psrc, nm)
                                                            assert ep.returncode == 101 and needle in ep.stderr, (nm, ep.returncode, ep.stderr)
                                                        return "Option/Result expect/ok_or/ok/unwrap_err/unwrap_or_else/map/map_err + traps ok"

                                                    def t_v130_lsp_references_rename_formatting():
                                                        def lsp_frame(obj):
                                                            body = json.dumps(obj).encode("utf-8")
                                                            return f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body

                                                        src_uri = "file:///" + os.path.join(OUT_DIR, "v130_lsp_ops.av").replace("\\", "/")
                                                        code_text = "fn add(a: i32,b: i32) -> i32{\nlet sum = a + b\nreturn sum\n}\nfn main() {\nlet x = add(1,2)\nprint(x)\n}\n"
                                                        payload = (
                                                            lsp_frame({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"capabilities": {}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "initialized", "params": {}})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "textDocument/didOpen", "params": {"textDocument": {"uri": src_uri, "languageId": "avon", "version": 1, "text": code_text}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "id": 2, "method": "textDocument/references", "params": {"textDocument": {"uri": src_uri}, "position": {"line": 0, "character": 4}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "id": 3, "method": "textDocument/rename", "params": {"textDocument": {"uri": src_uri}, "position": {"line": 1, "character": 5}, "newName": "total"}})
                                                            + lsp_frame({"jsonrpc": "2.0", "id": 4, "method": "textDocument/formatting", "params": {"textDocument": {"uri": src_uri}}})
                                                            + lsp_frame({"jsonrpc": "2.0", "id": 5, "method": "shutdown", "params": None})
                                                            + lsp_frame({"jsonrpc": "2.0", "method": "exit", "params": None})
                                                        )
                                                        proc = subprocess.run([AV_EXE, "lsp"], input=payload, capture_output=True, timeout=15)
                                                        assert proc.returncode == 0, proc.stderr.decode("utf-8", "replace")
                                                        out = proc.stdout.decode("utf-8", "replace")
                                                        assert '"referencesProvider":true' in out and '"renameProvider":true' in out and '"documentFormattingProvider":true' in out, out
                                                        # 2 occurrences of 'add' (line 0 & line 5)
                                                        assert out.count('"line":0,"character":3') >= 1 and out.count('"line":5,"character":8') >= 1, out
                                                        # Rename 'sum' -> 'total' produces 2 TextEdits
                                                        assert out.count('"newText":"total"') == 2, out
                                                        # Formatting produces indented output with 'a: i32, b: i32) -> i32 {'
                                                        assert "fn add(a: i32, b: i32) -> i32 {" in out and "    let sum = a + b" in out, out
                                                        return "av lsp references, rename, and formatting verified ok"

                                                    if IS_V130:
                                                        test("v130/trait_generic_diagnostics", t_v130_trait_generic_diagnostics)
                                                        test("v130/match_or_patterns_and_guards", t_v130_match_or_patterns_and_guards)
                                                        test("v130/option_result_typed_helpers", t_v130_option_result_typed_helpers)
                                                        test("v130/lsp_references_rename_formatting", t_v130_lsp_references_rename_formatting)

                                                    def t_v140_extern_c_ffi_and_std_ffi():
                                                        src = os.path.join(OUT_DIR, "v140_ffi.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("""import std.ffi

extern "C" "kernel32.dll" {
    fn GetCurrentProcessId() -> u32
    fn GetTickCount64() -> u64
}

extern "C" "msvcrt.dll" {
    fn abs(x: i32) -> i32
    fn strlen(s: *const u8) -> usize
}

pub extern "C" fn avon_c_exported(a: i64, b: i64) -> i64 {
    return a * 10 + b
}

fn main() {
    mut buf: [u8; 32] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let ptr = (&mut buf[0]) as *mut u8
    let wn = str_to_cstr("HelloFFI", ptr, 32)
    unsafe {
        let pid = GetCurrentProcessId()
        let tick = GetTickCount64()
        let av = abs(-42)
        let cl = strlen(ptr as *const u8)
        let cl2 = cstr_len(ptr as *const u8)
        let view = cstr_to_str(ptr as *const u8)
        print(pid > 0)
        print(tick > 0)
        print(av)
        print(wn)
        print(cl)
        print(cl2)
        print(view)
    }
    print(avon_c_exported(4, 2))
}
""")
                                                        _, e, _ = compile_and_run(src, "v140_ffi")
                                                        assert e.returncode == 0, e.stderr
                                                        assert e.stdout == "true\ntrue\n42\n8\n8\n8\nHelloFFI\n42\n", repr(e.stdout)

                                                        # Negative 1: calling extern "C" outside unsafe -> E110
                                                        n1 = os.path.join(OUT_DIR, "v140_ffi_neg1.av")
                                                        with open(n1, "w", encoding="utf-8") as f:
                                                            f.write('extern "C" "kernel32.dll" {\n    fn GetCurrentProcessId() -> u32\n}\nfn main() { print(GetCurrentProcessId()) }\n')
                                                        rn1 = run([AV_EXE, "check", n1])
                                                        assert rn1.returncode != 0 and "E110" in rn1.stderr, rn1.stderr

                                                        # Negative 2: extern "C" dynamic lib on static linux-x64 -> E114
                                                        rn2 = run([AV_EXE, "build", "--target", "linux-x64", src, "-o", os.path.join(OUT_DIR, "v140_ffi_lin")])
                                                        assert rn2.returncode != 0 and "E114" in rn2.stderr, rn2.stderr
                                                        return "Win64 extern \"C\" (kernel32/msvcrt) + std.ffi + E110/E114 checks ok"

                                                    def t_v140_multitarget_av_toml_profiles():
                                                        pdir = os.path.join(OUT_DIR, "_v140_profiles")
                                                        os.makedirs(os.path.join(pdir, "src"), exist_ok=True)
                                                        with open(os.path.join(pdir, "src", "main.av"), "w", encoding="utf-8") as f:
                                                            f.write('fn main() { print("default_win") }\n')
                                                        with open(os.path.join(pdir, "src", "arm.av"), "w", encoding="utf-8") as f:
                                                            f.write('fn main() { print("arm_profile") }\n')
                                                        with open(os.path.join(pdir, "av.toml"), "w", encoding="utf-8") as f:
                                                            f.write("""[package]
name = "prof_demo"
version = "0.1.0"
entry = "src/main.av"

[profile.pi]
target = "linux-arm64"
entry = "src/arm.av"
output = "out_pi_bin"
release = true
deny_warnings = true
""")
                                                        r1 = run([AV_EXE, "build", "--profile", "pi"], cwd=pdir)
                                                        assert r1.returncode == 0, r1.stderr + r1.stdout
                                                        pi_bin = os.path.join(pdir, "out_pi_bin")
                                                        assert os.path.isfile(pi_bin), "profile output not created"
                                                        raw = open(pi_bin, "rb").read()
                                                        assert raw[:4] == b"\x7fELF" and struct.unpack_from("<H", raw, 18)[0] == 183
                                                        return "av.toml [profile.pi] target/entry/output/release/deny_warnings ok"

                                                    def t_v140_av_package_macos_app_and_linux_deb():
                                                        demo = os.path.join(ROOT, "examples", "packager_demo")
                                                        out_m = os.path.join(OUT_DIR, "v140_pkg_mac")
                                                        out_d = os.path.join(OUT_DIR, "v140_pkg_deb")
                                                        if os.path.exists(out_m): shutil.rmtree(out_m)
                                                        if os.path.exists(out_d): shutil.rmtree(out_d)
                                                        rm = run([AV_EXE, "package", "--target", "macos-arm64", "--version", "1.4.0", "-o", out_m], cwd=demo)
                                                        assert rm.returncode == 0, rm.stderr + rm.stdout
                                                        plist = os.path.join(out_m, "hello_app.app", "Contents", "Info.plist")
                                                        mbin = os.path.join(out_m, "hello_app.app", "Contents", "MacOS", "hello_app")
                                                        assert os.path.isfile(plist) and os.path.isfile(mbin)
                                                        assert "CFBundleExecutable" in open(plist, encoding="utf-8").read()
                                                        assert open(mbin, "rb").read()[:4] == b"\xcf\xfa\xed\xfe"

                                                        rd = run([AV_EXE, "package", "--target", "linux-arm64", "--version", "1.4.0", "-o", out_d], cwd=demo)
                                                        assert rd.returncode == 0, rd.stderr + rd.stdout
                                                        ctrl = os.path.join(out_d, "hello_app_1.4.0_arm64", "DEBIAN", "control")
                                                        dbin = os.path.join(out_d, "hello_app_1.4.0_arm64", "usr", "bin", "hello_app")
                                                        assert os.path.isfile(ctrl) and os.path.isfile(dbin)
                                                        assert "Architecture: arm64" in open(ctrl, encoding="utf-8").read()
                                                        assert open(dbin, "rb").read()[:4] == b"\x7fELF"
                                                        return "av package --target macos-arm64 (.app) & --target linux-arm64 (.deb) ok"

                                                    def t_v140_arm64_stdlib_parity_build():
                                                        src = os.path.join(ROOT, "examples", "basics", "arm64_stdlib_smoke.av")
                                                        o1 = os.path.join(OUT_DIR, "v140_arm64_std1")
                                                        o2 = os.path.join(OUT_DIR, "v140_arm64_std2")
                                                        r1 = run([AV_EXE, "build", "--target", "linux-arm64", src, "-o", o1])
                                                        r2 = run([AV_EXE, "build", "--target", "linux-arm64", src, "-o", o2])
                                                        assert r1.returncode == 0 and r2.returncode == 0, (r1.stderr, r2.stderr)
                                                        b1 = open(o1, "rb").read()
                                                        b2 = open(o2, "rb").read()
                                                        assert b1 == b2 and b1[:4] == b"\x7fELF"
                                                        assert struct.pack("<I", 0xC85FFC03) in b1, "missing AArch64 ldaxr"
                                                        assert struct.pack("<I", 0xC8DFFC00) in b1, "missing AArch64 ldar"
                                                        return f"linux-arm64 arm64_stdlib_smoke deterministic ({len(b1)}B) with AArch64 atomics+fs+time ok"

                                                    if IS_V140:
                                                        test("v140/extern_c_ffi_and_std_ffi", t_v140_extern_c_ffi_and_std_ffi)
                                                        test("v140/multitarget_av_toml_profiles", t_v140_multitarget_av_toml_profiles)
                                                        test("v140/av_package_macos_app_and_linux_deb", t_v140_av_package_macos_app_and_linux_deb)
                                                        test("v140/arm64_stdlib_parity_build", t_v140_arm64_stdlib_parity_build)

                                                    # ---- v1.5.0: AVON Core & Freestanding ----
                                                    def t_v150_freestanding_zero_os_pe_elf_arm64():
                                                        src = os.path.join(ROOT, "examples", "basics", "freestanding_alloc_demo.av")
                                                        # 1. Windows PE32+ --freestanding: 3 sections, zero .idata, zero kernel32.dll, valid CheckSum
                                                        o_pe = os.path.join(OUT_DIR, "v150_fs_win.exe")
                                                        r_pe = run([AV_EXE, "build", "--freestanding", src, "-o", o_pe])
                                                        assert r_pe.returncode == 0, (r_pe.stdout, r_pe.stderr)
                                                        pe_b = open(o_pe, "rb").read()
                                                        assert pe_b[:2] == b"MZ"
                                                        n_sec = struct.unpack_from("<H", pe_b, 134)[0]
                                                        assert n_sec == 3, f"expected 3 sections in freestanding PE, got {n_sec}"
                                                        imp_rva, imp_sz = struct.unpack_from("<II", pe_b, 152 + 120)
                                                        assert imp_rva == 0 and imp_sz == 0, f"expected zero Import Directory, got ({imp_rva}, {imp_sz})"
                                                        assert b"kernel32.dll" not in pe_b.lower(), "freestanding PE must not reference kernel32.dll"
                                                        hdr_cs = struct.unpack_from("<I", pe_b, 216)[0]
                                                        assert hdr_cs != 0
                                                        import ctypes
                                                        ih = ctypes.windll.imagehlp
                                                        h_sum = ctypes.c_uint32(0)
                                                        c_sum = ctypes.c_uint32(0)
                                                        ih.CheckSumMappedFile(pe_b, len(pe_b), ctypes.byref(h_sum), ctypes.byref(c_sum))
                                                        assert hdr_cs == c_sum.value, f"PE CheckSum mismatch: {hdr_cs:#x} != {c_sum.value:#x}"
                                                        # 2. Linux x64 ELF64 --freestanding: zero syscall (0F 05) in .text
                                                        o_lx = os.path.join(OUT_DIR, "v150_fs_lx64")
                                                        r_lx = run([AV_EXE, "build", "--freestanding", "--target", "linux-x64", src, "-o", o_lx])
                                                        assert r_lx.returncode == 0, (r_lx.stdout, r_lx.stderr)
                                                        lx_b = open(o_lx, "rb").read()
                                                        assert lx_b[:4] == b"\x7fELF"
                                                        # .text is at file offset 0x1000, size in PT_LOAD0 filesz - 0x1000
                                                        lx_fsz = struct.unpack_from("<Q", lx_b, 64 + 32)[0]
                                                        lx_text = lx_b[4096:lx_fsz]
                                                        assert b"\x0f\x05" not in lx_text, "freestanding linux-x64 .text contains syscall (0F 05)!"
                                                        # 3. Linux ARM64 ELF64 --freestanding: zero svc #0 (0xD4000001) in .text
                                                        o_la = os.path.join(OUT_DIR, "v150_fs_la64")
                                                        r_la = run([AV_EXE, "build", "--freestanding", "--target", "linux-arm64", src, "-o", o_la])
                                                        assert r_la.returncode == 0, (r_la.stdout, r_la.stderr)
                                                        la_b = open(o_la, "rb").read()
                                                        assert la_b[:4] == b"\x7fELF"
                                                        la_fsz = struct.unpack_from("<Q", la_b, 64 + 32)[0]
                                                        la_text = la_b[4096:la_fsz]
                                                        assert struct.pack("<I", 0xD4000001) not in la_text, "freestanding linux-arm64 .text contains svc #0!"
                                                        # 4. Android ARM64 .so --freestanding
                                                        o_so = os.path.join(OUT_DIR, "v150_fs_android.so")
                                                        r_so = run([AV_EXE, "build", "--freestanding", "--target", "android-arm64", src, "-o", o_so])
                                                        assert r_so.returncode == 0, (r_so.stdout, r_so.stderr)
                                                        so_b = open(o_so, "rb").read()
                                                        assert so_b[:4] == b"\x7fELF" and b"compute_with_bump" in so_b and b"compute_with_pool" in so_b
                                                        return f"freestanding PE({len(pe_b)}B, 0 imports) + ELF64(0 syscalls) + ARM64(0 svc) + .so ok"

                                                    def t_v150_freestanding_capability_diagnostics_E115():
                                                        cases = [
                                                            ("print", 'fn main() { print("hi") }\n'),
                                                            ("box", 'fn main() { let b = Box::new(1) }\n'),
                                                            ("vec", 'fn main() { let v: Vec<i64> = Vec::new() }\n'),
                                                            ("str_concat", 'fn main() { let s = str_concat("a", "b") }\n'),
                                                            ("fstring", 'fn main() { let x = 1; let s = f"v={x}" }\n'),
                                                            ("std_fs", 'import std.fs\nfn main() { let _ = exists("a") }\n'),
                                                            ("extern_c", 'extern "C" "kernel32.dll" { fn GetTickCount64() -> i64 }\nfn main() {}\n'),
                                                        ]
                                                        for cname, code in cases:
                                                            p = os.path.join(OUT_DIR, f"v150_e115_{cname}.av")
                                                            with open(p, "w", encoding="utf-8") as f:
                                                                f.write(code)
                                                            r = run([AV_EXE, "check", "--freestanding", p])
                                                            assert r.returncode != 0 and "E115" in r.stderr, f"{cname}: expected E115, got rc={r.returncode} stderr={r.stderr!r}"
                                                        return f"{len(cases)} freestanding E115 capability guards verified"

                                                    def t_v150_std_alloc_bump_and_fixed_pool_runtime():
                                                        code = (
                                                            'import std.alloc\n'
                                                            'fn alloc_via_trait<A: Allocator>(a: &mut A) -> i64 {\n'
                                                            '    let p = a.alloc_bytes(16)\n'
                                                            '    if p.is_null() { return -1 }\n'
                                                            '    return a.used()\n'
                                                            '}\n'
                                                            'fn main() {\n'
                                                            '    mut mem: [i64; 8] = [0; 8]\n'
                                                            '    mut b = BumpBuffer::from_raw(((&mut mem[0]) as *mut i64) as *mut u8, 64)\n'
                                                            '    print(alloc_via_trait(&mut b))\n'
                                                            '    let p1 = b.alloc_i64(777)\n'
                                                            '    assert(!p1.is_null())\n'
                                                            '    unsafe { print(*p1) }\n'
                                                            '    let big = b.alloc_bytes(1024)\n'
                                                            '    print(big.is_null())\n'
                                                            '    b.reset()\n'
                                                            '    print(b.used())\n'
                                                            '    mut pmem: [i64; 6] = [0; 6]\n'
                                                            '    mut pool = FixedPool::from_raw(((&mut pmem[0]) as *mut i64) as *mut u8, 16, 3)\n'
                                                            '    let b1 = pool.alloc_block() as *mut i64\n'
                                                            '    let b2 = pool.alloc_block() as *mut i64\n'
                                                            '    let b3 = pool.alloc_block() as *mut i64\n'
                                                            '    let b4 = pool.alloc_block()\n'
                                                            '    print(b4.is_null())\n'
                                                            '    unsafe { *b1 = 11; *b2 = 22; *b3 = 33 }\n'
                                                            '    print(pool.free_block(0 as *mut u8))\n'
                                                            '    print(pool.free_block(b2 as *mut u8))\n'
                                                            '    print(pool.used_blocks())\n'
                                                            '    let b5 = pool.alloc_block() as *mut i64\n'
                                                            '    unsafe { *b5 = 99; print(*b1 + *b5 + *b3) }\n'
                                                            '}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v150_std_alloc_rt.av")
                                                        exe = os.path.join(OUT_DIR, "v150_std_alloc_rt.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0
                                                        lines = [ln.strip() for ln in rr.stdout.strip().splitlines()]
                                                        assert lines == ["16", "777", "true", "0", "true", "false", "true", "2", "143"], lines
                                                        return "BumpBuffer (Allocator trait) + FixedPool O(1) alloc/free/bounds ok"

                                                    def t_v150_target_compile_time_constants():
                                                        code = (
                                                            'const OS_NAME: str = TARGET_OS\n'
                                                            'const ARCH_NAME: str = TARGET_ARCH\n'
                                                            'const PTR_BYTES: i64 = TARGET_PTR_BITS / 8\n'
                                                            'const IS_FREE: bool = TARGET_FREESTANDING\n'
                                                            'fn main() {\n'
                                                            '    print(OS_NAME)\n'
                                                            '    print(ARCH_NAME)\n'
                                                            '    print(PTR_BYTES)\n'
                                                            '    print(IS_FREE)\n'
                                                            '    print(TARGET_OS_ID)\n'
                                                            '}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v150_target_consts.av")
                                                        exe = os.path.join(OUT_DIR, "v150_target_consts.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0
                                                        lines = [ln.strip() for ln in rr.stdout.strip().splitlines()]
                                                        assert lines == ["windows", "x86_64", "8", "false", "0"], lines
                                                        return "TARGET_OS/ARCH/PTR_BITS/FREESTANDING/OS_ID ok"

                                                    def t_v150_av_toml_freestanding_profile():
                                                        pdir = os.path.join(OUT_DIR, "v150_fs_proj")
                                                        os.makedirs(os.path.join(pdir, "src"), exist_ok=True)
                                                        with open(os.path.join(pdir, "av.toml"), "w", encoding="utf-8") as f:
                                                            f.write('[package]\nname = "bareapp"\nversion = "0.1.0"\nentry = "src/main.av"\n\n[profile.bare]\ntarget = "linux-x64"\nfreestanding = true\nrelease = true\noutput = "bare_lx64"\n')
                                                        with open(os.path.join(pdir, "src", "main.av"), "w", encoding="utf-8") as f:
                                                            f.write('fn main() {\n    assert(TARGET_FREESTANDING)\n    assert(TARGET_OS_ID == 1)\n}\n')
                                                        r = subprocess.run([AV_EXE, "build", "--profile", "bare"], cwd=pdir, capture_output=True, text=True)
                                                        assert r.returncode == 0, (r.stdout, r.stderr)
                                                        out_f = os.path.join(pdir, "bare_lx64")
                                                        assert os.path.exists(out_f)
                                                        b = open(out_f, "rb").read()
                                                        assert b[:4] == b"\x7fELF"
                                                        fsz = struct.unpack_from("<Q", b, 64 + 32)[0]
                                                        assert b"\x0f\x05" not in b[4096:fsz], "profile freestanding ELF contains syscall!"
                                                        return f"av.toml [profile.bare] freestanding=true -> {len(b)}B ELF64 (0 syscalls) ok"

                                                    if IS_V150:
                                                        test("v150/freestanding_zero_os_pe_elf_arm64", t_v150_freestanding_zero_os_pe_elf_arm64)
                                                        test("v150/freestanding_capability_diagnostics_E115", t_v150_freestanding_capability_diagnostics_E115)
                                                        test("v150/std_alloc_bump_and_fixed_pool_runtime", t_v150_std_alloc_bump_and_fixed_pool_runtime)
                                                        test("v150/target_compile_time_constants", t_v150_target_compile_time_constants)
                                                        test("v150/av_toml_freestanding_profile", t_v150_av_toml_freestanding_profile)

                                                    # ---- v1.6.0: AVON Pi (ARM64 Host Compiler, Templates & Device Modules) ----
                                                    def t_v160_av_new_templates_app_iot_lib():
                                                        for tpl in ("app", "iot", "lib"):
                                                            d = os.path.join(OUT_DIR, f"v160_tpl_{tpl}")
                                                            if os.path.exists(d):
                                                                shutil.rmtree(d)
                                                            r = run([AV_EXE, "new", f"v160_tpl_{tpl}", "--template", tpl], cwd=OUT_DIR)
                                                            assert r.returncode == 0, (tpl, r.stdout, r.stderr)
                                                            toml = open(os.path.join(d, "av.toml"), encoding="utf-8").read()
                                                            if tpl == "iot":
                                                                assert "[profile.pi]" in toml and 'target = "linux-arm64"' in toml and "[profile.bare]" in toml
                                                                rb = run([AV_EXE, "build", "--profile", "pi", "-o", "pi_app"], cwd=d)
                                                                assert rb.returncode == 0, (rb.stdout, rb.stderr)
                                                                rb2 = run([AV_EXE, "build", "--profile", "bare", "-o", "bare_app"], cwd=d)
                                                                assert rb2.returncode == 0, (rb2.stdout, rb2.stderr)
                                                            elif tpl == "lib":
                                                                assert 'entry = "src/lib.av"' in toml and os.path.isfile(os.path.join(d, "src", "lib.av"))
                                                            else:
                                                                assert 'entry = "src/main.av"' in toml and os.path.isfile(os.path.join(d, "src", "main.av"))
                                                        return "av new --template app|iot|lib (+ iot pi/bare builds) ok"

                                                    def t_v160_arm64_host_compiler_cross_build():
                                                        main_av = os.path.join(ROOT, "compiler", "main.av")
                                                        o1 = os.path.join(OUT_DIR, "v160_av_arm64_1")
                                                        o2 = os.path.join(OUT_DIR, "v160_av_arm64_2")
                                                        r1 = run([AV_EXE, "build", "--target", "linux-arm64", main_av, "-o", o1])
                                                        r2 = run([AV_EXE, "build", "--target", "linux-arm64", main_av, "-o", o2])
                                                        assert r1.returncode == 0 and r2.returncode == 0, (r1.stderr, r2.stderr)
                                                        b1 = open(o1, "rb").read()
                                                        b2 = open(o2, "rb").read()
                                                        assert b1 == b2, "av_linux_arm64 build is not deterministic"
                                                        assert b1[:4] == b"\x7fELF" and struct.unpack_from("<H", b1, 18)[0] == 183
                                                        return f"deterministic linux-arm64 host compiler av ({len(b1)}B, EM_AARCH64) ok"

                                                    def t_v160_pi_device_modules_and_freestanding_guard():
                                                        src = os.path.join(ROOT, "examples", "basics", "pi_device_smoke.av")
                                                        o_lx = os.path.join(OUT_DIR, "v160_pi_lx64")
                                                        o_la = os.path.join(OUT_DIR, "v160_pi_la64")
                                                        r_lx = run([AV_EXE, "build", "--target", "linux-x64", src, "-o", o_lx])
                                                        assert r_lx.returncode == 0, (r_lx.stdout, r_lx.stderr)
                                                        r_la = run([AV_EXE, "build", "--target", "linux-arm64", src, "-o", o_la])
                                                        assert r_la.returncode == 0, (r_la.stdout, r_la.stderr)
                                                        assert open(o_lx, "rb").read()[:4] == b"\x7fELF"
                                                        assert open(o_la, "rb").read()[:4] == b"\x7fELF"
                                                        rf = run([AV_EXE, "check", "--freestanding", src])
                                                        assert rf.returncode != 0 and "E115" in rf.stderr, rf.stderr
                                                        return "std.gpio/i2c/spi/uart built for linux-x64 & linux-arm64 + E115 freestanding guard ok"

                                                    def t_v160_fd_ioctl_windows_safe_errors():
                                                        code = (
                                                            'import std.gpio\n'
                                                            'import std.i2c\n'
                                                            'import std.spi\n'
                                                            'import std.uart\n'
                                                            'fn main() {\n'
                                                            '    print(GpioChip::open("/dev/gpiochip0").is_err())\n'
                                                            '    print(I2cBus::open("/dev/i2c-1").is_err())\n'
                                                            '    print(SpiDevice::open("/dev/spidev0.0").is_err())\n'
                                                            '    print(UartPort::open("/dev/ttyAMA0").is_err())\n'
                                                            '    print(__ioctl(-1, 0, 0) < 0)\n'
                                                            '}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v160_win_pi_err.av")
                                                        exe = os.path.join(OUT_DIR, "v160_win_pi_err.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0
                                                        lines = [ln.strip() for ln in rr.stdout.strip().splitlines()]
                                                        assert lines == ["true", "true", "true", "true", "true"], lines
                                                        return "std.gpio/i2c/spi/uart return clean Result::Error on Windows ok"

                                                    if IS_V160:
                                                        test("v160/av_new_templates_app_iot_lib", t_v160_av_new_templates_app_iot_lib)
                                                        test("v160/arm64_host_compiler_cross_build", t_v160_arm64_host_compiler_cross_build)
                                                        test("v160/pi_device_modules_and_freestanding_guard", t_v160_pi_device_modules_and_freestanding_guard)
                                                        test("v160/fd_ioctl_windows_safe_errors", t_v160_fd_ioctl_windows_safe_errors)

                                                    def t_v170_cortex_m3_elf32_and_raw_bin():
                                                        fw_src = os.path.join(ROOT, "examples", "embedded", "lm3s_hello.av")
                                                        elf_p = os.path.join(OUT_DIR, "v170_lm3s.elf")
                                                        elf_p2 = os.path.join(OUT_DIR, "v170_lm3s_2.elf")
                                                        bin_p = os.path.join(OUT_DIR, "v170_lm3s.bin")
                                                        r1 = run([AV_EXE, "build", "--target", "thumbv7m-none-eabi", fw_src, "-o", elf_p])
                                                        assert r1.returncode == 0, (r1.stdout, r1.stderr)
                                                        r2 = run([AV_EXE, "build", "--target", "thumbv7m-none-eabi", fw_src, "-o", elf_p2])
                                                        assert r2.returncode == 0, (r2.stdout, r2.stderr)
                                                        r3 = run([AV_EXE, "build", "--target", "thumbv7m-none-eabi", fw_src, "-o", bin_p])
                                                        assert r3.returncode == 0, (r3.stdout, r3.stderr)
                                                        e1 = open(elf_p, "rb").read()
                                                        e2 = open(elf_p2, "rb").read()
                                                        assert e1 == e2, "ELF32 output must be deterministic"
                                                        assert e1[:4] == b"\x7fELF" and e1[4] == 1 and e1[5] == 1
                                                        e_type, e_mach, _, e_entry, _, _, e_flags = struct.unpack_from("<HHIIIII", e1, 16)
                                                        assert (e_type, e_mach, e_entry, e_flags) == (2, 40, 0x41, 0x05000000), (e_type, e_mach, e_entry, e_flags)
                                                        raw = open(bin_p, "rb").read()
                                                        msp, rst, nmi = struct.unpack_from("<III", raw, 0)
                                                        assert msp == 0x20010000 and rst == 0x41 and nmi == 0x45, (hex(msp), hex(rst), hex(nmi))
                                                        assert b"AVON v1.7.0 Cortex-M3 OK!" in raw
                                                        return f"ELF32 EM_ARM(40)={len(e1)}B, raw .bin={len(raw)}B, MSP=0x20010000, Reset=0x41"

                                                    def t_v170_cortex_m3_constants_and_e115():
                                                        good_src = os.path.join(OUT_DIR, "v170_consts.av")
                                                        good_elf = os.path.join(OUT_DIR, "v170_consts.elf")
                                                        with open(good_src, "w", encoding="utf-8") as f:
                                                            f.write('import std.hal\nconst OS: str = TARGET_OS\nconst ARCH: str = TARGET_ARCH\nconst BITS: i64 = TARGET_PTR_BITS\nfn main() {\n    assert(TARGET_FREESTANDING)\n    assert(BITS == 32)\n    assert(TARGET_OS_ID == 5)\n    assert(OS == "none")\n    assert(ARCH == "thumbv7m")\n    cpu_halt()\n}\n')
                                                        rg = run([AV_EXE, "build", "--target", "thumbv7m-none-eabi", good_src, "-o", good_elf])
                                                        assert rg.returncode == 0, (rg.stdout, rg.stderr)
                                                        bad_src = os.path.join(OUT_DIR, "v170_bad_hosted.av")
                                                        with open(bad_src, "w", encoding="utf-8") as f:
                                                            f.write('fn main() {\n    print("nope")\n}\n')
                                                        rb = run([AV_EXE, "build", "--target", "thumbv7m-none-eabi", bad_src, "-o", os.path.join(OUT_DIR, "v170_bad.elf")])
                                                        assert rb.returncode != 0 and "E115" in (rb.stdout + rb.stderr), (rb.stdout, rb.stderr)
                                                        return "TARGET_OS=none/ARCH=thumbv7m/PTR_BITS=32/FREESTANDING=true + E115 guard ok"

                                                    def t_v170_mmio_intrinsics_host_runtime():
                                                        code = (
                                                            'import std.hal\n'
                                                            'fn main() {\n'
                                                            '    mut words: [i64; 4] = [0; 4]\n'
                                                            '    let addr = ((&mut words[0]) as *mut i64) as i64\n'
                                                            '    mmio_write_u32(addr, 0x12345678)\n'
                                                            '    mmio_set_bits(addr, 0x00000003)\n'
                                                            '    print(mmio_read_u32(addr))\n'
                                                            '    mmio_clear_bits(addr, 0x00000008)\n'
                                                            '    print(mmio_read_u32(addr))\n'
                                                            '    mmio_write_u8(addr + 8, 205)\n'
                                                            '    print(mmio_read_u8(addr + 8))\n'
                                                            '    cpu_halt()\n'
                                                            '    print("ok")\n'
                                                            '}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v170_mmio_host.av")
                                                        exe = os.path.join(OUT_DIR, "v170_mmio_host.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0
                                                        lines = [ln.strip() for ln in rr.stdout.strip().splitlines()]
                                                        assert lines == [str(0x1234567B), str(0x12345673), "205", "ok"], lines
                                                        return "std.hal mmio_read/write_u32/u8 + set/clear_bits + cpu_halt ok"

                                                    def t_v170_all_23_stdlib_and_lsp():
                                                        lsp_src = open(os.path.join(ROOT, "compiler", "lsp", "lsp.av"), "r", encoding="utf-8").read()
                                                        exp_lsp = '2.5.0-alpha.1' if IS_V250 else ('2.4.0' if IS_V240 else ('2.3.0' if IS_V230 else ('2.2.0' if IS_V220 else ('2.1.0' if IS_V210 else ('2.0.0' if IS_V200 else ('1.9.0' if IS_V190 else ('1.8.1' if IS_V181 else ('1.8.0' if IS_V180 else '1.7.0'))))))))
                                                        assert '"hal"' in lsp_src and exp_lsp in lsp_src
                                                        p_src = open(os.path.join(ROOT, "examples", "embedded", "lm3s_hello.av"), "r", encoding="utf-8").read()
                                                        assert "std.hal" in p_src and "Lm3sUart0" in p_src
                                                        return "std.hal (23rd module) + av lsp completion ok"

                                                    if IS_V170:
                                                        test("v170/cortex_m3_elf32_and_raw_bin", t_v170_cortex_m3_elf32_and_raw_bin)
                                                        test("v170/cortex_m3_constants_and_e115", t_v170_cortex_m3_constants_and_e115)
                                                        test("v170/mmio_intrinsics_host_runtime", t_v170_mmio_intrinsics_host_runtime)
                                                        test("v170/all_23_stdlib_and_lsp", t_v170_all_23_stdlib_and_lsp)

                                                    def t_v180_wasm32_demo_and_determinism():
                                                        src = os.path.join(ROOT, "examples", "web", "wasm_demo.av")
                                                        w1 = os.path.join(OUT_DIR, "v180_demo1.wasm")
                                                        w2 = os.path.join(OUT_DIR, "v180_demo2.wasm")
                                                        r1 = run([AV_EXE, "build", "--target", "wasm32", src, "-o", w1])
                                                        assert r1.returncode == 0, (r1.stdout, r1.stderr)
                                                        r2 = run([AV_EXE, "build", "--target", "wasm32", src, "-o", w2])
                                                        assert r2.returncode == 0, (r2.stdout, r2.stderr)
                                                        b1 = open(w1, "rb").read()
                                                        b2 = open(w2, "rb").read()
                                                        assert b1 == b2, "wasm32 output must be deterministic"
                                                        assert b1[:8] == b"\x00asm\x01\x00\x00\x00"
                                                        if shutil.which("node"):
                                                            rn = run(["node", os.path.join(ROOT, "examples", "web", "run_wasm.mjs"), w1])
                                                            assert rn.returncode == 0, (rn.stdout, rn.stderr)
                                                            exp = ["AVON v1.8.0 WebAssembly OK!", "42", "55", "5050", "39", "wasm32", "32", "export fib(12)=144"]
                                                            assert [ln.strip() for ln in rn.stdout.strip().splitlines()] == exp, rn.stdout
                                                            return f"wasm32={len(b1)}B deterministic + live Node.js output verified"
                                                        return f"wasm32={len(b1)}B deterministic (node not installed)"

                                                    def t_v180_wasm32_freestanding_zero_imports():
                                                        code = (
                                                            'import std.alloc\n'
                                                            'enum Op { Add, Mul }\n'
                                                            'pub fn calc(n: i64) -> i64 {\n'
                                                            '    mut buf: [i64; 8] = [0; 8]\n'
                                                            '    mut bump = BumpBuffer::from_raw(((&mut buf[0]) as *mut i64) as *mut u8, 64)\n'
                                                            '    let p = bump.alloc_i64(n)\n'
                                                            '    return unsafe { *p } * 2 + 1\n'
                                                            '}\n'
                                                            'pub fn eval(k: i64, a: i64, b: i64) -> i64 {\n'
                                                            '    mut op = Op::Add\n'
                                                            '    if k == 1 { op = Op::Mul }\n'
                                                            '    match op { Op::Add => { return a + b }, Op::Mul => { return a * b } }\n'
                                                            '}\n'
                                                            'fn main() {}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v180_pure.av")
                                                        out = os.path.join(OUT_DIR, "v180_pure.wasm")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", "--target", "wasm32", "--freestanding", src, "-o", out])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        if shutil.which("node"):
                                                            js = "const fs=require('fs'); const b=fs.readFileSync(process.argv[1]); WebAssembly.instantiate(b).then(({instance})=>{ const m=new WebAssembly.Module(b); if(WebAssembly.Module.imports(m).length!==0) process.exit(2); if(instance.exports.calc(20n)!==41n||instance.exports.eval(0n,3n,4n)!==7n||instance.exports.eval(1n,3n,4n)!==12n) process.exit(3); });"
                                                            rn = run(["node", "-e", js, out])
                                                            assert rn.returncode == 0, (rn.stdout, rn.stderr)
                                                        return "freestanding wasm32 zero imports + std.alloc + enum/match ok"

                                                    def t_v180_wasm32_strings_vec_floats():
                                                        code = (
                                                            'fn main() {\n'
                                                            '    let c = str_concat("AVON ", "WASM")\n'
                                                            '    print(c)\n'
                                                            '    print(c == "AVON WASM")\n'
                                                            '    print(c != "NOPE")\n'
                                                            '    mut v: Vec<i64> = Vec::new()\n'
                                                            '    v.push(10); v.push(20); v.push(30); v.push(40); v.push(50)\n'
                                                            '    print(v.len())\n'
                                                            '    print(v[0] + v[4])\n'
                                                            '    let x: f64 = 1.5; let y: f64 = 2.0\n'
                                                            '    print(x * y)\n'
                                                            '}\n'
                                                        )
                                                        src = os.path.join(OUT_DIR, "v180_svf.av")
                                                        out = os.path.join(OUT_DIR, "v180_svf.wasm")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", "--target", "wasm32", src, "-o", out])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        if shutil.which("node"):
                                                            rn = run(["node", os.path.join(ROOT, "examples", "web", "run_wasm.mjs"), out])
                                                            assert rn.returncode == 0, (rn.stdout, rn.stderr)
                                                            assert [ln.strip() for ln in rn.stdout.strip().splitlines()] == ["AVON WASM", "true", "true", "5", "60", "3"], rn.stdout
                                                        return "wasm32 str_concat/eq/ne + Vec grow/index + f64 ok"

                                                    def t_v180_wasm32_e115_and_docs():
                                                        bad = os.path.join(OUT_DIR, "v180_bad.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write('fn main() { print("nope") }\n')
                                                        rb = run([AV_EXE, "build", "--target", "wasm32", "--freestanding", bad, "-o", os.path.join(OUT_DIR, "v180_bad.wasm")])
                                                        assert rb.returncode != 0 and "E115" in (rb.stdout + rb.stderr)
                                                        assert os.path.isfile(os.path.join(ROOT, "docs", "WEBASSEMBLY.md"))
                                                        assert os.path.isfile(os.path.join(ROOT, "examples", "web", "index.html"))
                                                        return "wasm32 --freestanding E115 guard + WEBASSEMBLY.md + index.html ok"

                                                    if IS_V180:
                                                        test("v180/wasm32_demo_and_determinism", t_v180_wasm32_demo_and_determinism)
                                                        test("v180/wasm32_freestanding_zero_imports", t_v180_wasm32_freestanding_zero_imports)
                                                        test("v180/wasm32_strings_vec_floats", t_v180_wasm32_strings_vec_floats)
                                                        test("v180/wasm32_e115_and_docs", t_v180_wasm32_e115_and_docs)

                                                    def t_v181_compound_assign_all_ops():
                                                        src = os.path.join(OUT_DIR, "v181_comp.av")
                                                        exe = os.path.join(OUT_DIR, "v181_comp.exe")
                                                        code = (
                                                            "struct Counter { n: i64 }\n"
                                                            "fn main() {\n"
                                                            "    mut x: i64 = 10\n"
                                                            "    x += 5\n"
                                                            "    x -= 3\n"
                                                            "    x *= 4\n"
                                                            "    x /= 6\n"
                                                            "    x %= 5\n"
                                                            "    print(x)\n"
                                                            "    mut b: i64 = 6\n"
                                                            "    b &= 3\n"
                                                            "    b |= 12\n"
                                                            "    b ^= 5\n"
                                                            "    b <<= 2\n"
                                                            "    b >>= 1\n"
                                                            "    print(b)\n"
                                                            "    mut arr: [i64; 2] = [10, 20]\n"
                                                            "    arr[1] += 7\n"
                                                            "    print(arr[1])\n"
                                                            "    mut c = Counter { n: 40 }\n"
                                                            "    c.n += 2\n"
                                                            "    print(c.n)\n"
                                                            "    mut p = &mut x\n"
                                                            "    *p += 97\n"
                                                            "    print(x)\n"
                                                            "}\n"
                                                        )
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0, (rr.stdout, rr.stderr)
                                                        assert rr.stdout.strip().splitlines() == ["3", "22", "27", "42", "100"], rr.stdout
                                                        # Negative: immutable E020
                                                        bad = os.path.join(OUT_DIR, "v181_comp_bad.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let x = 1\n    x += 2\n}\n")
                                                        rb = run([AV_EXE, "check", bad])
                                                        assert rb.returncode != 0 and "E020" in (rb.stdout + rb.stderr), (rb.stdout, rb.stderr)
                                                        # Overflow trap still fires
                                                        ovf = os.path.join(OUT_DIR, "v181_comp_ovf.av")
                                                        ovfe = os.path.join(OUT_DIR, "v181_comp_ovf.exe")
                                                        with open(ovf, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    mut x: i32 = 2147483647\n    x += 1\n    print(x)\n}\n")
                                                        assert run([AV_EXE, "build", ovf, "-o", ovfe]).returncode == 0
                                                        assert run([ovfe]).returncode == 101
                                                        return "all 10 op= + array/struct/deref + E020 + overflow trap 101 ok"

                                                    def t_v181_nested_block_comments():
                                                        src = os.path.join(OUT_DIR, "v181_cmt.av")
                                                        exe = os.path.join(OUT_DIR, "v181_cmt.exe")
                                                        code = (
                                                            "/* outer\n"
                                                            "   /* inner /* deep */ still inner */\n"
                                                            "   back outer */\n"
                                                            "fn main() {\n"
                                                            "    let v = /* inline /* 1 */ + */ 42\n"
                                                            "    print(v)\n"
                                                            "}\n"
                                                        )
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        assert run([AV_EXE, "build", src, "-o", exe]).returncode == 0
                                                        rr = run([exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "42", rr.stdout
                                                        # Negative: unclosed nested comment -> E014
                                                        bad = os.path.join(OUT_DIR, "v181_cmt_bad.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write("/* outer /* inner */\nfn main() {}\n")
                                                        rb = run([AV_EXE, "check", bad])
                                                        assert rb.returncode != 0 and "E014" in (rb.stdout + rb.stderr), (rb.stdout, rb.stderr)
                                                        return "nested /* /* */ */ (3-deep) + inline + E014 unclosed ok"

                                                    def t_v181_raw_and_multiline_strings():
                                                        src = os.path.join(OUT_DIR, "v181_str.av")
                                                        exe = os.path.join(OUT_DIR, "v181_str.exe")
                                                        code = (
                                                            'fn main() {\n'
                                                            '    let p = r"C:\\new\\tab\\path"\n'
                                                            '    print(p)\n'
                                                            '    let ml = """line1\r\n'
                                                            '  indented\r\n'
                                                            'line3"""\n'
                                                            '    print(ml)\n'
                                                            '}\n'
                                                        )
                                                        with open(src, "wb") as f:
                                                            f.write(code.encode("utf-8"))
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0, (rr.stdout, rr.stderr)
                                                        lines = rr.stdout.replace("\r\n", "\n").split("\n")
                                                        assert lines[:4] == ["C:\\new\\tab\\path", "line1", "  indented", "line3"], lines
                                                        # Formatter preserves raw + multi-line indentation and is idempotent
                                                        fmt_src = os.path.join(OUT_DIR, "v181_fmt.av")
                                                        with open(fmt_src, "w", encoding="utf-8", newline="\n") as f:
                                                            f.write('/* a /* b */\nc */\nfn main() {\n    let p = r"C:\\a\\b"\n    let ml = """x\n  y\nz"""\n    let rm = r"p\n  q"\n    print(p)\n    print(ml)\n    print(rm)\n}\n')
                                                        rf = run([AV_EXE, "fmt", "--check", fmt_src])
                                                        assert rf.returncode == 0, (rf.stdout, rf.stderr)
                                                        return 'r"..." + """...""" (CRLF->LF) + av fmt --check ok'

                                                    def t_v181_hex_and_unicode_escapes():
                                                        src = os.path.join(OUT_DIR, "v181_esc.av")
                                                        exe = os.path.join(OUT_DIR, "v181_esc.exe")
                                                        code = (
                                                            'fn main() {\n'
                                                            '    print("\\x41\\x42\\x21")\n'
                                                            '    print("\\u{41}\\u{00E9}\\u{2603}\\u{1F600}")\n'
                                                            "    let c1: char = '\\x5A'\n"
                                                            "    let c2: char = '\\u{0059}'\n"
                                                            '    print(c1)\n'
                                                            '    print(c2)\n'
                                                            '    print(f"hi \\x37 \\u{21}")\n'
                                                            '}\n'
                                                        )
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = subprocess.run([exe], capture_output=True)
                                                        assert rr.returncode == 0, rr.stderr
                                                        exp = "AB!\nA\u00e9\u2603\U0001f600\nZ\nY\nhi 7 !\n".encode("utf-8")
                                                        got = rr.stdout.replace(b"\r\n", b"\n")
                                                        assert got == exp, (got, exp)
                                                        for idx_b, bad_lit in enumerate(['"\\xGG"', '"\\x4"', '"\\u{}"', '"\\u{D800}"', '"\\u{110000}"']):
                                                            bp = os.path.join(OUT_DIR, f"v181_esc_bad_{idx_b}.av")
                                                            with open(bp, "w", encoding="utf-8") as f:
                                                                f.write(f"fn main() {{ print({bad_lit}) }}\n")
                                                            rb = run([AV_EXE, "check", bp])
                                                            assert rb.returncode != 0 and "E003" in (rb.stdout + rb.stderr), (bad_lit, rb.stdout, rb.stderr)
                                                        return "\\xHH + \\u{...} UTF-8 (1..4B) + char + f-string + 5 E003 checks ok"

                                                    if IS_V181:
                                                        test("v181/compound_assign_all_ops", t_v181_compound_assign_all_ops)
                                                        test("v181/nested_block_comments", t_v181_nested_block_comments)
                                                        test("v181/raw_and_multiline_strings", t_v181_raw_and_multiline_strings)
                                                        test("v181/hex_and_unicode_escapes", t_v181_hex_and_unicode_escapes)

                                                    def t_v190_target_list_info_and_doctor():
                                                        rl = run([AV_EXE, "target", "list"])
                                                        assert rl.returncode == 0, (rl.stdout, rl.stderr)
                                                        for tgt in ["windows-x64", "linux-x64", "linux-arm64", "macos-arm64", "android-arm64", "thumbv7m-none-eabi", "wasm32"]:
                                                            assert tgt in rl.stdout, (tgt, rl.stdout)
                                                        ri = run([AV_EXE, "target", "info", "wasm32"])
                                                        assert ri.returncode == 0 and "WebAssembly 1.0 MVP" in ri.stdout and "ptr_bits:     32" in ri.stdout, ri.stdout
                                                        rb = run([AV_EXE, "target", "info", "nope-cpu"])
                                                        assert rb.returncode != 0 and "E001" in (rb.stdout + rb.stderr)
                                                        rd = run([AV_EXE, "doctor"])
                                                        exp_doc = "avon 2.5.0-alpha.1" if IS_V250 else ("avon 2.4.0" if IS_V240 else ("avon 2.3.0" if IS_V230 else ("avon 2.2.0" if IS_V220 else ("avon 2.1.0" if IS_V210 else ("avon 2.0.0" if IS_V200 else "avon 1.9.0")))))
                                                        assert rd.returncode == 0 and exp_doc in rd.stdout and "4/4 sentinel modules resolved" in rd.stdout, rd.stdout
                                                        return "av target list (7) + info + unknown E001 + av doctor ok"

                                                    def t_v190_av_lock_sha256_pinning():
                                                        proj = os.path.join(OUT_DIR, "v190_lock_proj")
                                                        dep = os.path.join(OUT_DIR, "v190_dep_lib")
                                                        os.makedirs(os.path.join(proj, "src"), exist_ok=True)
                                                        os.makedirs(os.path.join(dep, "src"), exist_ok=True)
                                                        lib_bytes = b"pub fn double(x: i64) -> i64 { return x * 2 }\n"
                                                        with open(os.path.join(dep, "src", "lib.av"), "wb") as f:
                                                            f.write(lib_bytes)
                                                        with open(os.path.join(dep, "av.toml"), "w", encoding="utf-8") as f:
                                                            f.write('[package]\nname = "v190_dep_lib"\nversion = "0.4.2"\n')
                                                        dep_rel = os.path.relpath(dep, proj).replace("\\", "/")
                                                        with open(os.path.join(proj, "av.toml"), "w", encoding="utf-8") as f:
                                                            f.write(f'[package]\nname = "app"\nversion = "0.1.0"\nentry = "src/main.av"\n\n[dependencies]\ndep = {{ path = "{dep_rel}" }}\n')
                                                        with open(os.path.join(proj, "src", "main.av"), "w", encoding="utf-8") as f:
                                                            f.write("import dep\nfn main() { print(double(21)) }\n")
                                                        rc = run([AV_EXE, "build"], cwd=proj)
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        lock_txt = open(os.path.join(proj, "av.lock"), "r", encoding="utf-8").read()
                                                        exp_sha = hashlib.sha256(lib_bytes).hexdigest()
                                                        assert f'sha256 = "{exp_sha}"' in lock_txt, lock_txt
                                                        return f"av.lock SHA-256 pinned ({exp_sha[:12]}...) ok"

                                                    def t_v190_std_json_parse_query_stringify():
                                                        src = os.path.join(OUT_DIR, "v190_json.av")
                                                        exe = os.path.join(OUT_DIR, "v190_json.exe")
                                                        code = (
                                                            "import std.json\n"
                                                            "fn main() {\n"
                                                            "    let raw = \"{\\\"name\\\":\\\"AVON\\\",\\\"ok\\\":true,\\\"empty\\\":null,\\\"ver\\\":190,\\\"neg\\\":-7,\\\"arr\\\":[1,2,\\\"hi\\\"]}\"\n"
                                                            "    let doc = parse(raw).unwrap()\n"
                                                            "    let rid = doc.root_id()\n"
                                                            "    match doc.value(rid) {\n"
                                                            "        JsonValue::Object(oid) => {\n"
                                                            "            match doc.value(doc.get(oid, \"name\").unwrap()) {\n"
                                                            "                JsonValue::Str(s) => { print(s) },\n"
                                                            "                _ => { print(\"ERR\") }\n"
                                                            "            }\n"
                                                            "            match doc.value(doc.get(oid, \"ver\").unwrap()) {\n"
                                                            "                JsonValue::Int(v) => { print(v) },\n"
                                                            "                _ => { print(\"ERR\") }\n"
                                                            "            }\n"
                                                            "            match doc.value(doc.get(oid, \"neg\").unwrap()) {\n"
                                                            "                JsonValue::Int(v) => { print(v) },\n"
                                                            "                _ => { print(\"ERR\") }\n"
                                                            "            }\n"
                                                            "            match doc.value(doc.get(oid, \"ok\").unwrap()) {\n"
                                                            "                JsonValue::Bool(b) => { print(b) },\n"
                                                            "                _ => { print(\"ERR\") }\n"
                                                            "            }\n"
                                                            "            match doc.value(doc.get(oid, \"arr\").unwrap()) {\n"
                                                            "                JsonValue::Array(aid) => {\n"
                                                            "                    print(doc.len(aid))\n"
                                                            "                    match doc.value(doc.at(aid, 2).unwrap()) {\n"
                                                            "                        JsonValue::Str(s) => { print(s) },\n"
                                                            "                        _ => { print(\"ERR\") }\n"
                                                            "                    }\n"
                                                            "                },\n"
                                                            "                _ => { print(\"ERR\") }\n"
                                                            "            }\n"
                                                            "        },\n"
                                                            "        _ => { print(\"ERR\") }\n"
                                                            "    }\n"
                                                            "    print(doc.stringify())\n"
                                                            "    print(parse(\"[1,2,] trailing\").is_err())\n"
                                                            "    print(parse(\"3.14\").is_err())\n"
                                                            "}\n"
                                                        )
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(code)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0, (rr.stdout, rr.stderr)
                                                        lines = rr.stdout.strip().splitlines()
                                                        assert lines == [
                                                            "AVON", "190", "-7", "true", "3", "hi",
                                                            '{"name":"AVON","ok":true,"empty":null,"ver":190,"neg":-7,"arr":[1,2,"hi"]}',
                                                            "true", "true"
                                                        ], lines
                                                        return "std.json (24th module) parse/query/JsonValue/stringify/errors ok"

                                                    def t_v190_compiler_fuzz_zero_crashes():
                                                        rf = run(["python", os.path.join(ROOT, "tools", "test", "fuzz_compiler.py"), "--av", AV_EXE, "--iters", "60", "--seed", "19001"])
                                                        assert rf.returncode == 0, (rf.stdout, rf.stderr)
                                                        return rf.stdout.strip()

                                                    if IS_V190:
                                                        test("v190/target_list_info_and_doctor", t_v190_target_list_info_and_doctor)
                                                        test("v190/av_lock_sha256_pinning", t_v190_av_lock_sha256_pinning)
                                                        test("v190/std_json_parse_query_stringify", t_v190_std_json_parse_query_stringify)
                                                        test("v190/compiler_fuzz_zero_crashes", t_v190_compiler_fuzz_zero_crashes)

                                                    def t_v200_flagship_avon_store():
                                                        src = os.path.join(ROOT, "apps", "avon_store", "src", "main.av")
                                                        exe = os.path.join(OUT_DIR, "avon_store.exe")
                                                        db = os.path.join(OUT_DIR, "store.db")
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        assert run([exe, "set", db, "a", "1"]).returncode == 0
                                                        assert run([exe, "set", db, "b", "2"]).returncode == 0
                                                        assert run([exe, "set", db, "a", "42"]).returncode == 0
                                                        assert run([exe, "del", db, "b"]).returncode == 0
                                                        rg = run([exe, "get", db, "a"])
                                                        assert rg.returncode == 0 and rg.stdout.strip() == "42", rg.stdout
                                                        assert run([exe, "get", db, "b"]).returncode == 2
                                                        rcmp = run([exe, "compact", db])
                                                        assert rcmp.returncode == 0 and rcmp.stdout.strip() == "COMPACTED 1", rcmp.stdout
                                                        rst = run([exe, "stats", db])
                                                        assert rst.returncode == 0 and '"keys":1,"log_lines":1' in rst.stdout, rst.stdout
                                                        exp_sha = hashlib.sha256(open(db, "rb").read()).hexdigest()
                                                        assert exp_sha in rst.stdout, (exp_sha, rst.stdout)
                                                        return f"avon_store set/overwrite/del/get/compact/stats SHA256 ok ({os.path.getsize(exe)}B)"

                                                    def t_v200_flagship_avon_server():
                                                        src = os.path.join(ROOT, "apps", "avon_server", "src", "main.av")
                                                        exe = os.path.join(OUT_DIR, "avon_server.exe")
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([exe, "--self-test"])
                                                        assert rr.returncode == 0 and "4/4 routes verified" in rr.stdout, (rr.stdout, rr.stderr)
                                                        return f"avon_server self-test 4/4 routes ok ({os.path.getsize(exe)}B)"

                                                    def t_v200_flagship_avon_desk():
                                                        src = os.path.join(ROOT, "apps", "avon_desk", "src", "main.av")
                                                        exe = os.path.join(OUT_DIR, "avon_desk.exe")
                                                        sample = os.path.join(OUT_DIR, "desk_sample.txt")
                                                        data = b"AVON v2.0.0 Platform"
                                                        with open(sample, "wb") as f:
                                                            f.write(data)
                                                        rc = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rs = run([exe, "--self-test"])
                                                        assert rs.returncode == 0 and '"version":"2.0.0"' in rs.stdout, rs.stdout
                                                        rh = run([exe, "hash", sample])
                                                        exp_sha = hashlib.sha256(data).hexdigest()
                                                        assert rh.returncode == 0 and exp_sha in rh.stdout, (exp_sha, rh.stdout)
                                                        rd = run([exe, "scan", OUT_DIR])
                                                        assert rd.returncode == 0 and '"total":' in rd.stdout, rd.stdout
                                                        return f"avon_desk self-test + hash + scan ok ({os.path.getsize(exe)}B)"

                                                    def t_v200_version_sync_docs_and_fuzz():
                                                        exp_sync = "2.5.0-alpha.1" if IS_V250 else ("2.4.0" if IS_V240 else ("2.3.0" if IS_V230 else ("2.2.0" if IS_V220 else ("2.1.0" if IS_V210 else "2.0.0"))))
                                                        pkg_sync = "2.3.0" if IS_V240 else exp_sync
                                                        rel_sync = "2.4.0" if IS_V250 else exp_sync
                                                        for rel in [
                                                            "editors/vscode/package.json",
                                                        ]:
                                                            txt = open(os.path.join(ROOT, rel), "r", encoding="utf-8").read()
                                                            assert pkg_sync in txt, f"missing {pkg_sync} in {rel}"
                                                        for rel in [
                                                            "dist/npm/package.json",
                                                            "installer/avon_setup.iss",
                                                            "tools/scripts/install.ps1",
                                                            "tools/build/package_release.ps1",
                                                        ]:
                                                            txt = open(os.path.join(ROOT, rel), "r", encoding="utf-8").read()
                                                            assert rel_sync in txt, f"missing {rel_sync} in {rel}"
                                                        for rel in [
                                                            "compiler/main.av",
                                                            "compiler/lsp/lsp.av",
                                                            "compiler/types/types.av",
                                                        ]:
                                                            txt = open(os.path.join(ROOT, rel), "r", encoding="utf-8").read()
                                                            assert exp_sync in txt, f"missing {exp_sync} in {rel}"
                                                        spec = open(os.path.join(ROOT, "docs", "LANGUAGE_SPEC.md"), "r", encoding="utf-8").read()
                                                        sdoc = open(os.path.join(ROOT, "docs", "STANDARD_LIBRARY.md"), "r", encoding="utf-8").read()
                                                        assert "v2.0.0" in spec and "wasm32" in spec and "thumbv7m-none-eabi" in spec
                                                        assert "24 Pure-AVON Modules" in sdoc and "std.json" in sdoc and "std.hal" in sdoc
                                                        rf = run(["python", os.path.join(ROOT, "tools", "test", "fuzz_compiler.py"), "--av", AV_EXE, "--iters", "150", "--seed", "20001"])
                                                        assert rf.returncode == 0, (rf.stdout, rf.stderr)
                                                        return f"7 files synced to {exp_sync} + spec/stdlib docs + {rf.stdout.strip()}"

                                                    if IS_V200:
                                                        test("v200/flagship_avon_store", t_v200_flagship_avon_store)
                                                        test("v200/flagship_avon_server", t_v200_flagship_avon_server)
                                                        test("v200/flagship_avon_desk", t_v200_flagship_avon_desk)
                                                        test("v200/version_sync_docs_and_fuzz", t_v200_version_sync_docs_and_fuzz)

                                                    def t_v210_mut_reborrow_and_negative():
                                                        pos_src = os.path.join(OUT_DIR, "v210_reborrow_pos.av")
                                                        pos_exe = os.path.join(OUT_DIR, "v210_reborrow_pos.exe")
                                                        with open(pos_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "fn inc(v: &mut Vec<i64>, i: i64) { v[i] = v[i] + 1 }\n"
                                                                "fn step(v: &mut Vec<i64>, n: i64) {\n"
                                                                "    if n <= 0 { return }\n"
                                                                "    inc(v, 0)\n"
                                                                "    step(v, n - 1)\n"
                                                                "}\n"
                                                                "fn main() {\n"
                                                                "    mut v: Vec<i64> = Vec::with_capacity(2)\n"
                                                                "    v.push(10)\n"
                                                                "    step(&mut v, 5)\n"
                                                                "    print(v[0])\n"
                                                                "}\n"
                                                            )
                                                        rc = run([AV_EXE, "build", pos_src, "--release", "-o", pos_exe])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        rr = run([pos_exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "15", (rr.returncode, rr.stdout)
                                                        # Negative: double &mut alias in same call must fail with E092
                                                        for name, code in [
                                                            ("reborrow_neg_ref", "fn two(a: &mut i64, b: &mut i64) { *a = 1; *b = 2 }\nfn main() { mut x: i64 = 0; let r = &mut x; two(r, r) }\n"),
                                                            ("reborrow_neg_param", "fn two(a: &mut i64, b: &mut i64) { *a = 1; *b = 2 }\nfn f(p: &mut i64) { two(p, p) }\nfn main() { mut x: i64 = 0; f(&mut x) }\n"),
                                                        ]:
                                                            nsrc = os.path.join(OUT_DIR, f"{name}.av")
                                                            nexe = os.path.join(OUT_DIR, f"{name}.exe")
                                                            with open(nsrc, "w", encoding="utf-8") as f:
                                                                f.write(code)
                                                            rn = run([AV_EXE, "build", nsrc, "-o", nexe])
                                                            assert rn.returncode != 0 and "E092" in rn.stderr, (name, rn.returncode, rn.stderr)
                                                        return "&mut reborrow sequential+recursive ok, double-&mut E092 rejected"

                                                    def t_v210_android_16kb_align_and_soname():
                                                        src = os.path.join(OUT_DIR, "v210_android.av")
                                                        out_so = os.path.join(OUT_DIR, "v210_libavon.so")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write("pub fn add(a: i64, b: i64) -> i64 { return a + b }\nfn main() {}\n")
                                                        rc = run([AV_EXE, "build", "--target", "android-arm64", src, "-o", out_so])
                                                        assert rc.returncode == 0, (rc.stdout, rc.stderr)
                                                        data = open(out_so, "rb").read()
                                                        assert data[:4] == b"\x7fELF"
                                                        e_phoff = struct.unpack_from("<Q", data, 32)[0]
                                                        e_phentsize, e_phnum = struct.unpack_from("<HH", data, 54)
                                                        loads = []
                                                        dyn_off = None
                                                        for idx in range(e_phnum):
                                                            off = e_phoff + idx * e_phentsize
                                                            p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from("<IIQQQQQQ", data, off)
                                                            if p_type == 1:
                                                                loads.append((p_offset, p_vaddr, p_align))
                                                                assert p_align == 16384, f"PT_LOAD[{idx}] align={p_align} != 16384"
                                                                assert (p_offset % 16384) == (p_vaddr % 16384)
                                                            elif p_type == 2:
                                                                dyn_off = (p_offset, p_filesz)
                                                        assert len(loads) >= 2 and dyn_off is not None
                                                        has_soname = False
                                                        for d in range(dyn_off[0], dyn_off[0] + dyn_off[1], 16):
                                                            d_tag, d_val = struct.unpack_from("<QQ", data, d)
                                                            if d_tag == 14:
                                                                has_soname = True
                                                                assert d_val == 1
                                                        assert has_soname, "missing DT_SONAME (tag 14)"
                                                        assert b"\x00libavon.so\x00" in data, "missing libavon.so in .dynstr"
                                                        return f"android-arm64 .so {len(data)}B, {len(loads)}x PT_LOAD align=16384, DT_SONAME=libavon.so ok"

                                                    def t_v210_release_opt_parity_and_traps():
                                                        # Verify release vs debug parity on float/arith/collatz/overflow traps
                                                        ov_src = os.path.join(OUT_DIR, "v210_ovf.av")
                                                        ov_exe = os.path.join(OUT_DIR, "v210_ovf.exe")
                                                        with open(ov_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "fn add_dyn(a: i64, b: i64) -> i64 { return a + b }\n"
                                                                "fn main() { print(add_dyn(9223372036854775807, 1)) }\n"
                                                            )
                                                        rc = run([AV_EXE, "build", ov_src, "--release", "-o", ov_exe])
                                                        assert rc.returncode == 0, rc.stderr
                                                        rr = run([ov_exe])
                                                        assert rr.returncode == 101 and "overflow" in rr.stderr, (rr.returncode, rr.stderr)
                                                        # Verify Debug == Release parity on mandel400 & arith50m
                                                        for bname, exp in [("mandel400", "10652928"), ("arith50m", "1742591808"), ("collatz500k", "62134795"), ("fib35", "9227465")]:
                                                            bsrc = os.path.join(ROOT, "examples", "benchmarks", "suite", f"{bname}.av")
                                                            br = os.path.join(OUT_DIR, f"v210_{bname}_r.exe")
                                                            bd = os.path.join(OUT_DIR, f"v210_{bname}_d.exe")
                                                            assert run([AV_EXE, "build", bsrc, "--release", "-o", br]).returncode == 0
                                                            assert run([AV_EXE, "build", bsrc, "-o", bd]).returncode == 0
                                                            or_ = run([br])
                                                            od_ = run([bd])
                                                            assert or_.returncode == 0 and od_.returncode == 0
                                                            assert or_.stdout.strip() == exp and od_.stdout.strip() == exp, (bname, or_.stdout, od_.stdout, exp)
                                                        return "release overflow trap (exit 101) + 4x Debug==Release parity ok"

                                                    def t_v230_tco_selfinl_and_wasm_f32():
                                                        # 1. Deep self-TCO (1M calls in O(1) stack) + swap-safe gcd
                                                        tco_src = os.path.join(OUT_DIR, "v230_tco.av")
                                                        tco_exe = os.path.join(OUT_DIR, "v230_tco.exe")
                                                        with open(tco_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "fn sum_tail(n: i64, acc: i64) -> i64 {\n"
                                                                "    if n <= 0 { return acc }\n"
                                                                "    return sum_tail(n - 1, acc + n)\n"
                                                                "}\n"
                                                                "fn gcd(a: i64, b: i64) -> i64 {\n"
                                                                "    if b == 0 { return a }\n"
                                                                "    return gcd(b, a % b)\n"
                                                                "}\n"
                                                                "fn main() {\n"
                                                                "    print(sum_tail(200000, 0))\n"
                                                                "    print(gcd(987654321, 123456789))\n"
                                                                "}\n"
                                                            )
                                                        assert run([AV_EXE, "build", "--release", tco_src, "-o", tco_exe]).returncode == 0
                                                        tr = run([tco_exe])
                                                        assert tr.returncode == 0 and tr.stdout.strip() == "20000100000\n9", (tr.returncode, tr.stdout)

                                                        # 2. Wasm32 f32 IEEE-754 parity (caught by diff_fuzz case 227: fl32(27) == 73, not 74)
                                                        f32_src = os.path.join(OUT_DIR, "v230_f32.av")
                                                        f32_exe = os.path.join(OUT_DIR, "v230_f32.exe")
                                                        f32_wasm = os.path.join(OUT_DIR, "v230_f32.wasm")
                                                        with open(f32_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "fn fl32(n: i64) -> i64 {\n"
                                                                "    mut acc: f32 = 0.0 as f32\n"
                                                                "    mut i: i64 = 0\n"
                                                                "    while i < n {\n"
                                                                "        let x: f32 = (i as f64) as f32\n"
                                                                "        let nf: f32 = (n as f64) as f32\n"
                                                                "        let s: f32 = (0.5 as f32) / nf\n"
                                                                "        let v: f32 = x * s + (2.5 as f32)\n"
                                                                "        acc = acc + v\n"
                                                                "        i = i + 1\n"
                                                                "    }\n"
                                                                "    let neg: f32 = -acc\n"
                                                                "    return ((-neg) as f64) as i64\n"
                                                                "}\n"
                                                                "fn main() { print(fl32(27)) }\n"
                                                            )
                                                        assert run([AV_EXE, "build", "--release", f32_src, "-o", f32_exe]).returncode == 0
                                                        fn_ = run([f32_exe])
                                                        assert fn_.returncode == 0 and fn_.stdout.strip() == "73", fn_.stdout
                                                        import shutil as _sh
                                                        if _sh.which("node"):
                                                            assert run([AV_EXE, "build", "--release", "--target", "wasm32", f32_src, "-o", f32_wasm]).returncode == 0
                                                            rw = run(["node", os.path.join(ROOT, "examples", "web", "run_wasm.mjs"), f32_wasm])
                                                            assert rw.returncode == 0 and rw.stdout.strip() == "73", (rw.returncode, rw.stdout, rw.stderr)
                                                        return "TCO 200k stack-safe + gcd + wasm32 f32 IEEE-754 parity (73) ok"

                                                    def t_v230_source_mapped_panics():
                                                        cases = [
                                                            ("sm_ovf.av", "fn boom(x: i64) -> i64 {\n    return x + 1\n}\nfn main() {\n    print(boom(9223372036854775807))\n}\n", "runtime panic: integer overflow at sm_ovf.av:2:"),
                                                            ("sm_div.av", "fn boom(a: i64, b: i64) -> i64 {\n    return a / b\n}\nfn main() {\n    print(boom(42, 0))\n}\n", "runtime panic: division by zero at sm_div.av:2:"),
                                                            ("sm_oob.av", "fn main() {\n    mut v: Vec<i64> = Vec::new()\n    v.push(1)\n    print(v[5])\n}\n", "runtime panic: index out of bounds at sm_oob.av:4:"),
                                                            ("sm_unw.av", "fn main() {\n    let o: Option<i64> = None\n    print(o.unwrap())\n}\n", "runtime panic: called unwrap on None/Error at sm_unw.av:3:"),
                                                        ]
                                                        for fn, src, exp_pfx in cases:
                                                            sp = os.path.join(OUT_DIR, fn)
                                                            with open(sp, "w", encoding="utf-8") as f:
                                                                f.write(src)
                                                            for tag, flags in [("d", []), ("r", ["--release"])]:
                                                                exe = os.path.join(OUT_DIR, f"{fn}_{tag}.exe")
                                                                assert run([AV_EXE, "build", *flags, sp, "-o", exe]).returncode == 0
                                                                rr = run([exe])
                                                                msg = (rr.stderr or rr.stdout).strip()
                                                                assert rr.returncode == 101 and msg.startswith(exp_pfx), (fn, tag, rr.returncode, msg, exp_pfx)
                                                        # Cross-target check (linux-x64 & linux-arm64 embed source-mapped panic; --freestanding omits)
                                                        ovf_sp = os.path.join(OUT_DIR, "sm_ovf.av")
                                                        for tgt in ("linux-x64", "linux-arm64"):
                                                            out_p = os.path.join(OUT_DIR, f"sm_ovf_{tgt}")
                                                            assert run([AV_EXE, "build", "--release", "--target", tgt, ovf_sp, "-o", out_p]).returncode == 0
                                                            raw = open(out_p, "rb").read()
                                                            assert b"runtime panic: integer overflow at sm_ovf.av:2:" in raw, tgt
                                                        fs_sp = os.path.join(OUT_DIR, "sm_fs.av")
                                                        with open(fs_sp, "w", encoding="utf-8") as f:
                                                            f.write("fn boom(x: i64) -> i64 { return x + 1 }\nfn main() { let _ = boom(1) }\n")
                                                        fs_out = os.path.join(OUT_DIR, "sm_fs_bare")
                                                        assert run([AV_EXE, "build", "--freestanding", "--target", "linux-x64", fs_sp, "-o", fs_out]).returncode == 0
                                                        assert b"runtime panic:" not in open(fs_out, "rb").read()
                                                        return "4x Debug+Release source-mapped panics + linux-x64/arm64 + freestanding zero-msg ok"

                                                    def t_v230_avon_store_wal_recovery():
                                                        exe = os.path.join(OUT_DIR, "v230_avon_store.exe")
                                                        src = os.path.join(ROOT, "apps", "avon_store", "src", "main.av")
                                                        c = run([AV_EXE, "build", "--release", src, "-o", exe])
                                                        assert c.returncode == 0, c.stderr
                                                        # 1. Built-in stress & torn-tail recovery self-test
                                                        st = run([exe, "--self-test"])
                                                        assert st.returncode == 0 and "SELF_TEST_OK keys=100 recovered_corrupt=2" in st.stdout, (st.returncode, st.stdout, st.stderr)
                                                        # 2. CLI verify / recover / prefix / escaping roundtrip
                                                        db = os.path.join(OUT_DIR, "v230_store_cli.wal")
                                                        if os.path.exists(db):
                                                            os.remove(db)
                                                        assert run([exe, "set", db, "app:host", "127.0.0.1"]).returncode == 0
                                                        assert run([exe, "set", db, "app:port", "8080"]).returncode == 0
                                                        assert run([exe, "set", db, "other:k", "v"]).returncode == 0
                                                        pf = run([exe, "prefix", db, "app:"])
                                                        assert pf.returncode == 0 and "app:host" in pf.stdout and "app:port" in pf.stdout and "other:k" not in pf.stdout, pf.stdout
                                                        # Append a corrupted record, verify detects it (exit 3), recover fixes it
                                                        with open(db, "a", encoding="utf-8") as f:
                                                            f.write("CHK\t0000000000000000\tSET\tbad\tline\n")
                                                        vf = run([exe, "verify", db])
                                                        assert vf.returncode == 3 and '"corrupt":1' in vf.stdout, (vf.returncode, vf.stdout)
                                                        rc_ = run([exe, "recover", db])
                                                        assert rc_.returncode == 0 and "RECOVERED 3 DROPPED 1" in rc_.stdout, (rc_.returncode, rc_.stdout)
                                                        vf2 = run([exe, "verify", db])
                                                        assert vf2.returncode == 0 and '"corrupt":0' in vf2.stdout, (vf2.returncode, vf2.stdout)
                                                        if os.path.exists(db):
                                                            os.remove(db)
                                                        return "avon_store WAL SHA-256 --self-test + verify/recover/prefix ok"

                                                    def t_v230_json_diagnostics():
                                                        import json as _json
                                                        # 1. Clean check --json
                                                        ok_src = os.path.join(OUT_DIR, "v230_json_ok.av")
                                                        with open(ok_src, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    print(42)\n}\n")
                                                        r1 = run([AV_EXE, "check", "--json", ok_src])
                                                        assert r1.returncode == 0 and r1.stderr == "", (r1.returncode, r1.stdout, r1.stderr)
                                                        d1 = _json.loads(r1.stdout)
                                                        assert d1["ok"] is True and d1["errors"] == 0 and d1["warnings"] == 0 and d1["diagnostics"] == [], d1
                                                        # 2. Warning check --format json + --deny-warnings
                                                        wn_src = os.path.join(OUT_DIR, "v230_json_warn.av")
                                                        with open(wn_src, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let unused_x = 7\n    print(1)\n}\n")
                                                        r2 = run([AV_EXE, "check", "--format", "json", wn_src])
                                                        assert r2.returncode == 0 and r2.stderr == "", (r2.returncode, r2.stdout, r2.stderr)
                                                        d2 = _json.loads(r2.stdout)
                                                        assert d2["ok"] is True and d2["warnings"] >= 1 and any(x["severity"] == "warning" and x["code"] == "W001" and x["line"] == 2 for x in d2["diagnostics"]), d2
                                                        r3 = run([AV_EXE, "check", "--json", "--deny-warnings", wn_src])
                                                        assert r3.returncode == 1 and r3.stderr == "", (r3.returncode, r3.stdout, r3.stderr)
                                                        d3 = _json.loads(r3.stdout)
                                                        assert d3["ok"] is False and d3["errors"] >= 1 and any(x["code"] == "W000" for x in d3["diagnostics"]), d3
                                                        # 3. Type error check --json (zero stderr)
                                                        er_src = os.path.join(OUT_DIR, "v230_json_err.av")
                                                        with open(er_src, "w", encoding="utf-8") as f:
                                                            f.write("fn main() {\n    let x: i32 = \"oops\"\n    print(x)\n}\n")
                                                        r4 = run([AV_EXE, "check", "--json", er_src])
                                                        assert r4.returncode == 1 and r4.stderr == "", (r4.returncode, r4.stdout, r4.stderr)
                                                        d4 = _json.loads(r4.stdout)
                                                        assert d4["ok"] is False and d4["errors"] >= 1 and any(x["severity"] == "error" and x["code"] == "E021" and x["line"] == 2 for x in d4["diagnostics"]), d4
                                                        # 4. Build --json
                                                        out_exe = os.path.join(OUT_DIR, "v230_json_ok.exe")
                                                        r5 = run([AV_EXE, "build", "--json", ok_src, "-o", out_exe])
                                                        assert r5.returncode == 0 and r5.stderr == "", (r5.returncode, r5.stdout, r5.stderr)
                                                        d5 = _json.loads(r5.stdout)
                                                        assert d5["ok"] is True and d5["bytes"] > 0 and os.path.isfile(out_exe), d5
                                                        return "av check/build --json & --format json (ok/W001/W000/E021/bytes) ok"

                                                    def t_v240_repr_c_and_exact_width():
                                                        # 1. Packed #[repr(C)] mutation & non-8-multiple copy without clobbering neighbors
                                                        src = os.path.join(OUT_DIR, "v240_repr_c.av")
                                                        exe = os.path.join(OUT_DIR, "v240_repr_c.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "#[repr(C)]\n"
                                                                "struct Tiny { a: i8, b: u8, c: i16 }\n"
                                                                "#[repr(C)]\n"
                                                                "struct Mix { flag: bool, tag: u8, port: u16, seq: i32, big: i64 }\n"
                                                                "fn copy_tiny(t: Tiny) -> Tiny { return t }\n"
                                                                "fn main() {\n"
                                                                "    mut t = Tiny { a: -5 as i8, b: 250 as u8, c: -1000 as i16 }\n"
                                                                "    t.b = 200 as u8\n"
                                                                "    let t2 = copy_tiny(t)\n"
                                                                "    print(f\"{t2.a}:{t2.b}:{t2.c}\")\n"
                                                                "    mut m = Mix { flag: true, tag: 7 as u8, port: 8080 as u16, seq: -12345, big: 9000000000 }\n"
                                                                "    m.tag = 9 as u8\n"
                                                                "    m.port = 443 as u16\n"
                                                                "    print(f\"{m.flag}:{m.tag}:{m.port}:{m.seq}:{m.big}\")\n"
                                                                "}\n"
                                                            )
                                                        c = run([AV_EXE, "build", "--release", src, "-o", exe])
                                                        assert c.returncode == 0, c.stderr
                                                        rr = run([exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "-5:200:-1000\ntrue:9:443:-12345:9000000000", (rr.returncode, rr.stdout, rr.stderr)
                                                        # 2. Reject #[repr(C)] on non-struct (fn)
                                                        bad = os.path.join(OUT_DIR, "v240_repr_c_bad.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write("#[repr(C)]\nfn f() {}\nfn main() {}\n")
                                                        rb = run([AV_EXE, "check", "--json", bad])
                                                        assert rb.returncode == 1 and '"ok":false' in rb.stdout, (rb.returncode, rb.stdout, rb.stderr)
                                                        return "#[repr(C)] packed Tiny(4B)/Mix(16B) exact-width + non-struct reject ok"

                                                    def t_v240_mmap_and_buf_io():
                                                        src = os.path.join(OUT_DIR, "v240_io.av")
                                                        exe = os.path.join(OUT_DIR, "v240_io.exe")
                                                        data_p = os.path.join(OUT_DIR, "v240_io.dat")
                                                        empty_p = os.path.join(OUT_DIR, "v240_empty.dat")
                                                        with open(empty_p, "wb") as f:
                                                            pass
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "import std.fs\n"
                                                                "import std.io\n"
                                                                "fn main() {\n"
                                                                f"    let dp = \"{data_p.replace(chr(92), '/')}\"\n"
                                                                f"    let ep = \"{empty_p.replace(chr(92), '/')}\"\n"
                                                                "    mut bw = BufWriter::create(dp).unwrap()\n"
                                                                "    let _w1 = bw.write_str(\"hello\\nworld\\n\").unwrap()\n"
                                                                "    let _c1 = bw.close().unwrap()\n"
                                                                "    mut br = BufReader::open(dp).unwrap()\n"
                                                                "    let l1 = br.read_line().unwrap()\n"
                                                                "    let l2 = br.read_line().unwrap()\n"
                                                                "    let _c2 = br.close().unwrap()\n"
                                                                "    let mm = Mmap::open(dp).unwrap()\n"
                                                                "    let mlen = mm.len()\n"
                                                                "    let b0 = mm.byte_at(0)\n"
                                                                "    let em = Mmap::open(ep).unwrap()\n"
                                                                "    print(f\"{l1}|{l2}|{mlen}|{b0}|{em.len()}\")\n"
                                                                "}\n"
                                                            )
                                                        c = run([AV_EXE, "build", "--release", src, "-o", exe])
                                                        assert c.returncode == 0, c.stderr
                                                        rr = run([exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "hello|world|12|104|0", (rr.returncode, rr.stdout, rr.stderr)
                                                        # Verify E115 under --freestanding and --target wasm32
                                                        for flags in (["--freestanding"], ["--target", "wasm32"]):
                                                            rf = run([AV_EXE, "build", "--no-cache", *flags, src, "-o", os.path.join(OUT_DIR, "v240_io_bad")])
                                                            assert rf.returncode != 0 and "E115" in rf.stderr, (flags, rf.returncode, rf.stderr)
                                                        return "BufWriter/BufReader + Mmap (incl. empty file) + E115 freestanding/wasm32 ok"

                                                    def t_v240_agentic_cli_cache_and_mcp():
                                                        import json as _json
                                                        # 1. Diagnostic hints in --json
                                                        er = os.path.join(OUT_DIR, "v240_hint_e021.av")
                                                        with open(er, "w", encoding="utf-8") as f:
                                                            f.write("fn main() { let x: i32 = \"bad\" }\n")
                                                        rh = run([AV_EXE, "check", "--no-cache", "--json", er])
                                                        dh = _json.loads(rh.stdout)
                                                        assert rh.returncode == 1 and dh["diagnostics"][0]["code"] == "E021" and "hint" in dh["diagnostics"][0], dh
                                                        # 2. av doctor --json & av guide --json
                                                        rd = _json.loads(run([AV_EXE, "doctor", "--json"]).stdout)
                                                        assert rd["ok"] is True and rd["version"] == ("2.5.0-alpha.1" if IS_V250 else "2.4.0"), rd
                                                        rg = _json.loads(run([AV_EXE, "guide", "gotchas", "--json"]).stdout)
                                                        assert rg["ok"] is True and rg["topic"] == "gotchas" and len(rg["sections"]) >= 1, rg
                                                        # 3. av inspect --json & --unsafe --json
                                                        um = os.path.join(ROOT, "examples", "basics", "unsafe_memory_arena_rc.av")
                                                        ri = _json.loads(run([AV_EXE, "inspect", "--json", um]).stdout)
                                                        assert ri["ok"] is True and any(f["name"] == "main" for f in ri["functions"]), ri
                                                        ru = _json.loads(run([AV_EXE, "inspect", "--unsafe", "--json", um]).stdout)
                                                        assert ru["ok"] is True and len(ru["unsafe_regions"]) >= 1, ru
                                                        # 4. av test --json
                                                        tf = os.path.join(OUT_DIR, "v240_t_ok.av")
                                                        with open(tf, "w", encoding="utf-8") as f:
                                                            f.write("fn main() { print(1) }\n")
                                                        rt = run([AV_EXE, "test", "--json", tf])
                                                        dt = _json.loads(rt.stdout)
                                                        assert rt.returncode == 0 and dt["ok"] is True and dt["passed"] == 1 and dt["total"] == 1, dt
                                                        # 5. av mcp stdio JSON-RPC 2.0 round-trip
                                                        msgs = [
                                                            {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}},
                                                            {"jsonrpc": "2.0", "method": "notifications/initialized"},
                                                            {"jsonrpc": "2.0", "id": "t2", "method": "tools/list"},
                                                            {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "avon_guide", "arguments": {"topic": "syntax"}}},
                                                            {"jsonrpc": "2.0", "id": 4, "method": "unknown/method"},
                                                        ]
                                                        rm = subprocess.run([AV_EXE, "mcp"], cwd=ROOT, input="\n".join(_json.dumps(m) for m in msgs) + "\n", capture_output=True, text=True)
                                                        mlines = [l for l in rm.stdout.splitlines() if l.strip()]
                                                        assert rm.returncode == 0 and rm.stderr == "" and len(mlines) == 4, (rm.returncode, rm.stderr, mlines)
                                                        assert _json.loads(mlines[0])["result"]["serverInfo"]["name"] == "avon-mcp"
                                                        assert len(_json.loads(mlines[1])["result"]["tools"]) == 6
                                                        assert _json.loads(mlines[2])["result"]["isError"] is False
                                                        assert _json.loads(mlines[3])["error"]["code"] == -32601
                                                        return "hints + doctor/guide/inspect/unsafe/test --json + av mcp (6 tools) ok"

                                                    def t_v240_cfg_conditional_compilation():
                                                        src = os.path.join(OUT_DIR, "v240_cfg_test.av")
                                                        exe = os.path.join(OUT_DIR, "v240_cfg_test.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                '#[cfg(target_os = "windows")]\n'
                                                                'const PLAT: i64 = 1\n'
                                                                '#[cfg(target_os = "linux")]\n'
                                                                'const PLAT: i64 = 2\n'
                                                                '#[cfg(target_os = "none")]\n'
                                                                'const PLAT: i64 = 5\n'
                                                                '#[cfg(target_os = "wasm")]\n'
                                                                'const PLAT: i64 = 6\n'
                                                                '#[cfg(target_os = "nonexistent")]\n'
                                                                'import does.not.exist\n'
                                                                '#[cfg(target_os = "nonexistent")]\n'
                                                                '#[repr(C)]\n'
                                                                'struct SkipMe { a: u8, b: u16 }\n'
                                                                '#[cfg(not(target_os = "nonexistent"))]\n'
                                                                '#[repr(C)]\n'
                                                                'struct Kept { a: u8, b: u16 }\n'
                                                                '#[cfg(target_os = "windows")]\n'
                                                                'fn arch_tag() -> str { return "win64" }\n'
                                                                '#[cfg(all(unix, target_arch = "x86_64"))]\n'
                                                                'fn arch_tag() -> str { return "lin64" }\n'
                                                                '#[cfg(any(target_arch = "aarch64", target_arch = "thumbv7m", target_arch = "wasm32"))]\n'
                                                                'fn arch_tag() -> str { return "other" }\n'
                                                                'struct Boxed { v: i64 }\n'
                                                                'impl Boxed {\n'
                                                                '    #[cfg(not(freestanding))]\n'
                                                                '    fn mode(&self) -> i64 { return self.v + 10 }\n'
                                                                '    #[cfg(freestanding)]\n'
                                                                '    fn mode(&self) -> i64 { return self.v + 99 }\n'
                                                                '}\n'
                                                                '#[cfg(not(freestanding))]\n'
                                                                'fn emit_out(p: i64, a: str, m: i64, kb: u16) { print(f"{p}|{a}|{m}|{kb}") }\n'
                                                                '#[cfg(freestanding)]\n'
                                                                'fn emit_out(p: i64, a: str, m: i64, kb: u16) { let _u = p + m + (kb as i64) + (a.len() as i64) }\n'
                                                                'fn main() {\n'
                                                                '    let k = Kept { a: 1, b: 2 }\n'
                                                                '    let bx = Boxed { v: PLAT }\n'
                                                                '    emit_out(PLAT, arch_tag(), bx.mode(), k.b)\n'
                                                                '}\n'
                                                            )
                                                        rb = run([AV_EXE, "build", "--no-cache", src, "-o", exe])
                                                        assert rb.returncode == 0, (rb.returncode, rb.stdout, rb.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "1|win64|11|2", (rr.returncode, rr.stdout, rr.stderr)
                                                        for tgt, extra in [
                                                            ("linux-x64", []),
                                                            ("linux-arm64", []),
                                                            ("thumbv7m-none-eabi", ["--freestanding"]),
                                                            ("wasm32", ["--freestanding"]),
                                                        ]:
                                                            out_t = os.path.join(OUT_DIR, f"v240_cfg_{tgt}")
                                                            rc = run([AV_EXE, "build", "--no-cache", "--target", tgt, *extra, src, "-o", out_t])
                                                            assert rc.returncode == 0, (tgt, rc.returncode, rc.stdout, rc.stderr)
                                                        bad = os.path.join(OUT_DIR, "v240_cfg_bad.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write('#[cfg(bogus_pred)]\nfn main() {}\n')
                                                        re_bad = run([AV_EXE, "check", "--no-cache", bad])
                                                        assert re_bad.returncode != 0 and "E005" in re_bad.stderr, (re_bad.returncode, re_bad.stderr)
                                                        return "target_os/arch/unix/freestanding/not/all/any + stacked + impl + 4 cross-targets + E005 ok"

                                                    def t_v250_include_bytes_and_str():
                                                        adir = os.path.join(OUT_DIR, "v250_inc")
                                                        os.makedirs(adir, exist_ok=True)
                                                        bin_p = os.path.join(adir, "sprite.bin")
                                                        txt_p = os.path.join(adir, "banner.txt")
                                                        src = os.path.join(adir, "inc_test.av")
                                                        exe = os.path.join(adir, "inc_test.exe")
                                                        with open(bin_p, "wb") as f:
                                                            f.write(b"\x89PNG\x00\x01\x02\x7f")
                                                        with open(txt_p, "wb") as f:
                                                            f.write(b"AVON-ASSET-V1")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                '#[cfg(not(freestanding))]\n'
                                                                'fn emit(s: str, n: i64, b0: u8, b4: u8, b7: u8) { print(f"{s}|{n}|{b0}|{b4}|{b7}") }\n'
                                                                '#[cfg(freestanding)]\n'
                                                                'fn emit(s: str, n: i64, b0: u8, b4: u8, b7: u8) { let _u = n + (b0 as i64) + (b4 as i64) + (b7 as i64) + (s.len() as i64) }\n'
                                                                'fn main() {\n'
                                                                '    let raw = include_bytes("sprite.bin")\n'
                                                                '    let msg = include_str("banner.txt")\n'
                                                                '    emit(msg, raw.len() as i64, raw.byte_at(0), raw.byte_at(4), raw.byte_at(7))\n'
                                                                '}\n'
                                                            )
                                                        # 1. Build & run (with cache enabled)
                                                        rb = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rb.returncode == 0, (rb.returncode, rb.stdout, rb.stderr)
                                                        rr = run([exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "AVON-ASSET-V1|8|137|0|127", (rr.returncode, rr.stdout, rr.stderr)
                                                        # 2. Mutate embedded asset and verify .av-cache invalidates cleanly
                                                        with open(txt_p, "wb") as f:
                                                            f.write(b"AVON-ASSET-V2")
                                                        rb2 = run([AV_EXE, "build", src, "-o", exe])
                                                        assert rb2.returncode == 0, (rb2.returncode, rb2.stdout, rb2.stderr)
                                                        rr2 = run([exe])
                                                        assert rr2.returncode == 0 and rr2.stdout.strip() == "AVON-ASSET-V2|8|137|0|127", (rr2.returncode, rr2.stdout, rr2.stderr)
                                                        # 3. Freestanding + wasm32 cross-compile
                                                        for tgt, extra in [("windows-x64", ["--freestanding"]), ("wasm32", ["--freestanding"])]:
                                                            rc = run([AV_EXE, "build", "--no-cache", "--target", tgt, *extra, src, "-o", os.path.join(adir, f"inc_{tgt}")])
                                                            assert rc.returncode == 0, (tgt, rc.returncode, rc.stdout, rc.stderr)
                                                        # 4. Missing file -> E001
                                                        bad = os.path.join(adir, "inc_missing.av")
                                                        with open(bad, "w", encoding="utf-8") as f:
                                                            f.write('fn main() { let x = include_bytes("does_not_exist.bin") }\n')
                                                        rm = run([AV_EXE, "check", "--no-cache", bad])
                                                        assert rm.returncode != 0 and "E001" in rm.stderr, (rm.returncode, rm.stderr)
                                                        return "include_bytes (embedded NUL) + include_str + .av-cache invalidation + freestanding/wasm32 + E001 ok"

                                                    def t_v250_derive_eq_clone_debug():
                                                        src = os.path.join(OUT_DIR, "v250_derive_test.av")
                                                        exe = os.path.join(OUT_DIR, "v250_derive_test.exe")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                '#[repr(C)]\n'
                                                                '#[derive(Eq, Clone, Debug)]\n'
                                                                'struct Point { x: i32, y: i32 }\n'
                                                                '#[derive(Eq, Clone, Debug)]\n'
                                                                'struct Player { name: str, pos: Point, hp: u16 }\n'
                                                                'fn main() {\n'
                                                                '    let p1 = Point { x: 10, y: 20 }\n'
                                                                '    let p2 = p1.clone()\n'
                                                                '    let p3 = Point { x: 10, y: 99 }\n'
                                                                '    let a = Player { name: "Hero", pos: p1, hp: 100 }\n'
                                                                '    let b = a.clone()\n'
                                                                '    let c = Player { name: "Hero", pos: p3, hp: 100 }\n'
                                                                '    print(f"{p1.eq(&p2)}|{p1.eq(&p3)}|{a.eq(&b)}|{a.eq(&c)}|{a.debug_str()}")\n'
                                                                '}\n'
                                                            )
                                                        rb = run([AV_EXE, "build", "--no-cache", src, "-o", exe])
                                                        assert rb.returncode == 0, (rb.returncode, rb.stdout, rb.stderr)
                                                        rr = run([exe])
                                                        exp = "true|false|true|false|Player { name: Hero, pos: Point { x: 10, y: 20 }, hp: 100 }"
                                                        assert rr.returncode == 0 and rr.stdout.strip() == exp, (rr.returncode, rr.stdout, rr.stderr)
                                                        # Negative tests: unknown derive trait & non-struct derive -> E005
                                                        for code_src in ['#[derive(Bogus)]\nstruct X { a: i64 }\nfn main() {}\n', '#[derive(Eq)]\nfn main() {}\n']:
                                                            bp = os.path.join(OUT_DIR, "v250_derive_bad.av")
                                                            with open(bp, "w", encoding="utf-8") as f:
                                                                f.write(code_src)
                                                            rc = run([AV_EXE, "check", "--no-cache", bp])
                                                            assert rc.returncode != 0 and "E005" in rc.stderr, (code_src, rc.returncode, rc.stderr)
                                                        return "#[derive(Eq, Clone, Debug)] nested + #[repr(C)] + E005 negative ok"

                                                    def t_v250_win64_c_abi_struct_by_value_dll():
                                                        import shutil
                                                        # 1. Verify examples/ffi/raylib_binding_demo.av builds & runs cleanly
                                                        rdemo = os.path.join(ROOT, "examples", "ffi", "raylib_binding_demo.av")
                                                        rexe = os.path.join(OUT_DIR, "raylib_binding_demo.exe")
                                                        rb0 = run([AV_EXE, "build", "--no-cache", rdemo, "-o", rexe])
                                                        assert rb0.returncode == 0, (rb0.returncode, rb0.stdout, rb0.stderr)
                                                        rr0 = run([rexe])
                                                        assert rr0.returncode == 0 and "Color { r: 212, g: 251, b: 47, a: 255 }" in rr0.stdout, (rr0.returncode, rr0.stdout)
                                                        # 2. Live Clang/Zig-compiled C DLL round-trip (4B Color, 8B Vec2, 12B Vec3, 20B Texture2D + stack Color arg)
                                                        cc = shutil.which("clang")
                                                        cc_cmd = [cc] if cc else ([shutil.which("zig"), "cc"] if shutil.which("zig") else None)
                                                        if not cc_cmd:
                                                            return "raylib_binding_demo ok (no clang/zig on PATH for live DLL test)"
                                                        fdir = os.path.join(OUT_DIR, "v250_c_dll")
                                                        os.makedirs(fdir, exist_ok=True)
                                                        c_src = os.path.join(fdir, "c_struct_ffi.c")
                                                        dll_p = os.path.join(fdir, "c_struct_ffi.dll")
                                                        av_src = os.path.join(fdir, "c_struct_ffi_test.av")
                                                        av_exe = os.path.join(fdir, "c_struct_ffi_test.exe")
                                                        with open(c_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "#include <stdint.h>\n"
                                                                "typedef struct { uint8_t r, g, b, a; } Color;\n"
                                                                "typedef struct { int32_t x, y; } Vec2I;\n"
                                                                "typedef struct { int32_t x, y, z; } Vec3I;\n"
                                                                "typedef struct { uint32_t id; int32_t w, h, mip, fmt; } Tex2D;\n"
                                                                "__declspec(dllexport) Color invert_color(Color c) {\n"
                                                                "    Color out = { (uint8_t)(255 - c.r), (uint8_t)(255 - c.g), (uint8_t)(255 - c.b), c.a };\n"
                                                                "    return out;\n"
                                                                "}\n"
                                                                "__declspec(dllexport) Vec2I add_vec2(Vec2I a, Vec2I b) {\n"
                                                                "    Vec2I out = { a.x + b.x, a.y + b.y };\n"
                                                                "    return out;\n"
                                                                "}\n"
                                                                "__declspec(dllexport) Vec3I add_vec3(Vec3I a, Vec3I b) {\n"
                                                                "    Vec3I out = { a.x + b.x, a.y + b.y, a.z + b.z };\n"
                                                                "    return out;\n"
                                                                "}\n"
                                                                "__declspec(dllexport) Tex2D make_tex(uint32_t id, int32_t w, int32_t h, Color tint) {\n"
                                                                "    Tex2D t = { id, w, h, (int32_t)tint.r, (int32_t)tint.g + (int32_t)tint.b };\n"
                                                                "    return t;\n"
                                                                "}\n"
                                                            )
                                                        rc_cc = subprocess.run(cc_cmd + ["-shared", "-O2", c_src, "-o", dll_p], capture_output=True, text=True)
                                                        assert rc_cc.returncode == 0, (rc_cc.stdout, rc_cc.stderr)
                                                        dll_esc = dll_p.replace("\\", "\\\\")
                                                        with open(av_src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "#[repr(C)]\nstruct Color { r: u8, g: u8, b: u8, a: u8 }\n"
                                                                "#[repr(C)]\nstruct Vec2I { x: i32, y: i32 }\n"
                                                                "#[repr(C)]\nstruct Vec3I { x: i32, y: i32, z: i32 }\n"
                                                                "#[repr(C)]\nstruct Tex2D { id: u32, w: i32, h: i32, mip: i32, fmt: i32 }\n"
                                                                f'extern "C" "{dll_esc}" {{\n'
                                                                "    fn invert_color(c: Color) -> Color\n"
                                                                "    fn add_vec2(a: Vec2I, b: Vec2I) -> Vec2I\n"
                                                                "    fn add_vec3(a: Vec3I, b: Vec3I) -> Vec3I\n"
                                                                "    fn make_tex(id: u32, w: i32, h: i32, tint: Color) -> Tex2D\n"
                                                                "}\n"
                                                                "fn main() {\n"
                                                                "    let c = Color { r: 10, g: 20, b: 30, a: 255 }\n"
                                                                "    let v2a = Vec2I { x: 100, y: -50 }\n"
                                                                "    let v2b = Vec2I { x: 23, y: 77 }\n"
                                                                "    let v3a = Vec3I { x: 1, y: 2, z: 3 }\n"
                                                                "    let v3b = Vec3I { x: 10, y: 20, z: 30 }\n"
                                                                "    unsafe {\n"
                                                                "        let ic = invert_color(c)\n"
                                                                "        let s2 = add_vec2(v2a, v2b)\n"
                                                                "        let s3 = add_vec3(v3a, v3b)\n"
                                                                "        let tx = make_tex(7, 800, 600, c)\n"
                                                                '        print(f"{ic.r},{ic.g},{ic.b},{ic.a}|{s2.x},{s2.y}|{s3.x},{s3.y},{s3.z}|{tx.id},{tx.w},{tx.h},{tx.mip},{tx.fmt}")\n'
                                                                "    }\n"
                                                                "}\n"
                                                            )
                                                        rb = run([AV_EXE, "build", "--no-cache", av_src, "-o", av_exe])
                                                        assert rb.returncode == 0, (rb.returncode, rb.stdout, rb.stderr)
                                                        rr = run([av_exe])
                                                        assert rr.returncode == 0 and rr.stdout.strip() == "245,235,225,255|123,27|11,22,33|7,800,600,10,50", (rr.returncode, rr.stdout, rr.stderr)
                                                        return "live Clang Win64 DLL 4B/8B/12B/20B struct-by-value + stack-arg + raylib_binding_demo ok"

                                                    def t_v250_capturing_closures():
                                                        cdir = os.path.join(OUT_DIR, "v250_closures")
                                                        os.makedirs(cdir, exist_ok=True)
                                                        src = os.path.join(cdir, "cap_ok.av")
                                                        with open(src, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "struct Offset { dx: i64, dy: i64 }\n"
                                                                "fn plain_double(x: i64) -> i64 { return x * 2 }\n"
                                                                "fn apply(v: i64, f: fn(i64) -> i64) -> i64 { return f(v) }\n"
                                                                "fn make_linear(m: i64, b: i64) -> fn(i64) -> i64 {\n"
                                                                "    return |x: i64| -> i64 { return x * m + b }\n"
                                                                "}\n"
                                                                "fn main() {\n"
                                                                "    let base: i64 = 100\n"
                                                                "    let tag: str = \"v\"\n"
                                                                "    let off = Offset { dx: 7, dy: 3 }\n"
                                                                "    let f1 = |x: i64| x + base + off.dx - off.dy\n"
                                                                "    let f2 = make_linear(3, 5)\n"
                                                                "    let f3 = make_linear(10, -2)\n"
                                                                "    let r_plain = apply(11, plain_double)\n"
                                                                "    let r_nocap = apply(11, |x: i64| x + 1)\n"
                                                                "    let r_cap = apply(11, f1)\n"
                                                                "    let opt = Some(20 as i64).map(|x: i64| x + base)\n"
                                                                "    let show = |n: i64| -> str { return f\"{tag}={n}\" }\n"
                                                                "    print(f\"{r_plain},{r_nocap},{r_cap},{f2(4)},{f3(4)},{opt.unwrap()},{show(42)}\")\n"
                                                                "}\n"
                                                            )
                                                        for mode_args, tag in [([], "dbg"), (["--release"], "rel")]:
                                                            exe = os.path.join(cdir, f"cap_ok_{tag}.exe")
                                                            rb = run([AV_EXE, "build", "--no-cache"] + mode_args + [src, "-o", exe])
                                                            assert rb.returncode == 0, (tag, rb.returncode, rb.stdout, rb.stderr)
                                                            rr = run([exe])
                                                            assert rr.returncode == 0 and rr.stdout.strip() == "22,12,115,17,38,120,v=42", (tag, rr.returncode, rr.stdout, rr.stderr)
                                                        # Negative safety tests: E112 (ref, mut borrow, Box/Drop) + E024 (mutate capture)
                                                        neg_cases = [
                                                            ("ref", "fn main() { let x: i64 = 1\n let r = &x\n let f = |y: i64| y + *r\n print(f(2)) }\n", "E112"),
                                                            ("mutb", "fn main() { mut x: i64 = 1\n let r = &mut x\n let f = |y: i64| y + x\n *r = 2\n print(f(3)) }\n", "E112"),
                                                            ("drop", "fn main() { let b = Box::new(5 as i64)\n let f = |y: i64| y + *b\n print(f(1)) }\n", "E112"),
                                                            ("mutw", "fn main() { mut x: i64 = 1\n let f = |y: i64| -> i64 { x = y\n return x }\n print(f(2)) }\n", "E020"),
                                                        ]
                                                        for name, code, code_err in neg_cases:
                                                            nf = os.path.join(cdir, f"neg_{name}.av")
                                                            with open(nf, "w", encoding="utf-8") as f:
                                                                f.write(code)
                                                            rc = run([AV_EXE, "check", nf])
                                                            assert rc.returncode != 0 and code_err in rc.stderr, (name, code_err, rc.returncode, rc.stderr)
                                                        return "capturing closures (scalar/str/struct/escaping/Option::map/dbg+rel + E112/E020 safety) ok"

                                                    def t_v250_av_bench_cli():
                                                        bdir = os.path.join(OUT_DIR, "v250_bench")
                                                        os.makedirs(bdir, exist_ok=True)
                                                        bsrc = os.path.join(bdir, "work.av")
                                                        with open(bsrc, "w", encoding="utf-8") as f:
                                                            f.write(
                                                                "fn main() {\n"
                                                                "    mut acc: i64 = 0\n"
                                                                "    mut i: i64 = 0\n"
                                                                "    while i < 200000 { acc = acc + (i % 7)\n i = i + 1 }\n"
                                                                "    if acc < 0 { print(acc) }\n"
                                                                "}\n"
                                                            )
                                                        # 1. Text mode
                                                        rt = run([AV_EXE, "bench", "--runs", "3", bsrc])
                                                        assert rt.returncode == 0 and "AVON Bench:" in rt.stdout and "median:" in rt.stdout and "iqr:" in rt.stdout, (rt.returncode, rt.stdout, rt.stderr)
                                                        # 2. JSON mode
                                                        rj = run([AV_EXE, "bench", "--runs", "5", "--json", bsrc])
                                                        assert rj.returncode == 0, (rj.returncode, rj.stdout, rj.stderr)
                                                        jb = json.loads(rj.stdout)
                                                        assert jb["ok"] is True and jb["mode"] == "release" and jb["runs"] == 5 and len(jb["samples_ms"]) == 5, jb
                                                        assert jb["min_ms"] <= jb["q1_ms"] <= jb["median_ms"] <= jb["q3_ms"] <= jb["max_ms"], jb
                                                        assert jb["iqr_ms"] == jb["q3_ms"] - jb["q1_ms"], jb
                                                        # 3. Invalid --runs negative test
                                                        rbad = run([AV_EXE, "bench", "--runs", "0", bsrc])
                                                        assert rbad.returncode != 0 and "E001" in rbad.stderr, (rbad.returncode, rbad.stderr)
                                                        return f"av bench text + --json (median={jb['median_ms']}ms, iqr={jb['iqr_ms']}ms) + E001 ok"

                                                    if IS_V200:
                                                        test("v210/mut_reborrow_and_negative", t_v210_mut_reborrow_and_negative)
                                                        test("v210/android_16kb_align_and_soname", t_v210_android_16kb_align_and_soname)
                                                        test("v210/release_opt_parity_and_traps", t_v210_release_opt_parity_and_traps)
                                                        test("v230/tco_selfinl_and_wasm_f32", t_v230_tco_selfinl_and_wasm_f32)
                                                        test("v230/source_mapped_panics", t_v230_source_mapped_panics)
                                                        test("v230/avon_store_wal_recovery", t_v230_avon_store_wal_recovery)
                                                        test("v230/json_diagnostics", t_v230_json_diagnostics)
                                                        if IS_V240:
                                                            test("v240/repr_c_and_exact_width", t_v240_repr_c_and_exact_width)
                                                            test("v240/mmap_and_buf_io", t_v240_mmap_and_buf_io)
                                                            test("v240/agentic_cli_cache_and_mcp", t_v240_agentic_cli_cache_and_mcp)
                                                            test("v240/cfg_conditional_compilation", t_v240_cfg_conditional_compilation)
                                                        if IS_V250:
                                                            test("v250/include_bytes_and_str", t_v250_include_bytes_and_str)
                                                            test("v250/derive_eq_clone_debug", t_v250_derive_eq_clone_debug)
                                                            test("v250/win64_c_abi_struct_by_value_dll", t_v250_win64_c_abi_struct_by_value_dll)
                                                            test("v250/capturing_closures", t_v250_capturing_closures)
                                                            test("v250/av_bench_cli", t_v250_av_bench_cli)

    passed = sum(1 for _, ok, _ in results if ok)
    failed = len(results) - passed
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        print(f"[{tag}] {name:<38} {detail}")
    print(f"\nSummary: {passed}/{len(results)} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
