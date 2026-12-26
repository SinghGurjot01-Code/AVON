# Installing AVON (`v1.1.0`)

**Official Download Page:** https://avon.laroft.site/download  
**Host Compilers:** Native self-hosted **Windows x86-64** (`av.exe`) and **Linux x86-64** (`av`) — zero LLVM, zero CRT/libc.  
**Cross-Compilation Targets (built into every `av` binary):** `windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64` (built-in SHA-256 ad-hoc CodeSig), and `android-arm64` (`.so`).

---

## 1. Windows GUI Setup Wizard (Recommended)

1. Download **`avon-v1.1.0-windows-x86_64-setup.exe`** from [GitHub Releases (`v1.1.0`)](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.1.0).
2. Verify checksum (optional, recommended):
   ```powershell
   Get-FileHash -Algorithm SHA256 .\avon-v1.1.0-windows-x86_64-setup.exe
   # Expected: 7539577279B35A572AC0CBBEFAA1156E5AA0ECC9991751DE02C98DA3F75BD6DA
   ```
3. Double-click to launch the setup wizard (no administrator privileges required by default):
   - Choose install directory (default: `%LOCALAPPDATA%\Programs\AVON`)
   - Add `av.exe` to `PATH`
   - Register `.av` File Explorer icon, double-click editor (VS Code / Notepad), and `"Run with AVON"` right-click context menu
   - Optionally install the official VS Code extension (`LaRoft.avon-lang`) via VS Code's CLI if VS Code is installed
   - Full Windows Add/Remove Programs uninstaller
4. Open a new terminal and verify:

```powershell
av --version
# avon 1.1.0 (x86_64-windows-pe32+, stage3-modular-self-hosted)
```

---

## 2. Windows Portable ZIP

1. Download `avon-v1.1.0-windows-x86_64.zip` and `SHA256SUMS.txt` from [GitHub Releases (`v1.1.0`)](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v1.1.0).
2. Verify checksum:
   ```powershell
   Get-FileHash -Algorithm SHA256 .\avon-v1.1.0-windows-x86_64.zip
   # Expected: C30BF4CE4A8B3C4FAE17ED8BF9197953DF24BE86C9E28E58D1B4E4D020C7772B
   ```
3. Extract and either run `powershell -ExecutionPolicy Bypass -File .\install.ps1` or add `<extract>\bin` to your `PATH`.

---

## 3. Linux x86-64 (Static Zero-Libc Tarball)

```bash
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v1.1.0/avon-v1.1.0-linux-x86_64.tar.gz
sha256sum avon-v1.1.0-linux-x86_64.tar.gz
# Expected: 18D20C843CDE81CBCA8EC896753EF3F1FA03B60F8380C4FD0CDFD50982B0C4D5
mkdir -p ~/.local/avon
tar -xzf avon-v1.1.0-linux-x86_64.tar.gz -C ~/.local/avon
export PATH="$HOME/.local/avon/bin:$PATH"
av --version
# avon 1.1.0 (x86_64-linux-elf64, stage3-modular-self-hosted)
```

---

## 4. VS Code Extension (Optional)

Install the official extension from the [Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=LaRoft.avon-lang) (`LaRoft.avon-lang`):

```powershell
code --install-extension LaRoft.avon-lang
```

Includes one-click `▶` Run & Build, live `av lsp` diagnostics/hover/go-to-definition/completion, syntax highlighting, snippets, and the bundled `AVON File Icons` theme.

---

## 5. WinGet & npm

```powershell
# Windows Package Manager (manifest under dist/winget/manifests/l/LaRoft/AVON/1.1.0/; pending upstream winget-pkgs PR)
winget install LaRoft.AVON

# Lightweight global npm wrapper (Windows x64 & Linux x64, SHA-256 verified)
npm install -g avon-lang
```

---

## 6. Building from Source (Full Bootstrap -> Verified Self-Hosting Fixpoint)

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler (build/bootstrap/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 3 modular self-hosted fixpoint (build/compiler/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_stage3.ps1

# 3. Verify pure-AVON 2-stage fixpoint (zero Python/PowerShell)
.\build\compiler\av.exe run tools/build/selfhost.av

# 4. Run full 382-test suite (269 Stage 3 + 113 Stage 1)
$env:AV_COMPILER = ".\build\compiler\av.exe"
python .\tools\test\run_tests.py
```
