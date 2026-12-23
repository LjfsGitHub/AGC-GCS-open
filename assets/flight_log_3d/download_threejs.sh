#!/bin/bash
# Three.js库下载脚本
# 用于下载Three.js r128版本到本地，支持离线3D视图

echo "正在下载Three.js库文件..."

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JS_DIR="$BASE_DIR/js"

# 创建js目录
mkdir -p "$JS_DIR"
echo "已创建目录: $JS_DIR"

# 下载Three.js核心库 (r128)
THREE_JS_URL="https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"
THREE_JS_PATH="$JS_DIR/three.min.js"

echo "下载Three.js核心库..."
if curl -L -o "$THREE_JS_PATH" "$THREE_JS_URL"; then
    echo "✓ Three.js核心库下载完成"
else
    echo "✗ Three.js核心库下载失败"
    exit 1
fi

# 下载OrbitControls
ORBIT_CONTROLS_URL="https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"
ORBIT_CONTROLS_PATH="$JS_DIR/OrbitControls.js"

echo "下载OrbitControls..."
if curl -L -o "$ORBIT_CONTROLS_PATH" "$ORBIT_CONTROLS_URL"; then
    echo "✓ OrbitControls下载完成"
else
    echo "✗ OrbitControls下载失败"
    exit 1
fi

echo ""
echo "所有文件下载完成！"
echo "文件位置:"
echo "  - $THREE_JS_PATH"
echo "  - $ORBIT_CONTROLS_PATH"
