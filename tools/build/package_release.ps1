# AVON Release Packager (Windows x86-64)
# Produces portable ZIP archive + Inno Setup GUI Installer (.exe) + SHA256SUMS.txt + release notes under dist/releases/
param(
    [string]$Version = "2.5.0"
)
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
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
if ($Version -like "2.5.0*") {
    @'
# AVON v__VERSION__ — Scale, Packed C ABI, Conditional Compilation, Fast I/O & Agentic CLI/MCP

**AVON** (*"Simple to write. Fast to run. Powerful when needed."*) by **LaRoft** — 22-module pure-AVON Stage 3 self-hosted compiler, zero LLVM, zero CRT/libc, verified uncached byte-for-byte SHA-256 fixpoints (`--no-cache`) on Windows x86-64, Linux x86-64, and Linux ARM64.

## Highlights
- **Compiler Scale & Caching:** O(1) FNV-1a hash tables across compiler lookups and `.av-cache/` SHA-256 incremental caching (`--no-cache` to bypass). Solo 11,285-line (`20` modules, `461` fns) benchmark: cold `av build --release` `780.32 -> 636.08 ms` (`1.23x` faster), warm `av check` `19.57 ms` (`3.41 MB` RSS), warm `av build --release` `22.90 ms` (`4.65 MB` RSS).
- **True C ABI Struct Layout (`#[repr(C)]`):** Natural alignment, field offsets, padding, and tail rounding for sub-64-bit scalars (`i8`/`i16`/`i32`/`u8`/`u16`/`u32`/`f32`/`bool`) and nested structs (`c_abi_parity.py --strict-sub64`: `18/18` match, `0` diffs vs Clang 21.1.0).
- **Conditional Compilation (`#[cfg(...)]`):** Target-aware `target_os`, `target_arch`, `freestanding`, `unix`, `not(...)`, `all(...)`, and `any(...)` across top-level `import`, `const`, `type`, `struct`, `enum`, `trait`, `impl`, `fn`, `unsafe fn`, `extern "C"` blocks, stacked `#[cfg(...)]` + `#[repr(C)]`, and `impl` methods.
- **High-Throughput I/O (`std.fs` & `std.io`):** Added `Mmap`, `BufReader`, and `BufWriter` (50 MiB benchmark checksum parity: `BufWriter 64 KiB` `1,600.0 MB/s`, `__mem_copy` `7,672.6 MB/s`, `Mmap` scan `587.2 MB/s`).
- **AArch64 Parity & Fixes:** Implemented AArch64 `IR_TO_STR` (`op == 52`) for `f"{...}"` string interpolation on ARM64, fixed 4-byte copy tail, `__mem_copy` 1-byte tail, 4 KiB stack-probe branch target, and Linux ARM64 `__mmap_file` `struct stat` overlap.
- **Agentic Tooling & MCP:** Added `av inspect --json` / `--unsafe`, `av guide <topic> --json`, `av test --json`, `av doctor --json`, diagnostic `"hint"` fields, and native stdio JSON-RPC 2.0 `av mcp` server (6 tools), plus `skills/avon/SKILL.md`.
- **Verification:** Uncached `gen2 == gen3` fixpoints across Windows, Linux x64, and Linux ARM64; `av check --deny-warnings compiler/main.av` (`0` errors, `0` warnings); `436/436` combined automated tests (`323/323` Stage 3 + `113/113` Stage 1); `1,000/1,000` diff-fuzz iterations (`wasm_ok=847`, `0` mismatches/crashes); live `ubuntu-24.04-arm` & `macos-15` CI.

> **Note:** npm (`avon-lang`) and VS Code Marketplace (`LaRoft.avon-lang`) remain held at `2.3.0` until after `v2.5.0`.

## Verified Windows Checksums (SHA-256)
- `__SETUP_NAME__` (__SETUP_SIZE__ bytes): `__SETUP_HASH__`
- `__ZIP_NAME__` (__ZIP_SIZE__ bytes): `__ZIP_HASH__`
- `bin/av.exe` (__AV_SIZE__ bytes): `__AV_HASH__`
(See `SHA256SUMS.txt` attached to this release for all Windows, Linux x86-64, and Linux ARM64 checksums.)
'@.Replace("__VERSION__", $Version).Replace("__SETUP_NAME__", $SetupName).Replace("__SETUP_SIZE__", "$SetupSize").Replace("__SETUP_HASH__", $SetupHash).Replace("__ZIP_NAME__", $ZipName).Replace("__ZIP_SIZE__", "$ZipSize").Replace("__ZIP_HASH__", $ZipHash).Replace("__AV_SIZE__", "$AvSize").Replace("__AV_HASH__", $AvHash) | Set-Content -Encoding UTF8 $NotesPath
} else {
    @'
# AVON v__VERSION__ — Cross-Platform Foundation

**AVON** (*"Simple to write. Fast to run. Powerful when needed."*) by **LaRoft** — 22-module pure-AVON self-hosted compiler, zero LLVM, zero CRT/libc, verified reproducible fixpoints on Windows and Linux.

## Verified Windows Checksums (SHA-256)
- `__SETUP_NAME__` (__SETUP_SIZE__ bytes): `__SETUP_HASH__`
- `__ZIP_NAME__` (__ZIP_SIZE__ bytes): `__ZIP_HASH__`
- `bin/av.exe` (__AV_SIZE__ bytes): `__AV_HASH__`
(See `SHA256SUMS.txt` attached to this release for all Windows, Linux x86-64, and Linux ARM64 checksums.)
'@.Replace("__VERSION__", $Version).Replace("__SETUP_NAME__", $SetupName).Replace("__SETUP_SIZE__", "$SetupSize").Replace("__SETUP_HASH__", $SetupHash).Replace("__ZIP_NAME__", $ZipName).Replace("__ZIP_SIZE__", "$ZipSize").Replace("__ZIP_HASH__", $ZipHash).Replace("__AV_SIZE__", "$AvSize").Replace("__AV_HASH__", $AvHash) | Set-Content -Encoding UTF8 $NotesPath
}

Write-Host "[AVON] Created: $SetupPath ($SetupSize bytes)"
Write-Host "[AVON] Created: $ZipPath ($ZipSize bytes)"
Write-Host "[AVON] SETUP SHA256: $SetupHash"
Write-Host "[AVON] ZIP   SHA256: $ZipHash"
Write-Host "[AVON] EXE   SHA256: $AvHash"
