# Installing AVON (`v2.2.0`)

**Official Download Page:** https://avon.laroft.site/download  
**Host Compilers:** Native self-hosted **Windows x86-64** (`av.exe`), **Linux x86-64** (`av`), and **Linux ARM64** (`av`) — zero LLVM, zero CRT/libc.  
**Cross-Compilation Targets (all 7 built into every `av` binary):** `windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64` (built-in SHA-256 ad-hoc CodeSig), `android-arm64` (`.so`), `thumbv7m-none-eabi` (bare-metal Cortex-M3 ELF32/raw `.bin`), and `wasm32` (WebAssembly 1.0 MVP).

---

## 1. Windows GUI Setup Wizard (Recommended)

1. Download **`avon-v2.2.0-windows-x86_64-setup.exe`** from [GitHub Releases (`v2.2.0`)](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v2.2.0).
2. Verify checksum against `SHA256SUMS.txt` on the release page:
   ```powershell
   Get-FileHash -Algorithm SHA256 .\avon-v2.2.0-windows-x86_64-setup.exe
   # Expected: 2917D48E9C27E4836373FD081549E1CE99781269D9599C6E3AE7AC7B711CF711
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
# avon 2.2.0 (x86_64-windows-pe32+, stage3-modular-self-hosted)
av doctor
av target list
```

---

## 2. Windows Portable ZIP

1. Download `avon-v2.2.0-windows-x86_64.zip` and `SHA256SUMS.txt` from [GitHub Releases (`v2.2.0`)](https://github.com/SinghGurjot01-Code/AVON/releases/tag/v2.2.0).
2. Verify checksum against `SHA256SUMS.txt`:
   ```powershell
   Get-FileHash -Algorithm SHA256 .\avon-v2.2.0-windows-x86_64.zip
   # Expected: F8D7F519E11F41816A9FA9564C6C68B93F7925730C24053BFAC167E911B5FDFE
   ```
3. Extract and either run `powershell -ExecutionPolicy Bypass -File .\install.ps1` or add `<extract>\bin` to your `PATH`.

---

## 3. Linux x86-64 (Static Zero-Libc Tarball)

```bash
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v2.2.0/avon-v2.2.0-linux-x86_64.tar.gz
sha256sum avon-v2.2.0-linux-x86_64.tar.gz
# Expected: 35948169976AF67ABD4A2130DD018ADA3DCCF2DB56BD791FFD68936BCACA3A5D
mkdir -p ~/.local/avon
tar -xzf avon-v2.2.0-linux-x86_64.tar.gz -C ~/.local/avon
export PATH="$HOME/.local/avon/bin:$PATH"
av --version
# avon 2.2.0 (x86_64-linux-elf64, stage3-modular-self-hosted)
```

---

## 4. Linux ARM64 / Raspberry Pi (`aarch64` Static Zero-Libc Tarball)

```bash
curl -LO https://github.com/SinghGurjot01-Code/AVON/releases/download/v2.2.0/avon-v2.2.0-linux-arm64.tar.gz
sha256sum avon-v2.2.0-linux-arm64.tar.gz
# Expected: 864065284BCFD371855C855FB5642D2E3C84AD423908CE1898870A1157D88619
mkdir -p ~/.local/avon
tar -xzf avon-v2.2.0-linux-arm64.tar.gz -C ~/.local/avon
export PATH="$HOME/.local/avon/bin:$PATH"
av --version
# avon 2.2.0 (aarch64-linux-elf64, stage3-modular-self-hosted)
```

---

## 5. VS Code Extension (Optional)

Install the official extension from the [Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=LaRoft.avon-lang) (`LaRoft.avon-lang` `v2.2.0`):

```powershell
code --install-extension LaRoft.avon-lang
```

Includes one-click `▶` Run & Build, live `av lsp` diagnostics/warnings/hover/go-to-definition/references/rename/formatting/completion, syntax highlighting, snippets, and the bundled `AVON File Icons` theme.

---

## 6. WinGet & npm

```powershell
# Windows Package Manager (manifest under dist/winget/manifests/l/LaRoft/AVON/2.2.0/; pending upstream winget-pkgs PR)
winget install LaRoft.AVON

# Lightweight global npm wrapper (dist/npm bumped to 2.2.0; publish manually when ready)
npm install -g avon-lang
```

---

## 7. Building from Source (Full Bootstrap -> Verified Self-Hosting Fixpoint)

```powershell
# 1. Assemble Stage 1 x86-64 seed compiler (build/bootstrap/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_bootstrap.ps1

# 2. Build & verify Stage 3 modular self-hosted fixpoint (build/compiler/av.exe)
powershell -ExecutionPolicy Bypass -File .\tools\build\build_stage3.ps1

# 3. Verify strict zero-warning self-compile
.\build\compiler\av.exe check --deny-warnings compiler\main.av

# 4. Run full 428-test suite (315 Stage 3 + 113 Stage 1)
$env:AV_COMPILER = ".\build\compiler\av.exe"
python .\tools\test\run_tests.py
```
