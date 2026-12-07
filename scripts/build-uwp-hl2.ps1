<# Stages and builds the actual SDL/ANGLE UWP HL2 application. Does not launch. #>
[CmdletBinding()]
param([string]$SdkVersion = '10.0.26100.0',
    [string]$AppDirectory = '',
    [string]$Hl2ContentRoot = 'C:/Program Files (x86)/Steam/steamapps/common/Half-Life 2',
    [string]$SdkContentRoot = 'C:/Program Files (x86)/Steam/steamapps/common/Source SDK Base 2013 Singleplayer',
    [string]$GamepadUiRoot = '',
    [string]$PythonToolsRoot = '',
    [string]$DependencyRoot = '')
$ErrorActionPreference = 'Stop'
if (!$DependencyRoot) { $DependencyRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies' }
if (!$GamepadUiRoot) { $GamepadUiRoot = Join-Path $DependencyRoot 'HL2-GamepadUI' }
if (!$PythonToolsRoot) { $PythonToolsRoot = Join-Path $DependencyRoot 'python-tools' }
$hlRoot = Split-Path -Parent $PSScriptRoot
$hlBuild = Join-Path $hlRoot 'build/uwp-hl2'
$hlPackage = Join-Path $hlBuild 'app'
if ($AppDirectory) { $hlPackage = [IO.Path]::GetFullPath($AppDirectory) }
$hlBin = Join-Path $hlRoot 'build/uwp-engine-gles/bin'
foreach ($hlDirectory in @($hlBuild,$hlPackage,"$hlPackage/bin","$hlPackage/hl2/bin")) {
    New-Item -ItemType Directory -Path $hlDirectory -Force | Out-Null
}
$hlRequired = @('tier0','vstdlib','togl','shaderapidx9','materialsystem','stdshader_dx9',
    'steam_api','filesystem_stdio','datacache','studiorender','soundemittersystem',
    'inputsystem','vgui2','vguimatsurface','GameUI','gamepadui','vphysics','engine','launcher','client','server','video_services','scenefilecache','vaudio_minimp3')
foreach ($hlModule in $hlRequired) {
    $hlDll = Join-Path $hlBin "$hlModule.dll"
    if (!(Test-Path -LiteralPath $hlDll)) { throw "Missing linked UWP module: $hlDll" }
    Copy-Item -LiteralPath $hlDll -Destination $hlPackage
    Copy-Item -LiteralPath $hlDll -Destination "$hlPackage/bin"
}
foreach ($hlModule in @('client','server','gamepadui')) {
    Copy-Item -LiteralPath "$hlBin/$hlModule.dll" -Destination "$hlPackage/hl2/bin"
}
foreach ($hlDll in @("$hlRoot/build/uwp-sdl/cmake/SDL2.dll",
    "$DependencyRoot/angle/out/SourceUwp/libEGL.dll",
    "$DependencyRoot/angle/out/SourceUwp/libGLESv2.dll",
    "${env:ProgramFiles(x86)}/Windows Kits/10/Redist/D3D/x64/d3dcompiler_47.dll")) {
    if (!(Test-Path -LiteralPath $hlDll)) { throw "Missing native UWP runtime dependency: $hlDll" }
    Copy-Item -LiteralPath $hlDll -Destination $hlPackage
}
# Keep overrides separate from the retail VPK directory and first in gameinfo.
# Refresh on every build, even when the large retail content copy is skipped.
& python "$hlRoot/scripts/stage-hl2-shaders.py" --archive "$SdkContentRoot/hl2/hl2_misc_dir.vpk" --stage --destination "$hlPackage/overrides"
if ($LASTEXITCODE) { throw 'Failed to stage matching Source shaders.' }
& python "$hlRoot/scripts/stage-hl2-ui.py" --sdk-root $SdkContentRoot --destination "$hlPackage/overrides"
if ($LASTEXITCODE) { throw 'Failed to stage Source-compatible UI resources.' }
if (!(Test-Path "$GamepadUiRoot/game/mod_hl2/gamepadui")) {
    throw 'Run build-xbox.cmd to download GamepadUI, or set -GamepadUiRoot.'
}
# Assets only: upstream desktop DLLs must never enter the UWP package.
New-Item -ItemType Directory -Path "$hlPackage/overrides/cfg" -Force | Out-Null
Copy-Item "$hlRoot/platform/uwp-engine/source_uwp_controller.cfg" "$hlPackage/overrides/cfg/source_uwp_controller.cfg"
Copy-Item "$hlRoot/platform/uwp-engine/source_uwp_perf.cfg" "$hlPackage/overrides/cfg/source_uwp_perf.cfg"
foreach ($hlUiDirectory in @('gamepadui','materials','resource')) {
    & robocopy "$GamepadUiRoot/game/mod_hl2/$hlUiDirectory" "$hlPackage/overrides/$hlUiDirectory" /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP
    if ($LASTEXITCODE -gt 7) { throw "Failed to stage GamepadUI $hlUiDirectory." }
}
Copy-Item "$hlRoot/game/gamepadui/mainmenu.res" "$hlPackage/overrides/gamepadui/mainmenu.res"
Copy-Item "$hlRoot/game/gamepadui/schememainmenu.res" "$hlPackage/overrides/gamepadui/schememainmenu.res"
& python "$hlRoot/platform/uwp-engine/make_assets.py" "$hlPackage/Assets" --hl2-root $Hl2ContentRoot --font-root "$hlPackage/overrides/resource" --python-tools $PythonToolsRoot
if ($LASTEXITCODE) { throw 'Package icon generation failed.' }
Copy-Item -LiteralPath "$hlRoot/platform/uwp-engine/AppxManifest.xml" -Destination "$hlPackage/AppxManifest.xml"
$hlVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$hlVs = & $hlVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$hlVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$hlSdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10'
$hlCommands = @('@echo off',
    "call `"$hlVs/VC/Auxiliary/Build/vcvars64.bat`" $SdkVersion >nul",
    'if errorlevel 1 exit /b %errorlevel%',
    'set "LIB=%VCToolsInstallDir%lib\x64\store;%LIB%"',
    "cl /nologo /std:c++17 /EHsc /MD /O2 /DWINAPI_FAMILY=WINAPI_FAMILY_APP /DWIN32_LEAN_AND_MEAN /DNOMINMAX /I`"$hlRoot/thirdparty/SDL`" /I`"$hlSdk/Include/$SdkVersion/cppwinrt`" /Fo`"$hlBuild/Main.obj`" `"$hlRoot/platform/uwp-engine/Main.cpp`" /link /APPCONTAINER /SUBSYSTEM:WINDOWS /WINMD:NO /INCREMENTAL:NO /OUT:`"$hlPackage/SourceHL2.exe`" WindowsApp.lib `"$hlRoot/build/uwp-sdl/cmake/SDL2.lib`" `"$hlBin/launcher.lib`" `"$hlBin/tier0.lib`"",
    'if errorlevel 1 exit /b %errorlevel%',
    'set "LIB=%VCToolsInstallDir%lib\x64;%LIB%"',
    "cl /nologo /EHsc /MD /O2 /Fo`"$hlBuild/Activate.obj`" `"$hlRoot/platform/uwp-engine/Activate.cpp`" /link /OUT:`"$hlBuild/ActivateApp.exe`" kernel32.lib",
    'exit /b %errorlevel%')
[IO.File]::WriteAllLines("$hlBuild/build.cmd", $hlCommands, [Text.Encoding]::ASCII)
& "$hlBuild/build.cmd"
if ($LASTEXITCODE) { throw 'Native HL2 UWP executable build failed.' }
$hlRuntime = Join-Path $DependencyRoot 'Microsoft.VCLibs.x64.14.00.appx'
if (!(Test-Path -LiteralPath $hlRuntime)) { throw 'Run scripts/get-uwp-vclibs.ps1 first.' }
$hlSignature = Get-AuthenticodeSignature -LiteralPath $hlRuntime
if ($hlSignature.Status -ne 'Valid' -or $hlSignature.SignerCertificate.Subject -ne 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US') { throw 'Microsoft UWP runtime signature validation failed.' }
& python "$hlRoot/platform/uwp-engine/runtime.py" $hlPackage $hlRuntime
if ($LASTEXITCODE) { throw 'App-local UWP runtime staging failed.' }
Write-Host "Built HL2 UWP loose package: $hlPackage"
