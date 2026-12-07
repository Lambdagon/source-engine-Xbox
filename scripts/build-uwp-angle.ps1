<#
.SYNOPSIS
Fetches pinned ANGLE dependencies and builds the x64 UWP D3D11 backend.
#>
[CmdletBinding()]
param([switch]$Sync, [switch]$ConfigureOnly,
      [ValidateRange(1,32)][int]$Jobs = 4,
      [string]$DependencyRoot = '')
$ErrorActionPreference = 'Stop'
if (!$DependencyRoot) { $DependencyRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies' }
$angleRoot = Split-Path -Parent $PSScriptRoot
$angleSource = Join-Path $DependencyRoot 'angle'
$angleTools = Join-Path $DependencyRoot 'depot_tools'
$angleOutput = Join-Path $angleSource 'out/SourceUwp'
$angleVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$angleVs = & $angleVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$angleVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$angleVs = $angleVs.Replace('\','/')
$angleSdkPath = (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10').Replace('\','/')
$anglePins = @{
    angle = '63ca6dbc76b6aa53f74bec8d8b522dcdc966f7c8'
    depot_tools = '6b4124cfaa6b07ec7c2669ea7280ff554468aec8'
}
foreach ($angleName in @('angle','depot_tools')) {
    $angleCheckout = Join-Path $DependencyRoot $angleName
    if (!(Test-Path -LiteralPath "$angleCheckout/.git")) {
        throw "Missing $angleCheckout. Clone the pinned dependencies described in README.md."
    }
    $angleRevision = & git -C $angleCheckout rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $angleRevision -ne $anglePins[$angleName]) {
        throw "$angleName is not at the documented revision; preserve local changes and use the pinned checkout."
    }
}
$angleOriginalPath = $env:PATH
$env:PATH = "$angleTools;$env:PATH"
$env:DEPOT_TOOLS_WIN_TOOLCHAIN = '0'
$env:DEPOT_TOOLS_UPDATE = '0'
$env:CIPD_CACHE_DIR = Join-Path $DependencyRoot 'cipd-cache'
$env:VPYTHON_VIRTUALENV_ROOT = Join-Path $DependencyRoot 'vpython-cache'
Push-Location $angleSource
try {
    if ($Sync) {
        $angleClient = @'
solutions = [{
  "name": ".",
  "url": "https://chromium.googlesource.com/angle/angle.git",
  "managed": False,
  "custom_vars": {
    "checkout_angle_cl_deps": False,
    "checkout_angle_dawn_deps": False,
    "download_remoteexec_cfg": False,
  },
}]
target_os = ["win"]
'@
        [IO.File]::WriteAllText("$angleSource/.gclient", $angleClient)
        & "$angleTools/gclient.bat" sync --no-history --shallow --nohooks -j $Jobs
        if ($LASTEXITCODE -ne 0) { throw 'ANGLE dependency synchronization failed.' }
    }
    New-Item -ItemType Directory -Path $angleOutput -Force | Out-Null
    if (!(Test-Path -LiteralPath "$angleSource/build/toolchain/win/rc/win/rc.exe")) {
        & "$angleTools/vpython3.bat" "$angleSource/third_party/depot_tools/download_from_google_storage.py" `
            --no_resume --bucket chromium-browser-clang/rc -s build/toolchain/win/rc/win/rc.exe.sha1
        if ($LASTEXITCODE -ne 0) { throw 'ANGLE resource compiler download failed.' }
    }
    & python "$angleRoot/platform/uwp-angle/prepare.py" $angleSource
    if ($LASTEXITCODE -ne 0) { throw 'ANGLE local toolchain preparation failed.' }
    Copy-Item -LiteralPath "$angleRoot/platform/uwp-angle/args.gn" -Destination "$angleOutput/args.gn" -Force
    # Use the installed SDK explicitly instead of Chromium's newer packaged SDK.
    $angleLocalToolchain = @"
visual_studio_path = "$angleVs"
visual_studio_version = "2022"
windows_sdk_path = "$angleSdkPath"
windows_sdk_version = "10.0.26100.0"
wdk_path = "$angleSdkPath"
"@
    Add-Content -LiteralPath "$angleOutput/args.gn" -Value $angleLocalToolchain
    & "$angleSource/buildtools/win/gn.exe" gen $angleOutput
    if ($LASTEXITCODE -ne 0) { throw 'ANGLE UWP generation failed.' }
    if (!$ConfigureOnly) {
        & "$angleSource/third_party/ninja/ninja.exe" -C $angleOutput -j $Jobs libEGL libGLESv2
        if ($LASTEXITCODE -ne 0) { throw 'ANGLE UWP build failed.' }
        Write-Host "UWP ANGLE DLLs: $angleOutput"
    }
} finally { Pop-Location; $env:PATH = $angleOriginalPath }
