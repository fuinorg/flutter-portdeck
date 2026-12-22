# Starts the prototype: the small service of the feed module, and the host. Both end with the window.
$at = $PSScriptRoot
$env:POC_FEED_PORT_FILE = Join-Path $env:TEMP "poc-feed-$PID.port"
if (-not $env:POC_LOG) { $env:POC_LOG = "$at\log.txt" }
$service = Start-Process "$at\feed-service.exe" "`"$env:POC_FEED_PORT_FILE`"" -WindowStyle Hidden -PassThru
try {
  $app = Start-Process "$at\host\poc_host.exe" -PassThru; $null = $app.Handle; $app.WaitForExit()
  Add-Content $env:POC_LOG "POC ended with $($app.ExitCode)"
} finally {
  Stop-Process -Id $service.Id -EA SilentlyContinue
  Remove-Item $env:POC_FEED_PORT_FILE -EA SilentlyContinue
}
