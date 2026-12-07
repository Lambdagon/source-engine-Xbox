[CmdletBinding()]
param([ValidateSet('Build','Rebuild','Clean')][string]$Action = 'Build', [switch]$SkipPackage)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSHOME 'Modules/Microsoft.PowerShell.Security/Microsoft.PowerShell.Security.psd1') -ErrorAction Stop
$vsRepo = Split-Path -Parent $PSScriptRoot
if ($Action -in @('Clean','Rebuild')) {
    foreach ($relative in @('build/uwp-engine-gles','build/uwp-codecs')) {
        $candidate = Join-Path $vsRepo $relative
        if (Test-Path -LiteralPath $candidate) {
            $resolved = (Resolve-Path -LiteralPath $candidate).Path
            if (!$resolved.StartsWith($vsRepo + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Clean target escaped repository.' }
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
    $appBuild = Join-Path $vsRepo 'build/uwp-hl2'
    if (Test-Path -LiteralPath $appBuild) {
        Get-ChildItem -LiteralPath $appBuild -File | Where-Object Extension -eq '.obj' |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
    }
    $appx = Join-Path $appBuild 'dist/SourceHL2Uwp-x64.appx'
    if (Test-Path -LiteralPath $appx) { Remove-Item -LiteralPath $appx -Force }
    $looseExecutable = Join-Path $appBuild 'vs-app/SourceHL2.exe'
    if (Test-Path -LiteralPath $looseExecutable) { Remove-Item -LiteralPath $looseExecutable -Force }
}
if ($Action -ne 'Clean') {
    & "$PSScriptRoot/build-xbox.ps1" -SkipPackage:$SkipPackage -AppDirectory (Join-Path $vsRepo 'build/uwp-hl2/vs-app')
}
