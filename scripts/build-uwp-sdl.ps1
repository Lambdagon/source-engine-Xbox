<#
.SYNOPSIS
Builds the pinned SDL2 WinRT backend as an x64 UWP DLL with VS 2022.
#>
[CmdletBinding()]
param([ValidatePattern('^\d+\.\d+\.\d+\.\d+$')][string]$SdkVersion = '10.0.26100.0',
    [string]$SdlSourceDirectory = '')
$ErrorActionPreference = 'Stop'
$sdlRoot = Split-Path -Parent $PSScriptRoot
$sdlBuild = Join-Path $sdlRoot 'build/uwp-sdl'
$sdlSource = Join-Path $sdlRoot 'dependencies/SDL-release-2.0.18'
if ($SdlSourceDirectory) { $sdlSource = (Resolve-Path -LiteralPath $SdlSourceDirectory).Path }
$sdlCmakeFile = Join-Path $sdlSource 'CMakeLists.txt'
$sdlCmakeText = [IO.File]::ReadAllText($sdlCmakeFile)
$sdlFixedText = $sdlCmakeText.Replace('add_definitions(-DSDL_BUILDING_WINRT=1 -ZW)',
    'add_definitions(-DSDL_BUILDING_WINRT=1)' + "`n" + '  add_compile_options("$<$<COMPILE_LANGUAGE:CXX>:/ZW>")')
$sdlFixedText = $sdlFixedText.Replace('target_compile_options(sdl-build-options INTERFACE "-ZW")',
    'target_compile_options(sdl-build-options INTERFACE "$<$<COMPILE_LANGUAGE:CXX>:/ZW>")')
# This SDL release's WGI backend calls desktop Raw Input APIs. Keep the
# supported XInput backend for UWP instead of compiling that desktop path.
$sdlFixedText = $sdlFixedText.Replace('if(HAVE_WINDOWS_GAMING_INPUT_H)', 'if(HAVE_WINDOWS_GAMING_INPUT_H AND NOT WINDOWS_STORE)')
if ($sdlFixedText -ne $sdlCmakeText) { [IO.File]::WriteAllText($sdlCmakeFile, $sdlFixedText) }
# SDL 2.0.18's WinRT URL source omits the internal header that selects the
# generated configuration before public headers include their source copy.
$sdlUrlFile = Join-Path $sdlSource 'src/misc/winrt/SDL_sysurl.cpp'
if (Test-Path -LiteralPath $sdlUrlFile) {
    $sdlUrlText = [IO.File]::ReadAllText($sdlUrlFile)
    if (!$sdlUrlText.Contains('SDL_internal.h')) {
        [IO.File]::WriteAllText($sdlUrlFile, $sdlUrlText.Replace('#include <windows.h>', '#include "../../SDL_internal.h"' + "`n" + '#include <windows.h>'))
    }
}
# SDL 2.0.17 disables desktop device notifications under WinRT. Without this
# rescan, a controller absent during initialization is never discovered later.
$sdlJoystickFile = Join-Path $sdlSource 'src/joystick/windows/SDL_windowsjoystick.c'
$sdlJoystickText = [IO.File]::ReadAllText($sdlJoystickFile)
if (!$sdlJoystickText.Contains('Source UWP controller rescan')) {
    $sdlDetectAnchor = '    /* only enum the devices if the joystick thread told us something changed */'
    if (!$sdlJoystickText.Contains($sdlDetectAnchor)) { throw 'SDL controller rescan patch needs updating for this SDL version.' }
    $sdlRescan = @'
#ifdef __WINRT__
    /* Source UWP controller rescan: WinRT has no desktop device notifications. */
    static Uint32 last_scan;
    Uint32 now = SDL_GetTicks();
    if (now - last_scan >= 500) {
        last_scan = now;
        s_bWindowsDeviceChanged = SDL_TRUE;
    }
#endif

'@
    [IO.File]::WriteAllText($sdlJoystickFile, $sdlJoystickText.Replace($sdlDetectAnchor, $sdlRescan + $sdlDetectAnchor))
}
$sdlVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$sdlVs = & $sdlVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$sdlVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$sdlCmake = (Get-Command cmake -ErrorAction Stop).Source
$sdlNinja = (Get-Command ninja.exe -ErrorAction Stop).Source
New-Item -ItemType Directory -Path $sdlBuild -Force | Out-Null
# Ninja uses the installed compiler directly; the old VS2015 project requires
# Visual Studio Store project targets that are absent on this development PC.
$sdlCommands = @('@echo off',
    "call `"$sdlVs/VC/Auxiliary/Build/vcvars64.bat`" $SdkVersion >nul",
    'if errorlevel 1 exit /b %errorlevel%',
    'set "LIB=%VCToolsInstallDir%lib\x64\store;%LIB%"',
    "`"$sdlCmake`" -S `"$sdlSource`" -B `"$sdlBuild/cmake`" -G Ninja -DCMAKE_SYSTEM_NAME=WindowsStore -DCMAKE_SYSTEM_VERSION=10.0 -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_SHARED_LINKER_FLAGS=/APPCONTAINER `"-DCMAKE_C_FLAGS=/DWINAPI_FAMILY=WINAPI_FAMILY_APP /DUNICODE /D_UNICODE`" `"-DCMAKE_CXX_FLAGS=/DWINAPI_FAMILY=WINAPI_FAMILY_APP /DUNICODE /D_UNICODE /EHsc`" -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF `"-DCMAKE_MAKE_PROGRAM=$sdlNinja`"",
    'if errorlevel 1 exit /b %errorlevel%',
    "`"$sdlCmake`" --build `"$sdlBuild/cmake`" --parallel 4",
    'exit /b %errorlevel%')
[IO.File]::WriteAllLines("$sdlBuild/build.cmd", $sdlCommands, [Text.Encoding]::ASCII)
& "$sdlBuild/build.cmd"
if ($LASTEXITCODE -ne 0) { throw 'SDL UWP compilation failed.' }
Write-Host "Built native UWP SDL2: $sdlBuild/cmake/SDL2.dll"
