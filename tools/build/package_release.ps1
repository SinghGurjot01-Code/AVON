# AVON v0.3.0 Release Packager (Windows x86-64)
# Produces portable ZIP archive + SHA256SUMS.txt + release notes under dist/releases/
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = "0.3.0"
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
@"
# AVON v$Version — Windows x86-64 Release

**Self-hosted native compiled programming language by LaRoft** — zero LLVM, zero CRT, `kernel32.dll` only.

## Highlights
- **`impl` Methods & Associated Functions:** `impl Type { pub fn new(...) -> Self; pub fn get(&self); pub fn inc(&mut self); pub fn into_val(self) }` with auto-deref, borrow/mutability/move checking, and cross-module visibility.
- **User-Defined Generics:** `struct Pair<A, B>`, `enum Either<L, R>`, `fn id<T>`, `impl<T> Stack<T>` via compile-time monomorphization, turbofish (`::<T>`), expected-type inference, and automatic generic function type-argument inference.
- **Standard Library Upgrades:** `std.io` (`print_str`, `eprint`, `eprintln`, `read_line`), `std.env` (`args`, `var`, `current_dir`), `std.time` (`now_ms`, `sleep_ms`, `elapsed_ms`), and `std.collections` (`impl` methods on `IntMap`/`StrMap`/`IntSet`/`StrSet` + generic `Stack<T>`).
- **VS Code Extension:** Official `.av` TextMate grammar, language config, and snippets bundled under `editors/vscode/`.
- **Borrowing, RAII & Toolchain:** Full v0.2.0 borrowing/lifetimes, RAII auto-drop, `Box<T>`, `Vec<T>`, `av fmt`, `av new`, `av build --release`, `av run`, `av check`, `av test`, `av clean`.

## Verified Checksums (SHA-256)
- ``$ZipName`` ($ZipSize bytes): ``$ZipHash``
- ``bin/av.exe`` ($AvSize bytes): ``$AvHash``
"@ | Set-Content -Encoding UTF8 $NotesPath

Write-Host "[AVON] Created: $ZipPath ($ZipSize bytes)"
Write-Host "[AVON] ZIP SHA256: $ZipHash"
Write-Host "[AVON] EXE SHA256: $AvHash"
