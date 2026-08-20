#define MyAppName "LagMic"
#define MyAppVersion "0.1.4"
#define MyAppPublisher "LagMic contributors"
#define MyAppExeName "LagMic.exe"

[Setup]
AppId={{0B59A845-9474-4904-B41D-95F7D8B71D56}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\LagMic
DefaultGroupName=LagMic
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
OutputDir=..\artifacts\release
OutputBaseFilename=LagMic-{#MyAppVersion}-win-x64-setup
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}

[Files]
Source: "..\artifacts\release\LagMic-{#MyAppVersion}-win-x64-self-contained\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\LagMic"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\LagMic"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch LagMic"; Flags: nowait postinstall skipifsilent
