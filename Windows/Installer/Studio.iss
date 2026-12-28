#define Version GetVersionNumbersString(Payload + "\VGNStudio.exe")
#define DisplayVersion Copy(Version, 1, Len(Version)-2)
#ifdef VerifySetup
  #define KeyName "VGNStudioInstallerQA"
  #define Product "VGN Studio Installer QA"
  #define Identity "BB3FFBED-A8F4-4D90-A0DD-9A998803BC18"
#else
  #define KeyName "VGNStudio"
  #define Product "VGN Studio"
  #define Identity "C9EF73F6-C141-4B48-A7F6-4C562C67C38C"
#endif

[Setup]
AppId={{{#Identity}}
AppName={#Product}
AppVersion={#DisplayVersion}
AppVerName={#Product} {#DisplayVersion}
AppPublisher=Kizaki Works
AppPublisherURL=https://github.com/kizaki-R/VGN-Studio
AppSupportURL=https://github.com/kizaki-R/VGN-Studio/issues
VersionInfoVersion={#Version}
VersionInfoProductName={#Product}
DefaultDirName={localappdata}\Programs\{#Product}
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
SetupIconFile=..\App\Studio.ico
UninstallDisplayName={#Product}
UninstallDisplayIcon={app}\VGNStudio.exe
OutputDir={#Destination}
OutputBaseFilename=Engine
WizardStyle=modern dynamic
DisableWelcomePage=no
DisableReadyPage=yes
ShowLanguageDialog=no
UsePreviousTasks=no
UsePreviousAppDir=yes
CloseApplications=no
RestartApplications=no
AppMutex=Local\{#KeyName}.Primary
SetupMutex=Local\{#KeyName}.Setup
Compression=lzma2/fast
SolidCompression=yes
LicenseFile={#Payload}\LICENSE.txt

[Languages]
Name: "zhTW"; MessagesFile: "compiler:Default.isl,{#Translation}"
Name: "zhCN"; MessagesFile: "compiler:Default.isl,{#Simplified}"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Messages]
zhCN.UninstallAppRunningError=请先在系统托盘右键单击蜻蜓图标，选择“退出 VGN Studio”，再单击“确定”卸载。
zhCN.ConfirmUninstall=确定要卸载 %1 吗？%n%n默认保留个人偏好和鼠标备份。
zhTW.UninstallAppRunningError=請先在系統匣按右鍵並選擇「結束 VGN Studio」，再按「確定」解除安裝。
zhTW.ConfirmUninstall=確定要解除安裝 %1 嗎？%n%n預設會保留個人偏好與滑鼠備份。
en.UninstallAppRunningError=Exit VGN Studio from the system tray, then click OK.
en.ConfirmUninstall=Remove %1? Preferences and mouse backups are kept by default.

[CustomMessages]
zhCN.Desktop=在桌面创建快捷方式
zhCN.Startup=登录 Windows 后自动在系统托盘启动
zhCN.Launch=打开 VGN Studio
zhCN.Newer=已安装较新版本，安装已停止以防降级。
zhCN.RemovePreferences=同时删除 VGN Studio 的窗口和提示偏好吗？%n%n选择“否”即可保留。鼠标设置备份会继续保留。
zhCN.RemoveBackups=同时删除 VGN Studio 创建的鼠标备份吗？%n%n删除后无法恢复。选择“否”即可保留。
zhTW.Desktop=在桌面建立捷徑
zhTW.Startup=登入 Windows 後自動在系統匣啟動
zhTW.Launch=開啟 VGN Studio
zhTW.Newer=電腦上已有較新版本，已停止安裝以避免降版。
zhTW.RemovePreferences=也要移除 VGN Studio 的視窗與提示偏好嗎？%n%n選「否」即可保留。滑鼠設定備份會繼續保留。
zhTW.RemoveBackups=要一併刪除 VGN Studio 建立的滑鼠設定備份嗎？%n%n刪除後無法復原。選「否」即可保留。
en.Desktop=Create a desktop shortcut
en.Startup=Start in the system tray when I sign in
en.Launch=Open VGN Studio
en.Newer=A newer version of VGN Studio is installed. Setup will not downgrade it.
en.RemovePreferences=Remove VGN Studio window and notification preferences too? Choose No to keep them. This will not remove backups.
en.RemoveBackups=Delete mouse backups created by VGN Studio? This cannot be undone. Choose No to keep them.

[Tasks]
Name: "desktop"; Description: "{cm:Desktop}"; Check: PriorDesktop
Name: "desktop"; Description: "{cm:Desktop}"; Check: not PriorDesktop; Flags: unchecked
Name: "startup"; Description: "{cm:Startup}"; Check: PriorLogin
Name: "startup"; Description: "{cm:Startup}"; Check: not PriorLogin; Flags: unchecked

[Files]
Source: "{#Payload}\VGNStudio.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[InstallDelete]
Type: files; Name: "{userdesktop}\{#Product}.lnk"; Tasks: not desktop; Check: IsUpgrade

[Registry]
Root: HKCU; Subkey: "Software\Kizaki Works\{#KeyName}"; ValueType: string; ValueName: "Language"; ValueData: "{language}"; Flags: uninsdeletevalue uninsdeletekeyifempty

[Icons]
Name: "{userprograms}\{#Product}"; Filename: "{app}\VGNStudio.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\{#Product}"; Filename: "{app}\VGNStudio.exe"; WorkingDir: "{app}"; Tasks: desktop

[Run]
Filename: "{app}\VGNStudio.exe"; Description: "{cm:Launch}"; Flags: postinstall nowait skipifsilent

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunName = '{#KeyName}';

var
  LastPercent: Integer;

procedure CurInstallProgressChanged(CurProgress, MaxProgress: Integer);
var Pct: Integer;
begin
  if MaxProgress > 0 then begin
    Pct := Round((CurProgress * 100.0) / MaxProgress);
    if Pct > LastPercent then begin
      LastPercent := Pct;
      SaveStringToFile(ExpandConstant('{src}\progress.txt'), IntToStr(Pct), False);
    end;
  end;
end;

function RunCommand: String;
begin
  Result := '"' + ExpandConstant('{app}\VGNStudio.exe') + '" --tray';
end;

function PriorLogin: Boolean;
var Cmd: String;
begin
  Result := RegQueryStringValue(HKCU, RunKey, RunName, Cmd) and
    (Copy(Cmd, 1, 1) = '"') and
    (CompareText(Copy(Cmd, Length(Cmd)-Length('\VGNStudio.exe" --tray')+1, MaxInt), '\VGNStudio.exe" --tray') = 0);
end;

function IsUpgrade: Boolean;
begin
  Result := FileExists(ExpandConstant('{app}\VGNStudio.exe')) and
            FileExists(ExpandConstant('{app}\unins000.exe'));
end;

function PriorDesktop: Boolean;
begin
  Result := FileExists(ExpandConstant('{userdesktop}\{#Product}.lnk'));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var Previous, Target: Int64;
begin
  Result := '';
  if GetPackedVersion(ExpandConstant('{app}\VGNStudio.exe'), Previous) and
    StrToVersion('{#Version}', Target) and (ComparePackedVersion(Previous,Target)>0) then
    Result := CustomMessage('Newer');
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then begin
    if WizardIsTaskSelected('startup') then
      RegWriteStringValue(HKCU, RunKey, RunName, RunCommand)
    else if PriorLogin then
      RegDeleteValue(HKCU, RunKey, RunName);

  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var Home, Cmd: String;
    Entry: TFindRec;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  if RegQueryStringValue(HKCU, RunKey, RunName, Cmd) and (CompareText(Cmd, RunCommand)=0) then
    RegDeleteValue(HKCU, RunKey, RunName);
  if UninstallSilent then Exit;
  Home := ExpandConstant('{localappdata}\{#Product}\');
  if FileExists(Home+'preferences.json') and
     (MsgBox(CustomMessage('RemovePreferences'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2)=IDYES) then
    DeleteFile(Home+'preferences.json');
  if DirExists(Home+'Backups') and
     (MsgBox(CustomMessage('RemoveBackups'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2)=IDYES) then
    if FindFirst(Home+'Backups\vgn-backup-????????-??????-????????????????????????????????.json', Entry) then begin
      try
        repeat
          if (Entry.Attributes and FILE_ATTRIBUTE_DIRECTORY)=0 then
            DeleteFile(Home+'Backups\'+Entry.Name);
        until not FindNext(Entry);
      finally
        FindClose(Entry);
      end;
    end;
end;
