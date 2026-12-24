# Contributing to AVON

Thank you for your interest in **AVON** ("Write simple. Run native.").

## Core Engineering Rules

Before proposing changes, verify they respect AVON's non-negotiable rules:

1. **No LLVM** — Do not introduce LLVM, Clang/LLD codegen, or third-party compiler backends.
2. **No permanent foreign-language compiler** — The current Stage 1 compiler lives in Intel x86-64 assembly (`bootstrap/assembly/`). Do not replace it with C, C++, Rust, Python, or JavaScript.
3. **Stay inside `D:\AVON`** — All source, docs, tests, scripts, and build outputs belong under the repository root.
4. **Honesty over hype** — Never claim a feature works unless it is implemented and verified by automated tests.
5. **Backward compatibility** — Once syntax enters an official specification release, preserve compatibility or follow [docs/VERSIONING.md](docs/VERSIONING.md).
6. **Zero silent stubs** — Do not add fake CLI subcommands or placeholder code pretending to compile unimplemented language features.

## Development Workflow

1. **Build Stage 1 compiler:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File D:\AVON\tools\build\build_bootstrap.ps1
   ```
2. **Run all tests:**
   ```powershell
   python D:\AVON\tools\test\run_tests.py
   ```
3. **Document architectural decisions:** Any change to syntax, ABI, A-IR, memory model, or bootstrap tooling must update the corresponding file under `docs/` in the same change.
4. **Add tests for every subsystem change:**
   - Lexer changes -> `tests/lexer/`
   - Parser / AST changes -> `tests/parser/`
   - Semantic / A-IR / Optimizer / Codegen / PE writer -> `tests/compiler/`
   - End-to-end native `.exe` execution -> `tests/integration/`
   - Fixed bugs -> `tests/regression/`

## Commit Conventions

Keep changes focused and commit-sized with descriptive subjects:

- `lexer: handle escaped quotes inside string literals`
- `codegen: fix Win64 shadow-space alignment before WriteFile`
- `docs: clarify newline semantics of print()` in SYNTAX.md`
- `tests: add regression test for empty main body`

## Licensing & Attribution

- Do not copy code from copyrighted or incompatible compiler implementations.
- Clearly note provenance and license of any third-party reference material.
- Contributions are dual-licensed under `MIT OR Apache-2.0`; see [LICENSE](LICENSE), [LICENSE-MIT](LICENSE-MIT), and [LICENSE-APACHE](LICENSE-APACHE).

## Reporting Issues & Security Vulnerabilities

- Bugs and feature requests: use templates in `.github/ISSUE_TEMPLATE/`.
- Pull requests: follow `.github/PULL_REQUEST_TEMPLATE.md`.
- Security vulnerabilities: see [SECURITY.md](SECURITY.md).
