// Driver-only installer: bind {app} to main AGC install directory.

function DriverInstallerInitializeSetup(): Boolean;
var
  MainDir: String;
begin
  Result := True;
  MainDir := ReadMainAppInstallDirFromRegistry();
  if IsValidMainAppDir(MainDir) then
    Log('检测到 AGC 主程序安装目录: ' + MainDir)
  else
    Log('未检测到 AGC 主程序，安装时需选择含 agc_flutter.exe 的目录');
  MsgBox(ExpandConstant('{cm:DriversIntro}'), mbInformation, MB_OK);
end;

procedure DriverInstallerInitializeWizard();
var
  MainDir: String;
begin
  MainDir := ReadMainAppInstallDirFromRegistry();
  if IsValidMainAppDir(MainDir) then
  begin
    WizardForm.DirEdit.Text := MainDir;
    Log('驱动将安装到主程序目录: ' + MainDir);
  end;
end;

function DriverInstallerNextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = wpSelectDir then
  begin
    if not IsValidMainAppDir(WizardForm.DirEdit.Text) then
    begin
      MsgBox(ExpandConstant('{cm:MainAppDirInvalid}'), mbError, MB_OK);
      Result := False;
    end;
  end;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if PageID = wpSelectDir then
    Result := ShouldDisableDriverDirPage();
end;
