#define AppName "Arizona Sunshine NoVR Mod Kit"
#define AppVersion "1.0.0"
#define AppPublisher "Vintendo"

[Setup]
AppId={{F10C1B9E-3E0C-41E8-BE62-40EE1B5C0CF2}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\Steam\steamapps\common\ArizonaSunshine
DisableProgramGroupPage=yes
OutputDir=..\release
OutputBaseFilename=ArizonaSunshineNoVRModKit-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
UninstallDisplayName={#AppName}

[Files]
Source: "..\payload\*"; DestDir: "{app}\ArizonaSunshineNoVRModKit"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\ArizonaSunshineNoVRModKit\ArizonaSunshineNoVRLauncher.exe"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\ArizonaSunshineNoVRModKit\ArizonaSunshineNoVRLauncher.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Code]
const
  ManagedDll = 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll';
  InstallerBackup = 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll.NOVR_INSTALLER_ORIGINAL';

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = wpSelectDir then
  begin
    if not FileExists(AddBackslash(WizardDirValue) + 'ArizonaSunshine.exe') then
    begin
      MsgBox('Select the Arizona Sunshine folder that contains ArizonaSunshine.exe.', mbError, MB_OK);
      Result := False;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  DllPath, BackupPath, MarkerPath: String;
begin
  if CurStep = ssInstall then
  begin
    DllPath := AddBackslash(WizardDirValue) + ManagedDll;
    BackupPath := AddBackslash(WizardDirValue) + InstallerBackup;
    MarkerPath := AddBackslash(WizardDirValue) + 'ArizonaSunshineNoVRModKit\ModKitBackupOwned.txt';
    if not FileExists(BackupPath) then
    begin
      if not CopyFile(DllPath, BackupPath, False) then
      begin
        MsgBox('Could not back up Assembly-CSharp.dll. Close Arizona Sunshine and run the installer again.', mbError, MB_OK);
        WizardForm.Close;
      end;
      ForceDirectories(ExtractFileDir(MarkerPath));
      SaveStringToFile(MarkerPath, 'owned', False);
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  DllPath, BackupPath, MarkerPath: String;
begin
  if CurUninstallStep = usUninstall then
  begin
    DllPath := AddBackslash(ExpandConstant('{app}')) + ManagedDll;
    BackupPath := AddBackslash(ExpandConstant('{app}')) + InstallerBackup;
    MarkerPath := AddBackslash(ExpandConstant('{app}')) + 'ArizonaSunshineNoVRModKit\ModKitBackupOwned.txt';
    if FileExists(MarkerPath) and FileExists(BackupPath) then
    begin
      if CopyFile(BackupPath, DllPath, False) then
        DeleteFile(BackupPath)
      else
        MsgBox('Could not restore the original DLL. Close Arizona Sunshine, then run the uninstaller again.', mbError, MB_OK);
    end;
  end;
end;
