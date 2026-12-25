# Reproducible Stage 2 Self-Hosting Bootstrap Build (av1 -> av2 -> av2_gen2 -> av2_gen3)
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Av1 = "$Root\build\bootstrap\av.exe"
$Av2Src = "$Root\bootstrap\stage2\av2.av"
$Av2 = "$Root\build\compiler\av2.exe"
$Av2Gen2 = "$Root\build\compiler\av2_gen2.exe"
$Av2Gen3 = "$Root\build\compiler\av2_gen3.exe"

if (-not (Test-Path $Av1)) {
    throw "Stage 1 compiler not found: $Av1. Run build_bootstrap.ps1 first."
}

New-Item -ItemType Directory -Force -Path "$Root\build\compiler" | Out-Null

Write-Host "[AVON] Stage 2a: av1 -> av2.exe"
& $Av1 build $Av2Src -o $Av2
if ($LASTEXITCODE -ne 0) { throw "av1 -> av2 failed ($LASTEXITCODE)" }

Write-Host "[AVON] Stage 2b: av2.exe -> av2_gen2.exe"
& $Av2 build $Av2Src -o $Av2Gen2
if ($LASTEXITCODE -ne 0) { throw "av2 -> av2_gen2 failed ($LASTEXITCODE)" }

Write-Host "[AVON] Stage 2c: av2_gen2.exe -> av2_gen3.exe (fixpoint check)"
& $Av2Gen2 build $Av2Src -o $Av2Gen3
if ($LASTEXITCODE -ne 0) { throw "av2_gen2 -> av2_gen3 failed ($LASTEXITCODE)" }

$H1 = (Get-FileHash -Algorithm SHA256 $Av2).Hash
$H2 = (Get-FileHash -Algorithm SHA256 $Av2Gen2).Hash
$H3 = (Get-FileHash -Algorithm SHA256 $Av2Gen3).Hash

Write-Host "[AVON] av2.exe       : $((Get-Item $Av2).Length) bytes  SHA256=$H1"
Write-Host "[AVON] av2_gen2.exe  : $((Get-Item $Av2Gen2).Length) bytes  SHA256=$H2"
Write-Host "[AVON] av2_gen3.exe  : $((Get-Item $Av2Gen3).Length) bytes  SHA256=$H3"

if ($H2 -ne $H3) {
    throw "SELF-HOST FIXPOINT MISMATCH: av2_gen2 ($H2) != av2_gen3 ($H3)"
}
Copy-Item -Force $Av2Gen2 "$Root\build\compiler\av.exe"
Write-Host "[AVON] Canonical self-hosted compiler: $Root\build\compiler\av.exe (SHA256=$H2)"
Write-Host "[AVON] VERIFIED SELF-HOSTING FIXPOINT: SHA256(av2_gen2) == SHA256(av2_gen3)!"
