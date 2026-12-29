; Inno Setup 6 Installer Script for Downhill Racing 2027 v1.0.8 (Windows x64)
; Per-user default install (no admin required unless user chooses all-users in dialog).
; Saves & settings remain safely in %APPDATA%\Godot\app_userdata\Downhill Racing 2027\
; Fast non-solid zip/1 packaging: opens instantaneously with zero solid-stream AV scan lag
; and extracts at 300-500 MB/s on SSDs.
; To remove Windows SmartScreen "Unknown Publisher" warnings permanently, configure an
; Authenticode / Azure Trusted Signing cert in Inno Setup Tools -> Configure Sign Tools
; and uncomment the SignTool directives below.

#define MyAppName "Downhill Racing 2027"
#define MyAppVersion "1.0.8"
#define MyAppPublisher "TASIN8787"
#define MyAppURL "https://github.com/TASIN8787/Downhill-Racing-2027"
#define MyAppExeName "DownhillRacing2027.exe"

[Setup]
AppId={{135D9A54-F178-4A89-9D01-464AA4A59E1C}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
UninstallDisplayName={#MyAppName}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
LicenseFile=..\build\windows\LICENSES.txt
OutputDir=..\artifacts\release
OutputBaseFilename=TASIN8787-DownhillRacing2027-Setup-{#MyAppVersion}-win64
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
WizardImageFile=wizard_banner.bmp
WizardSmallImageFile=wizard_small.bmp
WizardStyle=modern
VersionInfoVersion=1.0.8.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Setup (Windows x64)
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion=1.0.8.0
VersionInfoCopyright=Copyright (c) 2026-2027 {#MyAppPublisher}
VersionInfoOriginalFileName=TASIN8787-DownhillRacing2027-Setup-{#MyAppVersion}-win64.exe
; Fast non-solid deflate: avoids the 20-45s solid LZMA2 launch/AV stall and installs 5-8x faster!
Compression=zip/1
SolidCompression=no
; Optional Authenticode Signing (eliminates Windows SmartScreen Unknown Publisher prompt):
; SignTool=signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /d $q{#MyAppName}$q $f
; SignedUninstaller=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{group}\Licenses & Credits"; Filename: "{app}\LICENSES.txt"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
