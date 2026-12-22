# Builds the prototype on Windows into ..\out. Needs Flutter, the Visual Studio Build Tools 2022 with C++, and Rust.
# usage: powershell -ExecutionPolicy Bypass -File windows\build.ps1
$ErrorActionPreference = 'Continue'
$S = Split-Path $PSScriptRoot; $O = "$S\out"; $W = "$S\work"; mkdir $W -Force | Out-Null
$env:CMAKE_BUILD_PARALLEL_LEVEL = 4; $env:CI = 'true'
$F = Split-Path (Split-Path (Get-Command flutter).Source)
$E = "$F\bin\cache\artifacts\engine\windows-x64-release"
$VC = "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
function must($what) { if ($LASTEXITCODE -ne 0) { "FAILED: $what ($LASTEXITCODE)"; exit 1 } }
function app($name, $version) {
  $p = "$W\$name"
  if (-not (Test-Path "$p\windows")) { flutter create --platforms=windows --project-name "poc_$name" --org org.example.poc $p | Out-Null; must "create $name" }
  Remove-Item "$p\test" -Recurse -EA SilentlyContinue
  Copy-Item "$S\$name\lib\*.dart" "$p\lib\"
  if ($name -eq 'host') {
    Copy-Item "$S\windows\flutter_window.*", "$S\api\module_api.h" "$p\windows\runner\"
    $m = "$p\windows\runner\main.cpp"
    (Get-Content $m -Raw).Replace('L"poc_host"', 'L"Module trial"').Replace('size(1280, 720)', 'size(1100, 720)') | Set-Content $m
    $c = "$p\windows\CMakeLists.txt"; $t = Get-Content $c -Raw
    if ($t -notmatch 'MSVC_RUNTIME') { $t.Replace('project(poc_host LANGUAGES CXX)', "project(poc_host LANGUAGES CXX)`nset(CMAKE_MSVC_RUNTIME_LIBRARY `"MultiThreaded`")") | Set-Content $c }
  }
  Push-Location $p
  $t = [Diagnostics.Stopwatch]::StartNew()
  flutter build windows --release --dart-define=VERSION=$version 2>&1 | Select-Object -Last 12 | ForEach-Object { "$_" }
  must "build $name"; "-- $name $version built in $([int]$t.Elapsed.TotalSeconds) s"
  Pop-Location
}
function library($to, $import) {
  Push-Location $W
  "@call `"$VC`" >nul`r`n@cl /nologo /std:c++17 /O2 /MT /W3 /EHsc /LD /I`"$S\api`" /I`"$E`" `"$S\windows\module_shell.cc`" /Fe:`"$to`" /link `"$import`" user32.lib" | Set-Content shell.cmd -Encoding ascii
  cmd /c shell.cmd; must "module.dll"
  Pop-Location
}
function module($name, $shown, $version, $to) {
  app $name $version
  $b = "$W\$name\build\windows\x64\runner\Release\data"; $d = "$to\$name"; mkdir $d -Force | Out-Null
  Copy-Item "$b\app.so" $d; Copy-Item "$b\flutter_assets" $d -Recurse; Copy-Item "$S\icons\$name.png" "$d\icon.png"
  Copy-Item "$W\module.dll" $d
  [IO.File]::WriteAllText("$d\module.json", "{`"id`": `"$name`", `"name`": `"$shown`", `"icon`": `"icon.png`", `"library`": `"module.dll`"}")
}
if (Test-Path $O) { Remove-Item $O -Recurse -Force }
mkdir "$O\modules", "$O\exchange" | Out-Null
library "$W\module.dll" "$E\flutter_windows.dll.lib"
app host 1
Copy-Item "$W\host\build\windows\x64\runner\Release" "$O\host" -Recurse
module form 'Form' 1 "$O\modules"
module feed 'Service feed' 1 "$O\modules"
module form 'Form' 2 "$O\exchange"
module tasks 'Tasks (Rust)' 1 "$O\modules"
cargo build --release --locked --manifest-path "$S\tasks\backend\Cargo.toml" --target-dir "$W\tasks-backend"; must 'tasks_backend.dll'
Copy-Item "$W\tasks-backend\release\tasks_backend.dll" "$O\modules\tasks"
dart compile exe "$S\service\feed_service.dart" -o "$O\feed-service.exe"; must 'service'
Copy-Item "$S\windows\start.cmd", "$S\windows\start.ps1" $O
Get-ChildItem $O | ForEach-Object { "{0} {1:N1} MB" -f $_.Name, ((Get-ChildItem $_.FullName -Recurse -File | Measure-Object Length -Sum).Sum / 1MB) }
'BUILD DONE'
