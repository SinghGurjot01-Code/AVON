# AVON v0.6.0 Release Packager (Windows x86-64)
# Produces portable ZIP archive + SHA256SUMS.txt + release notes under dist/releases/
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = "0.6.0"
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
# AVON v__VERSION__ — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **`unsafe` Blocks, `unsafe fn` & Raw Pointers (`*const T` / `*mut T`):** Explicit unsafe boundaries (`E110`), raw pointer `as` casts, `is_null()`, `add(n)`/`sub(n)`, `Box.into_raw()`, and cross-platform `__mem_free` (`VirtualFree` / Linux `sys_munmap`).
- **Pure-AVON `std.memory` & `std.process`:** `Arena` bump allocator (`new`, `alloc_bytes`, `alloc_i64`, `alloc_str`, `reset`, `destroy`), generic `Rc<T>` reference-counted smart pointer (`new`, `clone`, `strong_count`, `as_ptr`, `get`, `release`), `std.process` (`run_command`, `exit`), and `std.fs::read_dir`.
- **Traits, Generics, `const`, `type` Aliases & `f"..."` Strings:** Full `trait` / `impl Trait for Type` / `<T: A + B>` bounds, compile-time `const`, `type` aliases, and native `f"..."` interpolation.
- **Modular Stage 3 Self-Hosted Compiler (`compiler/*.av`) & Live-Verified Linux ELF64:** 11 pure-AVON modules with verified 3-gen SHA-256 fixpoint, Windows PE32+ & static zero-libc Linux ELF64 (`--target linux-x64`) live-verified on Ubuntu Linux in CI.

## Verified Checksums (SHA-256)
- `__ZIP_NAME__` (__ZIP_SIZE__ bytes): `__ZIP_HASH__`
- `bin/av.exe` (__AV_SIZE__ bytes): `__AV_HASH__`
'@.Replace("__VERSION__", $Version).Replace("__ZIP_NAME__", $ZipName).Replace("__ZIP_SIZE__", "$ZipSize").Replace("__ZIP_HASH__", $ZipHash).Replace("__AV_SIZE__", "$AvSize").Replace("__AV_HASH__", $AvHash) | Set-Content -Encoding UTF8 $NotesPath

Write-Host "[AVON] Created: $ZipPath ($ZipSize bytes)"
Write-Host "[AVON] ZIP SHA256: $ZipHash"
Write-Host "[AVON] EXE SHA256: $AvHash"
