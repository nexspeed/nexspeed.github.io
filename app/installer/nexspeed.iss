; NexSpeed Windows installer (Inno Setup). Built by GitHub Actions.
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
[Setup]
AppId={{7B3E2C1A-5D4F-4E8B-9A61-3C2F8E7D1B90}
AppName=NexSpeed
AppVersion={#AppVersion}
AppPublisher=WSNex
AppPublisherURL=https://nexspeed.github.io/
DefaultDirName={localappdata}\Programs\NexSpeed
DefaultGroupName=NexSpeed
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename=NexSpeed-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
UninstallDisplayIcon={app}\nexspeed.exe
WizardStyle=modern

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\NexSpeed"; Filename: "{app}\nexspeed.exe"
Name: "{autodesktop}\NexSpeed"; Filename: "{app}\nexspeed.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Run]
Filename: "{app}\nexspeed.exe"; Description: "Open NexSpeed"; Flags: nowait postinstall
