# avon-lang

Global npm distribution wrapper for the **AVON** native compiled programming language toolchain (`av.exe`) by LaRoft.

## Supported Platforms

- **Windows x86-64 (`win32-x64`)** — prebuilt self-hosted native compiler (`av.exe`, zero LLVM, zero CRT) + pure-AVON standard library (`std/`).

## Installation

```powershell
npm install -g avon-lang
av --version
```

During installation, `scripts/install.js` downloads the official GitHub Release ZIP and `SHA256SUMS.txt` from [SinghGurjot01-Code/AVON](https://github.com/SinghGurjot01-Code/AVON), verifies the SHA-256 digest using Node's `crypto` module (refusing to extract unverified binaries), extracts `av.exe` + `std/`, and registers the `.av` Windows File Explorer file icon.
