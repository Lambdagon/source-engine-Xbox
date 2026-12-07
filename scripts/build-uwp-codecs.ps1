<# Builds the real UWP compression/image libraries; no desktop binary reuse. #>
[CmdletBinding()]
param([string]$SdkVersion = '10.0.26100.0',
    [string]$JpegSource = '')
$ErrorActionPreference = 'Stop'
if (!$JpegSource) { $JpegSource = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies/jpeg-8d' }
$codecRoot = Split-Path -Parent $PSScriptRoot
$codecBuild = Join-Path $codecRoot 'build/uwp-codecs'
$codecVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$codecVs = & $codecVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$codecVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$codecCmake = (Get-Command cmake -ErrorAction Stop).Source
$codecNinja = (Get-Command ninja.exe -ErrorAction Stop).Source
New-Item -ItemType Directory -Path $codecBuild -Force | Out-Null
$codecCommands = @('@echo off',
    "call `"$codecVs/VC/Auxiliary/Build/vcvars64.bat`" $SdkVersion >nul",
    'if errorlevel 1 exit /b %errorlevel%',
    'set "LIB=%VCToolsInstallDir%lib\x64\store;%LIB%"',
    "`"$codecCmake`" -S `"$codecRoot/platform/uwp-codecs`" -B `"$codecBuild`" -G Ninja -DCMAKE_SYSTEM_NAME=WindowsStore -DCMAKE_SYSTEM_VERSION=10.0 -DCMAKE_BUILD_TYPE=Release -DCMAKE_TRY_COMPILE_CONFIGURATION=Release -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY `"-DJPEG_SOURCE=$JpegSource`" `"-DCMAKE_MAKE_PROGRAM=$codecNinja`"",
    'if errorlevel 1 exit /b %errorlevel%',
    "`"$codecCmake`" --build `"$codecBuild`" --parallel 4",
    'exit /b %errorlevel%')
[IO.File]::WriteAllLines("$codecBuild/build.cmd", $codecCommands, [Text.Encoding]::ASCII)
& "$codecBuild/build.cmd"
if ($LASTEXITCODE) { throw 'UWP image/compression library build failed.' }
