# Builds three small portlets as teams would, and an app with the portal, and checks that the app finds, picks and loads them.
# Needs the C++ tools of Visual Studio and a desktop; a window shows for some seconds. Flutter comes from fvm. Ends with 1 on a
# fault.
# usage: powershell -ExecutionPolicy Bypass -File check\check.ps1         build and check
#                                                  check\check.ps1 keys    build and check the keyboard alone
#                                                  check\check.ps1 play    build, then leave the app open to try by hand;
#                                                                          `play again` and `keys again` do not build
param([string]$Part = '', [string]$Again = '')
# What a program writes to standard error is no fault here, its exit code is.
$ErrorActionPreference = 'Continue'
$here = $PSScriptRoot; $W = "$here\work"; $H = "$W\home"; $P = "$H\portlets"
$app = "$W\host\build\windows\x64\runner\Release\portdeck_example_host.exe"
$utf8 = New-Object Text.UTF8Encoding $false
function must($what) { if ($LASTEXITCODE -ne 0) { Write-Output "FAULT $what ended with $LASTEXITCODE"; exit 1 } }
function read_text($file) { [IO.File]::ReadAllText($file) }
function write_text($file, $text) { mkdir (Split-Path $file) -Force | Out-Null; [IO.File]::WriteAllText($file, $text, $utf8) }
function fill($from, $to, $words) { # copies text files and replaces the words in capitals
  foreach ($file in Get-ChildItem "$here\$from" -Recurse -File) {
    $text = read_text $file.FullName
    foreach ($word in $words.Keys) { $text = $text.Replace($word, $words[$word]) }
    write_text "$to$($file.FullName.Substring("$here\$from".Length))" $text
  }
}
function portlet($name, $version, $package, $start) {
  fill 'probe' "$W\$($name)_$version" ([ordered]@{ NAME = $name; VERSION = $version; GREETING = $package; START = $start })
  Push-Location "$W\$($name)_$version"
  fvm flutter pub get | Out-Null; must "pub get of $name $version"
  fvm dart run portdeck_api:build --output $P; must "building $name $version"
  Pop-Location
}
function sign($key) { # and folders
  Push-Location "$W\one_1.0.0"
  fvm dart run portdeck_api:sign --key $key @args | Out-Null; must 'signing'
  Pop-Location
}
function example_host { # the example host with the check in place of its own code
  $from = Resolve-Path "$here\..\..\..\example\host"
  robocopy $from "$W\host" /MIR /XD build .dart_tool ephemeral lib /XF pubspec.lock /NFL /NDL /NJH /NJS | Out-Null
  $yaml = (read_text "$from\pubspec.yaml").Replace('../../packages/', '../../../../')
  write_text "$W\host\pubspec.yaml" "$yaml`ndependency_overrides:`n  portdeck_api:`n    path: ../../../../portdeck_api`n"
  write_text "$W\host\lib\main.dart" (read_text "$here\host.dart")
  Copy-Item "$here\flutter_window.cpp" "$W\host\windows\runner\"
  Push-Location "$W\host"
  fvm flutter build windows --release; must 'building the app'
  Pop-Location
}
function change($file, $words) { $text = read_text $file; foreach ($each in $words.Keys) { $text = $text.Replace($each, $words[$each]) }; write_text $file $text }
function like_two($name, $version, $words) { # a portlet with the description of "two" and without anything else
  $to = "$P\org.example.$name\$version"
  write_text "$to\portlet.json" (read_text "$P\org.example.two\1.0.0\portlet.json")
  change "$to\portlet.json" $words
  $to
}
function library_of_version_2($to) {
  $studio = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  write_text "$W\other.c" '__declspec(dllexport) const unsigned* portdeck_portlet_api(void) { static const unsigned api[16] = {2}; return api; }'
  write_text "$W\other.cmd" ("@call `"$studio\VC\Auxiliary\Build\vcvars64.bat`" >nul`r`n" +
    "@cl /nologo /LD `"$W\other.c`" `"/Fo$W\other.obj`" `"/Fe$to`" /link `"/IMPLIB:$W\other.lib`"`r`n")
  cmd /c "$W\other.cmd" | Out-Null; must 'compiling a library of another version'
}
function run($what) {
  $env:PORTDECK_HOME = $H; $env:PORTDECK_CHECK = $what
  $running = Start-Process $app -PassThru; $null = $running.Handle; $running.WaitForExit()
  if ($running.ExitCode -ne 0) { Add-Content "$H\log" "FAULT the app ended with $($running.ExitCode)" }
}

if ($Again -ne 'again') {
  if (Test-Path $H) { Remove-Item $H -Recurse -Force }
  mkdir "$P", "$H\keys" -Force | Out-Null
  foreach ($version in '1.0.0', '2.0.0') { fill 'greeting' "$W\greeting_$version" @{ VERSION = $version } }
  example_host
  portlet one 1.0.0 1.0.0 with-app
  portlet one 2.0.0 2.0.0 with-app
  portlet two 1.0.0 1.0.0 on-open
  # One for another Flutter, and one whose library is none.
  $flutter = (read_text "$P\org.example.two\1.0.0\portlet.json" | ConvertFrom-Json).flutter
  $other = like_two two 2.0.0 ([ordered]@{ '"1.0.0"' = '"2.0.0"'; "`"flutter`": `"$flutter`"" = '"flutter": "1.0.0"' })
  $broken = like_two broken 1.0.0 @{ 'example.two' = 'example.broken'; 'two:all' = 'broken:all'; '"address": "two"' = '"address": "broken"' }
  foreach ($each in $other, $broken) { write_text "$each\module.dll" 'none' }
  # Those with a library that is no portlet's, with one that speaks another version, and without its code. Their names are the
  # reasons the app has to give.
  $wrong = foreach ($each in @('library', 'its library is not that of a portlet'),
      @('version', 'its library speaks version 2 of the portlet API, the app version 1'),
      @('files', 'the portlet lacks app.so or flutter_assets')) {
    $name = "wrong$($each[0])"
    like_two $name 1.0.0 @{ 'example.two' = "example.$name"; 'two:all' = "$($name):all"; '"address": "two"' = "`"address`": `"$name`""; '"name": "Probe two"' = "`"name`": `"$($each[1])`"" }
  }
  Copy-Item "$env:SystemRoot\System32\version.dll" "$($wrong[0])\module.dll"
  library_of_version_2 "$($wrong[1])\module.dll"
  Copy-Item "$P\org.example.two\1.0.0\module.dll" $wrong[2]
  # An update for later, and one of a stranger.
  if (Test-Path "$W\later") { Remove-Item "$W\later" -Recurse -Force }
  foreach ($copy in @("$W\later\3.0.0", '3.0.0'), @("$P\org.example.one\9.0.0", '9.0.0')) {
    mkdir (Split-Path $copy[0]) -Force | Out-Null
    Copy-Item "$P\org.example.one\2.0.0" $copy[0] -Recurse
    change "$($copy[0])\portlet.json" @{ '"version": "2.0.0"' = "`"version`": `"$($copy[1])`"" }
  }
  # The keys are made anew each time; the private ones never lie in the repository and are gone right after.
  $secret = Join-Path $env:TEMP "portdeck-$([guid]::NewGuid())"; mkdir $secret | Out-Null
  try {
    Push-Location "$W\one_1.0.0"
    foreach ($who in 'maker', 'stranger') { fvm dart run portdeck_api:key "$secret\$who" | Out-Null; must 'making a key' }
    Pop-Location
    Copy-Item "$secret\maker.pub" "$H\keys\"
    sign "$secret\stranger" "$P\org.example.one\9.0.0"
    sign "$secret\maker" "$P\org.example.one\1.0.0" "$P\org.example.one\2.0.0" "$P\org.example.two\1.0.0" $other $broken @wrong "$W\later\3.0.0"
  } finally { Remove-Item $secret -Recurse -Force }
  write_text "$H\portal.json" '{"id": "org.example.check", "name": "Check", "version": "1.0.0", "menu": ["org.example.one", "org.example.two"], "portlets": {"folders": ["portlets"], "trustedKeys": ["keys/maker.pub"]}}'
}
if ($Part -eq 'play') {
  Write-Output "The portlets are in $P"; $env:PORTDECK_HOME = $H; Remove-Item Env:PORTDECK_CHECK -ErrorAction SilentlyContinue
  Start-Process $app -Wait; exit
}
if (Test-Path "$H\log") { Remove-Item "$H\log" }
function good($times) {
  $log = Get-Content "$H\log" -Encoding UTF8; $log
  if (@($log -like 'All good*').Count -ne $times -or @($log -like 'FAULT*').Count -gt 0) { exit 1 }
  exit 0
}
if ($Part -eq 'keys') { run keys; good 1 }
run first; run keys; run back
# An update: a new folder beside the others.
Copy-Item "$W\later\3.0.0" "$P\org.example.one\3.0.0" -Recurse
run update
Remove-Item "$P\org.example.one\3.0.0" -Recurse -Force
if (@((Get-Content "$H\log") -like 'ok*it fails in words*').Count -ne 3) { Add-Content "$H\log" 'FAULT not all that cannot start were tried' }
good 4
