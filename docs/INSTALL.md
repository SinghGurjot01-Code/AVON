# Installing AVON (`v0.3.0`)

**Supported Platform:** Windows x86-64 (`win32-x64`) — native self-hosted PE32+ compiler (`av.exe`, zero LLVM, zero CRT, `kernel32.dll` only).

> Other platforms (Linux, macOS, ARM64) are planned for `v0.7.0` and are intentionally not advertised as supported yet.

---

## 1. Portable ZIP (GitHub Releases — Recommended)

1. Download `avon-v0.3.0-windows-x86_64.zip` and `SHA256SUMS.txt` from the GitHub Release.
2. Verify the SHA-256 checksum in PowerShell:

```powershell
Get-FileHash -Algorithm SHA256 .\avon-v0.3.0-windows-x86_64.zip
```

3. Extract to a folder such as `C:\Tools\avon` (contains `bin\av.exe`, `std\`, `examples\`, `docs\`, `editors\vscode\`).
4. Add `C:\Tools\avon\bin` to your `PATH`:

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
# avon 0.3.0 (x86_64-windows-pe32+, stage2-self-hosted)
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

WinGet 1.6 portable manifests live in [dist/winget/manifests/l/LaRoft/AVON/0.3.0/](../dist/winget/manifests/l/LaRoft/AVON/0.3.0/LaRoft.AVON.yaml):

```powershell
winget install LaRoft.AVON
```

---

## 4. VS Code Extension (`editors/vscode/`)

The portable ZIP and repository include the official `.av` VS Code extension (syntax highlighting, bracket matching, and snippets):

```powershell
Copy-Item -Recurse .\editors\vscode "$env:USERPROFILE\.vscode\extensions\laroft.avon-lang-0.3.0"
```

---

## 5. Building from Source

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler (build\bootstrap\av.exe)
powershell -ExecutionPolicy Bypass -File tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 2 self-hosted fixpoint (build\compiler\av.exe)
powershell -ExecutionPolicy Bypass -File tools\build\build_stage2.ps1

# 3. Package portable release ZIP + SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File tools\build\package_release.ps1
```
