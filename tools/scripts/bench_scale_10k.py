#!/usr/bin/env python3
"""
AVON v2.4.0 Pillar 1 — 10,000+ Line Multi-Module Scale Benchmark.

Generates a deterministic 10,000+ line multi-module AVON project (20 modules x ~530
lines + main.av) exercising structs, enums, impl blocks, match arms, local
shadowing, and cross-module imports/calls, then compares:
  1. Baseline main (cb88d27 / v2.3.0) cold `av check` and `av build --release`
     (built dynamically via `git worktree` + `av2.exe` when `--baseline-av` is omitted).
  2. Candidate compiler (`--av`) cold `av check --no-cache` and
     `av build --release --no-cache` (when `--no-cache` is supported).
  3. Candidate compiler warm `.av-cache/` `av check` and `av build --release`
     (checking the < 20 ms warm-cache target).
"""

from __future__ import annotations

import argparse
import ctypes
from ctypes import wintypes
import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IS_WIN = os.name == "nt"
EXE = ".exe" if IS_WIN else ""


if IS_WIN:
    class PROCESS_MEMORY_COUNTERS(ctypes.Structure):
        _fields_ = [
            ("cb", wintypes.DWORD),
            ("PageFaultCount", wintypes.DWORD),
            ("PeakWorkingSetSize", ctypes.c_size_t),
            ("WorkingSetSize", ctypes.c_size_t),
            ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
            ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
            ("PagefileUsage", ctypes.c_size_t),
            ("PeakPagefileUsage", ctypes.c_size_t),
        ]

    _psapi = ctypes.WinDLL("psapi", use_last_error=True)
    _GetProcessMemoryInfo = _psapi.GetProcessMemoryInfo
    _GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(PROCESS_MEMORY_COUNTERS), wintypes.DWORD]
    _GetProcessMemoryInfo.restype = wintypes.BOOL
else:
    import resource


def _query_peak_rss_bytes(proc: subprocess.Popen, rusage_obj=None) -> int | None:
    if IS_WIN:
        try:
            handle = getattr(proc, "_handle", None)
            if handle:
                pmc = PROCESS_MEMORY_COUNTERS()
                pmc.cb = ctypes.sizeof(PROCESS_MEMORY_COUNTERS)
                if _GetProcessMemoryInfo(int(handle), ctypes.byref(pmc), pmc.cb):
                    return int(pmc.PeakWorkingSetSize)
        except Exception:
            return None
        return None
    if rusage_obj is not None:
        rss = int(rusage_obj.ru_maxrss)
        if sys.platform == "darwin":
            return rss
        return rss * 1024
    return None


def run_measured(cmd: list[str], cwd: str | None = None, timeout: int = 300) -> dict:
    t0 = time.perf_counter()
    if IS_WIN:
        proc = subprocess.Popen(
            cmd,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            stdout, stderr = proc.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.communicate()
            raise RuntimeError(f"Command timed out ({timeout}s): {cmd}")
        dt_ms = (time.perf_counter() - t0) * 1000.0
        peak_bytes = _query_peak_rss_bytes(proc)
        rc = proc.returncode
    else:
        proc = subprocess.Popen(
            cmd,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            pid, status, rusage = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
            stdout = proc.stdout.read() if proc.stdout else ""
            stderr = proc.stderr.read() if proc.stderr else ""
        except Exception:
            proc.kill()
            proc.communicate()
            raise
        finally:
            if proc.stdout:
                proc.stdout.close()
            if proc.stderr:
                proc.stderr.close()
        dt_ms = (time.perf_counter() - t0) * 1000.0
        peak_bytes = _query_peak_rss_bytes(proc, rusage)
        rc = proc.returncode

    return {
        "returncode": rc,
        "stdout": stdout or "",
        "stderr": stderr or "",
        "ms": dt_ms,
        "peak_rss_bytes": peak_bytes,
    }


def run_checked(cmd: list[str], cwd: str | None = None, timeout: int = 300) -> dict:
    res = run_measured(cmd, cwd=cwd, timeout=timeout)
    if res["returncode"] != 0:
        raise RuntimeError(
            f"Command failed (exit {res['returncode']}): {' '.join(cmd)}\n"
            f"stdout:\n{res['stdout']}\nstderr:\n{res['stderr']}"
        )
    return res


def summarize_runs(samples: list[dict]) -> dict:
    times = sorted(s["ms"] for s in samples)
    rss_vals = [s["peak_rss_bytes"] for s in samples if s["peak_rss_bytes"] is not None]
    if len(times) >= 4:
        qs = statistics.quantiles(times, n=4, method="inclusive")
        q1_ms, q3_ms = qs[0], qs[2]
    else:
        q1_ms, q3_ms = times[0], times[-1]
    peak_rss_mb = round(max(rss_vals) / (1024.0 * 1024.0), 2) if rss_vals else None
    return {
        "median_ms": round(statistics.median(times), 2),
        "mean_ms": round(statistics.mean(times), 2),
        "min_ms": round(times[0], 2),
        "max_ms": round(times[-1], 2),
        "iqr_ms": round(q3_ms - q1_ms, 2),
        "runs_ms": [round(t, 2) for t in times],
        "peak_rss_mb": peak_rss_mb,
    }


def generate_module_source(mod_idx: int, funcs_per_mod: int) -> str:
    m = f"{mod_idx:02d}"
    lines: list[str] = [
        f"// Deterministic scale benchmark module {m}",
    ]
    if mod_idx > 0:
        lines.append(f"import mod_{mod_idx - 1:02d}")
    lines.extend([
        "",
        f"pub struct Packet_{m} {{",
        "    tag: i64,",
        "    seq: i64,",
        "    payload: i64,",
        "    checksum: i64,",
        "}",
        "",
        f"pub struct Metrics_{m} {{",
        "    count: i64,",
        "    total: i64,",
        "    peak: i64,",
        "    flags: i64,",
        "}",
        "",
        f"pub enum Mode_{m} {{",
        "    Idle,",
        "    Active,",
        "    Burst,",
        "    Halted,",
        "}",
        "",
        f"impl Packet_{m} {{",
        "    pub fn score(&self) -> i64 {",
        "        let base = (self.tag * 31 + self.seq * 17 + self.payload) & 2147483647",
        "        return (base ^ self.checksum) & 2147483647",
        "    }",
        "    pub fn combine(&self, m_count: i64, m_total: i64) -> i64 {",
        "        let s = self.score()",
        "        return (s + m_count * 13 + m_total) & 2147483647",
        "    }",
        "}",
        "",
    ])

    for k in range(funcs_per_mod):
        fk = f"{k:02d}"
        if k == 0:
            prev_expr = f"compute_{mod_idx - 1:02d}_00(seed ^ {mod_idx + 3}, Mode_{mod_idx - 1:02d}::Active)" if mod_idx > 0 else "((seed * 7 + 11) & 65535)"
        else:
            prev_expr = f"compute_{m}_{k - 1:02d}(seed + {k}, mode)"

        lines.extend([
            f"pub fn compute_{m}_{fk}(seed: i64, mode: Mode_{m}) -> i64 {{",
            f"    let prev_val = {prev_expr}",
            f"    let pkt = Packet_{m} {{ tag: {mod_idx + 1}, seq: {k + 1}, payload: (seed + prev_val) & 1048575, checksum: (seed ^ {(k + 1) * 97}) & 65535 }}",
            f"    let met = Metrics_{m} {{ count: {k + 2}, total: (pkt.payload + prev_val) & 2147483647, peak: pkt.tag * 19, flags: {(mod_idx + k) % 7} }}",
            f"    let weight = match mode {{",
            f"        Mode_{m}::Idle => 3,",
            f"        Mode_{m}::Active => 7,",
            f"        Mode_{m}::Burst => 13,",
            f"        Mode_{m}::Halted => 1,",
            "    }",
            "    mut acc: i64 = (pkt.combine(met.count, met.total) * weight) & 2147483647",
            "    mut step: i64 = 0",
            "    while step < 3 {",
            "        let inner_delta = ((acc >> 2) + step * 29 + met.peak) & 1048575",
            "        if (inner_delta & 1) == 0 {",
            "            let shadow = (acc + inner_delta + met.flags) & 2147483647",
            "            acc = shadow ^ (step * 5)",
            "        } else {",
            "            let shadow = (acc + inner_delta * 3) & 2147483647",
            "            acc = shadow + 1",
            "        }",
            "        step = step + 1",
            "    }",
            "    return acc & 2147483647",
            "}",
            "",
        ])

    last_fk = f"{funcs_per_mod - 1:02d}"
    lines.extend([
        f"pub fn module_entry_{m}(seed: i64) -> i64 {{",
        f"    let a = compute_{m}_{last_fk}(seed, Mode_{m}::Active)",
        f"    let b = compute_{m}_00(seed + 5, Mode_{m}::Burst)",
        f"    let c = compute_{m}_{funcs_per_mod // 2:02d}(seed + 9, Mode_{m}::Idle)",
        f"    let d = compute_{m}_{max(0, funcs_per_mod - 2):02d}(seed + 13, Mode_{m}::Halted)",
        "    return (a ^ b ^ c ^ d) & 2147483647",
        "}",
        "",
    ])
    return "\n".join(lines)


def generate_project(proj_dir: str, num_modules: int = 20, funcs_per_mod: int = 20) -> dict:
    os.makedirs(proj_dir, exist_ok=True)
    total_lines = 0
    total_bytes = 0

    for mod_idx in range(num_modules):
        src = generate_module_source(mod_idx, funcs_per_mod)
        mod_path = os.path.join(proj_dir, f"mod_{mod_idx:02d}.av")
        with open(mod_path, "w", encoding="utf-8", newline="\n") as f:
            f.write(src)
        total_lines += src.count("\n")
        total_bytes += len(src.encode("utf-8"))

    main_lines: list[str] = ["// Deterministic 10k-line scale benchmark entrypoint"]
    for mod_idx in range(num_modules):
        main_lines.append(f"import mod_{mod_idx:02d}")
    main_lines.extend([
        "",
        "fn main() {",
        "    mut total: i64 = 0",
    ])
    for mod_idx in range(num_modules):
        m = f"{mod_idx:02d}"
        main_lines.append(f"    total = (total + module_entry_{m}({100 + mod_idx * 17})) & 2147483647")
    main_lines.extend([
        "    print(total)",
        "}",
        "",
    ])
    main_src = "\n".join(main_lines)
    main_path = os.path.join(proj_dir, "main.av")
    with open(main_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(main_src)
    total_lines += main_src.count("\n")
    total_bytes += len(main_src.encode("utf-8"))

    return {
        "proj_dir": proj_dir,
        "main_path": main_path,
        "modules": num_modules,
        "funcs_per_module": funcs_per_mod,
        "total_lines": total_lines,
        "total_bytes": total_bytes,
        "total_functions": num_modules * (funcs_per_mod + 3) + 1,
        "total_structs": num_modules * 2,
        "total_enums": num_modules,
    }


def tool_version(bin_path: str) -> str:
    try:
        p = subprocess.run([bin_path, "--version"], capture_output=True, text=True, timeout=15)
        txt = (p.stdout or p.stderr).strip()
        return txt.splitlines()[0] if txt else "unknown"
    except Exception:
        return "unknown"


def resolve_git_ref(ref: str) -> str:
    for candidate in (ref, "main", "HEAD"):
        p = subprocess.run(["git", "rev-parse", "--verify", candidate], cwd=ROOT, capture_output=True, text=True)
        if p.returncode == 0:
            return candidate
    raise RuntimeError(f"Could not resolve git ref {ref!r} or fallback 'main'")


def build_baseline_from_worktree(tmp_root: str, baseline_ref: str, av2_bin: str) -> tuple[str, str, float, str | None]:
    resolved_ref = resolve_git_ref(baseline_ref)
    commit_p = subprocess.run(["git", "rev-parse", "--short", resolved_ref], cwd=ROOT, capture_output=True, text=True)
    short_sha = commit_p.stdout.strip() if commit_p.returncode == 0 else resolved_ref

    wt_dir = os.path.join(tmp_root, "wt_baseline")
    gen1_bin = os.path.join(tmp_root, f"av_gen1_{short_sha}{EXE}")
    out_bin = os.path.join(tmp_root, f"av_base_{short_sha}{EXE}")

    add_p = subprocess.run(
        ["git", "worktree", "add", "--detach", wt_dir, resolved_ref],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if add_p.returncode != 0:
        raise RuntimeError(f"git worktree add failed for {resolved_ref}: {add_p.stderr}")

    main_av = os.path.join(wt_dir, "compiler", "main.av")
    if not os.path.isfile(main_av):
        raise RuntimeError(f"Baseline worktree missing compiler/main.av at {resolved_ref}")

    # Match build_stage3.ps1: av2 (without --release) -> av_gen1 -> av_base (Stage 3 gen2 equivalent)
    r1 = run_checked([av2_bin, "build", main_av, "-o", gen1_bin], cwd=ROOT, timeout=300)
    r2 = run_checked([gen1_bin, "build", main_av, "-o", out_bin], cwd=ROOT, timeout=300)
    return out_bin, short_sha, round(r1["ms"] + r2["ms"], 2), wt_dir


def probe_supports_no_cache(av_bin: str, proj_dir: str, main_av: str) -> bool:
    p = subprocess.run(
        [av_bin, "check", "--no-cache", main_av],
        cwd=proj_dir,
        capture_output=True,
        text=True,
        timeout=60,
    )
    combined = (p.stdout or "") + "\n" + (p.stderr or "")
    if p.returncode == 0:
        return True
    if "unknown flag" in combined.lower() or "unrecognized" in combined.lower():
        return False
    return False


def clear_cache_dir(proj_dir: str) -> None:
    cache_dir = os.path.join(proj_dir, ".av-cache")
    if os.path.isdir(cache_dir):
        shutil.rmtree(cache_dir, ignore_errors=True)


def bench_cold_op(
    av_bin: str,
    args: list[str],
    proj_dir: str,
    runs: int,
    clear_cache: bool,
) -> dict:
    if clear_cache:
        clear_cache_dir(proj_dir)
    # 1 untimed warmup for OS page-cache fairness, ensuring cache stays cleared
    run_checked([av_bin, *args], cwd=proj_dir)
    samples = []
    for _ in range(runs):
        if clear_cache:
            clear_cache_dir(proj_dir)
        samples.append(run_checked([av_bin, *args], cwd=proj_dir))
    return summarize_runs(samples)


def bench_warm_op(av_bin: str, args: list[str], proj_dir: str, runs: int) -> dict:
    # Caller already primed .av-cache/; do 1 untimed hit + N timed hits
    run_checked([av_bin, *args], cwd=proj_dir)
    samples = []
    for _ in range(runs):
        samples.append(run_checked([av_bin, *args], cwd=proj_dir))
    return summarize_runs(samples)


def main() -> int:
    ap = argparse.ArgumentParser(description="AVON 10,000+ line multi-module scale benchmark")
    ap.add_argument("--av", default=os.path.join(ROOT, "build", "compiler", "av" + EXE))
    ap.add_argument("--baseline-av", default="", help="Optional prebuilt baseline compiler binary")
    ap.add_argument("--baseline-ref", default="cb88d27", help="Git ref to build baseline from if --baseline-av is omitted")
    ap.add_argument("--av2", default=os.path.join(ROOT, "build", "compiler", "av2" + EXE), help="Stage 2 seed compiler for baseline worktree build")
    ap.add_argument("--modules", type=int, default=20, help="Number of modules to generate (default: 20)")
    ap.add_argument("--funcs-per-module", type=int, default=20, help="Number of functions per module (default: 20)")
    ap.add_argument("--cold-runs", type=int, default=3, help="Timed cold runs per measurement (default: 3)")
    ap.add_argument("--warm-runs", type=int, default=5, help="Timed warm-cache runs per measurement (default: 5)")
    ap.add_argument("--json", action="store_true", help="Print JSON only to stdout")
    ap.add_argument("--json-out", default="", help="Optional path to write JSON report")
    ap.add_argument("--keep-tmp", action="store_true", help="Keep temporary generated project directory")
    args = ap.parse_args()

    cand_av = os.path.abspath(args.av)
    if not os.path.isfile(cand_av):
        raise SystemExit(f"Candidate AVON compiler not found: {cand_av}")

    tmp_root = tempfile.mkdtemp(prefix="avon_scale10k_")
    wt_dir: str | None = None

    try:
        proj_dir = os.path.join(tmp_root, "proj_10k")
        proj_meta = generate_project(proj_dir, num_modules=args.modules, funcs_per_mod=args.funcs_per_module)
        if proj_meta["total_lines"] < 10000:
            raise RuntimeError(f"Generated project has {proj_meta['total_lines']} lines (< 10,000)")

        main_av = proj_meta["main_path"]

        # Resolve or build baseline compiler
        if args.baseline_av:
            base_av = os.path.abspath(args.baseline_av)
            if not os.path.isfile(base_av):
                raise SystemExit(f"Baseline compiler not found: {base_av}")
            base_ref = "custom"
            base_build_ms = None
        else:
            av2_bin = os.path.abspath(args.av2)
            if not os.path.isfile(av2_bin):
                raise SystemExit(f"Stage 2 seed compiler not found: {av2_bin} (pass --baseline-av or --av2)")
            base_av, base_ref, base_build_ms, wt_dir = build_baseline_from_worktree(tmp_root, args.baseline_ref, av2_bin)

        # Verify output parity between baseline and candidate compiled binaries
        base_out_bin = os.path.join(tmp_root, f"app_base{EXE}")
        cand_out_bin = os.path.join(tmp_root, f"app_cand{EXE}")
        warm_out_bin = os.path.join(tmp_root, f"app_warm{EXE}")

        run_checked([base_av, "build", "--release", main_av, "-o", base_out_bin], cwd=proj_dir)
        run_checked([cand_av, "build", "--release", main_av, "-o", cand_out_bin], cwd=proj_dir)

        base_exec = run_checked([base_out_bin], cwd=tmp_root)
        cand_exec = run_checked([cand_out_bin], cwd=tmp_root)
        if base_exec["stdout"].strip() != cand_exec["stdout"].strip():
            raise AssertionError(
                f"Output mismatch between baseline ({base_exec['stdout']!r}) and candidate ({cand_exec['stdout']!r})"
            )

        supports_no_cache = probe_supports_no_cache(cand_av, proj_dir, main_av)
        clear_cache_dir(proj_dir)

        # Baseline cold measurements (do NOT pass --no-cache to cb88d27)
        base_cold_check = bench_cold_op(base_av, ["check", main_av], proj_dir, args.cold_runs, clear_cache=False)
        base_cold_build = bench_cold_op(
            base_av, ["build", "--release", main_av, "-o", base_out_bin], proj_dir, args.cold_runs, clear_cache=False
        )

        # Candidate cold measurements
        cand_check_args = ["check"] + (["--no-cache"] if supports_no_cache else []) + [main_av]
        cand_build_args = ["build", "--release"] + (["--no-cache"] if supports_no_cache else []) + [main_av, "-o", cand_out_bin]

        cand_cold_check = bench_cold_op(cand_av, cand_check_args, proj_dir, args.cold_runs, clear_cache=True)
        cand_cold_build = bench_cold_op(cand_av, cand_build_args, proj_dir, args.cold_runs, clear_cache=True)

        # Candidate warm .av-cache/ measurements
        clear_cache_dir(proj_dir)
        prime_check = run_checked([cand_av, "check", main_av], cwd=proj_dir)
        cache_dir = os.path.join(proj_dir, ".av-cache")
        cache_present_after_check = os.path.isdir(cache_dir) and bool(os.listdir(cache_dir))
        cand_warm_check = bench_warm_op(cand_av, ["check", main_av], proj_dir, args.warm_runs)

        prime_build = run_checked([cand_av, "build", "--release", main_av, "-o", warm_out_bin], cwd=proj_dir)
        cache_present_after_build = os.path.isdir(cache_dir) and bool(os.listdir(cache_dir))
        cand_warm_build = bench_warm_op(
            cand_av, ["build", "--release", main_av, "-o", warm_out_bin], proj_dir, args.warm_runs
        )

        warm_exec = run_checked([warm_out_bin], cwd=tmp_root)
        if warm_exec["stdout"].strip() != cand_exec["stdout"].strip():
            raise AssertionError(
                f"Warm cached binary output mismatch: {warm_exec['stdout']!r} != {cand_exec['stdout']!r}"
            )

        cold_check_speedup = round(base_cold_check["median_ms"] / max(cand_cold_check["median_ms"], 0.01), 2)
        cold_build_speedup = round(base_cold_build["median_ms"] / max(cand_cold_build["median_ms"], 0.01), 2)
        warm_check_under_20ms = cand_warm_check["median_ms"] < 20.0
        warm_build_under_20ms = cand_warm_build["median_ms"] < 20.0

        report = {
            "env": {
                "system": platform.system(),
                "machine": platform.machine(),
                "platform": platform.platform(),
                "cold_runs": args.cold_runs,
                "warm_runs": args.warm_runs,
            },
            "project": {
                "modules": proj_meta["modules"],
                "funcs_per_module": proj_meta["funcs_per_module"],
                "total_lines": proj_meta["total_lines"],
                "total_bytes": proj_meta["total_bytes"],
                "total_functions": proj_meta["total_functions"],
                "total_structs": proj_meta["total_structs"],
                "total_enums": proj_meta["total_enums"],
                "expected_stdout": cand_exec["stdout"].strip(),
            },
            "baseline": {
                "ref": base_ref,
                "compiler": base_av,
                "version": tool_version(base_av),
                "worktree_build_ms": base_build_ms,
                "cold_check": base_cold_check,
                "cold_build_release": base_cold_build,
                "output_bytes": os.path.getsize(base_out_bin),
            },
            "candidate": {
                "compiler": cand_av,
                "version": tool_version(cand_av),
                "supports_no_cache": supports_no_cache,
                "cache_active": cache_present_after_check or cache_present_after_build,
                "cache_present_after_check": cache_present_after_check,
                "cache_present_after_build": cache_present_after_build,
                "cold_check": cand_cold_check,
                "cold_build_release": cand_cold_build,
                "prime_check_ms": round(prime_check["ms"], 2),
                "prime_build_release_ms": round(prime_build["ms"], 2),
                "warm_check": cand_warm_check,
                "warm_build_release": cand_warm_build,
                "output_bytes": os.path.getsize(cand_out_bin),
            },
            "comparison": {
                "cold_check_speedup_x": cold_check_speedup,
                "cold_build_release_speedup_x": cold_build_speedup,
                "warm_check_under_20ms": warm_check_under_20ms,
                "warm_build_under_20ms": warm_build_under_20ms,
            },
        }

        if args.json_out:
            out_dir = os.path.dirname(os.path.abspath(args.json_out))
            if out_dir:
                os.makedirs(out_dir, exist_ok=True)
            with open(args.json_out, "w", encoding="utf-8") as f:
                json.dump(report, f, indent=2)

        if args.json:
            print(json.dumps(report, indent=2))
        else:
            print(
                f"=== AVON 10k-Line Multi-Module Scale Benchmark ===\n"
                f"Project: {proj_meta['modules']} modules, {proj_meta['total_lines']:,} lines, "
                f"{proj_meta['total_bytes']:,} bytes, {proj_meta['total_functions']} fns, "
                f"{proj_meta['total_structs']} structs, {proj_meta['total_enums']} enums\n"
                f"Verified stdout parity: {cand_exec['stdout'].strip()}\n"
                f"Baseline ({base_ref}): {report['baseline']['version']}\n"
                f"Candidate: {report['candidate']['version']} "
                f"(no_cache={supports_no_cache}, cache_active={report['candidate']['cache_active']})\n"
            )
            print("| Operation | Baseline (ms) | Candidate (ms) | Speedup / Target | Peak RSS Base -> Cand (MB) |")
            print("| --- | ---: | ---: | ---: | ---: |")
            b_chk_rss = base_cold_check["peak_rss_mb"] if base_cold_check["peak_rss_mb"] is not None else "-"
            c_chk_rss = cand_cold_check["peak_rss_mb"] if cand_cold_check["peak_rss_mb"] is not None else "-"
            b_bld_rss = base_cold_build["peak_rss_mb"] if base_cold_build["peak_rss_mb"] is not None else "-"
            c_bld_rss = cand_cold_build["peak_rss_mb"] if cand_cold_build["peak_rss_mb"] is not None else "-"
            w_chk_rss = cand_warm_check["peak_rss_mb"] if cand_warm_check["peak_rss_mb"] is not None else "-"
            w_bld_rss = cand_warm_build["peak_rss_mb"] if cand_warm_build["peak_rss_mb"] is not None else "-"
            print(
                f"| Cold `av check` | {base_cold_check['median_ms']:.2f} | "
                f"{cand_cold_check['median_ms']:.2f} | {cold_check_speedup:.2f}x | "
                f"{b_chk_rss} -> {c_chk_rss} |"
            )
            print(
                f"| Cold `av build --release` | {base_cold_build['median_ms']:.2f} | "
                f"{cand_cold_build['median_ms']:.2f} | {cold_build_speedup:.2f}x | "
                f"{b_bld_rss} -> {c_bld_rss} |"
            )
            chk_tag = "PASS (<20 ms)" if warm_check_under_20ms else ("PENDING (.av-cache inactive)" if not report["candidate"]["cache_active"] else "FAIL (>=20 ms)")
            bld_tag = "PASS (<20 ms)" if warm_build_under_20ms else ("PENDING (.av-cache inactive)" if not report["candidate"]["cache_active"] else "FAIL (>=20 ms)")
            print(
                f"| Warm `.av-cache` `av check` | - | {cand_warm_check['median_ms']:.2f} | {chk_tag} | - -> {w_chk_rss} |"
            )
            print(
                f"| Warm `.av-cache` `av build --release` | - | {cand_warm_build['median_ms']:.2f} | {bld_tag} | - -> {w_bld_rss} |"
            )
            print("\nJSON Summary:")
            print(json.dumps(report, indent=2))

        return 0
    finally:
        if wt_dir is not None:
            subprocess.run(["git", "worktree", "remove", "--force", wt_dir], cwd=ROOT, capture_output=True, text=True)
            subprocess.run(["git", "worktree", "prune"], cwd=ROOT, capture_output=True, text=True)
        if not args.keep_tmp:
            shutil.rmtree(tmp_root, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
