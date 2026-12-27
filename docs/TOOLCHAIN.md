# AVON Toolchain & Ecosystem Guide (`v2.0.0`)

AVON ships as a single self-hosted compiler executable (`av`) with all **7 native backends** built in — no external assembler, linker, LLVM, or downloadable target SDK required.

---

## 1. Inspecting Targets & Environment

```powershell
av target list                # List all 7 built-in native targets and verification status
av target info wasm32         # Show format, ABI, pointer bits, freestanding & runtime details
av doctor                     # Check compiler, host OS/arch, cwd, stdlib resolution, av.toml, av.lock
```

Supported built-in targets:
| Target | Format | Freestanding | Status |
| --- | --- | --- | --- |
| `windows-x64` | PE32+ `.exe` | Yes (0 imports) | Supported (native host + CI) |
| `linux-x64` | Static ELF64 | Yes (0 `syscall`) | Supported (native host + CI) |
| `linux-arm64` | Static ELF64 | Yes (0 `svc #0`) | Supported (native host + Pi API; physical pins pending) |
| `macos-arm64` | Mach-O + CodeSig | No | Supported (subset, `macos-15` CI) |
| `android-arm64` | PIC ELF64 `.so` | Yes (0 `svc #0`) | Supported (library, `aarch64` CI) |
| `thumbv7m-none-eabi` | ELF32 / raw `.bin` | Always | Supported (QEMU `lm3s6965evb` CI; silicon pending) |
| `wasm32` | Wasm 1.0 MVP `.wasm` | Yes (0 imports) | Supported (MVP, live Node.js `v24` CI) |

---

## 2. Reproducible Dependency Pinning (`av.lock`)

When a project defines path dependencies under `[dependencies]` in `av.toml`, `av build` generates `av.lock` containing each dependency's version, path source, and **pure-AVON FIPS 180-4 SHA-256** content hash (`sha256 = "..."`) computed from `src/lib.av` (or `av.toml` if no `src/lib.av` exists).

---

## 3. Structured Data Without `Any` (`std.json`)

Per AVON's permanent design decisions (no `try`/`catch`, no class inheritance, no `Any`/runtime reflection), dynamic JSON is modeled with an explicit `enum JsonValue` and arena-backed `JsonDoc` in `std.json`.

---

## 4. Compiler Fuzz Testing

Run the deterministic seeded fuzz harness to verify `av` never crashes or hangs on malformed inputs:

```powershell
python tools/test/fuzz_compiler.py --av build/compiler/av.exe --iters 200 --seed 19001
```

---

## 5. AV Code (Future Official Editor)

During `v1.x`, editor tooling focuses on the published VS Code extension (`LaRoft.avon-lang`) powered by pure-AVON `av lsp` (diagnostics, warnings, hover, definition, references, rename, formatting, and completions). Packaging a dedicated Code - OSS based **AV Code** distribution remains planned post-`v1.9.0` once compiler and ecosystem APIs stabilize for `v2.0.0`.
