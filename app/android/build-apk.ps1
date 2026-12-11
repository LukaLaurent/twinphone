$ErrorActionPreference = 'Continue'
$B = Join-Path $env:USERPROFILE '.hexline-android'
$env:JAVA_HOME = (Get-ChildItem (Join-Path $B 'jdk') -Directory | Select-Object -First 1).FullName
$env:ANDROID_HOME = Join-Path $B 'sdk'
$env:Path = (Join-Path $env:JAVA_HOME 'bin') + ';' + $env:Path
$gradle = Join-Path (Get-ChildItem (Join-Path $B 'gradle') -Directory | Select-Object -First 1).FullName 'bin\gradle.bat'
Set-Location $PSScriptRoot
& $gradle assembleRelease --no-daemon --console=plain
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$ver = (Select-String -Path 'app\build.gradle' -Pattern "versionName '([^']+)'").Matches[0].Groups[1].Value
$code = (Select-String -Path 'app\build.gradle' -Pattern "versionCode (\d+)").Matches[0].Groups[1].Value
$out = Join-Path $PSScriptRoot "..\..\data\android\Twinphone-$ver-build$code.apk"
Copy-Item 'app\build\outputs\apk\release\app-release.apk' $out -Force
Write-Host "APK ready: $((Resolve-Path $out).Path)"
