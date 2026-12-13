# Copy this file to tools/build/signing.local.ps1 (git-ignored) and fill in ONE Windows option and,
# if you have an Apple Developer ID, the macOS block. See docs/SIGNING.md.
# Keep the certificate/key files outside the project folder (it's synced to OneDrive).

# --- Windows option A: Microsoft Artifact Signing (run `az login` before building)
# $env:SEGFAULT96_SIGN = "azure"
# $env:SEGFAULT96_AZURE_METADATA = "C:\signing\metadata.json"

# --- Windows option B1: certificate on a USB token / in the Windows certificate store
# $env:SEGFAULT96_SIGN = "store"
# $env:SEGFAULT96_SIGN_THUMBPRINT = "0123456789ABCDEF0123456789ABCDEF01234567"

# --- Windows option B2: .pfx file
# $env:SEGFAULT96_SIGN = "pfx"
# $env:SEGFAULT96_SIGN_PFX = "C:\signing\codesign.pfx"
# $env:SEGFAULT96_SIGN_PFX_PASSWORD = "change-me"

# --- macOS: Developer ID + notarization through rcodesign
# $env:SEGFAULT96_RCODESIGN = "C:\signing\rcodesign\rcodesign.exe"
# $env:GODOT_MACOS_CODESIGN_CERTIFICATE_FILE = "C:\signing\devid.p12"
# $env:GODOT_MACOS_CODESIGN_CERTIFICATE_PASSWORD = "change-me"
# $env:GODOT_MACOS_NOTARIZATION_API_UUID = "00000000-0000-0000-0000-000000000000"
# $env:GODOT_MACOS_NOTARIZATION_API_KEY_ID = "ABC123DEFG"
# $env:GODOT_MACOS_NOTARIZATION_API_KEY = "C:\signing\AuthKey_ABC123DEFG.p8"
