# AVON Global Installer for Windows (Per-User, No Admin Required)
# Installs AVON into %LOCALAPPDATA%\Programs\AVON (C: drive by default),
# adds `av` to User PATH, registers the Windows File Explorer `.av` file icon,
# and installs the VS Code AVON language extension if VS Code is present.

param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA "Programs\AVON"),
    [switch]$NoPath,
    [switch]$NoFileAssoc,
    [switch]$InstallVSCode,
    [switch]$NoVSCode
)

$ErrorActionPreference = "Stop"

# Locate source root (works both from an extracted portable ZIP and from a repo checkout)
$ScriptDir = $PSScriptRoot
if (Test-Path (Join-Path $ScriptDir "bin\av.exe")) {
    $SrcRoot = $ScriptDir
    $SrcExe = Join-Path $SrcRoot "bin\av.exe"
} elseif (Test-Path (Join-Path $ScriptDir "..\..\build\compiler\av.exe")) {
    $SrcRoot = (Resolve-Path (Join-Path $ScriptDir "..\..")).Path
    $SrcExe = Join-Path $SrcRoot "build\compiler\av.exe"
} else {
    throw "Could not find av.exe. Run tools\build\build_stage3.ps1 first or run install.ps1 from an extracted AVON release ZIP."
}

$VerText = (& $SrcExe --version).Trim()
$Version = "1.4.0"
if ($VerText -match 'avon\s+(\d+\.\d+\.\d+)') {
    $Version = $Matches[1]
}

Write-Host "[AVON] Installing $VerText"
Write-Host "[AVON] Target directory: $InstallDir"

# 1. Copy compiler, stdlib, assets, docs, examples, editors, uninstall script
New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "bin") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "assets") | Out-Null

Copy-Item -Force $SrcExe (Join-Path $InstallDir "bin\av.exe")

foreach ($dir in @("std", "examples", "docs", "editors")) {
    $srcD = Join-Path $SrcRoot $dir
    if (Test-Path $srcD) {
        $dstD = Join-Path $InstallDir $dir
        if (Test-Path $dstD) { Remove-Item -Recurse -Force $dstD }
        Copy-Item -Recurse -Force $srcD $dstD
    }
}

foreach ($ico in @("avon-file.ico", "avon.ico")) {
    $srcIco = Join-Path $SrcRoot "assets\$ico"
    if (Test-Path $srcIco) {
        Copy-Item -Force $srcIco (Join-Path $InstallDir "assets\$ico")
    }
}

foreach ($f in @("README.md", "CHANGELOG.md", "LICENSE", "LICENSE-MIT", "LICENSE-APACHE")) {
    $srcF = Join-Path $SrcRoot $f
    if (Test-Path $srcF) {
        Copy-Item -Force $srcF (Join-Path $InstallDir $f)
    }
}

$UninstSrc = Join-Path $ScriptDir "uninstall.ps1"
if (Test-Path $UninstSrc) {
    Copy-Item -Force $UninstSrc (Join-Path $InstallDir "uninstall.ps1")
}

# 2. Add <InstallDir>\bin to persistent User PATH
$BinDir = Join-Path $InstallDir "bin"
if (-not $NoPath) {
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($null -eq $userPath) { $userPath = "" }
    $entries = @($userPath -split ';' | Where-Object { $_.Trim() -ne "" })
    $already = $false
    foreach ($e in $entries) {
        if ($e.TrimEnd('\').ToLowerInvariant() -eq $BinDir.TrimEnd('\').ToLowerInvariant()) {
            $already = $true
            break
        }
    }
    if (-not $already) {
        $newPath = if ($entries.Count -gt 0) { ($entries + $BinDir) -join ';' } else { $BinDir }
        [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        Write-Host "[AVON] Added to User PATH: $BinDir"
    } else {
        Write-Host "[AVON] Already in User PATH: $BinDir"
    }
    if ($env:Path -notlike "*$BinDir*") {
        $env:Path = "$env:Path;$BinDir"
    }
}

# 3. Register `.av` Windows File Explorer icon & file type (HKCU — no admin required)
$FileIco = Join-Path $InstallDir "assets\avon-file.ico"
if (-not $NoFileAssoc -and (Test-Path $FileIco)) {
    $extKey = "HKCU:\Software\Classes\.av"
    $progKey = "HKCU:\Software\Classes\AVON.SourceFile"
    $icoKey = "$progKey\DefaultIcon"

    New-Item -Path $extKey -Force | Out-Null
    Set-ItemProperty -Path $extKey -Name "(Default)" -Value "AVON.SourceFile"
    Set-ItemProperty -Path $extKey -Name "Content Type" -Value "text/plain"
    Set-ItemProperty -Path $extKey -Name "PerceivedType" -Value "text"

    New-Item -Path $progKey -Force | Out-Null
    Set-ItemProperty -Path $progKey -Name "(Default)" -Value "AVON Source File"

    New-Item -Path $icoKey -Force | Out-Null
    Set-ItemProperty -Path $icoKey -Name "(Default)" -Value "`"$FileIco`",0"

    # Register default double-click "open" handler (VS Code if installed, else Notepad)
    # so Windows never prompts "How do you want to open this file?" and wipes out the .av icon.
    $openExe = $null
    $codeCandidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Microsoft VS Code\Code.exe"),
        (Join-Path $env:ProgramFiles "Microsoft VS Code\Code.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Microsoft VS Code\Code.exe")
    )
    foreach ($cand in $codeCandidates) {
        if ($cand -and (Test-Path $cand)) {
            $openExe = $cand
            break
        }
    }
    if (-not $openExe) {
        $codeCmd = Get-Command code -ErrorAction SilentlyContinue
        if ($codeCmd -and $codeCmd.Source) {
            $maybeCode = Join-Path (Split-Path (Split-Path $codeCmd.Source -Parent) -Parent) "Code.exe"
            if (Test-Path $maybeCode) { $openExe = $maybeCode }
        }
    }
    $openCommand = if ($openExe) { "`"$openExe`" `"%1`"" } else { "notepad.exe `"%1`"" }
    New-Item -Path "$progKey\shell" -Force | Out-Null
    Set-ItemProperty -Path "$progKey\shell" -Name "(Default)" -Value "open"
    New-Item -Path "$progKey\shell\open\command" -Force | Out-Null
    Set-ItemProperty -Path "$progKey\shell\open\command" -Name "(Default)" -Value $openCommand

    # Right-click context menu action: "Run with AVON"
    $runCmdKey = "$progKey\shell\RunWithAVON\command"
    New-Item -Path "$progKey\shell\RunWithAVON" -Force | Out-Null
    Set-ItemProperty -Path "$progKey\shell\RunWithAVON" -Name "(Default)" -Value "Run with AVON"
    Set-ItemProperty -Path "$progKey\shell\RunWithAVON" -Name "Icon" -Value "`"$FileIco`",0"
    New-Item -Path $runCmdKey -Force | Out-Null
    Set-ItemProperty -Path $runCmdKey -Name "(Default)" -Value "cmd.exe /k `"`"$BinDir\av.exe`" run `"%1`"`""

    # Notify Windows Shell to refresh File Explorer icons immediately
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AvonShellNotify {
    [DllImport("shell32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
"@ -ErrorAction SilentlyContinue
    [AvonShellNotify]::SHChangeNotify(0x08000000, 0x0000, [IntPtr]::Zero, [IntPtr]::Zero)
    Write-Host "[AVON] Registered .av Windows File Explorer icon: $FileIco"
}

# 4. Optional VS Code extension installation (opt-in via -InstallVSCode; never overwrites existing installs)
if ($InstallVSCode -and -not $NoVSCode) {
    $codeCli = $null
    foreach ($cand in @(
        (Join-Path $env:LOCALAPPDATA "Programs\Microsoft VS Code\bin\code.cmd"),
        (Join-Path $env:ProgramFiles "Microsoft VS Code\bin\code.cmd"),
        "code.cmd",
        "code"
    )) {
        if ($cand -and (Get-Command $cand -ErrorAction SilentlyContinue)) {
            $codeCli = $cand
            break
        }
    }
    if (-not $codeCli) {
        Write-Host "[AVON] VS Code CLI not found; skipping extension install. Install later with: code --install-extension LaRoft.avon-lang"
    } else {
        $installed = & $codeCli --list-extensions 2>$null
        if ($installed -and ($installed -match '(?i)^laroft\.avon-lang$')) {
            Write-Host "[AVON] VS Code extension LaRoft.avon-lang is already installed; leaving existing install untouched."
        } else {
            $vsix = Get-ChildItem -Path (Join-Path $InstallDir "editors\vscode") -Filter "*.vsix" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
            if ($vsix) {
                & $codeCli --install-extension $vsix
                Write-Host "[AVON] Installed VS Code extension from VSIX: $vsix"
            } else {
                & $codeCli --install-extension LaRoft.avon-lang
                Write-Host "[AVON] Installed VS Code extension from Marketplace: LaRoft.avon-lang"
            }
        }
    }
}

Write-Host ""
Write-Host "[AVON] Global installation complete!"
Write-Host "  Compiler : $BinDir\av.exe"
Write-Host "  Verify   : open a new terminal and run 'av --version'"
Write-Host "  VS Code  : optional — run 'code --install-extension LaRoft.avon-lang'"
Write-Host "  Uninstall: powershell -ExecutionPolicy Bypass -File `"$InstallDir\uninstall.ps1`""
