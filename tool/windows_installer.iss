#ifndef AppVersion
#define AppVersion "0.0.0"
#endif
#ifndef SourceDir
#define SourceDir "build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
#define OutputDir "release"
#endif
#ifndef OutputBaseFilename
#define OutputBaseFilename "CovePlayer-windows-x64-installer"
#endif

[Setup]
AppId={{A8F7B4E2-0E3A-4F7E-A0EF-5B8F2DE5A9CB}
AppName=CovePlayer
AppVersion={#AppVersion}
AppPublisher=CovePlayer
AppPublisherURL=https://github.com/qianqi32/CovePlayer
DefaultDirName={localappdata}\Programs\CovePlayer
DefaultGroupName=CovePlayer
UninstallDisplayName=CovePlayer
UninstallDisplayIcon={app}\cove_player.exe
OutputDir={#OutputDir}
OutputBaseFilename={#OutputBaseFilename}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
CloseApplications=yes
RestartApplications=no

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "cove_config.json,CovePlayer.portable"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\CovePlayer"; Filename: "{app}\cove_player.exe"
Name: "{autodesktop}\CovePlayer"; Filename: "{app}\cove_player.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\cove_player.exe"; Description: "Launch CovePlayer"; Flags: nowait postinstall skipifsilent
