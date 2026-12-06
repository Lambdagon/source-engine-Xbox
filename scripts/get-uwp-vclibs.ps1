<# Downloads/extracts Microsoft's UWP runtime from the VS 2022 14.43 catalog; installs nothing. #>
[CmdletBinding()]
param([string]$DownloadRoot = '')
$ErrorActionPreference = 'Stop'
if (!$DownloadRoot) { $DownloadRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'dependencies' }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$runtimeDirectory = Join-Path $DownloadRoot 'vclibs-14.43.34808'
$runtimeExtract = Join-Path $runtimeDirectory 'extracted'
New-Item -ItemType Directory -Path $runtimeExtract -Force | Out-Null
$runtimeCab = Join-Path $runtimeDirectory 'cab1.cab'
$runtimeHash = 'fbd1d9191d474c5a98806246d389afa841a9a3086f063b7151572bd170d44081'
$runtimeUrl = 'https://download.visualstudio.microsoft.com/download/pr/dabb0235-aebb-4dd3-b6c9-f6a08335540d/fbd1d9191d474c5a98806246d389afa841a9a3086f063b7151572bd170d44081/cab1.cab'
if (!(Test-Path -LiteralPath $runtimeCab)) { Invoke-WebRequest -UseBasicParsing -Uri $runtimeUrl -OutFile $runtimeCab }
if ((Get-FileHash $runtimeCab -Algorithm SHA256).Hash.ToLowerInvariant() -ne $runtimeHash) { throw 'Microsoft runtime download SHA-256 mismatch.' }
& "$env:SystemRoot/System32/expand.exe" '-F:*' $runtimeCab $runtimeExtract > "$runtimeDirectory/extract.log"
if ($LASTEXITCODE) { throw 'Could not extract Microsoft runtime CAB.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$runtimeFound = $false
foreach ($runtimeFile in Get-ChildItem -LiteralPath $runtimeExtract -File -Recurse) {
    try { $runtimeZip = [IO.Compression.ZipFile]::OpenRead($runtimeFile.FullName) } catch { continue }
    try {
        $runtimeEntry = $runtimeZip.GetEntry('AppxManifest.xml')
        if (!$runtimeEntry) { continue }
        $runtimeReader = [IO.StreamReader]::new($runtimeEntry.Open())
        try { [xml]$runtimeXml = $runtimeReader.ReadToEnd() } finally { $runtimeReader.Dispose() }
        $runtimeIdentity = $runtimeXml.Package.Identity
        if ($runtimeIdentity.Name -eq 'Microsoft.VCLibs.140.00' -and $runtimeIdentity.ProcessorArchitecture -eq 'x64' -and
            [version]$runtimeIdentity.Version -ge [version]'14.0.33519.0' -and
            $runtimeIdentity.Publisher -eq 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US' -and
            $runtimeXml.Package.Properties.DisplayName -notmatch 'Debug') {
            $runtimeResult = Join-Path $DownloadRoot 'Microsoft.VCLibs.x64.14.00.appx'
            Copy-Item -LiteralPath $runtimeFile.FullName -Destination $runtimeResult
            $runtimeSignature = Get-AuthenticodeSignature -LiteralPath $runtimeResult
            if ($runtimeSignature.Status -ne 'Valid' -or $runtimeSignature.SignerCertificate.Subject -ne
                'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US') { throw 'UWP runtime Microsoft signature validation failed.' }
            $runtimeFound = $true
            Write-Host "Extracted UWP x64 runtime $($runtimeIdentity.Version): $runtimeResult"
            break
        }
    } finally { $runtimeZip.Dispose() }
}
if (!$runtimeFound) { throw 'Expected x64 UWP retail framework was not present in the pinned Microsoft CAB.' }
Write-Host 'No runtime installation or machine configuration was performed.'
