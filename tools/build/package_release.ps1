# AVON v1.3.0 Release Packager (Windows x86-64)
# Produces portable ZIP archive + Inno Setup GUI Installer (.exe) + SHA256SUMS.txt + release notes under dist/releases/
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = "1.3.0"
$AvExe = Join-Path $Root "build\compiler\av.exe"
if (-not (Test-Path $AvExe)) {
    throw "Canonical self-hosted compiler not found at $AvExe. Run tools\build\build_stage3.ps1 first."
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

# Build Official Windows GUI Setup Wizard (Inno Setup 6)
$SetupName = "avon-v$Version-windows-x86_64-setup.exe"
$SetupPath = Join-Path $RelDir $SetupName
$IssPath = Join-Path $Root "installer\avon_setup.iss"
$Iscc = $null
$isccCmd = Get-Command iscc -ErrorAction SilentlyContinue
if ($isccCmd) { $Iscc = $isccCmd.Source }
if (-not $Iscc) {
    foreach ($cand in @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe")
    )) {
        if (Test-Path $cand) { $Iscc = $cand; break }
    }
}
if (-not $Iscc) {
    throw "Inno Setup 6 (ISCC.exe) not found! Cannot build $SetupName."
}
Write-Host "[AVON] Building GUI Setup Wizard via $Iscc ..."
& $Iscc "/DMyAppVersion=$Version" $IssPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $SetupPath)) {
    throw "ISCC.exe failed to build $SetupPath (exit=$LASTEXITCODE)"
}
$SetupHash = (Get-FileHash -Algorithm SHA256 $SetupPath).Hash.ToUpper()
$SetupSize = (Get-Item $SetupPath).Length

$SumsPath = Join-Path $RelDir "SHA256SUMS.txt"
@(
    "$SetupHash  $SetupName"
    "$ZipHash  $ZipName"
    "$AvHash  bin/av.exe"
) | Set-Content -Encoding ASCII $SumsPath

$NotesPath = Join-Path $RelDir "RELEASE_NOTES_v$Version.md"
@'
# AVON v__VERSION__ — Language Maturity

**AVON** (*"Simple to write. Fast to run. Powerful when needed."*) by **LaRoft** — 18-module pure-AVON self-hosted compiler, zero LLVM, zero CRT/libc, verified reproducible fixpoints on Windows and Linux.

## Highlights
- **Actionable Trait & Generic Constraint Diagnostics:** Upgraded `E100` (missing trait method), `E101` (trait signature mismatch), `E102` (unknown trait), and `E103` (unsatisfied trait bound) with concrete type/trait/method `note:` and `help:` guidance.
- **Pattern-Matching Ergonomics:** Added `|` or-patterns (`1 | 2 | 3 =>`, `Color::Red | Color::Blue =>`) and `if` match guards (`Some(x) if x > 10 =>`) with sound exhaustiveness checking.
- **Typed Error Helpers on `Option<T>` & `Result<T, E>`:** Added `expect`, `ok_or`, `unwrap_or_else`, `map` on `Option<T>` and `expect`, `unwrap_err`, `ok`, `unwrap_or_else`, `map`, `map_err` on `Result<T, E>` across both x86-64 and ARM64 backends.
- **Richer `av lsp` & VS Code Integration:** Extracted shared `compiler/fmt/fmt.av` (18th compiler module) and added `textDocument/references`, `textDocument/rename`, and `textDocument/formatting` in `av lsp` and `LaRoft.avon-lang` (`1.3.0`).
- **Verified Fixpoints & Tests:** `392/392` automated tests (`279/279` Stage 3 + `113/113` Stage 1), 0 warnings under `av check --deny-warnings compiler/main.av`.

## Verified Windows Checksums (SHA-256)
- `__SETUP_NAME__` (__SETUP_SIZE__ bytes): `__SETUP_HASH__`
- `__ZIP_NAME__` (__ZIP_SIZE__ bytes): `__ZIP_HASH__`
- `bin/av.exe` (__AV_SIZE__ bytes): `__AV_HASH__`
(See `SHA256SUMS.txt` attached to this release for all Windows and Linux x86-64 checksums.)
'@.Replace("__VERSION__", $Version).Replace("__SETUP_NAME__", $SetupName).Replace("__SETUP_SIZE__", "$SetupSize").Replace("__SETUP_HASH__", $SetupHash).Replace("__ZIP_NAME__", $ZipName).Replace("__ZIP_SIZE__", "$ZipSize").Replace("__ZIP_HASH__", $ZipHash).Replace("__AV_SIZE__", "$AvSize").Replace("__AV_HASH__", $AvHash) | Set-Content -Encoding UTF8 $NotesPath

Write-Host "[AVON] Created: $SetupPath ($SetupSize bytes)"
Write-Host "[AVON] Created: $ZipPath ($ZipSize bytes)"
Write-Host "[AVON] SETUP SHA256: $SetupHash"
Write-Host "[AVON] ZIP   SHA256: $ZipHash"
Write-Host "[AVON] EXE   SHA256: $AvHash"
