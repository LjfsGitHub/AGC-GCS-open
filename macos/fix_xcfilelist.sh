#!/bin/bash
# macOS xcfilelist 文件修复脚本

set -e

echo "🔧 修复 macOS xcfilelist 文件..."

cd "$(dirname "$0")"

# 确保 ephemeral 目录存在
mkdir -p Flutter/ephemeral

# 创建空的 xcfilelist 文件（如果不存在）
if [ ! -f "Flutter/ephemeral/FlutterInputs.xcfilelist" ]; then
    touch Flutter/ephemeral/FlutterInputs.xcfilelist
    echo "✅ 已创建 FlutterInputs.xcfilelist"
fi

if [ ! -f "Flutter/ephemeral/FlutterOutputs.xcfilelist" ]; then
    touch Flutter/ephemeral/FlutterOutputs.xcfilelist
    echo "✅ 已创建 FlutterOutputs.xcfilelist"
fi

# 运行 Flutter 命令以生成正确的文件内容
if command -v flutter &> /dev/null; then
    echo "📦 运行 flutter pub get 以生成正确的文件..."
    cd ..
    flutter pub get
    cd macos
fi

echo "✅ xcfilelist 文件修复完成！"
