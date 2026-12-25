# Installing AVON (`v0.4.0`)

**Supported Host / Targets:** Windows x86-64 (`win32-x64`) host compiler (`av.exe`, zero LLVM, zero CRT, `kernel32.dll` only), targeting **Windows x86-64 PE32+** (`--target windows-x64`) and **Linux x86-64 static ELF64** (`--target linux-x64`, zero libc, zero `ld`).

> Other platforms (Linux, macOS, ARM64) are planned for `v0.7.0` and are intentionally not advertised as supported yet.

---

## 1. Portable ZIP (GitHub Releases — Recommended)

1. Download `avon-v0.4.0-windows-x86_64.zip` and `SHA256SUMS.txt` from the GitHub Release.
2. Verify the SHA-256 checksum in PowerShell:

```powershell
Get-FileHash -Algorithm SHA256 .\avon-v0.4.0-windows-x86_64.zip
```

3. Extract the ZIP and run the included global installer (installs to `C:\Users\<user>\AppData\Local\Programs\AVON`, adds `av` to User `PATH`, registers the Windows File Explorer `.av` file icon, and installs the VS Code extension — no admin required):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

*(To uninstall later, run `powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\AVON\uninstall.ps1"`.)*

Or install manually by extracting to a folder such as `C:\Tools\avon` and adding `C:\Tools\avon\bin` to your `PATH`:

**PowerShell (persistent user PATH):**
```powershell
[Environment]::SetEnvironmentVariable("Path", $env:Path + ";C:\Tools\avon\bin", "User")
```

**CMD (current session):**
```cmd
set PATH=%PATH%;C:\Tools\avon\bin
```

5. Verify:
```powershell
av --version
# avon 0.4.0 (x86_64-windows-pe32+, stage3-modular-self-hosted)
```

`av.exe` automatically discovers its bundled `std\` directory relative to `bin\av.exe` — no environment variables are required.

---

## 2. npm (`avon-lang`)

```powershell
npm install -g avon-lang
av --version
```

The `avon-lang` package scaffold lives in [dist/npm/](../dist/npm/package.json). Its `postinstall` script verifies the Windows x86-64 platform/arch and validates the SHA-256 checksum against `SHA256SUMS.txt` before extracting `bin/av.exe`.

---

## 3. Windows Package Manager (`LaRoft.AVON`)

WinGet 1.6 portable manifests live in [dist/winget/manifests/l/LaRoft/AVON/0.4.0/](../dist/winget/manifests/l/LaRoft/AVON/0.4.0/LaRoft.AVON.yaml):

```powershell
winget install LaRoft.AVON
```

---

## 4. VS Code Extension (`editors/vscode/`)

The portable ZIP and repository include the official `.av` VS Code extension (syntax highlighting, bracket matching, and snippets):

```powershell
Copy-Item -Recurse .\editors\vscode "$env:USERPROFILE\.vscode\extensions\laroft.avon-lang-0.4.0"
```

---

## 5. Building from Source

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler (build\bootstrap\av.exe)
powershell -ExecutionPolicy Bypass -File tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 3 modular self-hosted fixpoint (build\compiler\av.exe)
powershell -ExecutionPolicy Bypass -File tools\build\build_stage3.ps1

# 3. Package portable release ZIP + SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File tools\build\package_release.ps1
```
