; SEGFAULT '96 - Windows installer (Inno Setup 6).
; Built by tools/build/build_windows.ps1, which passes the version: /DAppVersion=0.9.0-beta
; Per-user install (no admin rights needed), Start-menu shortcut, optional desktop shortcut,
; and an uninstaller in Settings > Apps.

#ifndef AppVersion
  #define AppVersion "0.9.0-beta"
#endif
#define AppName "SEGFAULT '96"
#define AppExe "SEGFAULT96.exe"

[Setup]
AppId={{6B1F3A52-96D1-4C3E-9E5A-5E6F96AB0096}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=SEGFAULT 96
DefaultDirName={localappdata}\Programs\SEGFAULT 96
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\build\installer
OutputBaseFilename=SEGFAULT96-{#AppVersion}-Setup
SetupIconFile=..\..\icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
InfoBeforeFile=beta_readme.txt
; build_windows.ps1 defines SIGN (and the "segsign" tool) when code signing is configured, so
; Setup.exe and the uninstaller inside it are Authenticode-signed too.
#ifdef SIGN
SignTool=segsign
SignedUninstaller=yes
#endif

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "..\..\build\windows\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "beta_readme.txt"; DestDir: "{app}"; DestName: "BETA README.txt"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{group}\Beta README"; Filename: "{app}\BETA README.txt"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Play {#AppName} now"; Flags: nowait postinstall skipifsilent
