# Builds the example into a folder of its own and lets the app check itself twice, with both portlets loaded. A window shows for
# some seconds. The key is made for this run alone. Ends with 1 on a fault.
# usage: powershell -ExecutionPolicy Bypass -File example\check.ps1
# What a program writes to standard error is no fault here, its exit code is.
$ErrorActionPreference = 'Continue'
$here = $PSScriptRoot; $W = "$here\build\check"; $H = "$W\home"
foreach ($each in $H, "$W\data") { if (Test-Path $each) { Remove-Item $each -Recurse -Force } }
mkdir "$W\host", $H -Force | Out-Null
$secret = Join-Path $env:TEMP "portdeck-$([guid]::NewGuid())"; mkdir $secret | Out-Null
try {
  $env:PORTDECK_KEY = "$secret\key"; $env:PORTDECK_BUILD = $H
  & "$here\build.ps1" orders machines
  if ($LASTEXITCODE -ne 0) { exit 1 }
} finally { Remove-Item $secret -Recurse -Force }
# The same app with another main and a runner that can click.
robocopy "$here\host" "$W\host" /MIR /XD build .dart_tool ephemeral /NFL /NDL /NJH /NJS | Out-Null
$yaml = [IO.File]::ReadAllText("$W\host\pubspec.yaml").Replace('../../packages/', '../../../../packages/')
[IO.File]::WriteAllText("$W\host\pubspec.yaml", $yaml)
Copy-Item "$here\..\packages\portdeck\check\flutter_window.cpp" "$W\host\windows\runner\"
Set-Location "$W\host"
fvm flutter build windows --release -t lib/check.dart
if ($LASTEXITCODE -ne 0) { exit 1 }
Copy-Item "$here\host\portal.json", "$here\host\icon.png" $H
$env:PORTDECK_HOME = $H; $env:PORTDECK_DATA = "$W\data"
foreach ($part in 'first', 'again') {
  $env:PORTDECK_CHECK = $part
  $running = Start-Process build\windows\x64\runner\Release\portdeck_example_host.exe -PassThru
  $null = $running.Handle; $running.WaitForExit()
  if ($running.ExitCode -ne 0) { Add-Content "$H\log" "FAULT the app ended with $($running.ExitCode)" }
}
$log = Get-Content "$H\log" -Encoding UTF8; $log
if (@($log -like 'All good*').Count -ne 2 -or @($log -like 'FAULT*').Count -gt 0) { exit 1 }
exit 0
