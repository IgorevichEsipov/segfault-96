# Builds the macOS port from Windows: a universal (Intel + Apple Silicon) "SEGFAULT '96.app" via the
# "macOS" preset, then assembles the shipping folder
# release/SEGFAULT96-<version>-macOS/ (app zip, Mac readme, credits, SHA-256 checksums).
# Needs: Godot 4.7.2 + its macOS export template (macos.zip in %APPDATA%\Godot\export_templates\4.7.2.stable).
# Signing: with an Apple Developer ID certificate + App Store Connect API key configured (see
# docs/SIGNING.md), the app is Developer ID signed (hardened runtime) and sent to Apple for
# notarization via rcodesign, all from Windows. Otherwise it is ad-hoc signed and Gatekeeper warns.
# Usage:  powershell -File tools/build/build_macos.ps1
param([string]$Godot = $env:GODOT)
$ErrorActionPreference = "Continue"   # Godot prints warnings on stderr; success is checked explicitly
$root = Resolve-Path "$PSScriptRoot/../.."
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction SilentlyContinue).Source }
if (-not $Godot) { Write-Error "Set GODOT to your Godot 4.7.2 executable (the console one is best)."; exit 1 }
if (-not (Test-Path "$env:APPDATA\Godot\export_templates\4.7.2.stable\macos.zip")) {
	Write-Error "macOS export template missing: install Godot 4.7.2 export templates (Editor > Manage Export Templates)."; exit 1 }

$version = (Select-String -Path "$root/project.godot" -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
$short = ($version -replace '[^0-9.].*$', '').TrimEnd('.')
Write-Host "SEGFAULT '96 $version (macOS)"
. "$PSScriptRoot/signing.ps1"
$macSign = Test-MacSigning
$rcodesign = $null
if ($macSign) {
	$rcodesign = Find-RCodesign
	if (-not $rcodesign) { Write-Error "rcodesign.exe not found: download it (see docs/SIGNING.md) and set SEGFAULT96_RCODESIGN"; exit 1 }
	Write-Host "Code signing: Developer ID + notarization (rcodesign: $rcodesign)"
} else {
	Write-Warning "Developer ID signing is OFF (see docs/SIGNING.md): the app is ad-hoc signed and Gatekeeper will warn testers."
}
# the app's version strings follow project.godot
$preset = "$root/export_presets.cfg"
$pc = [IO.File]::ReadAllText($preset)
$pc = $pc -replace 'application/short_version="[^"]*"', "application/short_version=`"$short`"" -replace 'application/version="[^"]*"', "application/version=`"$short`""
[IO.File]::WriteAllText($preset, $pc)
# Godot reads the rcodesign path from its editor settings; the preset switches from ad-hoc to
# rcodesign signing + notarization for this export only (certificate/key paths stay in env vars).
$edset = Get-ChildItem "$env:APPDATA\Godot\editor_settings-4*.tres" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
$edOrig = $null
if ($macSign) {
	if ($edset) {
		$edOrig = [IO.File]::ReadAllText($edset.FullName)
		$rc = $rcodesign -replace '\\', '/'
		$ed = if ($edOrig -match '(?m)^export/macos/rcodesign = ') { $edOrig -replace '(?m)^export/macos/rcodesign = .*$', "export/macos/rcodesign = `"$rc`"" }
			else { $edOrig.TrimEnd() + "`nexport/macos/rcodesign = `"$rc`"`n" }
		[IO.File]::WriteAllText($edset.FullName, $ed)
	} else { Write-Warning "Godot editor settings not found; open the Godot editor once, then re-run." }
	$signed = $pc -replace 'codesign/codesign=1', 'codesign/codesign=2' -replace 'notarization/notarization=0', 'notarization/notarization=1'
	[IO.File]::WriteAllText($preset, $signed)
}

New-Item -ItemType Directory -Force "$root/build/macos" | Out-Null
Remove-Item "$root/build/macos/SEGFAULT96.zip" -ErrorAction SilentlyContinue
Write-Host "[1/3] Importing assets..."
& $Godot --headless --path $root --import 2>&1 | Out-Null
Write-Host "[2/3] Exporting build/macos/SEGFAULT96.zip..."
try {
	$log = & $Godot --headless --path $root --export-release "macOS" "$root/build/macos/SEGFAULT96.zip" 2>&1
} finally {   # put the preset (ad-hoc) and editor settings back
	[IO.File]::WriteAllText($preset, $pc)
	if ($edOrig) { [IO.File]::WriteAllText($edset.FullName, $edOrig) }
}
if (-not (Test-Path "$root/build/macos/SEGFAULT96.zip")) { $log | Select-Object -Last 25; Write-Error "Export failed"; exit 1 }
$log | Select-String '^(ERROR|WARNING):' | Select-Object -First 10 | ForEach-Object { "  godot: $_" }
if ($macSign) {
	$log | Select-String 'Notariz|rcodesign|request UUID|Code Signing' | Select-Object -First 12 | ForEach-Object { "  godot: $_" }
	if (-not ($log | Select-String 'Notarization request UUID')) { Write-Error "Signing/notarization did not complete; see the messages above"; exit 1 }
	Write-Host "  Submitted to Apple. Notarization usually finishes within an hour; check it with:"
	Write-Host "    rcodesign notary-log --api-issuer <issuer> --api-key <key id> <request UUID>"
	Write-Host "  Testers need to be online the first time they open the app (Gatekeeper fetches the ticket)."
}

Write-Host "[3/3] Assembling the shipping folder..."
$ship = "$root/release/SEGFAULT96-$version-macOS"
if (Test-Path $ship) { Remove-Item -Recurse -Force $ship }
New-Item -ItemType Directory -Force $ship | Out-Null
Copy-Item "$root/build/macos/SEGFAULT96.zip" "$ship/SEGFAULT96-$version-macOS.zip"
Copy-Item "$root/tools/installer/beta_readme_mac.txt" "$ship/README.txt"
Copy-Item "$root/CREDITS.md" "$ship/CREDITS.txt"
$sums = Get-ChildItem $ship -File | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | ForEach-Object {
	"{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name }
Set-Content "$ship/SHA256SUMS.txt" $sums -Encoding ASCII
Get-ChildItem $ship -File | ForEach-Object { "{0,-44} {1,8:N1} MB" -f $_.Name, ($_.Length / 1MB) }
Write-Host "Shipping folder: $ship"
