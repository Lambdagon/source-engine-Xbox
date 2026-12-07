<#
.SYNOPSIS
Links the compiled UWP Source foundation modules with the Store CRT.
#>
[CmdletBinding()]
param([ValidatePattern('^\d+\.\d+\.\d+\.\d+$')][string]$SdkVersion = '10.0.26100.0',
    [switch]$Renderer,
    [string[]]$Modules)
$ErrorActionPreference = 'Stop'
$linkRoot = Split-Path -Parent $PSScriptRoot
$linkBuild = Join-Path $linkRoot 'build/uwp-engine-gles'
$linkOutput = Join-Path $linkBuild 'bin'
New-Item -ItemType Directory -Path $linkOutput -Force | Out-Null
$linkModules = @('tier0','mathlib','tier1','vstdlib')
if ($Renderer) { $linkModules += @('tier2','togles','bitmap','materialsystem/shaderlib','vtf','materialsystem/shaderapidx9','materialsystem','materialsystem/stdshaders') }
if ($Modules) { $linkModules = $Modules }
& python "$linkRoot/platform/uwp-engine/manifest.py" --output "$linkBuild/sources-foundation-link.json" --gles @linkModules
if ($LASTEXITCODE) { throw 'Unable to collect foundation source lists.' }
$linkManifest = Get-Content -LiteralPath "$linkBuild/sources-foundation-link.json" -Raw | ConvertFrom-Json
$linkVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$linkVs = & $linkVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$linkVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$linkCommands = @('@echo off', "call `"$linkVs/VC/Auxiliary/Build/vcvars64.bat`" $SdkVersion >nul",
    'if errorlevel 1 exit /b %errorlevel%', 'set "LIB=%VCToolsInstallDir%lib\x64\store;%LIB%"')
$linkPlannedLibraries = @()
foreach ($linkModule in $linkModules) {
    $linkName = $linkManifest.$linkModule[0].target
    $linkObjects = @()
    $linkIndex = 0
    foreach ($linkSource in $linkManifest.$linkModule[0].source) {
        $linkExtension = [IO.Path]::GetExtension($linkSource)
        if ($linkExtension -in @('.cpp','.c','.cxx','.cc')) {
            $linkTask = Join-Path "$linkBuild/$linkModule" ('{0:D3}-{1}' -f $linkIndex++, [IO.Path]::GetFileNameWithoutExtension($linkSource))
            if (!(Test-Path -LiteralPath "$linkTask.exit") -or [int](Get-Content -LiteralPath "$linkTask.exit") -ne 0) {
                throw "Compile $linkSource successfully with build-uwp-engine-objects.ps1 -Gles before linking."
            }
            $linkObjects += '"' + $linkTask + '.obj"'
        } elseif ($linkExtension -eq '.masm') {
            $linkAsmObject = Join-Path "$linkBuild/$linkModule" ('asm-' + [IO.Path]::GetFileNameWithoutExtension($linkSource) + '.obj')
            $linkCommands += @("ml64 /nologo /c /Fo`"$linkAsmObject`" `"$linkRoot/$linkSource`"",
                'if errorlevel 1 exit /b %errorlevel%')
            $linkObjects += '"' + $linkAsmObject + '"'
        }
    }
    if ($linkManifest.$linkModule[0].kind -eq 'static') {
        $linkArguments = @('/nologo',"/OUT:`"$linkOutput/$linkName.lib`"") + $linkObjects
        $linkTool = 'lib'
    } else {
        $linkArguments = @('/nologo','/DLL','/APPCONTAINER','/MACHINE:X64','/DYNAMICBASE','/NXCOMPAT',
            '/OPT:REF','/OPT:ICF','/INCREMENTAL:NO',"/OUT:`"$linkOutput/$linkName.dll`"", "/MAP:`"$linkOutput/$linkName.map`"",
            "/IMPLIB:`"$linkOutput/$linkName.lib`"", 'WindowsApp.lib') + $linkObjects
        if ($Modules) {
            # Desktop service libraries must never silently enter a UWP link.
            $linkDesktop = @('USER32','GDI32','SHELL32','IMM32','OLE32','SHLWAPI','WINMM','ADVAPI32','RPCRT4','WS2_32','UNWIND','RT','FT2','FC')
            foreach ($linkDependency in $linkManifest.$linkModule[0].use) {
                if ($linkDependency -in $linkDesktop) { continue }
                if ($linkDependency -eq 'SDL2') { $linkDependencyPath = "$linkRoot/build/uwp-sdl/cmake/SDL2.lib" }
                else { $linkDependencyPath = "$linkOutput/$linkDependency.lib" }
                if (!(Test-Path -LiteralPath $linkDependencyPath) -and $linkDependency -notin $linkPlannedLibraries) { throw "Missing UWP dependency: $linkDependencyPath" }
                $linkArguments += "`"$linkDependencyPath`""
            }
            if ($linkModule -in @('vguimatsurface','vgui2/src')) { $linkArguments += 'Dwrite.lib' }
        }
        if ($linkModule -eq 'vstdlib') { $linkArguments += @("`"$linkOutput/tier0.lib`"", "`"$linkOutput/tier1.lib`"") }
        if ($linkModule -in @('togles','materialsystem/shaderapidx9')) {
            $linkArguments += @('tier0','tier1','tier2','vstdlib','mathlib' | ForEach-Object { "`"$linkOutput/$_.lib`"" })
            $linkArguments += "`"$linkRoot/build/uwp-sdl/cmake/SDL2.lib`""
            if ($linkModule -eq 'materialsystem/shaderapidx9') {
                $linkArguments += @("`"$linkOutput/togl.lib`"", "`"$linkOutput/bitmap.lib`"")
            }
        }
        if ($linkModule -eq 'materialsystem') {
            $linkArguments += @('tier0','tier1','tier2','vstdlib','mathlib','bitmap','shaderlib','vtf' | ForEach-Object { "`"$linkOutput/$_.lib`"" })
        }
        if ($linkModule -eq 'materialsystem/stdshaders') {
            $linkArguments += @('tier0','tier1','mathlib','shaderlib' | ForEach-Object { "`"$linkOutput/$_.lib`"" })
        }
        $linkTool = 'link'
    }
    [IO.File]::WriteAllLines("$linkBuild/link-$linkName.rsp", $linkArguments)
    $linkCommands += @("$linkTool @`"$linkBuild/link-$linkName.rsp`"", 'if errorlevel 1 exit /b %errorlevel%')
    $linkPlannedLibraries += $linkName
}
$linkCommands += 'exit /b 0'
[IO.File]::WriteAllLines("$linkBuild/link-foundations.cmd", $linkCommands, [Text.Encoding]::ASCII)
& "$linkBuild/link-foundations.cmd"
if ($LASTEXITCODE) { throw 'UWP foundation linking failed; inspect the unresolved symbols.' }
Write-Host "Linked native UWP foundations: $linkOutput"
