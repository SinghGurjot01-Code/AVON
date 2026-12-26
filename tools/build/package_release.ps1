# AVON v0.8.0 Release Packager (Windows x86-64)
# Produces portable ZIP archive + SHA256SUMS.txt + release notes under dist/releases/
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = "0.8.0"
$AvExe = Join-Path $Root "build\compiler\av.exe"
if (-not (Test-Path $AvExe)) {
    throw "Canonical self-hosted compiler not found at $AvExe. Run tools\build\build_stage2.ps1 first."
}

$VerOut = & $AvExe --version
Write-Host "[AVON] Packaging: $VerOut"
$AvHash = (Get-FileHash -Algorithm SHA256 $AvExe).Hash.ToUpper()
$AvSize = (Get-Item $AvExe).Length

$RelDir = Join-Path $Root "dist\releases"
New-Item -ItemType Directory -Force -Path $RelDir | Out-Null

$StageDir = Join-Path $Root "build\_release_stage_v$Version"
if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "bin") | Out-Null

Copy-Item $AvExe (Join-Path $StageDir "bin\av.exe")
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "assets") | Out-Null
foreach ($ico in @("avon-file.ico", "avon.ico")) {
    $srcIco = Join-Path $Root "assets\$ico"
    if (Test-Path $srcIco) { Copy-Item $srcIco (Join-Path $StageDir "assets\$ico") }
}
foreach ($sc in @("install.ps1", "uninstall.ps1")) {
    $srcSc = Join-Path $Root "tools\scripts\$sc"
    if (Test-Path $srcSc) { Copy-Item $srcSc (Join-Path $StageDir $sc) }
}
Copy-Item -Recurse (Join-Path $Root "std") (Join-Path $StageDir "std")
Copy-Item -Recurse (Join-Path $Root "examples") (Join-Path $StageDir "examples")
Copy-Item -Recurse (Join-Path $Root "docs") (Join-Path $StageDir "docs")
Copy-Item -Recurse (Join-Path $Root "editors") (Join-Path $StageDir "editors")
foreach ($f in @("README.md", "CHANGELOG.md", "LICENSE", "LICENSE-MIT", "LICENSE-APACHE")) {
    Copy-Item (Join-Path $Root $f) (Join-Path $StageDir $f)
}

$ZipName = "avon-v$Version-windows-x86_64.zip"
$ZipPath = Join-Path $RelDir $ZipName
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
Compress-Archive -Path (Join-Path $StageDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal
Remove-Item -Recurse -Force $StageDir

$ZipHash = (Get-FileHash -Algorithm SHA256 $ZipPath).Hash.ToUpper()
$ZipSize = (Get-Item $ZipPath).Length

$SumsPath = Join-Path $RelDir "SHA256SUMS.txt"
@(
    "$ZipHash  $ZipName"
    "$AvHash  bin/av.exe"
) | Set-Content -Encoding ASCII $SumsPath

$NotesPath = Join-Path $RelDir "RELEASE_NOTES_v$Version.md"
@'
# AVON v__VERSION__ — Windows x86-64 & Linux x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT/libc, verified self-hosting fixpoint on both Windows and Linux.

## Highlights
- **Native Linux x86-64 Host Compiler & Linux-on-Linux Fixpoint:** Full Linux syscall parity (`_start` `argc`/`argv`/`envp` capture, `getdents64`, `fork`/`execve`/`wait4`, `0755` executable output, cross-platform `/` paths & runtime host-OS auto-detection). Ships both `avon-v__VERSION__-windows-x86_64.zip` and `avon-v__VERSION__-linux-x86_64.tar.gz`.
- **Pure-AVON Language Server (`av lsp`) & VS Code IntelliSense:** Built-in JSON-RPC 2.0 LSP server written in AVON (`compiler/lsp/lsp.av`) providing live compiler diagnostics, hover signatures, and go-to-definition, wired into `editors/vscode/extension.js` with zero external dependencies.
- **Permanent Windows/npm Installer Fix:** Both `install.ps1` and `avon-lang` npm postinstall register `HKCU:\Software\Classes\AVON.SourceFile\shell\open\command` (VS Code / Notepad fallback) so double-clicking `.av` files preserves the AVON File Explorer icon, and `npm install -g avon-lang` now supports both Windows & Linux x86-64 and auto-installs the VS Code extension.

## Verified Windows Checksums (SHA-256)
- `__ZIP_NAME__` (__ZIP_SIZE__ bytes): `__ZIP_HASH__`
- `bin/av.exe` (__AV_SIZE__ bytes): `__AV_HASH__`
(See `SHA256SUMS.txt` attached to this release for both Windows and Linux x86-64 checksums.)
'@.Replace("__VERSION__", $Version).Replace("__ZIP_NAME__", $ZipName).Replace("__ZIP_SIZE__", "$ZipSize").Replace("__ZIP_HASH__", $ZipHash).Replace("__AV_SIZE__", "$AvSize").Replace("__AV_HASH__", $AvHash) | Set-Content -Encoding UTF8 $NotesPath

Write-Host "[AVON] Created: $ZipPath ($ZipSize bytes)"
Write-Host "[AVON] ZIP SHA256: $ZipHash"
Write-Host "[AVON] EXE SHA256: $AvHash"
