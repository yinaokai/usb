# Build the Windows x64 LTSC 2019 integrated MSI candidate.
# Optional: supply a known official driver EXE and expected SHA256 for a pinned build.
param([string]$DriverExe, [string]$DriverSha256, [string]$CrtMsmPath)
# Requires Rust stable MSVC toolchain and Visual Studio C++ build tools.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$version = (Select-String -Path "$root\Cargo.toml" -Pattern '^version\s*=\s*"([^"]+)"' | Select-Object -First 1).Matches.Groups[1].Value
$tag = 'v.0.9.7.2'
$asset = 'USBip-0.9.7.2-x64-release.exe'
$repo = 'https://github.com/vadimgrn/usbip-win2'
# Version-specific paths prevent the old 0.9.8.1 cache from being reused.
$redist = Join-Path $root 'packaging\windows\redist\0.9.7.2'
$target = 'x86_64-pc-windows-msvc'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    throw 'Rust cargo not found. Install Rust and the Visual Studio C++ build tools, then reopen PowerShell.'
}
function Get-Download([string]$url, [string]$out) {
    if ((Test-Path $out -PathType Leaf) -and (Get-Item $out).Length -gt 0) { return }
    $tmp = "$out.download"
    try {
        Write-Host "Downloading $url"
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -ErrorAction Stop
        if ((Get-Item $tmp).Length -eq 0) { throw 'Empty download' }
        Move-Item -LiteralPath $tmp -Destination $out -Force
    } finally {
        if (Test-Path $tmp) { Remove-Item -LiteralPath $tmp -Force }
    }
}
New-Item -ItemType Directory -Force $redist | Out-Null
$setup = Join-Path $redist $asset
if ($DriverExe) {
    $source = (Resolve-Path -LiteralPath $DriverExe).Path
    if ($source -ne $setup) { Copy-Item -LiteralPath $source -Destination $setup -Force }
} else {
    Get-Download "$repo/releases/download/$tag/$asset" $setup
}
$lic = Join-Path $redist 'LICENSE-usbip-win2.txt'
Get-Download "https://raw.githubusercontent.com/vadimgrn/usbip-win2/$tag/LICENSE.txt" $lic
# Ensure the cached installer is an EXE, not an HTML download error page.
$stream = [IO.File]::OpenRead($setup)
try {
    if ($stream.ReadByte() -ne 77 -or $stream.ReadByte() -ne 90) { throw 'Driver installer is not a Windows executable. Delete the cached file and retry.' }
} finally { $stream.Dispose() }
$hash = (Get-FileHash -Algorithm SHA256 $setup).Hash
Write-Host "Driver SHA256: $hash"
if ($DriverSha256 -and ($hash -ne $DriverSha256)) { throw 'Driver SHA256 mismatch' }
# The release EXE is project-test-signed; do not import trust or disable signing here.
$signature = Get-AuthenticodeSignature -FilePath $setup
Write-Host "Driver installer Authenticode: $($signature.Status)"
if ($signature.Status -eq 'HashMismatch' -or $signature.Status -eq 'NotSigned' -or -not $signature.SignerCertificate) { throw 'Driver executable signature missing or invalid' }
$wix = Join-Path $root 'tools\wix3'
if (-not ((Test-Path "$wix\candle.exe") -and (Test-Path "$wix\light.exe"))) {
    New-Item -ItemType Directory -Force $wix | Out-Null
    $zip = Join-Path $wix 'wix314-binaries.zip'
    Get-Download 'https://github.com/wixtoolset/wix3/releases/download/wix3141rtm/wix314-binaries.zip' $zip
    Expand-Archive $zip -DestinationPath $wix -Force
}
# Merge the official x64 VC++ CRT rather than starting a second MSI via vc_redist.exe.
if (-not $CrtMsmPath) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { throw 'Visual Studio Installer / vswhere not found.' }
    $vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Redist.MSM -property installationPath
    if (-not $vs) { throw 'Install VS 2022 individual component: C++ 2022 Redistributable MSMs (Microsoft.VisualStudio.Component.VC.Redist.MSM).' }
    $CrtMsmPath = Get-ChildItem -Path (Join-Path $vs 'VC\Redist\MSVC') -Filter 'Microsoft_VC143_CRT_x64.msm' -Recurse -File | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $CrtMsmPath -or -not (Test-Path -LiteralPath $CrtMsmPath -PathType Leaf)) { throw 'Microsoft_VC143_CRT_x64.msm missing.' }
$CrtMsmPath = (Resolve-Path -LiteralPath $CrtMsmPath).Path
Write-Host "CRT merge module: $CrtMsmPath"
Push-Location $root
try {
    cargo test --locked --target $target
    if ($LASTEXITCODE -ne 0) { throw 'cargo test failed' }
    cargo build --release --locked --target $target
    if ($LASTEXITCODE -ne 0) { throw 'cargo build failed' }
    New-Item -ItemType Directory -Force dist | Out-Null
    $exe = Join-Path $root "target\$target\release\usbip-client.exe"
    Copy-Item $exe "$root\dist\usbip-client.exe" -Force
    # Upstream installer retained for support; not needed for normal MSI deployment.
    Copy-Item $setup (Join-Path "$root\dist" $asset) -Force
    Copy-Item $lic "$root\dist\LICENSE-usbip-win2.txt" -Force
    $obj = Join-Path $root 'dist\product.wixobj'
    $msi = Join-Path $root "dist\usbip-client-$version-ltsc2019-x64.msi"
    & "$wix\candle.exe" -nologo -arch x64 "-dVersion=$version" "-dExePath=$exe" `
        "-dCrtMsmPath=$CrtMsmPath" "-dIconPath=$root\assets\logo.ico" "-dRedistPath=$setup" "-dLicensePath=$lic" -out $obj "$root\packaging\windows\product.wxs"
    if ($LASTEXITCODE -ne 0) { throw 'candle failed' }
    & "$wix\light.exe" -nologo -ext WixUIExtension -sice:ICE38 -sice:ICE43 -sice:ICE57 -sice:ICE64 -o $msi $obj
    if ($LASTEXITCODE -ne 0) { throw 'light failed' }
    Get-FileHash -Algorithm SHA256 $msi | ForEach-Object { "$($_.Hash)  $([IO.Path]::GetFileName($_.Path))" } | Set-Content -Encoding ascii "$root\dist\SHA256SUMS.txt"
    Copy-Item "$root\Deploy-Silent.cmd" "$root\dist\Deploy-Silent.cmd" -Force
    Write-Host "Built $msi"
} finally { Pop-Location }
