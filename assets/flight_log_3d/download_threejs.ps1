# Three.js库下载脚本
# 用于下载Three.js r128版本到本地，支持离线3D视图

Write-Host "正在下载Three.js库文件..." -ForegroundColor Green

$baseDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$jsDir = Join-Path $baseDir "js"

# 创建js目录
if (-not (Test-Path $jsDir)) {
    New-Item -ItemType Directory -Path $jsDir | Out-Null
    Write-Host "已创建目录: $jsDir" -ForegroundColor Yellow
}

# 下载Three.js核心库 (r128)
$threeJsUrl = "https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"
$threeJsPath = Join-Path $jsDir "three.min.js"

Write-Host "下载Three.js核心库..." -ForegroundColor Cyan
try {
    Invoke-WebRequest -Uri $threeJsUrl -OutFile $threeJsPath -UseBasicParsing
    Write-Host "✓ Three.js核心库下载完成" -ForegroundColor Green
} catch {
    Write-Host "✗ Three.js核心库下载失败: $_" -ForegroundColor Red
    exit 1
}

# 下载OrbitControls
$orbitControlsUrl = "https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"
$orbitControlsPath = Join-Path $jsDir "OrbitControls.js"

Write-Host "下载OrbitControls..." -ForegroundColor Cyan
try {
    Invoke-WebRequest -Uri $orbitControlsUrl -OutFile $orbitControlsPath -UseBasicParsing
    Write-Host "✓ OrbitControls下载完成" -ForegroundColor Green
} catch {
    Write-Host "✗ OrbitControls下载失败: $_" -ForegroundColor Red
    exit 1
}

Write-Host "`n所有文件下载完成！" -ForegroundColor Green
Write-Host "文件位置:" -ForegroundColor Yellow
Write-Host "  - $threeJsPath" -ForegroundColor White
Write-Host "  - $orbitControlsPath" -ForegroundColor White
