<# Build the UWP app and a single binary-only APPX. Never launches or deploys. #>
[CmdletBinding()]
param([switch]$Setup, [switch]$PackageOnly, [switch]$SkipPackage,
    [string]$AppDirectory = '',
    [string]$DependencyRoot = '',
    [string]$Hl2ContentRoot = 'C:/Program Files (x86)/Steam/steamapps/common/Half-Life 2',
    [string]$SdkContentRoot = 'C:/Program Files (x86)/Steam/steamapps/common/Source SDK Base 2013 Singleplayer',
    [ValidateRange(1,16)][int]$Jobs = 4)
$ErrorActionPreference = 'Stop'
if (!$DependencyRoot) { $DependencyRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies' }
$DependencyRoot = [IO.Path]::GetFullPath($DependencyRoot)
$repo = Split-Path -Parent $PSScriptRoot
Push-Location $repo
try {
    $requiredDependencies = @('angle/.git','depot_tools/.git','HL2-GamepadUI/.git',
        'SDL-release-2.0.18/.git','jpeg-8d/jpeglib.h',
        'python-tools/pillow-12.0.0.dist-info/METADATA','Microsoft.VCLibs.x64.14.00.appx')
    $missingDependencies = @($requiredDependencies | Where-Object {
        !(Test-Path -LiteralPath (Join-Path $DependencyRoot $_))
    })
    if ($Setup -or $missingDependencies.Count) {
        Write-Host 'Preparing missing build dependencies...'
        & "$PSScriptRoot/setup-xbox-dependencies.ps1" -DependencyRoot $DependencyRoot
    }
    if (!$PackageOnly) {
        if (!(Test-Path 'thirdparty/zlib/zlib.h') -or !(Test-Path 'ivp/ivp_physics')) { throw 'Initialize Git submodules first; see README.md.' }
        if (!(Test-Path 'build/uwp-sdl/cmake/SDL2.dll')) {
            & "$PSScriptRoot/build-uwp-sdl.ps1" -SdlSourceDirectory "$DependencyRoot/SDL-release-2.0.18"
        }
        if (!(Test-Path "$DependencyRoot/angle/out/SourceUwp/libGLESv2.dll")) {
            & "$PSScriptRoot/build-uwp-angle.ps1" -Sync -DependencyRoot $DependencyRoot -Jobs $Jobs
        }
        & "$PSScriptRoot/build-uwp-codecs.ps1" -JpegSource "$DependencyRoot/jpeg-8d"
        # Original Waf targets in dependency order; static library dependencies
        # are linked by their consumers in link-uwp-gles-foundations.ps1.
        $modules = @('tier0','mathlib','tier1','vstdlib','tier2','stub_steam',
            'togles','bitmap','materialsystem/shaderlib','vtf','materialsystem/shaderapidx9',
            'materialsystem','materialsystem/stdshaders','tier3','vpklib','filesystem',
            'datamodel','dmxloader','vgui2/vgui_controls','vgui2/matsys_controls',
            'vgui2/vgui_surfacelib','vgui2/src','vguimatsurface','gameui','inputsystem','appframework',
            'ivp/havana/havok/hk_base','ivp/havana/havok/hk_math','ivp/ivp_compact_builder',
            'ivp/havana','ivp/ivp_physics','vphysics','datacache','studiorender','soundemittersystem',
            'particles','choreoobjects','video','scenefilecache','engine/voice_codecs/minimp3',
            'engine','launcher','game/gamepadui','game/client','game/server')
        & "$PSScriptRoot/build-uwp-engine-objects.ps1" -Gles -Incremental -Modules $modules -Jobs $Jobs
        & "$PSScriptRoot/link-uwp-gles-foundations.ps1" -Modules $modules
    }
    & "$PSScriptRoot/build-uwp-hl2.ps1" -AppDirectory $AppDirectory -DependencyRoot $DependencyRoot -Hl2ContentRoot $Hl2ContentRoot `
        -SdkContentRoot $SdkContentRoot -GamepadUiRoot "$DependencyRoot/HL2-GamepadUI" -PythonToolsRoot "$DependencyRoot/python-tools"
    if (!$SkipPackage) { & "$PSScriptRoot/package-uwp-hl2.ps1" -PayloadDirectory $AppDirectory }
} finally { Pop-Location }
