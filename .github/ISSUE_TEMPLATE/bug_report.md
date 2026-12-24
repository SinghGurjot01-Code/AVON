---
name: Bug Report
about: Report a compiler bug, miscompilation, crash, or specification mismatch
labels: bug
---

## Environment
- AVON version (`av --version`):
- OS & CPU architecture:
- Target format (e.g. `x86_64-windows-pe32+`):

## Minimal Reproducer (`.av`)
```avon
fn main() {
    print("Replace with minimal repro")
}
```

## Command Run
```powershell
av build repro.av -o repro.exe
```

## Actual Output / Diagnostics
```text
Paste exact stdout/stderr and exit code
```

## Expected Behavior
Describe what should happen according to `docs/LANGUAGE_SPEC.md`.
