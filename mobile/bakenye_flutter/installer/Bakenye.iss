#define MyAppName "Bakenye"
#ifndef MyAppVersion
  #define MyAppVersion "0.1.0"
#endif

[Setup]
AppId={{8F0C9A4B-2E9D-4B65-9F4B-61F3E4D0A2B7}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=Bakenye
DefaultDirName={localappdata}\Programs\Bakenye
DefaultGroupName=Bakenye
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesInstallIn64BitMode=x64
OutputDir=..\build\installer
OutputBaseFilename=Bakenye-Setup
SetupIconFile=
UninstallDisplayIcon={app}\bakenye.exe
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
Uninstallable=yes
UninstallPreviousVersion=yes
UsePreviousAppDir=yes
Compression=lzma2
SolidCompression=yes

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Bakenye"; Filename: "{app}\bakenye.exe"
Name: "{autodesktop}\Bakenye"; Filename: "{app}\bakenye.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\bakenye.exe"; Description: "Launch Bakenye"; Flags: postinstall nowait skipifsilent
