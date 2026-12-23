@echo off
REM Three.js库下载脚本
REM 用于下载Three.js r128版本到本地，支持离线3D视图

echo 正在下载Three.js库文件...

set "BASE_DIR=%~dp0"
set "JS_DIR=%BASE_DIR%js"

REM 创建js目录
if not exist "%JS_DIR%" (
    mkdir "%JS_DIR%"
    echo 已创建目录: %JS_DIR%
)

REM 下载Three.js核心库 (r128)
set "THREE_JS_URL=https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"
set "THREE_JS_PATH=%JS_DIR%\three.min.js"

echo 下载Three.js核心库...
powershell -Command "Invoke-WebRequest -Uri '%THREE_JS_URL%' -OutFile '%THREE_JS_PATH%' -UseBasicParsing"
if %ERRORLEVEL% EQU 0 (
    echo ✓ Three.js核心库下载完成
) else (
    echo ✗ Three.js核心库下载失败
    exit /b 1
)

REM 下载OrbitControls
set "ORBIT_CONTROLS_URL=https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"
set "ORBIT_CONTROLS_PATH=%JS_DIR%\OrbitControls.js"

echo 下载OrbitControls...
powershell -Command "Invoke-WebRequest -Uri '%ORBIT_CONTROLS_URL%' -OutFile '%ORBIT_CONTROLS_PATH%' -UseBasicParsing"
if %ERRORLEVEL% EQU 0 (
    echo ✓ OrbitControls下载完成
) else (
    echo ✗ OrbitControls下载失败
    exit /b 1
)

echo.
echo 所有文件下载完成！
echo 文件位置:
echo   - %THREE_JS_PATH%
echo   - %ORBIT_CONTROLS_PATH%
pause
