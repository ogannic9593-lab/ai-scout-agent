#ifndef MyAppVersion
  #define MyAppVersion "2.4.0"
#endif
#ifndef ReleaseDir
  #define ReleaseDir "..\app\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{9E5A14B1-7D28-4C32-B9D4-7A1E8F3D02A1}
AppName=AI Scout Club
AppVersion={#MyAppVersion}
AppPublisher=AI Scout Club
AppSupportURL=https://github.com/ogannic9593-lab/ai-scout-agent
AppUpdatesURL=https://github.com/ogannic9593-lab/ai-scout-agent/releases
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany=AI Scout Club
VersionInfoDescription=AI Scout Club Desktop Installer
VersionInfoProductName=AI Scout Club
DefaultDirName={localappdata}\Programs\AI Scout Club
DefaultGroupName=AI Scout Club
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir=..
OutputBaseFilename=ai-scout-agent-setup
Compression=lzma2/normal
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\AI Scout Club"; Filename: "{app}\ai_scout_agent.exe"
Name: "{autodesktop}\AI Scout Club"; Filename: "{app}\ai_scout_agent.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\ai_scout_agent.exe"; Description: "{cm:LaunchProgram,AI Scout Club}"; Flags: nowait postinstall skipifsilent
