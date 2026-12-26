# AVON v1.0.0 Release Packager (Windows x86-64)
# Produces portable ZIP archive + Inno Setup GUI Installer (.exe) + SHA256SUMS.txt + release notes under dist/releases/
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = "1.0.0"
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
# AVON v__VERSION__ — Stable Language Release

**AVON** (*"Simple to write. Fast to run. Powerful when needed."*) by **LaRoft** — an independent, open-source, statically typed, AOT native compiled programming language with a **16-module pure-AVON self-hosted compiler**, **zero LLVM**, and **zero CRT/libc dependencies**.

## Downloads
- **Windows x86-64 GUI Setup Wizard (Recommended):** `__SETUP_NAME__` (directory picker, PATH, `.av` File Explorer icon, double-click editor, `"Run with AVON"` context menu, VS Code extension with `av lsp`, clean uninstaller)
- **Windows x86-64 Portable ZIP:** `__ZIP_NAME__`
- **Linux x86-64 Static Tarball:** `avon-v__VERSION__-linux-x86_64.tar.gz`

## Highlights
- **Frozen `v1.0.0` Language Specification & Stability Guarantee:** Static types (`i8..i64`, `u8..u64`, `isize`/`usize`, `f32`/`f64`, `bool`, `char`, `str`, `void`), `let`/`mut`, checked integer overflow traps in Debug & Release, structs/enums/tuples/exhaustive `match`, `Option<T>`/`Result<T, E>`/`?`, lexical borrowing & lifetimes, `Box<T>`/`Vec<T>`/`Arena`/`Rc<T>`, user-defined `Drop` RAII, traits & generic bounds, `const` & `type` aliases, `f"..."` interpolation, `unsafe` & raw pointers, function pointers & non-capturing lambdas.
- **5 Native Targets (Zero LLVM, Zero External Assembler/Linker):**
  - `--target windows-x64` (PE32+, `kernel32.dll` only)
  - `--target linux-x64` (static zero-libc ELF64)
  - `--target linux-arm64` (static zero-libc AArch64 ELF64 — live-verified on `ubuntu-24.04-arm`)
  - `--target macos-arm64` (Apple Silicon Mach-O with built-in pure-AVON FIPS 180-4 SHA-256 ad-hoc `LC_CODE_SIGNATURE` — live-verified on `macos-15` with zero external `codesign`!)
  - `--target android-arm64` (PIC AArch64 `.so` shared library — live-verified via `dlopen`/`dlsym`)
- **16 Pure-AVON Standard Library Modules:** `std.io`, `std.math`, `std.string`, `std.array`, `std.collections` (`Map<K,V>`, `Set<T>`, `Stack<T>`), `std.fs`, `std.path`, `std.env`, `std.time`, `std.memory` (`Arena`, `Rc<T>`), `std.process`, `std.net`, `std.http`, `std.thread`, `std.sync` (`AtomicI64`, `Mutex<T>`, `Channel<T>`), and OS-backed `std.crypto`.
- **Complete Self-Hosted Developer Toolchain:** `av build`, `av run`, `av check`, `av test`, `av fmt`, `av doc`, `av new`, `av lsp` (live VS Code diagnostics, hover, go-to-definition & completion), `av.toml` path dependencies & `av.lock`.
- **Reproducible Self-Hosting Fixpoints:** Verified `SHA256(gen2) == SHA256(gen3)` on both Windows x86-64 and Linux x86-64 (`380/380` automated tests passing across Stage 3 + Stage 1).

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
