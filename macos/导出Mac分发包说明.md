# 导出 macOS 正式分发包说明

## 客户反馈「已损坏，无法打开」是什么原因？

**不是 zip 真的坏了。** macOS Gatekeeper 对「从网上下载、且未做 Developer ID 签名 + 公证」的应用，常显示：

> 「agc_flutter」已损坏，无法打开。您应该将它移到废纸篓。

上次用 `flutter build macos` 默认打出来的是 **ad-hoc 签名**（`Signature=adhoc`），没有经过 Apple 公证，客户双击就会遇到上述提示。

临时绕过（仅用于内部测试，**不要**发给客户）：

```bash
xattr -cr /path/to/agc_flutter.app
```

正式对外分发必须走 **Developer ID 签名 + notarytool 公证 + stapler 装订**。

## 支持哪些 Mac？

- **芯片**：Apple Silicon（M1 / M2 / M3 / M4 / M5 …），均为 **arm64**，一个包即可覆盖全部 M 系列。
- **系统**：macOS **12.0 (Monterey)** 及以上（见 `MACOSX_DEPLOYMENT_TARGET`）。
- **Intel Mac**：当前工程 Release 仅构建 arm64；如需 Intel 需另行配置 universal 或 x86_64 构建。

## 一次性准备

### 1. 安装 Developer ID Application 证书

1. 登录 [Apple Developer](https://developer.apple.com/account)（Team ID: `YOUR_TEAM_ID`）。
2. **Certificates** → **+** → **Developer ID Application** → 按向导创建。
3. 下载 `.cer`，双击安装到「登录」钥匙串。
4. 验证：

```bash
security find-identity -v -p codesigning
# 应出现：Developer ID Application: … (YOUR_TEAM_ID)
```

### 2. 配置公证凭据

在 [appleid.apple.com](https://appleid.apple.com) 生成** App 专用密码**，然后：

```bash
xcrun notarytool store-credentials "AGC-Notary" \
  --apple-id YOUR_APPLE_ID \
  --team-id YOUR_TEAM_ID \
  --password YOUR_APP_SPECIFIC_PASSWORD
```

或使用 App Store Connect API Key（适合 CI）：

```bash
export NOTARY_KEY_PATH=/path/to/AuthKey_XXXX.p8
export NOTARY_KEY_ID=XXXX
export NOTARY_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
```

## 打包命令（推荐）

在项目根目录：

```bash
export PATH="$HOME/flutter/bin:$PATH"
NOTARY_PROFILE=AGC-Notary ./scripts/build_macos_release.sh
```

产出：

```
ToServer/AGC_v{version}_macOS_arm64_signed.zip
```

解压得到 `agc_flutter.app`，客户拖入「应用程序」后应可直接双击打开，无「损坏」提示。

## 方式二：Xcode 手动 Archive（可选）

1. `open macos/Runner.xcworkspace`（或 `Runner.xcodeproj`）
2. Scheme 选 **Runner**，Destination 选 **Any Mac (Apple Silicon)**
3. **Product → Archive**
4. Organizer → **Distribute App** → **Copy App** 或 **Developer ID** → 导出
5. 对导出的 `.app` 执行公证与 stapler（或使用 `scripts/build_macos_release.sh` 中的 sign + notary 步骤）

## 验证签名与公证

```bash
APP=build/macos/Build/Products/Release/agc_flutter.app
codesign --verify --deep --strict -vv "$APP"
spctl -a -t exec -vv "$APP"
xcrun stapler validate "$APP"
```

期望 `spctl` 显示 `accepted` 且 `source=Notarized Developer ID`。

## 当前本机状态（打包前自检）

若只有 `Apple Development` 而没有 `Developer ID Application`，脚本会报错并退出——需先在开发者网站创建分发证书。
