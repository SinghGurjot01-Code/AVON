; AVON Programming Language — Official Windows GUI Setup Wizard (Inno Setup 6)
; Builds: dist\releases\avon-v<MyAppVersion>-windows-x86_64-setup.exe

#define MyAppName "AVON"
#ifndef MyAppVersion
  #define MyAppVersion "1.5.0"
#endif
#define MyAppPublisher "LaRoft"
#define MyAppURL "https://avon.laroft.site/"
#define MyRepoURL "https://github.com/SinghGurjot01-Code/AVON"

[Setup]
AppId={{7E4A6C1B-9F22-4D84-B6D1-2026A70B1000}
AppName={#MyAppName} Programming Language
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyRepoURL}/issues
AppUpdatesURL={#MyRepoURL}/releases
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\AVON
DefaultGroupName={#MyAppName}
LicenseFile=..\LICENSE
SetupIconFile=..\assets\avon.ico
UninstallDisplayIcon={app}\assets\avon.ico
UninstallDisplayName={#MyAppName} Programming Language {#MyAppVersion}
OutputDir=..\dist\releases
OutputBaseFilename=avon-v{#MyAppVersion}-windows-x86_64-setup
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
ChangesEnvironment=yes
ChangesAssociations=yes
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addtopath"; Description: "Add AVON compiler (av.exe) to PATH"; GroupDescription: "System Integration:"
Name: "fileassoc"; Description: "Register .av file icon, double-click editor, and 'Run with AVON' context menu"; GroupDescription: "System Integration:"
Name: "vscodeext"; Description: "Install official AVON extension for VS Code via CLI (skips if VS Code is absent or extension is already installed)"; GroupDescription: "Editor Integration:"; Flags: unchecked

[Files]
Source: "..\build\compiler\av.exe"; DestDir: "{app}\bin"; Flags: ignoreversion
Source: "..\assets\avon.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\assets\avon-file.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\std\*"; DestDir: "{app}\std"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\examples\*"; DestDir: "{app}\examples"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\docs\*"; DestDir: "{app}\docs"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\editors\*"; DestDir: "{app}\editors"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE-MIT"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE-APACHE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\tools\scripts\install.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\tools\scripts\uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Registry]
Root: HKA; Subkey: "Software\Classes\.av"; ValueType: string; ValueName: ""; ValueData: "AVON.SourceFile"; Flags: uninsdeletevalue; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\.av"; ValueType: string; ValueName: "Content Type"; ValueData: "text/plain"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\.av"; ValueType: string; ValueName: "PerceivedType"; ValueData: "text"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile"; ValueType: string; ValueName: ""; ValueData: "AVON Source File"; Flags: uninsdeletekey; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\assets\avon-file.ico"",0"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile\shell"; ValueType: string; ValueName: ""; ValueData: "open"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile\shell\RunWithAVON"; ValueType: string; ValueName: ""; ValueData: "Run with AVON"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile\shell\RunWithAVON"; ValueType: string; ValueName: "Icon"; ValueData: """{app}\assets\avon-file.ico"",0"; Tasks: fileassoc
Root: HKA; Subkey: "Software\Classes\AVON.SourceFile\shell\RunWithAVON\command"; ValueType: string; ValueName: ""; ValueData: "cmd.exe /k """"{app}\bin\av.exe"" run ""%1"""""; Tasks: fileassoc

[Run]
Filename: "cmd.exe"; Parameters: "/k """"{app}\bin\av.exe"" --version"""; Description: "Verify AVON installation in Command Prompt"; Flags: nowait postinstall skipifsilent unchecked

[Code]
procedure EnvAddPath(PathToAdd: string);
var
  Paths: string;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths) then
    Paths := '';
  if Pos(';' + UpperCase(PathToAdd) + ';', ';' + UpperCase(Paths) + ';') = 0 then
  begin
    if (Paths <> '') and (Paths[Length(Paths)] <> ';') then
      Paths := Paths + ';';
    Paths := Paths + PathToAdd;
    RegWriteExpandStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths);
  end;
end;

procedure EnvRemovePath(PathToRemove: string);
var
  Paths, UpperPaths, UpperTarget, NewPaths: string;
  P, LenTarget: Integer;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths) then
    Exit;
  UpperPaths := ';' + UpperCase(Paths) + ';';
  UpperTarget := ';' + UpperCase(PathToRemove) + ';';
  P := Pos(UpperTarget, UpperPaths);
  if P = 0 then
    Exit;
  LenTarget := Length(PathToRemove);
  NewPaths := Paths;
  if (P = 1) then
  begin
    Delete(NewPaths, 1, LenTarget);
    if (Length(NewPaths) > 0) and (NewPaths[1] = ';') then
      Delete(NewPaths, 1, 1);
  end
  else
  begin
    Delete(NewPaths, P - 1, LenTarget + 1);
  end;
  RegWriteExpandStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', NewPaths);
end;

procedure RegisterOpenCommand();
var
  CodeExe, OpenCmd: string;
  RootKey: Integer;
begin
  CodeExe := ExpandConstant('{localappdata}\Programs\Microsoft VS Code\Code.exe');
  if not FileExists(CodeExe) then
    CodeExe := ExpandConstant('{pf}\Microsoft VS Code\Code.exe');
  if FileExists(CodeExe) then
    OpenCmd := '"' + CodeExe + '" "%1"'
  else
    OpenCmd := 'notepad.exe "%1"';
  if IsAdminInstallMode then
    RootKey := HKEY_LOCAL_MACHINE
  else
    RootKey := HKEY_CURRENT_USER;
  RegWriteStringValue(RootKey, 'Software\Classes\AVON.SourceFile\shell\open\command', '', OpenCmd);
end;

procedure InstallVSCodeExtension();
var
  AppDir, Cmd: string;
  ResultCode: Integer;
begin
  AppDir := ExpandConstant('{app}');
  Cmd := '-NoProfile -ExecutionPolicy Bypass -Command "' +
    '$code = $null; ' +
    'foreach ($c in @(' +
      '(Join-Path $env:LOCALAPPDATA ''Programs\Microsoft VS Code\bin\code.cmd''), ' +
      '(Join-Path $env:ProgramFiles ''Microsoft VS Code\bin\code.cmd''), ' +
      '''code.cmd'', ''code'')) { ' +
      'if ($c -and (Get-Command $c -ErrorAction SilentlyContinue)) { $code = $c; break } ' +
    '}; ' +
    'if (-not $code) { exit 0 }; ' +
    '$installed = & $code --list-extensions 2>$null; ' +
    'if ($installed -and ($installed -match ''(?i)^laroft\.avon-lang$'')) { exit 0 }; ' +
    '$vsix = Get-ChildItem -Path ''' + AppDir + '\editors\vscode'' -Filter ''*.vsix'' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName; ' +
    'if ($vsix) { & $code --install-extension $vsix 2>$null } else { & $code --install-extension LaRoft.avon-lang 2>$null }"';
  Exec('powershell.exe', Cmd, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    if WizardIsTaskSelected('addtopath') then
      EnvAddPath(ExpandConstant('{app}\bin'));
    if WizardIsTaskSelected('fileassoc') then
      RegisterOpenCommand();
    if WizardIsTaskSelected('vscodeext') then
      InstallVSCodeExtension();
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    EnvRemovePath(ExpandConstant('{app}\bin'));
  end;
end;
