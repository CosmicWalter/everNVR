#define AppVersion "0.6.0"
[Setup]
AppId=io.evernvr.host
AppName=everNVR
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\everNVR
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible or arm64
OutputBaseFilename=everNVR-0.6.0-windows
Compression=lzma2
SolidCompression=yes
[Files]
Source: "{#SourcePath}\setup.ps1"; DestDir: "{app}"
Source: "{#SourcePath}\payload\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
[Icons]
Name: "{autoprograms}\everNVR"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy RemoteSigned -NoExit -File ""{app}\setup.ps1"""
[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy RemoteSigned -NoExit -File ""{app}\setup.ps1"""; Description: "Open everNVR setup"; Flags: postinstall nowait skipifsilent
[UninstallRun]
Filename: "{sys}\schtasks.exe"; Parameters: "/End /TN everNVR"; Flags: runhidden
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN everNVR /F"; Flags: runhidden
