# Project AVON — Status Report (`v1.4.0` — Cross-Platform Foundation)

**Date:** 2026-12-27
**Current Version:** **`v1.4.0` (canonical 18-module Stage 3 self-hosted compiler `build\compiler\av.exe` & Linux `av`)**
**License:** Dual **`MIT OR Apache-2.0`** ([LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE))
**Git Status:** Local & remote (`https://github.com/SinghGurjot01-Code/AVON`, **public**, branch `main`, release [`v1.4.0`](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.4.0))
**Project Root:** Repository root (zero files outside repository root, zero hardcoded local paths)

---

## 1. Compiler Build Status & Self-Hosting Fixpoint (`v1.4.0`)

| Artifact | Built By | Size | SHA-256 | Notes |
| --- | --- | --- | --- | --- |
| `build\bootstrap\av.exe` (`av1`) | `asm64.py` | **55,296 B** | `2CA2C000E8AA332F692B74439244D765659F0A96C7613D89C96A4F30FA032AB6` | Stage 1 Intel x86-64 asm seed (`v0.0.5`, untouched) |
| `build\compiler\av2.exe` | `av1` | **984,576 B** | `9A12B46A59E95BD9294B40CF7497B87DFA51C37D19B5903EE2E642F58F6AE9A2` | Stage 2 single-file seed (`bootstrap/stage2/av2.av`) |
| `build\compiler\av3_gen1.exe` | `av2.exe` | **1,947,648 B** | `9A756F48A462E68C7BE5E12B4F40752B1ABE30260FB203E55225E586F72D3D02` | Stage 3 modular compiler (unoptimized `av2` build, 18 modules) |
| `build\compiler\av3_gen2.exe` | `av3_gen1.exe` | **1,222,144 B** | `63802B8CF281C92ED5DBE4417A0A406D38D38082AD00746C696990EB36EF12C7` | **-37.3% smaller vs `gen1` (`gen2 == gen3`)** |
| `build\compiler\av.exe` | `build_stage3.ps1` | **1,222,144 B** | `63802B8CF281C92ED5DBE4417A0A406D38D38082AD00746C696990EB36EF12C7` | **Canonical `v1.4.0` Windows self-hosted compiler** (PE32+ `CheckSum` verified via `imagehlp`) |
| `build\compiler\av_linux_x64` | `av.exe --target linux-x64` | **1,225,088 B** | `45DC19005ADF6C393C5A1B8533311E6B3A0113FF544428B820CC6A1C77058219` | **Native Linux x86-64 host compiler (bit-for-bit identical to GitHub Release `bin/av`)** |

### Published `v1.4.0` Release Assets (Release Workflow [`52012152175`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52012152175) & 4-Platform CI [`52012146415`](https://github.com/SinghGurjot01-Code/AVON/actions/runs/52012146415))

| Asset | SHA-256 |
| --- | --- |
| `avon-v1.4.0-windows-x86_64-setup.exe` | `5FD15006D7C5EF0F7F18136DBCF2A6529106E1F73E049A3DE7250468D9E7CA53` |
| `avon-v1.4.0-windows-x86_64.zip` | `8FB681980FA2A46CB0D9919D628AF2C4CAFD848DCF5F2BB7E3BAB9A80559B86C` |
| `avon-v1.4.0-linux-x86_64.tar.gz` | `6FB4BF22A75F865E751543316FA489AAAD2CD7C6182844B6ECA04C573EA49795` |
| `bin/av.exe` *(bit-for-bit local == CI)* | `63802B8CF281C92ED5DBE4417A0A406D38D38082AD00746C696990EB36EF12C7` |
| `bin/av` *(bit-for-bit local == CI)* | `45DC19005ADF6C393C5A1B8533311E6B3A0113FF544428B820CC6A1C77058219` |

---

## 2. Completed in `v1.4.0`

- **C ABI / FFI (`extern "C"`) & `std.ffi`:** Added `extern "C" "<library>" { fn ... }` dynamic Win64 FFI import blocks (automatically `unsafe`, resolved via `LoadLibraryA`/`GetProcAddress` tail-call thunks preserving `rcx..r9`, `xmm0..3`, and stack args), `extern "C" fn` exports, compile-time target capability diagnostic `E114`, and pure-AVON 17th stdlib module `std.ffi` (`cstr_len`, `cstr_to_str`, `str_to_cstr`).
- **Multi-Target `av.toml` Profiles:** Added `[target.<triple>]`, `[profile.<name>]`, and `--profile <name>` support to `av build` and `av run`.
- **macOS `.app` & Linux `.deb` Packaging:** Extended `av package --target <triple>` to emit macOS `.app` bundles (`Contents/Info.plist` + `Contents/MacOS/<name>`) and Linux `.deb` package trees (`DEBIAN/control` + `usr/bin/<name>`).
- **ARM64 Stdlib & Hardware Atomic Parity:** Implemented AArch64 `ldaxr`/`stlxr`/`ldar`/`stlr` atomics (`AtomicI64`) and Linux ARM64 syscalls for `std.fs` and `std.time`, verified live on `ubuntu-24.04-arm` hardware in CI.

---

## 3. Test Totals & Verification

- **Canonical modular Stage 3 `v1.4.0` (`build\compiler\av.exe`):** **`283/283 passed, 0 failed`**
- **Stage 1 seed `v0.0.5` (`build\bootstrap\av.exe`):** **`113/113 passed, 0 failed`**
- **Combined Automated Suite:** **`396/396 passed, 0 failed`**
- **Pure-AVON Self-Hosting Fixpoint (`av.exe run tools/build/selfhost.av`):** Verified (`1,222,144 B`, `3,312 ms`, exact matching `SHA256`).
- **Strict Warning Self-Compile (`av.exe check --deny-warnings compiler/main.av`):** Passed with `0` warnings.

---

## 4. Next Milestone

Proceed to **`v1.5.0` — AVON Core & Freestanding** (`--freestanding` zero-runtime compilation mode, compile-time OS capability diagnostics `E115`, freestanding static/pool/bump allocators in `std.memory`, and core/std/platform separation).
