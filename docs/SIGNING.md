# Code signing: getting rid of the "unknown app" warnings

Windows and macOS warn about downloaded apps that aren't **code-signed**. A code signature is a
certificate tied to a verified person or company. A license file or a EULA doesn't affect these
warnings; only a signature does.

| | Without signing (current beta) | With signing |
|---|---|---|
| Windows | SmartScreen: "Windows protected your PC", publisher "Unknown" | Your name shown as publisher; SmartScreen warnings fade as the signed builds build reputation |
| macOS | Gatekeeper: "can't be opened" / "Apple could not verify..." | Opens normally (Developer ID + Apple notarization) |

The certificates are tied to **your verified identity** and cost money, so the developer has to buy
and set them up. The build scripts already do the rest: once the settings below exist, every
`build_windows.ps1` / `build_macos.ps1` run signs automatically. Without them, the builds still
work and print a warning that signing is off.

Secrets never go in the repo. Put them in **`tools/build/signing.local.ps1`** (git-ignored); copy
`tools/build/signing.example.ps1` to start. Keep `.pfx`, `.p12` and `.p8` files outside the
project folder: the project folder is in OneDrive and gets synced.

---

## Windows

Pick **one** option.

### Option A: Microsoft Artifact Signing (formerly "Trusted Signing"). Cheapest; recommended if eligible

- Individual developers must be located in the **United States or Canada**. Organizations in more
  countries can use it.
- Monthly Azure subscription, about $10/month for the Basic tier. Check the
  [Azure pricing page](https://azure.microsoft.com/pricing/details/artifact-signing/) for the current price.
- Identity validation takes 1 to 30 business days.
- Docs: <https://learn.microsoft.com/azure/artifact-signing/quickstart>

1. Create an Azure account with an **Individual** billing account. Your legal name and address must
   match your government ID.
2. In the Azure portal, create an **Artifact Signing account**, run **Identity validation**
   (Public Trust, individual), then create a **Certificate profile** (Public Trust).
3. Give your own Azure user the role **Artifact Signing Certificate Profile Signer** on that account.
4. Install the signing client tools (signtool + the signing library) and the Azure CLI:
   ```powershell
   winget install -e --id Microsoft.Azure.ArtifactSigningClientTools
   winget install -e --id Microsoft.AzureCLI
   ```
5. Create a `metadata.json` somewhere outside the project, for example `C:\signing\metadata.json`:
   ```json
   { "Endpoint": "https://eus.codesigning.azure.net/",
     "CodeSigningAccountName": "<your account name>",
     "CertificateProfileName": "<your certificate profile name>" }
   ```
   Use the endpoint for the region you picked. The portal shows it on the account's overview page.
6. In `tools/build/signing.local.ps1`:
   ```powershell
   $env:SEGFAULT96_SIGN = "azure"
   $env:SEGFAULT96_AZURE_METADATA = "C:\signing\metadata.json"
   ```
7. Before each build, run `az login`. Then run `powershell -File tools/build/build_windows.ps1`.
   If the build says it can't find signtool or the signing library, set `SEGFAULT96_SIGNTOOL` and
   `SEGFAULT96_AZURE_DLIB` in `signing.local.ps1`. They are the full paths to `signtool.exe` and to the
   x64 `*Dlib.dll` in the client tools' install folder.

### Option B: a code-signing certificate from a certificate authority

You can buy an OV ("organization/individual validated") code-signing certificate from a CA such as
Certum, SSL.com, Sectigo or DigiCert. Certum has a low-cost **open source developer** certificate
that fits this public repo. Since 2023 the private key must live on a USB token or in the CA's
cloud HSM, so you can't just download a file.

- **USB token** (the usual case): plug it in, then find the certificate's thumbprint with
  `Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert`. In `signing.local.ps1`:
  ```powershell
  $env:SEGFAULT96_SIGN = "store"
  $env:SEGFAULT96_SIGN_THUMBPRINT = "<thumbprint>"
  ```
- **A .pfx file** (if your CA gives you one):
  ```powershell
  $env:SEGFAULT96_SIGN = "pfx"
  $env:SEGFAULT96_SIGN_PFX = "C:\signing\codesign.pfx"
  $env:SEGFAULT96_SIGN_PFX_PASSWORD = "<password>"
  ```

### What gets signed

`build_windows.ps1` signs the game exe (`SEGFAULT96.exe`, before it goes into the installer and the
portable zip), `Setup.exe`, and the uninstaller inside it. Every signature uses SHA-256 with an
RFC 3161 timestamp, so it stays valid after the certificate expires. At the end, the script prints
each file's signature status.

> SmartScreen reputation: the publisher name appears straight away, but SmartScreen decides how
> trusted a publisher is from download history. A newly signed app can still show the blue warning
> until enough people have downloaded and run it. Keep signing every build with the same identity.

---

## macOS (works from this Windows PC)

You need the **Apple Developer Program**, which costs $99/year:
<https://developer.apple.com/programs/enroll/>. Individuals can enroll; your legal name becomes the
publisher.

The build uses **rcodesign**, an open-source re-implementation of Apple's signing tools that runs
on Windows. Godot calls it to sign the app with hardened runtime and submit it to Apple's notary
service.

1. **rcodesign:** download `apple-codesign-<version>-x86_64-pc-windows-msvc.zip` from
   <https://github.com/indygreg/apple-platform-rs/releases>. Unzip it to, for example,
   `C:\signing\rcodesign\rcodesign.exe`.
2. **Developer ID Application certificate.** Create a key and a signing request using the
   `openssl` that comes with Git Bash:
   ```bash
   cd /c/signing
   openssl genrsa -out devid.key 2048
   openssl req -new -key devid.key -out devid.csr -subj "/CN=Your Name/C=US"
   ```
   - Go to developer.apple.com > Certificates, IDs & Profiles > Certificates > **+**.
   - Choose **Developer ID Application**, upload `devid.csr`, and download the `.cer` file.
   - Then bundle the key and the certificate into a `.p12`:
   ```bash
   openssl x509 -inform DER -in developerID_application.cer -out devid.pem
   openssl pkcs12 -export -inkey devid.key -in devid.pem -out devid.p12
   ```
   If rcodesign later can't read the `.p12`, re-run the last command with `-legacy` added.
3. **Notarization API key:**
   - Go to App Store Connect > Users and Access > Integrations > **App Store Connect API**.
   - Create a team key with the **Developer** role.
   - Download the `.p8` file (Apple lets you download it only once).
   - Note the **Key ID** and the **Issuer ID**.
4. In `tools/build/signing.local.ps1`:
   ```powershell
   $env:SEGFAULT96_RCODESIGN = "C:\signing\rcodesign\rcodesign.exe"
   $env:GODOT_MACOS_CODESIGN_CERTIFICATE_FILE = "C:\signing\devid.p12"
   $env:GODOT_MACOS_CODESIGN_CERTIFICATE_PASSWORD = "<p12 password>"
   $env:GODOT_MACOS_NOTARIZATION_API_UUID = "<Issuer ID>"
   $env:GODOT_MACOS_NOTARIZATION_API_KEY_ID = "<Key ID>"
   $env:GODOT_MACOS_NOTARIZATION_API_KEY = "C:\signing\AuthKey_<KeyID>.p8"
   ```
5. Run `powershell -File tools/build/build_macos.ps1`.
   - For this export only, the script switches the "macOS" preset from ad-hoc signing to rcodesign
     signing and notarization, then puts the preset back.
   - It prints the notarization request ID. Apple usually finishes within an hour. Check with:
     ```powershell
     C:\signing\rcodesign\rcodesign.exe notary-log --api-issuer <Issuer ID> --api-key <Key ID> --api-key-path C:\signing\AuthKey_<KeyID>.p8 <request ID>
     ```
   - Ship the zip only after the log says **Accepted**.
   - The notarization ticket isn't stapled inside the zip, so testers need to be online the first time
     they open the app. Gatekeeper fetches the ticket from Apple.

Once a notarized build ships, remove the right-click > Open / `xattr` steps from
`tools/installer/beta_readme_mac.txt` and the README.

---

## Steam

Steam doesn't require signing. Games installed through the Steam client don't carry the
"downloaded from the internet" flag, so testers on Steam mostly won't see these prompts. Signing
still matters for anything shared as a direct download, like the beta installer and the zips.
