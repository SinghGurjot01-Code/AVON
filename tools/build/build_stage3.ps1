# Reproducible Stage 3 Modular Self-Hosting Bootstrap Build
# Chain: av1 -> av2 (Stage 2 seed) -> av3_gen1 (compiler/main.av) -> av3_gen2 -> av3_gen3 (exact SHA-256 fixpoint)
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Av1 = "$Root\build\bootstrap\av.exe"
$Av2Src = "$Root\bootstrap\stage2\av2.av"
$Av2 = "$Root\build\compiler\av2.exe"
$Av3Src = "$Root\compiler\main.av"
$Av3Gen1 = "$Root\build\compiler\av3_gen1.exe"
$Av3Gen2 = "$Root\build\compiler\av3_gen2.exe"
$Av3Gen3 = "$Root\build\compiler\av3_gen3.exe"

if (-not (Test-Path $Av1)) {
    throw "Stage 1 compiler not found: $Av1. Run tools\build\build_bootstrap.ps1 first."
}

New-Item -ItemType Directory -Force -Path "$Root\build\compiler" | Out-Null

if (-not (Test-Path $Av2)) {
    Write-Host "[AVON] Stage 2 seed: av1 -> av2.exe"
    & $Av1 build $Av2Src -o $Av2
    if ($LASTEXITCODE -ne 0) { throw "av1 -> av2 failed ($LASTEXITCODE)" }
}

Write-Host "[AVON] Stage 3a: av2.exe -> av3_gen1.exe (modular compiler/main.av)"
& $Av2 build $Av3Src -o $Av3Gen1
if ($LASTEXITCODE -ne 0) { throw "av2 -> av3_gen1 failed ($LASTEXITCODE)" }

Write-Host "[AVON] Stage 3b: av3_gen1.exe -> av3_gen2.exe"
& $Av3Gen1 build --no-cache $Av3Src -o $Av3Gen2
if ($LASTEXITCODE -ne 0) { throw "av3_gen1 -> av3_gen2 failed ($LASTEXITCODE)" }

Write-Host "[AVON] Stage 3c: av3_gen2.exe -> av3_gen3.exe (fixpoint check)"
& $Av3Gen2 build --no-cache $Av3Src -o $Av3Gen3
if ($LASTEXITCODE -ne 0) { throw "av3_gen2 -> av3_gen3 failed ($LASTEXITCODE)" }

$H1 = (Get-FileHash -Algorithm SHA256 $Av3Gen1).Hash
$H2 = (Get-FileHash -Algorithm SHA256 $Av3Gen2).Hash
$H3 = (Get-FileHash -Algorithm SHA256 $Av3Gen3).Hash

Write-Host "[AVON] av3_gen1.exe  : $((Get-Item $Av3Gen1).Length) bytes  SHA256=$H1"
Write-Host "[AVON] av3_gen2.exe  : $((Get-Item $Av3Gen2).Length) bytes  SHA256=$H2"
Write-Host "[AVON] av3_gen3.exe  : $((Get-Item $Av3Gen3).Length) bytes  SHA256=$H3"

if ($H2 -ne $H3) {
    throw "STAGE 3 SELF-HOST FIXPOINT MISMATCH: av3_gen2 ($H2) != av3_gen3 ($H3)"
}
Copy-Item -Force $Av3Gen2 "$Root\build\compiler\av.exe"
Write-Host "[AVON] Canonical modular Stage 3 compiler: $Root\build\compiler\av.exe (SHA256=$H2)"
Write-Host "[AVON] VERIFIED STAGE 3 MODULAR SELF-HOSTING FIXPOINT: SHA256(av3_gen2) == SHA256(av3_gen3)!"
