# Runs one automated play-test: parse-checks all scripts, then plays the scenario windowed
# (rendering is needed for screenshots). Usage:  powershell -File tools/test/run_test.ps1 m4
param([string]$Name = "m1", [string]$Godot = $env:GODOT)
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction SilentlyContinue).Source }
if (-not $Godot) { Write-Error "Set GODOT to your Godot 4 console executable"; exit 1 }
$root = Resolve-Path "$PSScriptRoot/../.."
$errors = & $Godot --headless --path $root --import 2>&1 | Select-String 'Parse Error|Compile Error'
if ($errors) { $errors; Write-Error "Script errors - not running the test"; exit 1 }
& $Godot --path $root -- "--autotest=$Name" 2>&1 | Select-String '\[test\]|\[level\]|SCRIPT ERROR|ERROR:'
