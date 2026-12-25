# Builds the example: both portlets, each on its own, and the app. Needs the C++ tools of Visual Studio; Flutter comes from fvm.
# The first time it also makes a key to sign the portlets with, outside of the repository.
# usage: powershell -ExecutionPolicy Bypass -File example\build.ps1 [orders|machines|host]...     all three if none is named
# What a program writes to standard error is no fault here, its exit code is.
$ErrorActionPreference = 'Continue'
$here = $PSScriptRoot
$to = if ($env:PORTDECK_BUILD) { $env:PORTDECK_BUILD } else { "$here\build\app" }
$key = if ($env:PORTDECK_KEY) { $env:PORTDECK_KEY } else { "$env:LOCALAPPDATA\portdeck\example.key" }
$parts = if ($args) { $args } else { 'orders', 'machines', 'host' }
if ($parts | Where-Object { $_ -notin 'orders', 'machines', 'host' }) {
  Write-Output 'usage: example\build.ps1 [orders|machines|host]...'; exit 2
}
function must($what) { if ($LASTEXITCODE -ne 0) { Write-Output "Fault: $what ended with $LASTEXITCODE"; exit 1 } }
mkdir "$to\portlets", "$to\keys" -Force | Out-Null

Set-Location "$here\host"
fvm flutter pub get | Out-Null; must 'pub get of the app'
if (-not (Test-Path $key)) { fvm dart run portdeck_api:key $key; must 'making a key' }
Copy-Item "$key.pub" "$to\keys\example.pub" -ErrorAction Stop

foreach ($part in $parts) {
  Set-Location "$here\$part"
  if ($part -ne 'host') {
    fvm flutter pub get | Out-Null; must "pub get of $part"
    fvm dart run portdeck_api:build --key $key --output "$to\portlets"; must "building $part"
    continue
  }
  Copy-Item portal.json, icon.png $to -ErrorAction Stop
  fvm dart run portdeck:check "$to\portal.json"; must 'checking portal.json'
  fvm flutter build windows --release; must 'building the app'
  # Fails while the app of the last build still runs.
  if (Test-Path "$to\Workshop") { Remove-Item "$to\Workshop" -Recurse -Force -ErrorAction Stop }
  Copy-Item build\windows\x64\runner\Release "$to\Workshop" -Recurse -ErrorAction Stop
}
Write-Output "Built into $to. Start it with: example\start.ps1"
