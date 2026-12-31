#!/usr/bin/env python3
"""
AVON v2.4.0 Pillar 2B — I/O & Memory Throughput Benchmark.

Generates a deterministic 50 MB test file in a temporary directory, compiles and
runs AVON (--release) vs C (clang -O2 / zig cc -O2 / gcc -O2) for:
  1. 50 MB zero-copy Mmap sequential scan (verifying exact byte checksum parity)
  2. 50 MB BufWriter sequential buffered write (64 KiB user-space buffer vs FILE* 64 KiB)
  3. Large __mem_copy (50 MB x iterations) vs C memcpy

Reports throughput in MB/s and GB/s side-by-side and cleans up temporary files.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IS_WIN = os.name == "nt"
EXE = ".exe" if IS_WIN else ""


def find_c_compiler(explicit_cc: str | None) -> list[str]:
    if explicit_cc:
        parts = explicit_cc.split()
        exe = shutil.which(parts[0]) or parts[0]
        return [exe] + parts[1:]
    for candidate in (["clang"], ["zig", "cc"], ["gcc"]):
        found = shutil.which(candidate[0])
        if found:
            return [found] + candidate[1:]
    raise RuntimeError("No C compiler found (tried clang, zig cc, gcc). Pass --cc.")


def run_cmd(cmd: list[str], cwd: str | None = None, timeout: int = 300) -> subprocess.CompletedProcess[str]:
    proc = subprocess.run(
        cmd,
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        timeout=timeout,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command failed ({proc.returncode}): {' '.join(cmd)}\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def make_test_file(path: str, size_bytes: int) -> int:
    # Deterministic 64 KiB pattern block repeated cleanly to size_bytes
    block_size = 65536
    block = bytes(((i * 37 + (i >> 8) * 13 + 7) & 0xFF) for i in range(block_size))
    block_sum = sum(block)
    total_sum = 0
    remaining = size_bytes
    with open(path, "wb") as f:
        while remaining >= block_size:
            f.write(block)
            total_sum += block_sum
            remaining -= block_size
        if remaining > 0:
            tail = block[:remaining]
            f.write(tail)
            total_sum += sum(tail)
    return total_sum


AVON_BENCH_SRC = r'''import std.fs
import std.io
import std.env
import std.time
import std.process

fn parse_num(s: str) -> i64 {
    mut acc: i64 = 0
    mut i: i64 = 0
    let n = s.len() as i64
    let ptr = __str_ptr(s)
    while i < n {
        let ch = __mem_load_u8(ptr, i)
        if ch >= 48 && ch <= 57 {
            acc = acc * 10 + (ch - 48)
        }
        i = i + 1
    }
    return acc
}

fn bench_mmap_scan(path: str, iters: i64) -> i64 {
    mut total_sum: i64 = 0
    mut last_sum: i64 = 0
    let t0 = now_ms()
    mut k: i64 = 0
    while k < iters {
        let rm = Mmap::open(path)
        if !rm.is_ok() {
            eprintln("Mmap::open failed")
            exit(10 as i32)
        }
        let m = rm.unwrap()
        let ptr = m.as_ptr()
        let n = m.len()
        mut s: i64 = 0
        mut i: i64 = 0
        while i + 8 <= n {
            let w = __mem_load_i64(ptr, i)
            s = s + (w & 255) + ((w >> 8) & 255) + ((w >> 16) & 255) + ((w >> 24) & 255) + ((w >> 32) & 255) + ((w >> 40) & 255) + ((w >> 48) & 255) + ((w >> 56) & 255)
            i = i + 8
        }
        while i < n {
            s = s + __mem_load_u8(ptr, i)
            i = i + 1
        }
        last_sum = s
        total_sum = total_sum + s
        // m drops cleanly here (unmaps file)
        k = k + 1
    }
    let dt = elapsed_ms(t0)
    print_str("MMAP_CHECKSUM=")
    print_i64(last_sum)
    println("")
    print_str("MMAP_MS=")
    print_i64(dt)
    println("")
    return total_sum
}

fn bench_buf_write(out_path: str, size_bytes: i64, iters: i64) {
    let chunk_sz: i64 = 4096
    let chunk = __mem_alloc(chunk_sz)
    mut j: i64 = 0
    while j < chunk_sz {
        __mem_store_u8(chunk, j, ((j * 17 + 3) & 255))
        j = j + 1
    }

    let t0 = now_ms()
    mut k: i64 = 0
    while k < iters {
        let rb = BufWriter::create(out_path)
        if !rb.is_ok() {
            eprintln("BufWriter::create failed")
            exit(20 as i32)
        }
        mut bw = rb.unwrap()
        mut rem: i64 = size_bytes
        while rem >= chunk_sz {
            let rw = bw.write_bytes(chunk, chunk_sz)
            if !rw.is_ok() { exit(21 as i32) }
            rem = rem - chunk_sz
        }
        if rem > 0 {
            let rw2 = bw.write_bytes(chunk, rem)
            if !rw2.is_ok() { exit(22 as i32) }
        }
        let rc = bw.close()
        if !rc.is_ok() { exit(23 as i32) }
        k = k + 1
    }
    let dt = elapsed_ms(t0)
    __mem_free(chunk)
    print_str("BUFWRITE_MS=")
    print_i64(dt)
    println("")
}

fn bench_memcpy(size_bytes: i64, iters: i64) {
    let src = __mem_alloc(size_bytes)
    let dst = __mem_alloc(size_bytes)
    mut i: i64 = 0
    while i + 8 <= size_bytes {
        __mem_store_i64(src, i, 72340172838076673 + i)
        i = i + 8
    }
    while i < size_bytes {
        __mem_store_u8(src, i, (i & 255))
        i = i + 1
    }
    // Warm up page tables before timing
    __mem_copy(dst, src, size_bytes)

    let t0 = now_ms()
    mut k: i64 = 0
    while k < iters {
        __mem_copy(dst, src, size_bytes)
        __mem_store_u8(dst, 0, (__mem_load_u8(dst, 0) ^ (k & 1)))
        k = k + 1
    }
    let dt = elapsed_ms(t0)
    let guard = __mem_load_i64(dst, size_bytes - 8)
    __mem_free(src)
    __mem_free(dst)
    print_str("MEMCPY_MS=")
    print_i64(dt)
    println("")
    print_str("MEMCPY_GUARD=")
    print_i64(guard)
    println("")
}

fn main() {
    let argv = args()
    if argv.len() < 7 {
        eprintln("usage: avon_bench <in_file> <out_file> <size_bytes> <mmap_iters> <write_iters> <memcpy_iters>")
        exit(2 as i32)
    }
    let in_path = argv[1]
    let out_path = argv[2]
    let size_bytes = parse_num(argv[3])
    let mmap_iters = parse_num(argv[4])
    let write_iters = parse_num(argv[5])
    let memcpy_iters = parse_num(argv[6])

    let _t = bench_mmap_scan(in_path, mmap_iters)
    bench_buf_write(out_path, size_bytes, write_iters)
    bench_memcpy(size_bytes, memcpy_iters)
}
'''


C_BENCH_SRC = r'''#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static double now_sec(void) {
    LARGE_INTEGER freq, cnt;
    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&cnt);
    return (double)cnt.QuadPart / (double)freq.QuadPart;
}
#else
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}
#endif

static void bench_mmap_scan(const char *path, int64_t iters) {
    uint64_t last_sum = 0;
    double t0 = now_sec();
    for (int64_t k = 0; k < iters; k++) {
#ifdef _WIN32
        HANDLE hFile = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, NULL,
                                   OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
        if (hFile == INVALID_HANDLE_VALUE) { fprintf(stderr, "CreateFileA failed\n"); exit(10); }
        LARGE_INTEGER fsz;
        if (!GetFileSizeEx(hFile, &fsz)) { fprintf(stderr, "GetFileSizeEx failed\n"); exit(11); }
        HANDLE hMap = CreateFileMappingA(hFile, NULL, PAGE_READONLY, 0, 0, NULL);
        if (!hMap) { fprintf(stderr, "CreateFileMappingA failed\n"); exit(12); }
        const uint8_t *ptr = (const uint8_t *)MapViewOfFile(hMap, FILE_MAP_READ, 0, 0, 0);
        if (!ptr) { fprintf(stderr, "MapViewOfFile failed\n"); exit(13); }
        int64_t n = (int64_t)fsz.QuadPart;
#else
        int fd = open(path, O_RDONLY);
        if (fd < 0) { perror("open"); exit(10); }
        struct stat st;
        if (fstat(fd, &st) != 0) { perror("fstat"); exit(11); }
        int64_t n = (int64_t)st.st_size;
        const uint8_t *ptr = (const uint8_t *)mmap(NULL, (size_t)n, PROT_READ, MAP_PRIVATE, fd, 0);
        if (ptr == MAP_FAILED) { perror("mmap"); exit(12); }
#endif
        uint64_t s = 0;
        int64_t i = 0;
        for (; i + 8 <= n; i += 8) {
            uint64_t w;
            memcpy(&w, ptr + i, 8);
            s += (w & 0xFFu)
              + ((w >> 8) & 0xFFu)
              + ((w >> 16) & 0xFFu)
              + ((w >> 24) & 0xFFu)
              + ((w >> 32) & 0xFFu)
              + ((w >> 40) & 0xFFu)
              + ((w >> 48) & 0xFFu)
              + ((w >> 56) & 0xFFu);
        }
        for (; i < n; i++) s += ptr[i];
        last_sum = s;
#ifdef _WIN32
        UnmapViewOfFile(ptr);
        CloseHandle(hMap);
        CloseHandle(hFile);
#else
        munmap((void *)ptr, (size_t)n);
        close(fd);
#endif
    }
    double dt_ms = (now_sec() - t0) * 1000.0;
    printf("MMAP_CHECKSUM=%llu\n", (unsigned long long)last_sum);
    printf("MMAP_MS=%.3f\n", dt_ms);
}

static void bench_buf_write(const char *out_path, int64_t size_bytes, int64_t iters) {
    const int64_t chunk_sz = 4096;
    uint8_t *chunk = (uint8_t *)malloc((size_t)chunk_sz);
    uint8_t *vbuf = (uint8_t *)malloc(65536);
    for (int64_t j = 0; j < chunk_sz; j++) chunk[j] = (uint8_t)((j * 17 + 3) & 255);

    double t0 = now_sec();
    for (int64_t k = 0; k < iters; k++) {
        FILE *fp = fopen(out_path, "wb");
        if (!fp) { perror("fopen"); exit(20); }
        setvbuf(fp, (char *)vbuf, _IOFBF, 65536);
        int64_t rem = size_bytes;
        while (rem >= chunk_sz) {
            if (fwrite(chunk, 1, (size_t)chunk_sz, fp) != (size_t)chunk_sz) exit(21);
            rem -= chunk_sz;
        }
        if (rem > 0) {
            if (fwrite(chunk, 1, (size_t)rem, fp) != (size_t)rem) exit(22);
        }
        fclose(fp);
    }
    double dt_ms = (now_sec() - t0) * 1000.0;
    free(vbuf);
    free(chunk);
    printf("BUFWRITE_MS=%.3f\n", dt_ms);
}

static void bench_memcpy(int64_t size_bytes, int64_t iters) {
    uint8_t *src = (uint8_t *)malloc((size_t)size_bytes);
    uint8_t *dst = (uint8_t *)malloc((size_t)size_bytes);
    int64_t i = 0;
    for (; i + 8 <= size_bytes; i += 8) {
        int64_t val = 72340172838076673LL + i;
        memcpy(src + i, &val, 8);
    }
    for (; i < size_bytes; i++) src[i] = (uint8_t)(i & 255);
    memcpy(dst, src, (size_t)size_bytes);

    double t0 = now_sec();
    for (int64_t k = 0; k < iters; k++) {
        memcpy(dst, src, (size_t)size_bytes);
        volatile uint8_t *vdst = dst;
        vdst[0] = (uint8_t)(vdst[0] ^ (uint8_t)(k & 1));
    }
    double dt_ms = (now_sec() - t0) * 1000.0;
    int64_t guard = 0;
    memcpy(&guard, dst + size_bytes - 8, 8);
    free(src);
    free(dst);
    printf("MEMCPY_MS=%.3f\n", dt_ms);
    printf("MEMCPY_GUARD=%lld\n", (long long)guard);
}

int main(int argc, char **argv) {
    if (argc < 7) return 2;
    const char *in_path = argv[1];
    const char *out_path = argv[2];
    int64_t size_bytes = strtoll(argv[3], NULL, 10);
    int64_t mmap_iters = strtoll(argv[4], NULL, 10);
    int64_t write_iters = strtoll(argv[5], NULL, 10);
    int64_t memcpy_iters = strtoll(argv[6], NULL, 10);

    bench_mmap_scan(in_path, mmap_iters);
    bench_buf_write(out_path, size_bytes, write_iters);
    bench_memcpy(size_bytes, memcpy_iters);
    return 0;
}
'''


def parse_kv(stdout: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for line in stdout.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def calc_rates(total_bytes: int, ms: float) -> tuple[float, float]:
    sec = max(ms, 0.001) / 1000.0
    mb_s = (total_bytes / (1024.0 * 1024.0)) / sec
    gb_s = (total_bytes / (1024.0 * 1024.0 * 1024.0)) / sec
    return mb_s, gb_s


def main() -> int:
    ap = argparse.ArgumentParser(description="AVON v2.4.0 I/O & __mem_copy throughput benchmark vs C -O2")
    ap.add_argument("--av", default=os.path.join(ROOT, "build", "compiler", f"av{EXE}"), help="Path to av compiler")
    ap.add_argument("--cc", default=None, help="C compiler command (auto-detects clang, zig cc, gcc)")
    ap.add_argument("--size-mb", type=int, default=50, help="Payload size in MiB (default: 50)")
    ap.add_argument("--mmap-iters", type=int, default=20, help="Iterations for Mmap scan (default: 20 -> 1000 MiB)")
    ap.add_argument("--write-iters", type=int, default=8, help="Iterations for BufWriter write (default: 8 -> 400 MiB)")
    ap.add_argument("--memcpy-iters", type=int, default=60, help="Iterations for __mem_copy/memcpy (default: 60 -> 3000 MiB)")
    ap.add_argument("--json", action="store_true", help="Print JSON summary")
    ap.add_argument("--keep-tmp", action="store_true", help="Keep temporary files")
    args = ap.parse_args()

    av_bin = os.path.abspath(args.av)
    if not os.path.isfile(av_bin):
        raise RuntimeError(f"AVON compiler not found: {av_bin}")
    cc_cmd = find_c_compiler(args.cc)
    cc_label = " ".join(os.path.basename(x) if i == 0 else x for i, x in enumerate(cc_cmd)) + " -O2"

    size_bytes = args.size_mb * 1024 * 1024
    tmp_dir = tempfile.mkdtemp(prefix="avon_bench_io_")
    try:
        in_file = os.path.join(tmp_dir, "payload_50mb.bin")
        out_av = os.path.join(tmp_dir, "out_avon.bin")
        out_c = os.path.join(tmp_dir, "out_c.bin")

        expected_checksum = make_test_file(in_file, size_bytes)

        av_src = os.path.join(tmp_dir, "bench_avon.av")
        av_exe = os.path.join(tmp_dir, f"bench_avon{EXE}")
        c_src = os.path.join(tmp_dir, "bench_c.c")
        c_exe = os.path.join(tmp_dir, f"bench_c{EXE}")

        with open(av_src, "w", encoding="utf-8") as f:
            f.write(AVON_BENCH_SRC)
        with open(c_src, "w", encoding="utf-8") as f:
            f.write(C_BENCH_SRC)

        run_cmd([av_bin, "build", "--release", av_src, "-o", av_exe])
        run_cmd(cc_cmd + ["-O2", c_src, "-o", c_exe])

        # Warm OS page cache for input file once before benchmarking both
        with open(in_file, "rb") as f:
            while f.read(1024 * 1024):
                pass

        av_run = run_cmd([
            av_exe, in_file, out_av, str(size_bytes),
            str(args.mmap_iters), str(args.write_iters), str(args.memcpy_iters),
        ])
        c_run = run_cmd([
            c_exe, in_file, out_c, str(size_bytes),
            str(args.mmap_iters), str(args.write_iters), str(args.memcpy_iters),
        ])

        av_kv = parse_kv(av_run.stdout)
        c_kv = parse_kv(c_run.stdout)

        av_sum = int(av_kv["MMAP_CHECKSUM"])
        c_sum = int(c_kv["MMAP_CHECKSUM"])
        if av_sum != expected_checksum or c_sum != expected_checksum:
            raise AssertionError(
                f"Checksum mismatch! expected={expected_checksum}, avon={av_sum}, c={c_sum}"
            )
        if os.path.getsize(out_av) != size_bytes or os.path.getsize(out_c) != size_bytes:
            raise AssertionError(
                f"Output size mismatch! expected={size_bytes}, avon={os.path.getsize(out_av)}, c={os.path.getsize(out_c)}"
            )
        if int(av_kv["MEMCPY_GUARD"]) != int(c_kv["MEMCPY_GUARD"]):
            raise AssertionError(
                f"Memcpy guard mismatch! avon={av_kv['MEMCPY_GUARD']}, c={c_kv['MEMCPY_GUARD']}"
            )

        mmap_bytes = size_bytes * args.mmap_iters
        write_bytes = size_bytes * args.write_iters
        memcpy_bytes = size_bytes * args.memcpy_iters

        av_mmap_ms = float(av_kv["MMAP_MS"])
        c_mmap_ms = float(c_kv["MMAP_MS"])
        av_write_ms = float(av_kv["BUFWRITE_MS"])
        c_write_ms = float(c_kv["BUFWRITE_MS"])
        av_cpy_ms = float(av_kv["MEMCPY_MS"])
        c_cpy_ms = float(c_kv["MEMCPY_MS"])

        av_mmap_mb, av_mmap_gb = calc_rates(mmap_bytes, av_mmap_ms)
        c_mmap_mb, c_mmap_gb = calc_rates(mmap_bytes, c_mmap_ms)
        av_wr_mb, av_wr_gb = calc_rates(write_bytes, av_write_ms)
        c_wr_mb, c_wr_gb = calc_rates(write_bytes, c_write_ms)
        av_cp_mb, av_cp_gb = calc_rates(memcpy_bytes, av_cpy_ms)
        c_cp_mb, c_cp_gb = calc_rates(memcpy_bytes, c_cpy_ms)

        report = {
            "payload_mib": args.size_mb,
            "checksum": expected_checksum,
            "checksum_parity": True,
            "c_compiler": cc_label,
            "benchmarks": {
                "mmap_scan": {
                    "total_mib": round(mmap_bytes / (1024.0 * 1024.0), 2),
                    "avon_ms": av_mmap_ms,
                    "avon_mb_s": round(av_mmap_mb, 2),
                    "avon_gb_s": round(av_mmap_gb, 3),
                    "c_ms": round(c_mmap_ms, 2),
                    "c_mb_s": round(c_mmap_mb, 2),
                    "c_gb_s": round(c_mmap_gb, 3),
                },
                "buf_write": {
                    "total_mib": round(write_bytes / (1024.0 * 1024.0), 2),
                    "avon_ms": av_write_ms,
                    "avon_mb_s": round(av_wr_mb, 2),
                    "avon_gb_s": round(av_wr_gb, 3),
                    "c_ms": round(c_write_ms, 2),
                    "c_mb_s": round(c_wr_mb, 2),
                    "c_gb_s": round(c_wr_gb, 3),
                },
                "mem_copy": {
                    "total_mib": round(memcpy_bytes / (1024.0 * 1024.0), 2),
                    "avon_ms": av_cpy_ms,
                    "avon_mb_s": round(av_cp_mb, 2),
                    "avon_gb_s": round(av_cp_gb, 3),
                    "c_ms": round(c_cpy_ms, 2),
                    "c_mb_s": round(c_cp_mb, 2),
                    "c_gb_s": round(c_cp_gb, 3),
                },
            },
        }

        if args.json:
            print(json.dumps(report, indent=2))
        else:
            print(f"=== AVON v2.4.0 I/O & __mem_copy Benchmark ({args.size_mb} MiB payload) ===")
            print(f"Checksum parity verified: {expected_checksum} (AVON == C == Python)")
            print(f"C Baseline: {cc_label}\n")
            print("| Benchmark | Volume | AVON (--release) | C (-O2) |")
            print("| --- | ---: | ---: | ---: |")
            print(
                f"| Mmap sequential scan | {args.size_mb * args.mmap_iters} MiB | "
                f"{av_mmap_mb:,.1f} MB/s ({av_mmap_gb:.2f} GB/s, {av_mmap_ms:.0f} ms) | "
                f"{c_mmap_mb:,.1f} MB/s ({c_mmap_gb:.2f} GB/s, {c_mmap_ms:.1f} ms) |"
            )
            print(
                f"| BufWriter 64 KiB write | {args.size_mb * args.write_iters} MiB | "
                f"{av_wr_mb:,.1f} MB/s ({av_wr_gb:.2f} GB/s, {av_write_ms:.0f} ms) | "
                f"{c_wr_mb:,.1f} MB/s ({c_wr_gb:.2f} GB/s, {c_write_ms:.1f} ms) |"
            )
            print(
                f"| __mem_copy vs memcpy | {args.size_mb * args.memcpy_iters} MiB | "
                f"{av_cp_mb:,.1f} MB/s ({av_cp_gb:.2f} GB/s, {av_cpy_ms:.0f} ms) | "
                f"{c_cp_mb:,.1f} MB/s ({c_cp_gb:.2f} GB/s, {c_cpy_ms:.1f} ms) |"
            )
        return 0
    finally:
        if not args.keep_tmp:
            shutil.rmtree(tmp_dir, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
