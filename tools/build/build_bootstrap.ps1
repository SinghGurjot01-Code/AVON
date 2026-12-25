$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$AsmTool = Join-Path $Root "bootstrap\stage0\asm64.py"
$EntryAsm = Join-Path $Root "bootstrap\assembly\av_stage1.asm"
$OutExe = Join-Path $Root "build\bootstrap\av.exe"
$OutLst = Join-Path $Root "build\bootstrap\av_stage1.lst"

Write-Host "[AVON] Assembling Stage 1 x86-64 compiler..."
& python $AsmTool $EntryAsm -o $OutExe --lst $OutLst
if ($LASTEXITCODE -ne 0) {
    throw "Stage 1 assembly failed with exit code $LASTEXITCODE"
}

$hash = (Get-FileHash -Path $OutExe -Algorithm SHA256).Hash
$size = (Get-Item -Path $OutExe).Length
Write-Host "[AVON] Built: $OutExe ($size bytes)"
Write-Host "[AVON] SHA256: $hash"
Write-Host "[AVON] Listing: $OutLst"
