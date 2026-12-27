; Inno Setup 6 Installer Script for Downhill Racing 2027 v1.0.0 (Windows x64)
; Per-user default install (no admin required unless user chooses all-users in dialog).
; Saves & settings remain safely in %APPDATA%\Godot\app_userdata\Downhill Racing 2027\

#define MyAppName "Downhill Racing 2027"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Downhill Racing 2027 Studio"
#define MyAppURL "https://github.com/TASIN8787/Downhill-Racing-2027"
#define MyAppExeName "DownhillRacing2027.exe"
#define MyRtxLauncher "Launch_Ultra_RTX_ForwardPlus.bat"

[Setup]
AppId={{135D9A54-F178-4A89-9D01-464AA4A59E1C}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
LicenseFile=..\ASSETS_LICENSES.md
OutputDir=..\artifacts\release
OutputBaseFilename=DownhillRacing2027-Setup-1.0.0-win64
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
WizardImageFile=wizard_banner.bmp
WizardSmallImageFile=wizard_small.bmp
WizardStyle=modern
Compression=lzma2/fast
SolidCompression=yes
DiskSpanning=yes
SlicesPerDisk=1
DiskSliceSize=1900000000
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
Name: "{group}\{#MyAppName} (Ultra RTX Forward+)"; Filename: "{app}\{#MyRtxLauncher}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{group}\Licenses & Credits"; Filename: "{app}\LICENSES.txt"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
