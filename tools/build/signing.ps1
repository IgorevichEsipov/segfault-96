# Code signing for the release builds. Dot-sourced by build_windows.ps1 / build_macos.ps1, and run
# directly by Inno Setup (via build_windows.ps1) to sign the installer and its uninstaller:
#     powershell -File tools/build/signing.ps1 -Sign <file.exe>
#
# Nothing secret lives in the repo. Settings come from environment variables, or from the
# git-ignored file tools/build/signing.local.ps1 (copy signing.example.ps1 to start).
# See docs/SIGNING.md for how to get the certificates.
#
# Windows: SEGFAULT96_SIGN selects the method
#   azure  - Microsoft Artifact Signing (formerly Trusted Signing). Needs signtool + the Artifact
#            Signing dlib (winget install -e --id Microsoft.Azure.ArtifactSigningClientTools) and
#            SEGFAULT96_AZURE_METADATA (path to your metadata.json). Sign in first with: az login
#   pfx    - a .pfx/.p12 code-signing certificate: SEGFAULT96_SIGN_PFX, SEGFAULT96_SIGN_PFX_PASSWORD
#   store  - a certificate in the Windows certificate store (incl. USB tokens): SEGFAULT96_SIGN_THUMBPRINT
#   (unset) - unsigned; the build still works but Windows SmartScreen will warn testers
# macOS (rcodesign, works from Windows; read by Godot itself):
#   GODOT_MACOS_CODESIGN_CERTIFICATE_FILE / _PASSWORD    Developer ID Application .p12 + password
#   GODOT_MACOS_NOTARIZATION_API_UUID / _API_KEY / _API_KEY_ID   App Store Connect API issuer, .p8, key id
#   SEGFAULT96_RCODESIGN                                 path to rcodesign.exe (else found on PATH)
param([string]$Sign)

$local = Join-Path $PSScriptRoot "signing.local.ps1"
if (Test-Path $local) { . $local }

$script:TimestampUrl = if ($env:SEGFAULT96_TIMESTAMP_URL) { $env:SEGFAULT96_TIMESTAMP_URL } else { "http://timestamp.digicert.com" }

function Get-WinSignMode {
	$m = "$env:SEGFAULT96_SIGN".Trim().ToLower()
	if ($m -in @("azure", "pfx", "store")) { return $m }
	if ($m) { Write-Warning "SEGFAULT96_SIGN='$m' is not azure, pfx or store; building unsigned." }
	return ""
}

function Find-SignTool {
	if ($env:SEGFAULT96_SIGNTOOL -and (Test-Path $env:SEGFAULT96_SIGNTOOL)) { return $env:SEGFAULT96_SIGNTOOL }
	$c = Get-Command signtool.exe -ErrorAction SilentlyContinue
	if ($c) { return $c.Source }
	$roots = @("$env:LOCALAPPDATA\Microsoft\MicrosoftArtifactSigningClientTools", "$env:LOCALAPPDATA\Microsoft\MicrosoftTrustedSigningClientTools",
		"${env:ProgramFiles(x86)}\Windows Kits\10\bin", "$env:ProgramFiles\Microsoft\ArtifactSigningClientTools")
	foreach ($r in $roots) {
		if (-not (Test-Path $r)) { continue }
		$hit = Get-ChildItem $r -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
			Where-Object { $_.FullName -match '\\x64\\' } | Sort-Object FullName -Descending | Select-Object -First 1
		if ($hit) { return $hit.FullName }
	}
	return $null
}

function Find-AzureDlib {
	if ($env:SEGFAULT96_AZURE_DLIB -and (Test-Path $env:SEGFAULT96_AZURE_DLIB)) { return $env:SEGFAULT96_AZURE_DLIB }
	foreach ($r in @("$env:LOCALAPPDATA\Microsoft\MicrosoftArtifactSigningClientTools", "$env:LOCALAPPDATA\Microsoft\MicrosoftTrustedSigningClientTools",
			"$env:ProgramFiles\Microsoft\ArtifactSigningClientTools", "$env:ProgramFiles\Microsoft\TrustedSigningClientTools")) {
		if (-not (Test-Path $r)) { continue }
		$hit = Get-ChildItem $r -Recurse -Filter "*Dlib.dll" -ErrorAction SilentlyContinue |
			Where-Object { $_.FullName -match 'x64' } | Select-Object -First 1
		if ($hit) { return $hit.FullName }
	}
	return $null
}

# Signs one Windows executable in place (SHA-256, RFC 3161 timestamp). Returns $true on success.
function Invoke-WinSign([string]$File) {
	$mode = Get-WinSignMode
	if (-not $mode) { return $false }
	if (-not (Test-Path $File)) { Write-Warning "sign: no such file $File"; return $false }
	switch ($mode) {
		"azure" {
			$st = Find-SignTool; $dlib = Find-AzureDlib; $meta = $env:SEGFAULT96_AZURE_METADATA
			if (-not $st) { Write-Warning "sign: signtool.exe not found (winget install -e --id Microsoft.Azure.ArtifactSigningClientTools)"; return $false }
			if (-not $dlib) { Write-Warning "sign: Artifact Signing dlib not found; set SEGFAULT96_AZURE_DLIB"; return $false }
			if (-not $meta -or -not (Test-Path $meta)) { Write-Warning "sign: SEGFAULT96_AZURE_METADATA must point at your metadata.json"; return $false }
			$ts = if ($env:SEGFAULT96_TIMESTAMP_URL) { $env:SEGFAULT96_TIMESTAMP_URL } else { "http://timestamp.acs.microsoft.com" }
			& $st sign /v /fd SHA256 /tr $ts /td SHA256 /dlib $dlib /dmdf $meta $File | Out-Host
			if ($LASTEXITCODE -ne 0) { Write-Warning "sign: signtool failed ($LASTEXITCODE)"; return $false }
		}
		"pfx" {
			$pfx = $env:SEGFAULT96_SIGN_PFX
			if (-not $pfx -or -not (Test-Path $pfx)) { Write-Warning "sign: SEGFAULT96_SIGN_PFX must point at your .pfx/.p12"; return $false }
			$pw = ConvertTo-SecureString "$env:SEGFAULT96_SIGN_PFX_PASSWORD" -AsPlainText -Force
			try {
				$cert = Get-PfxCertificate -FilePath $pfx -Password $pw -ErrorAction Stop
			} catch {   # Windows PowerShell 5.1 has no -Password: load it directly
				$cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($pfx, "$env:SEGFAULT96_SIGN_PFX_PASSWORD",
					[System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable)
			}
			$r = Set-AuthenticodeSignature -FilePath $File -Certificate $cert -HashAlgorithm SHA256 -TimestampServer $script:TimestampUrl -IncludeChain All
			if (-not $r.SignerCertificate) { Write-Warning "sign: $($r.StatusMessage)"; return $false }
		}
		"store" {
			$tp = "$env:SEGFAULT96_SIGN_THUMBPRINT" -replace '\s', ''
			$cert = Get-ChildItem Cert:\CurrentUser\My, Cert:\LocalMachine\My -CodeSigningCert -ErrorAction SilentlyContinue |
				Where-Object { $_.Thumbprint -eq $tp } | Select-Object -First 1
			if (-not $cert) { Write-Warning "sign: no code-signing certificate with thumbprint '$tp' in the certificate store"; return $false }
			$r = Set-AuthenticodeSignature -FilePath $File -Certificate $cert -HashAlgorithm SHA256 -TimestampServer $script:TimestampUrl -IncludeChain All
			if (-not $r.SignerCertificate) { Write-Warning "sign: $($r.StatusMessage)"; return $false }
		}
	}
	$sig = Get-AuthenticodeSignature $File
	if (-not $sig.SignerCertificate) { Write-Warning "sign: $File has no signature after signing"; return $false }
	Write-Host ("  signed {0}  ({1}; {2})" -f (Split-Path $File -Leaf), $sig.SignerCertificate.Subject, $sig.Status)
	return $true
}

# macOS: true when the Developer ID certificate and notarization key are configured.
function Test-MacSigning {
	$need = @("GODOT_MACOS_CODESIGN_CERTIFICATE_FILE", "GODOT_MACOS_CODESIGN_CERTIFICATE_PASSWORD",
		"GODOT_MACOS_NOTARIZATION_API_UUID", "GODOT_MACOS_NOTARIZATION_API_KEY", "GODOT_MACOS_NOTARIZATION_API_KEY_ID")
	$missing = $need | Where-Object { -not [Environment]::GetEnvironmentVariable($_) }
	if ($missing.Count -eq $need.Count) { return $false }
	if ($missing) { Write-Warning "macOS signing is half-configured; missing: $($missing -join ', '). Building ad-hoc signed."; return $false }
	return $true
}

function Find-RCodesign {
	if ($env:SEGFAULT96_RCODESIGN -and (Test-Path $env:SEGFAULT96_RCODESIGN)) { return $env:SEGFAULT96_RCODESIGN }
	$c = Get-Command rcodesign.exe -ErrorAction SilentlyContinue
	if ($c) { return $c.Source }
	return $null
}

if ($Sign) {
	if (Invoke-WinSign $Sign) { exit 0 } else { exit 1 }
}
