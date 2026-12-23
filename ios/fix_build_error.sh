#!/bin/bash
# iOS 构建错误修复脚本
# 用于修复 PhaseScriptExecution 错误

set -e

echo "🔧 开始修复 iOS 构建错误..."

# 1. 清理 Flutter 构建缓存
echo "📦 清理 Flutter 构建缓存..."
cd "$(dirname "$0")/.."
flutter clean

# 2. 清理 iOS 构建产物
echo "📦 清理 iOS 构建产物..."
cd ios
rm -rf Pods
rm -rf Podfile.lock
rm -rf ~/Library/Developer/Xcode/DerivedData/*
rm -rf build
rm -rf .symlinks
rm -rf Flutter/Flutter.framework
rm -rf Flutter/Flutter.podspec

# 3. 重新获取 Flutter 依赖
echo "📦 重新获取 Flutter 依赖..."
cd ..
flutter pub get

# 4. 重新安装 CocoaPods 依赖
echo "📦 重新安装 CocoaPods 依赖..."
cd ios
pod deintegrate || true
pod install --repo-update

# 5. 检查 Flutter 路径
echo "🔍 检查 Flutter 配置..."
if [ ! -f "Flutter/Generated.xcconfig" ]; then
    echo "⚠️  Flutter/Generated.xcconfig 不存在，运行 flutter pub get..."
    cd ..
    flutter pub get
    cd ios
fi

echo "✅ 修复完成！请尝试重新构建项目。"
echo ""
echo "如果问题仍然存在，请尝试："
echo "1. 在 Xcode 中：Product -> Clean Build Folder (Shift+Cmd+K)"
echo "2. 关闭 Xcode，重新打开项目"
echo "3. 确保 Flutter 路径正确：flutter config"
