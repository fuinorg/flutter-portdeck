# Builds a probe portlet twice, as a team would, and loads both into a small app of its own. Ends with 1 on a fault.
# Needs the C++ tools of Visual Studio and a desktop; a small window shows for a moment. Flutter comes from fvm. The probe is
# that of the check for macOS.
# usage: powershell -ExecutionPolicy Bypass -File windows\check\check.ps1
# What a program writes to standard error is no fault here, its exit code is.
$ErrorActionPreference = 'Continue'
$here = $PSScriptRoot; $W = "$here\work"
$utf8 = New-Object Text.UTF8Encoding $false
function must($what) { if ($LASTEXITCODE -ne 0) { Write-Output "FAULT $what ended with $LASTEXITCODE"; exit 1 } }
foreach ($name in 'one', 'two', 'host') { # copies of the probe with their own names, as deep below the package as it is
  mkdir "$W\$name\lib" -Force | Out-Null
  foreach ($file in 'pubspec.yaml', 'portlet.json', 'lib\main.dart', 'lib\host.dart') {
    $text = [IO.File]::ReadAllText("$here\..\..\macos\check\probe\$file").Replace('NAME', $name)
    [IO.File]::WriteAllText("$W\$name\$file", $text, $utf8)
  }
  Set-Location "$W\$name"
  fvm flutter pub get | Out-Null; must "pub get of $name"
  if ($name -ne 'host') { fvm dart run portdeck_api:build; must "building $name"; continue }
  fvm flutter assemble --no-version-check --output=out -dTargetPlatform=windows-x64 '-dTargetFile=lib/host.dart' `
    -dBuildMode=release -dTreeShakeIcons=true release_bundle_windows-x64_assets | Out-Null
  must 'building the app'
}
$engine = "$((fvm flutter --version --machine | Out-String | ConvertFrom-Json).flutterRoot)\bin\cache\artifacts\engine"
must 'asking for the folder of Flutter'
$app = "$W\app"
if (Test-Path $app) { Remove-Item $app -Recurse -Force }
mkdir "$app\data" | Out-Null
Copy-Item "$engine\windows-x64-release\flutter_windows.dll" $app
Copy-Item "$engine\windows-x64\icudtl.dat", "$W\host\out\windows\app.so" "$app\data"
Copy-Item "$W\host\out\flutter_assets" "$app\data" -Recurse
$studio = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * `
  -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
[IO.File]::WriteAllText("$W\host.cmd", "@call `"$studio\VC\Auxiliary\Build\vcvars64.bat`" >nul`r`n" +
  "@cl /nologo /std:c++17 /O2 /MT /W4 /EHsc /utf-8 `"/I$engine\windows-x64-release`" `"$here\host.cc`" `"/Fo$W\host.obj`" " +
  "`"/Fe$app\check.exe`" /link `"$engine\windows-x64-release\flutter_windows.dll.lib`" user32.lib ole32.lib`r`n")
cmd /c "$W\host.cmd"; must 'compiling the app'
function built($name) { "$W\$name\build\portdeck\org.example.probe_$name\1.0.0" }
& "$app\check.exe" (built one) (built two)
exit $LASTEXITCODE
