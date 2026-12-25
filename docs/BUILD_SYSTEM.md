# AVON Build System & CLI Specification

**Status:** `v0.2.0` implements `av build [--release] [-o] [--emit-*]`, `av run`, `av check`, `av test`, `av fmt [--check]`, `av new <name>`, `av clean`, `--version`, `--help`, portable `std` discovery, and minimal `av.toml` (`[package]` `name`/`entry`); package lockfiles remain planned for `v0.3.0+`.

---

## 1. Implemented CLI (`v0.0.1`)

```powershell
av --version
av --help
av build <file.av> [-o <out.exe>] [--emit-tokens] [--emit-ast] [--emit-ir]
```

## 2. Planned CLI Additions

Only exposed once genuinely implemented and tested (no stub commands):
- `av run <file.av>` — build to temp output under `build\binaries` (or project `build/`) and execute, propagating exit code (`v0.0.5`)
- `av check <file.av>` — run lex, parse, semantic, and type checking without emitting `.exe` (`v0.0.5`)
- `av build --release` — enable additional A-IR optimization passes while keeping **checked integer overflow ON by default** (`v0.0.9+`)
- `av test` — discover and execute AVON test suites (`v0.1.0`)
- `av clean` — remove generated build artifacts (`v0.1.0`)
- `av fmt` — canonical source formatter (`v0.2.0`)

## 3. Project Configuration (`av.toml`, Planned `v0.0.9`)

Keep minimal — no bloated registry config before the module system is stable:

```toml
[package]
name = "hello_avon"
version = "0.1.0"
entry = "src/main.av"
```

## 4. Reproducible Builds

- PE32+ `TimeDateStamp` is fixed to `0`.
- Identical inputs + identical compiler binary produce byte-identical executables.
- All outputs remain strictly inside `the repository root` (or the user's explicit `-o` target).

## 5. Exit Codes

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `1` | CLI, I/O, or compile-time diagnostic error |
| `101` | Runtime trap / panic in compiled AVON executable |
