# 复制 wfb-ng 和 devourer 源代码从 FPVue 项目
# 使用方法: .\copy_wfbng_sources.ps1

$fpvueBasePath = "E:\FPVue_android-main\FPVue_android-main"
$wfbngSourcePath = "$fpvueBasePath\app\wfbngrtl8812\src\main\cpp"
$targetBasePath = "app\src\main\cpp\wfbng"

Write-Host "正在从 FPVue 项目复制 wfb-ng 源代码..."

# 检查源路径是否存在
if (-not (Test-Path $wfbngSourcePath)) {
    Write-Host "错误: FPVue 源代码路径不存在: $wfbngSourcePath"
    Write-Host "请确认 FPVue 项目路径是否正确"
    exit 1
}

# 复制 wfb-ng 源代码
$wfbngSource = "$wfbngSourcePath\wfb-ng"
$wfbngTarget = "$targetBasePath\wfb-ng"

if (Test-Path $wfbngSource) {
    Write-Host "复制 wfb-ng 源代码..."
    if (Test-Path $wfbngTarget) {
        Remove-Item $wfbngTarget -Recurse -Force
    }
    Copy-Item $wfbngSource $wfbngTarget -Recurse -Force
    Write-Host "✅ wfb-ng 源代码已复制到: $wfbngTarget"
} else {
    Write-Host "⚠️ 警告: wfb-ng 源代码路径不存在: $wfbngSource"
}

# 复制 devourer 源代码
$devourerSource = "$wfbngSourcePath\devourer"
$devourerTarget = "$targetBasePath\devourer"

if (Test-Path $devourerSource) {
    Write-Host "复制 devourer 源代码..."
    if (Test-Path $devourerTarget) {
        Remove-Item $devourerTarget -Recurse -Force
    }
    Copy-Item $devourerSource $devourerTarget -Recurse -Force
    Write-Host "✅ devourer 源代码已复制到: $devourerTarget"
} else {
    Write-Host "⚠️ 警告: devourer 源代码路径不存在: $devourerSource"
}

Write-Host ""
Write-Host "源代码复制完成！"
Write-Host "现在可以运行编译命令："
Write-Host "  cd android"
Write-Host "  .\gradlew.bat :app:assembleDebug"

