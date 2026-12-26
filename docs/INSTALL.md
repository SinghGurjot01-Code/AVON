# Installing AVON (`v1.0.0`)

**Host Compilers:** Native self-hosted **Windows x86-64** (`av.exe`) and **Linux x86-64** (`av`) — zero LLVM, zero CRT/libc.
**Cross-Compilation Targets (built into every `av` binary):** `windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64` (built-in SHA-256 ad-hoc CodeSig), and `android-arm64` (`.so`).

---

## 1. Windows GUI Setup Wizard (Recommended)

1. Download **`avon-v1.0.0-windows-x86_64-setup.exe`** from [GitHub Releases](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.0.0).
2. Double-click to launch the modern setup wizard (no administrator privileges required by default):
   - Choose install directory (default: `%LOCALAPPDATA%\Programs\AVON`)
   - Add `av.exe` to `PATH`
   - Register `.av` File Explorer icon, double-click editor (VS Code / Notepad), and `"Run with AVON"` right-click context menu
   - Auto-install the official VS Code extension (`av lsp` live diagnostics, hover, go-to-definition, completion, syntax highlighting)
   - Full Windows Add/Remove Programs uninstaller
3. Open a new terminal and verify:

```powershell
av --version
# avon 1.0.0 (x86_64-windows-pe32+, stage3-modular-self-hosted)
```

---

## 2. Windows Portable ZIP

1. Download `avon-v1.0.0-windows-x86_64.zip` and `SHA256SUMS.txt` from [GitHub Releases](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.0.0).
2. Verify checksum: `Get-FileHash -Algorithm SHA256 .\avon-v1.0.0-windows-x86_64.zip`
3. Extract and either run `powershell -ExecutionPolicy Bypass -File .\install.ps1` or add `<extract>\bin` to your `PATH`.

---

## 3. Linux x86-64 (Static Zero-Libc Tarball)

```bash
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v1.0.0/avon-v1.0.0-linux-x86_64.tar.gz
mkdir -p ~/.local/avon
tar -xzf avon-v1.0.0-linux-x86_64.tar.gz -C ~/.local/avon
export PATH="$HOME/.local/avon/bin:$PATH"
av --version
# avon 1.0.0 (x86_64-linux-elf64, stage3-modular-self-hosted)
```

---

## 4. WinGet & npm

```powershell
# Windows Package Manager (manifest under dist/winget/manifests/l/LaRoft/AVON/1.0.0/)
winget install LaRoft.AVON

# Global npm wrapper (Windows x64 & Linux x64, SHA-256 verified)
npm install -g avon-lang
```

---

## 5. Building from Source (Full Bootstrap -> Verified Self-Hosting Fixpoint)

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler (build/bootstrap/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 3 modular self-hosted fixpoint (build/compiler/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_stage3.ps1

# 3. Verify pure-AVON 2-stage fixpoint (zero Python/PowerShell)
.\build\compiler\av.exe run tools/build/selfhost.av

# 4. Run full 380-test suite (267 Stage 3 + 113 Stage 1)
$env:AV_COMPILER = ".\build\compiler\av.exe"
python .\tools\test\run_tests.py
```
