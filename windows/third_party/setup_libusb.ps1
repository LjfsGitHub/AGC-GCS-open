# libusb 自动安装脚本
# 此脚本会自动解压和配置 libusb

Write-Host "=== libusb 安装脚本 ===" -ForegroundColor Cyan

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$7zFile = Join-Path $scriptDir "libusb-1.0.26-binaries.7z"
$extractDir = Join-Path $scriptDir "libusb-1.0.26-binaries"
$targetDir = Join-Path $scriptDir "libusb"

# 检查 7z 文件是否存在
if (-not (Test-Path $7zFile)) {
    Write-Host "错误: 找不到 $7zFile" -ForegroundColor Red
    Write-Host "请确保 libusb-1.0.26-binaries.7z 文件存在" -ForegroundColor Yellow
    exit 1
}

# 查找 7-Zip
$7zPath = $null
$7zLocations = @(
    "7z",
    "C:\Program Files\7-Zip\7z.exe",
    "C:\Program Files (x86)\7-Zip\7z.exe"
)

foreach ($location in $7zLocations) {
    try {
        $cmd = Get-Command $location -ErrorAction Stop
        $7zPath = $cmd.Source
        break
    } catch {
        continue
    }
}

if (-not $7zPath) {
    Write-Host "错误: 未找到 7-Zip" -ForegroundColor Red
    Write-Host "请从 https://www.7-zip.org/ 下载并安装 7-Zip" -ForegroundColor Yellow
    Write-Host "或者手动解压 libusb-1.0.26-binaries.7z 文件" -ForegroundColor Yellow
    exit 1
}

Write-Host "找到 7-Zip: $7zPath" -ForegroundColor Green

# 解压文件
Write-Host "正在解压文件..." -ForegroundColor Yellow
& $7zPath x $7zFile -o"$scriptDir" -y

if ($LASTEXITCODE -ne 0) {
    Write-Host "解压失败" -ForegroundColor Red
    exit 1
}

# 检查解压结果
$ms64Dir = Join-Path $extractDir "MS64"
if (-not (Test-Path $ms64Dir)) {
    Write-Host "错误: 解压后未找到 MS64 目录" -ForegroundColor Red
    exit 1
}

# 创建目标目录
if (Test-Path $targetDir) {
    Write-Host "清理现有目录..." -ForegroundColor Yellow
    Remove-Item $targetDir -Recurse -Force
}

New-Item -ItemType Directory -Path $targetDir -Force | Out-Null

# 复制文件
Write-Host "复制文件到 libusb 目录..." -ForegroundColor Yellow
Copy-Item -Path "$ms64Dir\*" -Destination $targetDir -Recurse -Force

# 清理临时文件
Write-Host "清理临时文件..." -ForegroundColor Yellow
Remove-Item $extractDir -Recurse -Force

# 验证安装
$libFile = Join-Path $targetDir "lib\libusb-1.0.lib"
$headerFile = Join-Path $targetDir "include\libusb-1.0\libusb.h"
$dllFile = Join-Path $targetDir "dll\libusb-1.0.dll"

if ((Test-Path $libFile) -and (Test-Path $headerFile) -and (Test-Path $dllFile)) {
    Write-Host "`n=== 安装成功 ===" -ForegroundColor Green
    Write-Host "libusb 已安装到: $targetDir" -ForegroundColor Green
    Write-Host "`n文件结构:" -ForegroundColor Cyan
    Write-Host "  - $libFile" -ForegroundColor White
    Write-Host "  - $headerFile" -ForegroundColor White
    Write-Host "  - $dllFile" -ForegroundColor White
    Write-Host "`n现在可以重新运行构建命令了！" -ForegroundColor Green
} else {
    Write-Host "警告: 某些文件可能缺失，请检查 $targetDir" -ForegroundColor Yellow
}

