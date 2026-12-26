# avon-lang

Global npm distribution wrapper for the **AVON `v1.1.0`** native compiled programming language toolchain (`av` / `av.exe`) by LaRoft.

**Official Website:** https://avon.laroft.site/

## Supported Host Platforms

- **Windows x86-64 (`win32-x64`)** — prebuilt self-hosted native compiler (`av.exe`, zero LLVM, zero CRT) + 16-module pure-AVON standard library (`std/`).
- **Linux x86-64 (`linux-x64`)** — prebuilt static zero-libc self-hosted native compiler (`av`) + `std/`.

Both host compilers cross-compile natively to **5 targets** (`windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `android-arm64`).

## Installation

```bash
npm install -g avon-lang
av --version
```

During installation, `scripts/install.js` downloads the official GitHub Release archive and `SHA256SUMS.txt` from [SinghGurjot01-Code/AVON](https://github.com/SinghGurjot01-Code/AVON), verifies the SHA-256 digest using Node's `crypto` module (refusing to extract unverified binaries), extracts `av` + `std/`, and on Windows registers the `.av` File Explorer icon and open handler.

## Optional VS Code Extension

The npm installer does **not** modify your VS Code installation automatically. To add syntax highlighting, one-click Run/Build, file icons, and live `av lsp` diagnostics in Visual Studio Code, install the official Marketplace extension via VS Code's CLI:

```bash
code --install-extension LaRoft.avon-lang
```
