# Starts the example that build.ps1 built.
$app = "$PSScriptRoot\build\app\Workshop\portdeck_example_host.exe"
if (-not (Test-Path $app)) { Write-Output 'Build it first: example\build.ps1'; exit 1 }
Start-Process $app
