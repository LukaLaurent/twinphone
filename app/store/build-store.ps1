param([switch]$Sign)
$ErrorActionPreference = 'Stop'
$store = Split-Path -Parent $MyInvocation.MyCommand.Path
$app = Split-Path -Parent $store
$root = Split-Path -Parent $app
$tools = Join-Path $root 'data\tools'
$out = Join-Path $root 'data\store'
$stage = Join-Path $out 'stage'
$sdkVersion = '10.0.28000.3231'
New-Item -ItemType Directory -Force $tools, $out | Out-Null

$sdk = Join-Path $tools "sdk-$sdkVersion"
$shared = Join-Path (Split-Path -Parent $root) "Hindreel\data\tools\sdk-$sdkVersion"
if (-not (Test-Path $sdk) -and (Test-Path $shared)) { $sdk = $shared }
if (-not (Test-Path $sdk)) {
    $pkg = Join-Path $tools 'sdk.zip'
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/$sdkVersion/microsoft.windows.sdk.buildtools.$sdkVersion.nupkg" -OutFile $pkg -UseBasicParsing
    Expand-Archive $pkg $sdk -Force
    Remove-Item $pkg
}
$makeappx = Get-ChildItem $sdk -Recurse -Filter makeappx.exe | Where-Object { $_.FullName -match '\\x64\\' } | Select-Object -First 1
$signtool = Get-ChildItem $sdk -Recurse -Filter signtool.exe | Where-Object { $_.FullName -match '\\x64\\' } | Select-Object -First 1

$programText = [IO.File]::ReadAllText((Join-Path $app 'src\Program.cs'))
if ($programText -notmatch 'AssemblyVersion\("(\d+)\.(\d+)\.(\d+)') { throw 'No version' }
$version = "$($Matches[1]).$($Matches[2]).$($Matches[3]).0"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
$fw = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$wm = Join-Path $env:WINDIR 'System32\WinMetadata'
$refs = 'System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Xml.dll','System.Management.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll',
        (Join-Path $fw 'System.Runtime.dll'), (Join-Path $fw 'System.Runtime.WindowsRuntime.dll'),
        (Join-Path $wm 'Windows.ApplicationModel.winmd'), (Join-Path $wm 'Windows.Foundation.winmd'), (Join-Path $wm 'Windows.Services.winmd')
$sources = @(Get-ChildItem (Join-Path $app 'src') -Filter *.cs) + @(Get-ChildItem $store -Filter *.cs) | ForEach-Object { $_.FullName }
$exe = Join-Path $stage 'Twinphone.exe'
& (Join-Path $fw 'csc.exe') /nologo /target:winexe /define:STORE /platform:x64 /optimize+ /langversion:5 /warn:4 "/out:$exe" "/win32icon:$(Join-Path $root 'assets\icon.ico')" ($refs | ForEach-Object { "/reference:$_" }) $sources
if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }

Copy-Item (Join-Path $root 'assets') (Join-Path $stage 'assets') -Recurse
Get-ChildItem (Join-Path $stage 'assets') -Filter *.svg | Remove-Item
Copy-Item (Join-Path $app 'server') (Join-Path $stage 'server') -Recurse
$env:TWINPHONE_HOME = Join-Path $out 'home'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'Twinphone.ps1') --store-images (Join-Path $stage 'Images')
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'Twinphone.ps1') --store-shots (Join-Path $out 'listing')
Remove-Item Env:\TWINPHONE_HOME
if (-not (Test-Path (Join-Path $stage 'Images\SplashScreen.png'))) { throw 'Images missing' }

if (-not (Test-Path (Join-Path $out 'listing\screenshot-1.png'))) { throw 'Screenshots missing' }

$id = Get-Content (Join-Path $store 'identity.json') -Raw | ConvertFrom-Json
$manifest = [IO.File]::ReadAllText((Join-Path $store 'AppxManifest.template.xml'))
$manifest = $manifest.Replace('{Name}', $id.name).Replace('{Publisher}', [Security.SecurityElement]::Escape($id.publisher)).Replace('{PublisherDisplayName}', [Security.SecurityElement]::Escape($id.publisherDisplayName)).Replace('{Version}', $version)
[IO.File]::WriteAllText((Join-Path $stage 'AppxManifest.xml'), $manifest, (New-Object Text.UTF8Encoding($false)))

$msix = Join-Path $out "Twinphone-$version.msix"
if (Test-Path $msix) { Remove-Item $msix }
$makepri = Get-ChildItem $sdk -Recurse -Filter makepri.exe | Where-Object { $_.FullName -match '\\x64\\' } | Select-Object -First 1
$priConfig = Join-Path $out 'priconfig.xml'
& $makepri.FullName createconfig /cf $priConfig /dq en-US_fr-FR /pv 10.0.0 /o | Out-Null
& $makepri.FullName new /pr $stage /cf $priConfig /mn (Join-Path $stage 'AppxManifest.xml') /of (Join-Path $stage 'resources.pri') /o | Out-Null
if (-not (Test-Path (Join-Path $stage 'resources.pri'))) { throw 'makepri failed' }
& $makeappx.FullName pack /o /h SHA256 /d $stage /p $msix | Select-Object -Last 1
if ($LASTEXITCODE -ne 0) { throw 'Packaging failed' }

if ($Sign) {
    $cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -eq $id.publisher } | Select-Object -First 1
    if (-not $cert) {
        $cert = New-SelfSignedCertificate -Type Custom -Subject $id.publisher -KeyUsage DigitalSignature -FriendlyName 'Twinphone local test' -CertStoreLocation Cert:\CurrentUser\My -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
    }
    & $signtool.FullName sign /fd SHA256 /sha1 $cert.Thumbprint $msix | Select-Object -Last 1
    Export-Certificate -Cert $cert -FilePath (Join-Path $out 'Twinphone-test.cer') | Out-Null
}

Write-Host "Built: $msix ($([math]::Round((Get-Item $msix).Length / 1MB, 1)) MB)" -ForegroundColor Green
