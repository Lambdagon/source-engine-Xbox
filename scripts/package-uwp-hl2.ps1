#requires -Version 5.1
<# Creates a signed, verified x64 APPX from the existing HL2 UWP loose package. #>
[CmdletBinding()]
param([string]$SdkVersion = '10.0.26100.0', [string]$PayloadDirectory = '')
$ErrorActionPreference = 'Stop'
$packageRoot = Split-Path -Parent $PSScriptRoot
$packageBuild = Join-Path $packageRoot 'build/uwp-hl2'
$packagePayload = Join-Path $packageBuild 'app'
if ($PayloadDirectory) { $packagePayload = [IO.Path]::GetFullPath($PayloadDirectory) }
$packageOutput = Join-Path $packageBuild 'dist'
$packageDependencyRoot = Join-Path $packageRoot 'dependencies'
$packageSdk = "${env:ProgramFiles(x86)}/Windows Kits/10/bin/$SdkVersion/x64"
foreach ($required in @("$packagePayload/SourceHL2.exe", "$packagePayload/vcruntime140_app.dll", "$packageSdk/makeappx.exe", "$packageSdk/signtool.exe")) {
    if (!(Test-Path -LiteralPath $required)) { throw "Missing prerequisite: $required. Build/stage UWP HL2 first." }
}
New-Item -ItemType Directory -Path $packageOutput -Force | Out-Null
$packageAppx = Join-Path $packageOutput 'SourceHL2Uwp-x64.appx'
$packagePfx = Join-Path $packageDependencyRoot 'SourceHL2-development.pfx'
$legacyPackagePfx = Join-Path $packageBuild 'SourceHL2-development.pfx'
$packageCer = Join-Path $packageOutput 'SourceHL2-development.cer'
New-Item -ItemType Directory -Path $packageDependencyRoot -Force | Out-Null
if (!(Test-Path -LiteralPath $packagePfx) -and (Test-Path -LiteralPath $legacyPackagePfx)) {
    Copy-Item -LiteralPath $legacyPackagePfx -Destination $packagePfx
}
if (!(Test-Path -LiteralPath $packagePfx)) {
    $packageKey = [Security.Cryptography.RSACng]::new(2048)
    try {
        $packageRequest = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
            'CN=SourceXboxProbeDevelopment', $packageKey, [Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $packageOids = [Security.Cryptography.OidCollection]::new()
        $null = $packageOids.Add([Security.Cryptography.Oid]::new('1.3.6.1.5.5.7.3.3'))
        $packageRequest.CertificateExtensions.Add([Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]::new($packageOids, $true))
        $packageRequest.CertificateExtensions.Add([Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
            [Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature, $true))
        $packageCertificate = $packageRequest.CreateSelfSigned([DateTimeOffset]::UtcNow.AddMinutes(-5), [DateTimeOffset]::UtcNow.AddYears(1))
        try { [IO.File]::WriteAllBytes($packagePfx, $packageCertificate.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, '')) }
        finally { $packageCertificate.Dispose() }
    } finally { $packageKey.Dispose() }
}
$packageSigner = [Security.Cryptography.X509Certificates.X509Certificate2]::new($packagePfx, '')
try {
    if ($packageSigner.Subject -ne 'CN=SourceXboxProbeDevelopment' -or $packageSigner.NotAfter -lt [DateTime]::Now) { throw 'Development signing certificate has the wrong publisher or has expired.' }
    [IO.File]::WriteAllBytes($packageCer, $packageSigner.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert))
    $packageThumbprint = $packageSigner.Thumbprint
} finally { $packageSigner.Dispose() }
# A mapping avoids copying gigabytes of owned content and excludes build/debug products.
$packageManifest = Join-Path $packageBuild 'XboxTest.AppxManifest.xml'
[xml]$packageXml = Get-Content "$packagePayload/AppxManifest.xml" -Raw
if ($packageXml.Package.Dependencies.PackageDependency) { throw 'Binary-only package must use the app-local UWP runtime.' }
$packageIdentity = $packageXml.SelectSingleNode("/*[local-name()='Package']/*[local-name()='Identity']")
if (!$packageIdentity) { throw 'AppxManifest.xml has no package Identity.' }
$packageClock = [DateTime]::UtcNow
$packageVersion = '{0}.{1}.{2}.{3}' -f $packageClock.Year, $packageClock.DayOfYear, $packageClock.Hour, ($packageClock.Minute * 60 + $packageClock.Second)
$packageIdentity.SetAttribute('Version', $packageVersion)
$packageXml.Save($packageManifest)
$packageMapping = @('[Files]', ('"{0}" "AppxManifest.xml"' -f $packageManifest))
$packageBase = [IO.Path]::GetFullPath($packagePayload).TrimEnd('\') + '\'
foreach ($packageFile in Get-ChildItem -LiteralPath $packagePayload -File -Recurse | Sort-Object FullName) {
    if (!$packageFile.FullName.StartsWith($packageBase, [StringComparison]::OrdinalIgnoreCase)) { throw 'Payload file escaped package directory.' }
    $packageRelative = $packageFile.FullName.Substring($packageBase.Length).Replace('\','/')
    if ($packageRelative -eq 'AppxManifest.xml' -or $packageFile.Extension -in @('.lib','.exp','.pdb','.map','.log','.tmp','.cache','.pfx','.cer')) { continue }
    if ($packageRelative -match '(^|/)(save|download|custom)/|(^|/)cfg/(config|touch)\.cfg$') { continue }
    if ($packageFile.Extension -in @('.vpk','.bsp')) { throw "Retail game content must not enter the app: $packageRelative" }
    $packageMapping += '"{0}" "{1}"' -f $packageFile.FullName, $packageRelative
}
$packageMapPath = Join-Path $packageBuild 'xbox-package-mapping.txt'
[IO.File]::WriteAllLines($packageMapPath, $packageMapping, [Text.UTF8Encoding]::new($false))
& "$packageSdk/makeappx.exe" pack /f $packageMapPath /p $packageAppx /o /h SHA256 > "$packageBuild/appx-pack.log" 2>&1
if ($LASTEXITCODE) { Get-Content "$packageBuild/appx-pack.log" -Tail 15; throw 'APPX packaging/manifest validation failed.' }
& "$packageSdk/signtool.exe" sign /fd SHA256 /f $packagePfx $packageAppx
if ($LASTEXITCODE) { throw 'APPX signing failed.' }
& python "$packageRoot/platform/uwp-engine/verify_hl2_package.py" $packageAppx --output "$packageOutput/package-verification.json"
if ($LASTEXITCODE) { throw 'HL2 package verification failed.' }
# Validate CMS signing mathematics without installing a self-signed root certificate.
if ($PSVersionTable.PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.Security }
else { Add-Type -AssemblyName System.Security.Cryptography.Pkcs }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$packageZip = [IO.Compression.ZipFile]::OpenRead($packageAppx)
try {
    $packageStream = $packageZip.GetEntry('AppxSignature.p7x').Open()
    $packageBuffer = [IO.MemoryStream]::new()
    try { $packageStream.CopyTo($packageBuffer); $packageSignature = $packageBuffer.ToArray() }
    finally { $packageStream.Dispose(); $packageBuffer.Dispose() }
} finally { $packageZip.Dispose() }
$packageCms = [Security.Cryptography.Pkcs.SignedCms]::new()
$packageCms.Decode([byte[]]$packageSignature[4..($packageSignature.Length-1)])
$packageCms.CheckSignature($true)
if ($packageCms.SignerInfos.Count -ne 1 -or $packageCms.SignerInfos[0].Certificate.Thumbprint -ne $packageThumbprint) { throw 'Unexpected package signer.' }
@{appx='SourceHL2Uwp-x64.appx'; version=$packageVersion; sha256=(Get-FileHash $packageAppx -Algorithm SHA256).Hash;
    signer_thumbprint=$packageThumbprint; cms_signature_verified=$true;
    runtime='App-local Microsoft UWP CRT'; xbox_hardware_tested=$false; contains_owned_hl2_content=$false} |
    ConvertTo-Json | Set-Content "$packageOutput/deployment.json" -Encoding utf8
Copy-Item "$packageRoot/README.md" "$packageOutput/INSTALL.md"
Write-Host "Signed binary-only package: $packageAppx"
Write-Host 'Upload only SourceHL2Uwp-x64.appx; supply your game content separately. No registration or console settings were changed.'
