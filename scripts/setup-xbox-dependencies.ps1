<# Download build dependencies only, into the chosen external dependency folder. #>
[CmdletBinding()]
param([string]$DependencyRoot = '')
$ErrorActionPreference = 'Stop'
if (!$DependencyRoot) { $DependencyRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies' }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$DependencyRoot = [IO.Path]::GetFullPath($DependencyRoot)
$env:PIP_CACHE_DIR = Join-Path $DependencyRoot 'pip-cache'
New-Item -ItemType Directory -Path $DependencyRoot -Force | Out-Null
function Get-PinnedRepository([string]$Name, [string]$Url, [string]$Revision) {
    $checkout = Join-Path $DependencyRoot $Name
    if (!(Test-Path -LiteralPath $checkout)) {
        & git init $checkout
        if ($LASTEXITCODE) { throw "Cannot create $Name checkout" }
        & git -C $checkout remote add origin $Url
        if ($LASTEXITCODE) { throw "Cannot configure $Name remote" }
        & git -C $checkout fetch --depth 1 origin $Revision
        if ($LASTEXITCODE) { throw "Cannot fetch $Name" }
        & git -C $checkout checkout --detach FETCH_HEAD
        if ($LASTEXITCODE) { throw "Cannot check out $Name" }
    }
    $actual = & git -C $checkout rev-parse HEAD
    $expected = & git -C $checkout rev-parse "$Revision^{commit}"
    if ($LASTEXITCODE -or $actual -ne $expected) { throw "$Name has a different revision; preserve local changes and use the documented pin." }
}
Get-PinnedRepository 'angle' 'https://chromium.googlesource.com/angle/angle.git' '63ca6dbc76b6aa53f74bec8d8b522dcdc966f7c8'
Get-PinnedRepository 'depot_tools' 'https://chromium.googlesource.com/chromium/tools/depot_tools.git' '6b4124cfaa6b07ec7c2669ea7280ff554468aec8'
Get-PinnedRepository 'HL2-GamepadUI' 'https://github.com/misyltoad/HL2-GamepadUI.git' '866232f82de9454479c277491fd310e06ccbaa52'
Get-PinnedRepository 'SDL-release-2.0.18' 'https://github.com/libsdl-org/SDL.git' '2e9821423a237a1206e3c09020778faacfe430be'
if (!(Test-Path "$DependencyRoot/jpeg-8d/jpeglib.h")) {
    $archive = Join-Path $DependencyRoot 'jpegsrc.v8d.tar.gz'
    Invoke-WebRequest -UseBasicParsing 'https://www.ijg.org/files/jpegsrc.v8d.tar.gz' -OutFile $archive
    if ((Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne 'fdc4d4c11338ad028a7d23fb53f5bb9354671392a67fb1b52e0c32a7121891f8') { throw 'JPEG download hash mismatch' }
    & tar -xf $archive -C $DependencyRoot
    if ($LASTEXITCODE) { throw 'JPEG extraction failed' }
}
if (!(Test-Path -LiteralPath "$DependencyRoot/python-tools/pillow-12.0.0.dist-info/METADATA")) {
    & python -m pip install --target "$DependencyRoot/python-tools" 'Pillow==12.0.0'
    if ($LASTEXITCODE) { throw 'Pillow installation failed' }
}
if (!(Test-Path -LiteralPath "$DependencyRoot/Microsoft.VCLibs.x64.14.00.appx")) {
    & "$PSScriptRoot/get-uwp-vclibs.ps1" -DownloadRoot $DependencyRoot
}
