# AVON Uninstaller for Windows (Per-User)
# Removes AVON install directory, User PATH entry, Windows `.av` file icon association,
# and sideloaded VS Code AVON extension.

param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA "Programs\AVON")
)

$ErrorActionPreference = "Stop"

# 1. Remove from User PATH
$BinDir = Join-Path $InstallDir "bin"
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($null -ne $userPath -and $userPath -ne "") {
    $filtered = @($userPath -split ';' | Where-Object {
        $_.Trim() -ne "" -and ($_.TrimEnd('\').ToLowerInvariant() -ne $BinDir.TrimEnd('\').ToLowerInvariant())
    })
    [Environment]::SetEnvironmentVariable("Path", ($filtered -join ';'), "User")
    Write-Host "[AVON] Removed from User PATH: $BinDir"
}

# 2. Remove `.av` Windows File Explorer association & icon
foreach ($k in @("HKCU:\Software\Classes\.av", "HKCU:\Software\Classes\AVON.SourceFile")) {
    if (Test-Path $k) {
        Remove-Item -Recurse -Force $k
        Write-Host "[AVON] Removed registry key: $k"
    }
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AvonShellNotifyUninst {
    [DllImport("shell32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
"@ -ErrorAction SilentlyContinue
[AvonShellNotifyUninst]::SHChangeNotify(0x08000000, 0x0000, [IntPtr]::Zero, [IntPtr]::Zero)

# 3. Remove sideloaded VS Code extension
$extRoot = Join-Path $env:USERPROFILE ".vscode\extensions"
if (Test-Path $extRoot) {
    Get-ChildItem -Path $extRoot -Directory -Filter "laroft.avon-lang-*" -ErrorAction SilentlyContinue | ForEach-Object {
        Remove-Item -Recurse -Force $_.FullName
        Write-Host "[AVON] Removed VS Code extension: $($_.FullName)"
    }
}

# 4. Remove installation directory (if not running from inside it, delete directly; otherwise schedule cleanup)
if (Test-Path $InstallDir) {
    $selfPath = $MyInvocation.MyCommand.Path
    if ($selfPath -and $selfPath.ToLowerInvariant().StartsWith($InstallDir.ToLowerInvariant())) {
        Start-Process -WindowStyle Hidden cmd.exe -ArgumentList "/c ping 127.0.0.1 -n 2 >nul & rmdir /s /q `"$InstallDir`""
        Write-Host "[AVON] Scheduled removal of $InstallDir"
    } else {
        Remove-Item -Recurse -Force $InstallDir
        Write-Host "[AVON] Removed $InstallDir"
    }
}

Write-Host "[AVON] Uninstall complete."
