# AVON Versioning Policy (`v2.0.0`)

AVON uses Semantic Versioning (`MAJOR.MINOR.PATCH`).

## Release Stages

- **`0.0.x` (Bootstrap / First Light):** Experimental proof-of-concept releases (`v0.0.1`–`v0.0.5`). Syntax and internal A-IR may change freely between `0.0.x` milestones, with changes recorded in `CHANGELOG.md`.
- **`0.x.0` (Pre-1.0 Feature Milestones):** Usable language growth (`v0.1.0`–`v0.9.0`). Breaking changes require a clear specification note and migration entry in `CHANGELOG.md`.
- **`1.0.0` – `2.0.0+` (Stable):**
  - `MAJOR`: Major platform milestones or breaking language syntax, ABI, or stdlib API changes (e.g., `v2.0.0` AVON Platform).
  - `MINOR`: Backward-compatible features, new stdlib APIs, new targets, optimizations.
  - `PATCH`: Bug fixes, ergonomics polish, diagnostics improvements, security patches.

## Release Gate

A version tag is declared **only** when:
1. All milestone acceptance criteria in [ROADMAP.md](../ROADMAP.md) pass.
2. The automated test suite (`tools/test/run_tests.py`) passes with zero failures.
3. Specification docs (`docs/`), `CHANGELOG.md`, and `PROJECT_STATUS.md` match actual verified behavior.
4. `av --version` reports the exact version string and target triple.

## Stability & Edition Plan (`v2.0.0+`)

Future incompatible syntax refinements (if ever needed after `v2.0.0`) will use opt-in language editions so existing code continues compiling unchanged.
