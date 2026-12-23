# PhaseScriptExecution 错误修复指南

## 问题描述

在 Xcode 构建 macOS 应用时遇到错误：
```
Command PhaseScriptExecution failed with a nonzero exit code
```

## 常见原因

1. **Flutter ephemeral 目录缺失或文件不完整**
2. **FLUTTER_ROOT 环境变量未正确设置**
3. **xcfilelist 文件缺失**
4. **CocoaPods 依赖未正确安装**

## 解决方案

### 方法1：使用自动修复脚本（推荐）

运行修复脚本：
```bash
cd macos
bash fix_build_script.sh
```

这个脚本会自动：
- 检查 Flutter 环境
- 运行 `flutter pub get`
- 创建必要的 xcfilelist 文件
- 运行 `pod install`
- 验证构建脚本

### 方法2：手动修复

#### 步骤1：清理并重新获取依赖

```bash
cd /Users/liyanjie/AGC-Flutter
flutter clean
flutter pub get
```

#### 步骤2：确保 ephemeral 目录存在

```bash
cd macos
mkdir -p Flutter/ephemeral
```

#### 步骤3：创建必要的文件

```bash
# 创建 xcfilelist 文件（如果不存在）
touch Flutter/ephemeral/FlutterInputs.xcfilelist
touch Flutter/ephemeral/FlutterOutputs.xcfilelist
touch Flutter/ephemeral/tripwire
```

#### 步骤4：运行 pod install

```bash
cd macos
pod install
```

#### 步骤5：在 Xcode 中清理构建

1. 打开 `macos/Runner.xcworkspace`（注意是 `.xcworkspace`，不是 `.xcodeproj`）
2. 选择菜单：`Product > Clean Build Folder` (Shift + Command + K)
3. 重新构建项目

### 方法3：检查 Xcode 构建脚本

如果问题仍然存在，检查 Xcode 项目中的构建脚本：

1. 在 Xcode 中打开项目
2. 选择 `Runner` target
3. 打开 `Build Phases` 标签
4. 找到 `ShellScript` 阶段
5. 检查脚本内容是否正确：
   ```bash
   echo "$PRODUCT_NAME.app" > "$PROJECT_DIR"/Flutter/ephemeral/.app_filename && "$FLUTTER_ROOT"/packages/flutter_tools/bin/macos_assemble.sh embed
   ```

6. 确保 `FLUTTER_ROOT` 环境变量已设置：
   - 在 Xcode 中，选择 `Runner` scheme
   - 编辑 scheme (Product > Scheme > Edit Scheme)
   - 在 `Run` 或 `Build` 的 `Arguments` 标签中
   - 添加环境变量：`FLUTTER_ROOT=/Users/liyanjie/flutter`

## 验证修复

运行以下命令验证修复是否成功：

```bash
cd /Users/liyanjie/AGC-Flutter
flutter build macos --debug
```

如果构建成功，说明问题已解决。

## 常见问题

### Q: 仍然出现 "Invalid key/value pair: DART_DEFINES" 警告

A: 这是 CocoaPods 的警告，不影响构建。可以忽略。

### Q: CocoaPods 警告 "did not set the base configuration"

A: 这是正常的，因为项目使用了自定义的 xcconfig 文件。不影响构建。

### Q: 脚本执行权限问题

A: 确保脚本有执行权限：
```bash
chmod +x macos/fix_build_script.sh
```

## 预防措施

1. **定期运行 `flutter pub get`**：确保依赖是最新的
2. **不要手动修改 ephemeral 目录**：这个目录由 Flutter 自动管理
3. **使用 `.xcworkspace` 而不是 `.xcodeproj`**：CocoaPods 需要 workspace
4. **保持 Flutter 和 CocoaPods 更新**：使用最新版本可以减少问题

## 相关文件

- `macos/fix_build_script.sh` - 自动修复脚本
- `macos/fix_xcfilelist.sh` - xcfilelist 修复脚本
- `macos/Flutter/ephemeral/` - Flutter 临时文件目录
