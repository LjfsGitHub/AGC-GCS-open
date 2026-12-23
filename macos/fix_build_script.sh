#!/bin/bash
# macOS 构建脚本修复工具
# 修复 PhaseScriptExecution 错误

set -e

echo "🔧 修复 macOS 构建脚本问题..."

cd "$(dirname "$0")"

# 1. 确保 Flutter 环境正确
if ! command -v flutter &> /dev/null; then
    echo "❌ 错误: Flutter 未找到，请确保 Flutter 已安装并在 PATH 中"
    exit 1
fi

FLUTTER_ROOT=$(flutter --version | grep "Flutter version" | awk '{print $NF}' || echo "")
if [ -z "$FLUTTER_ROOT" ]; then
    FLUTTER_ROOT=$(which flutter | sed 's|/bin/flutter||')
fi

echo "📦 Flutter 路径: $FLUTTER_ROOT"

# 2. 运行 flutter pub get 确保 ephemeral 目录存在
echo "📦 运行 flutter pub get..."
cd ..
flutter pub get
cd macos

# 3. 确保 ephemeral 目录存在
mkdir -p Flutter/ephemeral

# 4. 检查并创建必要的文件
if [ ! -f "Flutter/ephemeral/FlutterInputs.xcfilelist" ]; then
    touch Flutter/ephemeral/FlutterInputs.xcfilelist
    echo "✅ 已创建 FlutterInputs.xcfilelist"
fi

if [ ! -f "Flutter/ephemeral/FlutterOutputs.xcfilelist" ]; then
    touch Flutter/ephemeral/FlutterOutputs.xcfilelist
    echo "✅ 已创建 FlutterOutputs.xcfilelist"
fi

if [ ! -f "Flutter/ephemeral/tripwire" ]; then
    touch Flutter/ephemeral/tripwire
    echo "✅ 已创建 tripwire"
fi

# 5. 检查 macos_assemble.sh 脚本是否存在
MACOS_ASSEMBLE="$FLUTTER_ROOT/packages/flutter_tools/bin/macos_assemble.sh"
if [ ! -f "$MACOS_ASSEMBLE" ]; then
    echo "⚠️  警告: macos_assemble.sh 未找到在 $MACOS_ASSEMBLE"
    echo "   尝试查找 Flutter 安装路径..."
    FLUTTER_BIN=$(which flutter)
    FLUTTER_DIR=$(dirname "$FLUTTER_BIN")
    FLUTTER_ROOT=$(dirname "$FLUTTER_DIR")
    MACOS_ASSEMBLE="$FLUTTER_ROOT/packages/flutter_tools/bin/macos_assemble.sh"
    if [ ! -f "$MACOS_ASSEMBLE" ]; then
        echo "❌ 错误: 无法找到 macos_assemble.sh"
        exit 1
    fi
fi

echo "✅ macos_assemble.sh 路径: $MACOS_ASSEMBLE"

# 6. 测试运行 macos_assemble.sh（不执行实际构建）
echo "🧪 测试构建脚本..."
if bash -n "$MACOS_ASSEMBLE" 2>&1; then
    echo "✅ 构建脚本语法正确"
else
    echo "❌ 构建脚本语法错误"
    exit 1
fi

# 7. 运行 pod install
echo "📦 运行 pod install..."
if command -v pod &> /dev/null; then
    pod install --repo-update 2>&1 | grep -v "Invalid key/value pair" || true
    echo "✅ pod install 完成"
else
    echo "⚠️  警告: CocoaPods 未安装，跳过 pod install"
fi

echo "✅ 构建脚本修复完成！"
echo ""
echo "📝 下一步:"
echo "   1. 在 Xcode 中打开 Runner.xcworkspace"
echo "   2. 清理构建文件夹 (Product > Clean Build Folder)"
echo "   3. 重新构建项目"
