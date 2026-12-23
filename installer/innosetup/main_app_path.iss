// Shared: resolve / persist AGC main application install directory (split driver installer).

#define MainAppInnoId "{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}"
#define MainAppRegistryRoot "Software\com.agc\AGC"
#define MainAppExeFileName "agc_flutter.exe"

function GetMainAppUninstallRegKey(): String;
begin
  Result := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' +
    '{#MainAppInnoId}_is1';
end;

function IsValidMainAppDir(const Dir: String): Boolean;
var
  Normalized: String;
begin
  Normalized := RemoveQuotes(Trim(Dir));
  Result := (Normalized <> '') and
    DirExists(Normalized) and
    FileExists(Normalized + '\{#MainAppExeFileName}');
end;

function ReadMainAppInstallDirFromRegistry(): String;
var
  Path: String;
begin
  Result := '';
  if RegQueryStringValue(HKEY_LOCAL_MACHINE, '{#MainAppRegistryRoot}',
    'InstallPath', Path) then
  begin
    Path := RemoveQuotes(Trim(Path));
    if IsValidMainAppDir(Path) then
    begin
      Result := Path;
      Exit;
    end;
  end;
  if RegQueryStringValue(HKEY_LOCAL_MACHINE, GetMainAppUninstallRegKey(),
    'InstallLocation', Path) then
  begin
    Path := RemoveQuotes(Trim(Path));
    if IsValidMainAppDir(Path) then
      Result := Path;
  end;
end;

procedure WriteMainAppInstallRegistry();
var
  AppDir: String;
begin
  AppDir := ExpandConstant('{app}');
  RegWriteStringValue(HKEY_LOCAL_MACHINE, '{#MainAppRegistryRoot}',
    'InstallPath', AppDir);
  Log('已写入主程序安装路径 (HKLM\{#MainAppRegistryRoot}\InstallPath): ' + AppDir);
end;

function GetMainAppDirForDrivers(Param: String): String;
begin
  Result := ReadMainAppInstallDirFromRegistry();
  if not IsValidMainAppDir(Result) then
    Result := ExpandConstant('{autopf}\AGC');
end;

function ShouldDisableDriverDirPage(): Boolean;
begin
  Result := IsValidMainAppDir(ReadMainAppInstallDirFromRegistry());
end;
