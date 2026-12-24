# Security Policy

## Reporting a Vulnerability

If you discover a security issue in the AVON compiler, Stage 0 bootstrap assembler, runtime, standard library, or generated executables:

1. **Do not** disclose the vulnerability publicly before it has been triaged and patched.
2. Report privately via GitHub Security Advisories once the repository is hosted on GitHub (`SinghGurjot01-Code`), or directly to the maintainer (`singhGurjotpal84@gmail.com`) before public launch.
3. Include:
   - Affected AVON version and target triple (e.g., `0.0.1` / `x86_64-windows-pe32+`)
   - Minimal `.av` reproducer or malformed input
   - Observed behavior vs. expected behavior
   - Impact assessment (crash, memory corruption, miscompilation, arbitrary code execution)

## Scope

Security issues include:
- Compiler crashes or memory corruption when processing untrusted `.av` source files (note: Stage 1 uses fixed-size bounds-checked buffers; buffer-overflow reports are high priority).
- Miscompilation or silent safety-rule violations (once `unsafe` and ownership checks exist).
- Invalid PE/ELF/Mach-O emission causing unsafe OS loader behavior.
- Supply-chain issues in bootstrap tooling.

## Cryptography Policy

AVON will not roll custom insecure cryptographic primitives in `std.crypto`. Cryptographic operations will wrap established, reviewed platform or audited library implementations behind documented interfaces.
