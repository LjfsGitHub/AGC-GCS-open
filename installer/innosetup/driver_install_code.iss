// Shared Inno Setup Pascal: USB driver + com0com installation (drivers-only installer).

procedure AddMissingDriverFileIfNeeded(const DisplayName, FilePath: String; MissingFiles: TStringList);
begin
  if not FileExists(FilePath) then
  begin
    MissingFiles.Add('• ' + DisplayName + '  (缺失: ' + FilePath + ')');
  end;
end;

function BuildDriverIntegrityMissingList(): TStringList;
var
  MissingFiles: TStringList;
  PixhawkDir: String;
  CP210xDir: String;
  FTDIDir: String;
  FindRec: TFindRec;
  HasFTDIExe: Boolean;
begin
  MissingFiles := TStringList.Create;

  PixhawkDir := ExpandConstant('{app}\_driver_payload\pixhawk');
  CP210xDir := ExpandConstant('{app}\_driver_payload\cp210x');
  FTDIDir := ExpandConstant('{app}\_driver_payload\ftdi');

  if DirExists(PixhawkDir) then
  begin
    AddMissingDriverFileIfNeeded('pixhawk\DPInstx64.exe', PixhawkDir + '\DPInstx64.exe', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\DPInstx86.exe', PixhawkDir + '\DPInstx86.exe', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\dpinst.xml', PixhawkDir + '\dpinst.xml', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\signed.cer', PixhawkDir + '\signed.cer', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\STM32Bootloader.inf', PixhawkDir + '\STM32Bootloader.inf', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\stm32bootloader.cat', PixhawkDir + '\stm32bootloader.cat', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\px4fmu.inf', PixhawkDir + '\px4fmu.inf', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\px4fmu.cat', PixhawkDir + '\px4fmu.cat', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\ChibiOS.inf', PixhawkDir + '\ChibiOS.inf', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\chibios.cat', PixhawkDir + '\chibios.cat', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\arduino.inf', PixhawkDir + '\arduino.inf', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\arduino.cat', PixhawkDir + '\arduino.cat', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\amd64\WdfCoInstaller01009.dll', PixhawkDir + '\amd64\WdfCoInstaller01009.dll', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\amd64\winusbcoinstaller2.dll', PixhawkDir + '\amd64\winusbcoinstaller2.dll', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\x86\WdfCoInstaller01009.dll', PixhawkDir + '\x86\WdfCoInstaller01009.dll', MissingFiles);
    AddMissingDriverFileIfNeeded('pixhawk\x86\winusbcoinstaller2.dll', PixhawkDir + '\x86\winusbcoinstaller2.dll', MissingFiles);
  end;

  if DirExists(CP210xDir) then
    AddMissingDriverFileIfNeeded('cp210x\CP210xVCPInstaller_x64.exe', CP210xDir + '\CP210xVCPInstaller_x64.exe', MissingFiles);

  if DirExists(FTDIDir) then
  begin
    HasFTDIExe := False;
    if FindFirst(FTDIDir + '\CDM*.exe', FindRec) then
    begin
      try
        repeat
          if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
          begin
            HasFTDIExe := True;
            Break;
          end;
        until not FindNext(FindRec);
      finally
        FindClose(FindRec);
      end;
    end;
    if not HasFTDIExe then
      MissingFiles.Add('• ftdi\CDM*.exe  (缺失: ' + FTDIDir + '\CDM*.exe)');
  end;

  Result := MissingFiles;
end;

function PreflightCheckDriverIntegrity(var AllowDriverInstall: Boolean): Boolean;
var
  MissingFiles: TStringList;
  DriversRoot: String;
begin
  Result := False;
  AllowDriverInstall := False;
  DriversRoot := ExpandConstant('{app}\_driver_payload');

  if not DirExists(DriversRoot) then
  begin
    Log('未找到 {app}\\_driver_payload，驱动完整性检查失败');
    Exit;
  end;

  MissingFiles := BuildDriverIntegrityMissingList();
  try
    if MissingFiles.Count = 0 then
    begin
      Log('驱动完整性自检通过：未发现缺失文件');
      AllowDriverInstall := True;
      Result := True;
      Exit;
    end;

    Log('检测到驱动包不完整，停止安装。缺失项如下：');
    Log(MissingFiles.Text);
    AllowDriverInstall := False;
    Result := False;
  finally
    MissingFiles.Free;
  end;
end;

function IsCom0comInstalled(): Boolean;
begin
  Result := FileExists(ExpandConstant('{pf32}\com0com\setupc.exe'));
end;

function Com0comInstallerExists(): Boolean;
begin
  Result := FileExists(ExpandConstant('{tmp}\com0com_setup.exe'));
end;

function InstallCom0comDriver(): Boolean;
var
  SetupPath: String;
  ResultCode: Integer;
begin
  Result := IsCom0comInstalled();
  if Result then
  begin
    Log('com0com already installed, skip driver setup');
    Exit;
  end;

  SetupPath := ExpandConstant('{tmp}\com0com_setup.exe');
  if not FileExists(SetupPath) then
  begin
    Log('com0com installer not bundled: ' + SetupPath);
    Exit;
  end;

  SuppressibleMsgBox(ExpandConstant('{cm:Com0comInstalling}'), mbInformation, MB_OK, IDOK);
  Log('Installing com0com: ' + SetupPath);
  if Exec(SetupPath, '/S', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    Log('com0com setup exit code: ' + IntToStr(ResultCode));
    Result := IsCom0comInstalled();
    if Result then
      Log('✓ com0com driver installed')
    else
      Log('⚠ com0com driver install finished but setupc.exe not found');
  end
  else
    Log('✗ Failed to launch com0com installer');
end;

function ConfigureCom0comPair(): Boolean;
var
  ScriptPath: String;
  ResultCode: Integer;
begin
  Result := False;
  if not IsCom0comInstalled() then
  begin
    Log('com0com not installed, skip pair configuration');
    Exit;
  end;

  ScriptPath := ExpandConstant('{app}\scripts\install_com0com_pair.ps1');
  if not FileExists(ScriptPath) then
  begin
    Log('install_com0com_pair.ps1 not found: ' + ScriptPath);
    Exit;
  end;

  Log('Configuring com0com pair via: ' + ScriptPath);
  if Exec('powershell.exe',
    '-ExecutionPolicy Bypass -NoProfile -File "' + ScriptPath + '"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    Log('com0com pair script exit code: ' + IntToStr(ResultCode));
    Result := (ResultCode = 0);
  end
  else
    Log('✗ Failed to run com0com pair script');
end;

function InstallDriverCertificate(): Boolean;
var
  CertPath: String;
  ResultCode: Integer;
begin
  Result := True;
  CertPath := ExpandConstant('{app}\_driver_payload\pixhawk\signed.cer');
  if not FileExists(CertPath) then
  begin
    Log('驱动证书文件不存在: ' + CertPath + '，跳过证书安装');
    Exit;
  end;
  Log('安装驱动签名证书到受信任的根证书存储...');
  if Exec('certutil.exe', '-addstore -f "Root" "' + CertPath + '"', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    if ResultCode = 0 then
      Log('驱动证书安装成功')
    else
      Log('certutil 返回代码: ' + IntToStr(ResultCode));
  end
  else
    Log('无法执行 certutil');
end;

function InstallPixhawkDrivers(): Boolean;
var
  DPInstPath: String;
  DriverInfGlob: String;
  ResultCode: Integer;
begin
  Result := False;
  DPInstPath := ExpandConstant('{app}\_driver_payload\pixhawk\DPInstx64.exe');
  DriverInfGlob := ExpandConstant('{app}\_driver_payload\pixhawk\*.inf');

  if not FileExists(DPInstPath) then
  begin
    Log('Pixhawk 驱动文件不存在: ' + DPInstPath);
    Exit;
  end;

  InstallDriverCertificate();
  Log('安装 Pixhawk/PX4 FMU 驱动...');

  try
    if Exec(DPInstPath, '/Q /SE', ExpandConstant('{app}\_driver_payload\pixhawk'), SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    begin
      if ResultCode = 0 then
      begin
        Result := True;
        Log('Pixhawk 驱动安装成功');
      end
      else
      begin
        Log('Pixhawk 驱动安装失败，错误代码: ' + IntToStr(ResultCode));
        if Exec(ExpandConstant('{sys}\pnputil.exe'),
          '/add-driver "' + DriverInfGlob + '" /subdirs /install',
          '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
          Log('Pixhawk 驱动 pnputil 返回代码: ' + IntToStr(ResultCode));
        Result := True;
      end;
    end
    else
      Result := True;
  except
    Log('安装 Pixhawk 驱动时发生错误');
    Result := True;
  end;
end;

function InstallCP210xDriver(): Boolean;
var
  DriverPath: String;
  ResultCode: Integer;
begin
  Result := False;
  DriverPath := ExpandConstant('{app}\_driver_payload\cp210x\CP210xVCPInstaller_x64.exe');

  if not FileExists(DriverPath) then
    Exit;

  Log('安装 CP210x 驱动...');
  try
    if Exec(DriverPath, '/S', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    begin
      Result := True;
      Log('CP210x 驱动安装完成，返回代码: ' + IntToStr(ResultCode));
    end
    else
      Result := True;
  except
    Result := True;
  end;
end;

function InstallAPFirmwareDriver(): Boolean;
var
  DriverMsiPath: String;
  ResultCode: Integer;
begin
  Result := False;
  DriverMsiPath := ExpandConstant('{app}\_driver_payload\ap\driver.msi');

  if not FileExists(DriverMsiPath) then
    Exit;

  Log('安装 AP 固件驱动包 (driver.msi)...');
  try
    if Exec('msiexec.exe',
      '/i "' + DriverMsiPath + '" REINSTALL=ALL REINSTALLMODE=vomus /qn /norestart',
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    begin
      Result := (ResultCode = 0) or (ResultCode = 3010) or (ResultCode = 1638);
      Log('AP 固件驱动包安装完成，返回代码: ' + IntToStr(ResultCode));
      if not Result then
        Result := True;
    end
    else
      Result := True;
  except
    Result := True;
  end;
end;

function InstallFTDIDriver(): Boolean;
var
  DriverPath: String;
  TempDriverPath: String;
  ResultCode: Integer;
  FindRec: TFindRec;
  FindResult: Boolean;
begin
  Result := False;
  DriverPath := '';

  if FileExists(ExpandConstant('{app}\_driver_payload\ftdi\CDM212364_Setup.exe')) then
    DriverPath := ExpandConstant('{app}\_driver_payload\ftdi\CDM212364_Setup.exe')
  else if FileExists(ExpandConstant('{app}\_driver_payload\ftdi\CDM21228_Setup.exe')) then
    DriverPath := ExpandConstant('{app}\_driver_payload\ftdi\CDM21228_Setup.exe')
  else
  begin
    FindResult := FindFirst(ExpandConstant('{app}\_driver_payload\ftdi\CDM*.exe'), FindRec);
    if FindResult then
    begin
      try
        DriverPath := ExpandConstant('{app}\_driver_payload\ftdi\') + FindRec.Name;
      finally
        FindClose(FindRec);
      end;
    end;
  end;

  if (DriverPath = '') or not FileExists(DriverPath) then
    Exit;

  Log('安装 FTDI 驱动: ' + DriverPath);
  TempDriverPath := ExpandConstant('{tmp}\agc_ftdi_setup.exe');
  try
    if not CopyFile(DriverPath, TempDriverPath, False) then
      TempDriverPath := DriverPath;
    if Exec(TempDriverPath, '/passive /norestart', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    begin
      Result := True;
      Log('FTDI 驱动安装完成，返回代码: ' + IntToStr(ResultCode));
    end
    else
      Result := True;
  except
    Result := True;
    Log('安装 FTDI 驱动时发生错误');
  end;
end;

function InstallDFUDriver(): Boolean;
var
  InfPath: String;
  CatPath: String;
  DPInstPath: String;
  ResultCode: Integer;
  PowerShellPath: String;
  Script: String;
begin
  Result := False;
  InfPath := ExpandConstant('{app}\_driver_payload\pixhawk\STM32Bootloader.inf');
  CatPath := ExpandConstant('{app}\_driver_payload\pixhawk\stm32bootloader.cat');
  DPInstPath := ExpandConstant('{app}\_driver_payload\pixhawk\DPInstx64.exe');

  if not FileExists(InfPath) or not FileExists(CatPath) then
    Exit;

  Log('安装 STM32 DFU 驱动...');
  try
    if FileExists(DPInstPath) then
    begin
      if Exec(DPInstPath, '/Q /SE', ExpandConstant('{app}\_driver_payload\pixhawk'), SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      begin
        if ResultCode = 0 then
        begin
          Result := True;
          Log('DFU 驱动安装成功（DPInst）');
          Exit;
        end;
      end;
    end;

    PowerShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\PowerShell.exe');
    if FileExists(PowerShellPath) then
    begin
      Script := Format(
        'try { $null = pnputil /add-driver "%s" /install 2>&1; exit 0 } catch { exit 1 }', [InfPath]);
      if Exec(PowerShellPath, Format('-NoProfile -ExecutionPolicy Bypass -Command "%s"', [Script]),
        '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      begin
        if ResultCode = 0 then
          Log('DFU 驱动安装成功（pnputil）');
        Result := True;
      end
      else
        Result := True;
    end
    else
      Result := True;
  except
    Result := True;
  end;
end;

function InstallAllDrivers(): Boolean;
begin
  Result := True;
  Log('USB 驱动：开始静默安装...');

  if FileExists(ExpandConstant('{app}\_driver_payload\pixhawk\DPInstx64.exe')) then
    InstallPixhawkDrivers()
  else
    Log('跳过 Pixhawk');

  if FileExists(ExpandConstant('{app}\_driver_payload\ap\driver.msi')) then
    InstallAPFirmwareDriver()
  else
    Log('跳过 AP 固件驱动');

  if FileExists(ExpandConstant('{app}\_driver_payload\cp210x\CP210xVCPInstaller_x64.exe')) then
    InstallCP210xDriver()
  else
    Log('跳过 CP210x');

  if DirExists(ExpandConstant('{app}\_driver_payload\ftdi')) then
    InstallFTDIDriver()
  else
    Log('跳过 FTDI');

  if FileExists(ExpandConstant('{app}\_driver_payload\pixhawk\STM32Bootloader.inf')) and
     FileExists(ExpandConstant('{app}\_driver_payload\pixhawk\stm32bootloader.cat')) then
    InstallDFUDriver()
  else
    Log('跳过 DFU');

  Log('USB 驱动安装流程结束');
end;

procedure RunDriverInstallPostCopy();
var
  AllowDriverInstall: Boolean;
begin
  Log('========================================');
  Log('驱动安装包：校验并安装 USB 驱动...');

  if not PreflightCheckDriverIntegrity(AllowDriverInstall) then
  begin
    MsgBox(ExpandConstant('{cm:DriversIncomplete}'), mbCriticalError, MB_OK);
    WizardForm.Close;
    Exit;
  end;

  if not AllowDriverInstall then
  begin
    MsgBox(ExpandConstant('{cm:DriversInstallDisabled}'), mbCriticalError, MB_OK);
    WizardForm.Close;
    Exit;
  end;

  InstallAllDrivers();

  if WizardIsTaskSelected('installcom0com') then
  begin
    Log('User selected com0com virtual COM...');
    if Com0comInstallerExists() or IsCom0comInstalled() then
    begin
      if InstallCom0comDriver() or IsCom0comInstalled() then
      begin
        if ConfigureCom0comPair() then
          Log('✓ com0com COM10/COM11 configured')
        else
          Log('⚠ com0com pair script failed');
      end;
    end
    else
      Log('com0com installer not bundled');
  end;

  Log('========================================');
end;
