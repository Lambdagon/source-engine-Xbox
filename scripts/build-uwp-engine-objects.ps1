<#
.SYNOPSIS
Compiles full original Source modules against UWP headers, recording every failure.
.DESCRIPTION
Object compilation milestone only; no desktop DLLs are packaged or loaded.
#>
[CmdletBinding()]
param([string[]]$Modules = @('tier0','tier1','vstdlib','filesystem','appframework','engine'),
    [switch]$Gles,
    [switch]$Incremental,
    [ValidateRange(1,16)][int]$Jobs = 4,
    [string]$SdkVersion = '10.0.26100.0')
$ErrorActionPreference = 'Stop'
$engineRoot = Split-Path -Parent $PSScriptRoot
$engineBuild = Join-Path $engineRoot 'build/uwp-engine'
if ($Gles) { $engineBuild = Join-Path $engineRoot 'build/uwp-engine-gles' }
New-Item -ItemType Directory -Path $engineBuild -Force | Out-Null
$engineScope = ($Modules -join '-').Replace('/', '_').Replace('\', '_')
if ($engineScope.Length -gt 100) {
    $engineHasher = [Security.Cryptography.SHA256]::Create()
    try { $engineDigest = $engineHasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($engineScope)) }
    finally { $engineHasher.Dispose() }
    $engineScope = 'all-' + [BitConverter]::ToString($engineDigest).Replace('-','').Substring(0,16)
}
$engineSourcesPath = Join-Path $engineBuild "sources-$engineScope.json"
$engineManifestOptions = @()
if ($Gles) { $engineManifestOptions += '--gles' }
& python "$engineRoot/platform/uwp-engine/manifest.py" --output $engineSourcesPath @engineManifestOptions @Modules
if ($LASTEXITCODE -ne 0) { throw 'Unable to collect original module source lists.' }
$engineManifest = Get-Content -LiteralPath $engineSourcesPath -Raw | ConvertFrom-Json
$engineVswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$engineVs = & $engineVswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $engineVs) { throw 'Visual Studio 2022 C++ tools are required.' }
$engineFlags = @('/nologo','/c','/std:c++14','/EHsc','/MD','/O2','/Gy','/Gw','/W3','/DNDEBUG','/DWIN32','/DMSVC',
    '/DCOMPILER_MSVC','/DCOMPILER_MSVC64','/DPLATFORM_64BITS','/DPLATFORM_UWP','/DNO_VCR','/DNO_MALLOC_OVERRIDE',
    '/DWINAPI_FAMILY=WINAPI_FAMILY_APP','/D_DLL_EXT=.dll','/D_CRT_SECURE_NO_WARNINGS','/D_CRT_NONSTDC_NO_WARNINGS')
if ($Gles) { $engineFlags += @('/DUSE_SDL','/DDX_TO_GL_ABSTRACTION','/DTOGLES') }
$engineIncludes = @('public','public/tier0','public/tier1','common','thirdparty/SDL','thirdparty/curl/include',
    'thirdparty/zlib','thirdparty/bzip2','utils/sapi51/include','dx9sdk/include') |
    ForEach-Object { "/I`"$engineRoot/$_`"" }
$engineBatch = @('@echo off', "call `"$engineVs\VC\Auxiliary\Build\vcvars64.bat`" $SdkVersion >nul", 'if errorlevel 1 exit /b %errorlevel%')
$engineTasks = @()
$engineDependencyTimes = @{}
foreach ($engineModule in $engineManifest.PSObject.Properties) {
    $engineModuleBuild = Join-Path $engineBuild $engineModule.Name
    New-Item -ItemType Directory -Path $engineModuleBuild -Force | Out-Null
    foreach ($engineTarget in $engineModule.Value) {
        $engineTargetFlags = @($engineTarget.defines | ForEach-Object { '/D' + $_.Replace('"', '\"') }) +
            @($engineTarget.includes | ForEach-Object { "/I`"$_`"" })
        $engineIndex = 0
        foreach ($engineSource in $engineTarget.source) {
            if ([IO.Path]::GetExtension($engineSource) -notin @('.cpp','.cxx','.cc') -and !($Gles -and [IO.Path]::GetExtension($engineSource) -eq '.c')) { continue }
            $engineName = '{0:D3}-{1}' -f $engineIndex++, [IO.Path]::GetFileNameWithoutExtension($engineSource)
            $engineTaskPath = Join-Path $engineModuleBuild $engineName
            $engineArguments = $engineFlags + $engineIncludes + $engineTargetFlags +
                @("/sourceDependencies `"$engineTaskPath.deps.json`"", "/Fo`"$engineTaskPath.obj`"", "`"$engineRoot/$engineSource`"")
            $engineResponse = [string]::Join([Environment]::NewLine, $engineArguments) + [Environment]::NewLine
            $engineReuse = $false
            if ($Incremental -and (Test-Path "$engineTaskPath.obj") -and (Test-Path "$engineTaskPath.deps.json") -and
                (Test-Path "$engineTaskPath.exit") -and (Test-Path "$engineTaskPath.rsp") -and
                [int](Get-Content "$engineTaskPath.exit") -eq 0 -and [IO.File]::ReadAllText("$engineTaskPath.rsp") -eq $engineResponse) {
                $engineDependencies = (Get-Content "$engineTaskPath.deps.json" -Raw | ConvertFrom-Json).Data
                $engineObjectTime = (Get-Item "$engineTaskPath.obj").LastWriteTimeUtc
                $engineReuse = $true
                foreach ($engineDependency in @($engineDependencies.Source) + @($engineDependencies.Includes)) {
                    if (!$engineDependencyTimes.ContainsKey($engineDependency)) {
                        $engineDependencyTimes[$engineDependency] = if ([IO.File]::Exists($engineDependency)) {
                            [IO.File]::GetLastWriteTimeUtc($engineDependency)
                        } else { [DateTime]::MaxValue }
                    }
                    if ($engineDependencyTimes[$engineDependency] -gt $engineObjectTime) { $engineReuse = $false; break }
                }
            }
            [IO.File]::WriteAllText("$engineTaskPath.rsp", $engineResponse)
            if (!$engineReuse) { $engineBatch += @("cl @`"$engineTaskPath.rsp`" >`"$engineTaskPath.log`" 2>&1", "echo %errorlevel% >`"$engineTaskPath.exit`"") }
            $engineTasks += [ordered]@{module=$engineModule.Name; source=$engineSource; task=$engineTaskPath}
        }
    }
}
$engineBatch += 'exit /b 0'
[IO.File]::WriteAllLines("$engineBuild/compile-$engineScope.cmd", $engineBatch, [Text.Encoding]::ASCII)
$engineProcesses = @()
if ($engineBatch.Count -gt 4) {
    for ($engineWorker = 0; $engineWorker -lt $Jobs; ++$engineWorker) {
        $engineWorkerBatch = @($engineBatch[0..2])
        for ($engineCommand = 3 + $engineWorker * 2; $engineCommand -lt $engineBatch.Count - 1; $engineCommand += $Jobs * 2) {
            $engineWorkerBatch += @($engineBatch[$engineCommand], $engineBatch[$engineCommand + 1])
        }
        $engineWorkerBatch += 'exit /b 0'
        $engineWorkerPath = "$engineBuild/compile-$engineScope-$engineWorker.cmd"
        [IO.File]::WriteAllLines($engineWorkerPath, $engineWorkerBatch, [Text.Encoding]::ASCII)
        # Keep the real cmd.exe handle: Windows PowerShell's shell-based
        # Start-Process can return before the compiler worker is finished.
        $engineStart = New-Object Diagnostics.ProcessStartInfo
        $engineStart.FileName = $env:ComSpec
        $engineStart.Arguments = "/d /c `"$engineWorkerPath`""
        $engineStart.UseShellExecute = $false
        $engineStart.CreateNoWindow = $true
        $engineStart.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
        $engineProcesses += [Diagnostics.Process]::Start($engineStart)
    }
    foreach ($engineProcess in $engineProcesses) {
        $engineProcess.WaitForExit()
        if ($engineProcess.ExitCode -ne 0) { throw 'Compiler initialization failed.' }
        $engineProcess.Dispose()
    }
}
$engineResults = foreach ($engineTask in $engineTasks) {
    $engineSucceeded = [int](Get-Content -LiteralPath ($engineTask.task + '.exit')) -eq 0
    $engineErrors = @(Get-Content -LiteralPath ($engineTask.task + '.log') | Where-Object { $_ -match '(fatal )?error C\d+' })
    [pscustomobject][ordered]@{module=$engineTask.module; source=$engineTask.source; compiled=$engineSucceeded; errors=$engineErrors}
}
$engineReportPath = Join-Path $engineBuild "object-report-$engineScope.json"
$engineResults | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $engineReportPath -Encoding utf8
foreach ($engineGroup in ($engineResults | Group-Object module)) {
    $enginePassCount = @($engineGroup.Group | Where-Object compiled).Count
    Write-Host "$($engineGroup.Name): $enginePassCount/$($engineGroup.Count) translation units compile for UWP"
}
Write-Host "Object report: $engineReportPath (not a linked engine)"
if (@($engineResults | Where-Object { !$_.compiled }).Count) { throw "UWP compilation failed; see $engineReportPath" }
