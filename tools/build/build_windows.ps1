# Builds the Windows release: build/windows/SEGFAULT96.exe (single file, data embedded) and the
# installer build/installer/SEGFAULT96-<version>-Setup.exe, then assembles the shipping folder
# release/SEGFAULT96-<version>/ (installer, portable copy + zip, readme, credits, SHA-256 checksums).
# Needs: Godot 4.7.2 + its export templates, and Inno Setup 6 (winget install JRSoftware.InnoSetup).
# Signing: if tools/build/signing.local.ps1 (or SEGFAULT96_SIGN env vars) is set up, the game exe, the
# installer and its uninstaller are Authenticode-signed. See docs/SIGNING.md.
# Usage:  powershell -File tools/build/build_windows.ps1
param([string]$Godot = $env:GODOT)
$ErrorActionPreference = "Continue"   # Godot prints warnings on stderr; success is checked explicitly
$root = Resolve-Path "$PSScriptRoot/../.."
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction SilentlyContinue).Source }
if (-not $Godot) { Write-Error "Set GODOT to your Godot 4.7.2 executable (the console one is best)."; exit 1 }
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "C:\Program Files (x86)\Inno Setup 6\ISCC.exe") |
	Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { Write-Error "Inno Setup 6 not found: winget install JRSoftware.InnoSetup"; exit 1 }
. "$PSScriptRoot/signing.ps1"
$signMode = Get-WinSignMode
if ($signMode) { Write-Host "Code signing: $signMode" } else { Write-Warning "Code signing is OFF (see docs/SIGNING.md): Windows SmartScreen will warn testers." }

$version = (Select-String -Path "$root/project.godot" -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
Write-Host "SEGFAULT '96 $version"
# the exe's file/product version follow project.godot (0.11.0-beta -> 0.11.0.0)
$num = ($version -replace '[^0-9.].*$', '').TrimEnd('.')
while (($num.Split('.')).Count -lt 4) { $num += '.0' }
$preset = "$root/export_presets.cfg"
$pc = [IO.File]::ReadAllText($preset)
$pc = $pc -replace 'application/file_version="[^"]*"', "application/file_version=`"$num`"" -replace 'application/product_version="[^"]*"', "application/product_version=`"$num`""
[IO.File]::WriteAllText($preset, $pc)
New-Item -ItemType Directory -Force "$root/build/windows", "$root/build/installer" | Out-Null
Remove-Item "$root/build/windows/SEGFAULT96.exe" -ErrorAction SilentlyContinue

Write-Host "[1/4] Importing assets..."
& $Godot --headless --path $root --import 2>&1 | Out-Null

Write-Host "[2/4] Exporting build/windows/SEGFAULT96.exe..."
$log = & $Godot --headless --path $root --export-release "Windows Desktop" "$root/build/windows/SEGFAULT96.exe" 2>&1
if (-not (Test-Path "$root/build/windows/SEGFAULT96.exe")) { $log | Select-Object -Last 20; Write-Error "Export failed"; exit 1 }
$log | Select-String '^(ERROR|WARNING):' | Select-Object -First 10 | ForEach-Object { "  godot: $_" }
if ($signMode -and -not (Invoke-WinSign "$root/build/windows/SEGFAULT96.exe")) { Write-Error "Signing the game exe failed"; exit 1 }

Write-Host "[3/4] Building the installer..."
$isccArgs = @("/Q", "/DAppVersion=$version")
if ($signMode) {   # Inno calls signing.ps1 for Setup.exe and the uninstaller it embeds
	$ps = (Get-Command powershell.exe).Source
	$isccArgs += @("/DSIGN", "/Ssegsign=`$q$ps`$q -NoProfile -ExecutionPolicy Bypass -File `$q$PSScriptRoot\signing.ps1`$q -Sign `$f")
}
& $iscc @isccArgs "$root/tools/installer/segfault96.iss"
if ($LASTEXITCODE -ne 0) { Write-Error "Inno Setup failed"; exit 1 }

Write-Host "[4/4] Assembling the shipping folder..."
$ship = "$root/release/SEGFAULT96-$version"
if (Test-Path $ship) { Remove-Item -Recurse -Force $ship }
$portable = "$ship/SEGFAULT96 (portable)"
New-Item -ItemType Directory -Force $portable | Out-Null
Copy-Item "$root/build/installer/SEGFAULT96-$version-Setup.exe" $ship
Copy-Item "$root/build/windows/SEGFAULT96.exe" $portable
Copy-Item "$root/tools/installer/beta_readme.txt" "$portable/README.txt"
Copy-Item "$root/tools/installer/beta_readme.txt" "$ship/README.txt"
Copy-Item "$root/CREDITS.md" "$ship/CREDITS.txt"
Copy-Item "$root/CREDITS.md" "$portable/CREDITS.txt"
Compress-Archive -Path "$portable/*" -DestinationPath "$ship/SEGFAULT96-$version-Portable.zip" -Force
$sums = Get-ChildItem $ship -File -Recurse | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | ForEach-Object {
	"{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.FullName.Substring($ship.Length + 1).Replace("\", "/") }
Set-Content "$ship/SHA256SUMS.txt" $sums -Encoding ASCII
Get-ChildItem $ship -Recurse -File | ForEach-Object { "{0,-58} {1,8:N1} MB" -f $_.FullName.Substring($ship.Length + 1), ($_.Length / 1MB) }
if ($signMode) {
	foreach ($f in @("$ship/SEGFAULT96-$version-Setup.exe", "$portable/SEGFAULT96.exe")) {
		$sig = Get-AuthenticodeSignature $f
		"  signature: {0,-34} {1}" -f (Split-Path $f -Leaf), $(if ($sig.SignerCertificate) { "$($sig.Status) - $($sig.SignerCertificate.Subject)" } else { "NOT SIGNED" })
	}
}
Write-Host "Shipping folder: $ship"
