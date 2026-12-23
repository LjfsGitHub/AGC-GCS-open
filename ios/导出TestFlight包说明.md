# 导出 TestFlight 发布包（IPA）说明

## 当前状态

- **Archive 已生成**：`build/ios/archive/Runner.xcarchive`（约 304MB）
- **应用信息**：AGC GCS（App Store Connect），Bundle ID 须与后台一致：**`com.agc.groundcontrol`**
- **命令行导出 IPA 时**：需要连接 Apple 开发者服务；若你本机网络超时或 TLS 报错，可用下面方式在 Xcode 里完成导出与上传。

## 方式一：用 Xcode Organizer 导出并上传（推荐）

1. 打开 Xcode。
2. 菜单 **Window → Organizer**（或 `Cmd+Shift+Option+O`）。
3. 左侧选 **Archives**。
4. 若列表里没有本次构建：
   - 点 **“+”** 或 **Add**，选 `AGC-Flutter/build/ios/archive/Runner.xcarchive` 添加。
5. 选中 **Runner** 这条 Archive，点右侧 **Distribute App**。
6. 选 **App Store Connect** → Next。
7. 选 **Upload**（上传到 App Store Connect，用于 TestFlight）→ Next。
8. 按提示勾选选项（通常保持默认即可）→ Next。
9. 选择 **Automatically manage signing**（或你的分发证书）→ Next。
10. 等待上传完成。上传成功后到 [App Store Connect](https://appstoreconnect.apple.com) → 你的 App → TestFlight，等处理完成即可用 **TestFlight 兑换码** 安装。

## 方式二：网络正常时用命令行导出 IPA

若本机可以稳定访问 Apple（无超时/TLS 错误），在项目根目录执行：

```bash
export PATH="/Users/liyanjie/flutter/bin:$PATH"
cd /Users/liyanjie/AGC-Flutter/ios
xcodebuild -exportArchive \
  -archivePath ../build/ios/archive/Runner.xcarchive \
  -exportPath ../build/ios/ipa \
  -exportOptionsPlist ExportOptions.plist
```

导出成功后 IPA 在：`build/ios/ipa/`。
再用 **Transporter**（Mac App Store 下载）或 Xcode Organizer 将该 IPA 上传到 App Store Connect，即可在 TestFlight 中使用兑换码。

## 方式三：重新打 Archive 并导出

若需要重新生成 Archive 再导出：

```bash
export PATH="/Users/liyanjie/flutter/bin:$PATH"
cd /Users/liyanjie/AGC-Flutter
flutter build ipa
```

完成后同样在 `build/ios/archive/Runner.xcarchive`，再按方式一或方式二导出/上传。

## 使用 TestFlight 兑换码

1. 在 App Store Connect 中为 TestFlight 测试员生成或使用已有兑换码。
2. 在 iPhone 上安装 **TestFlight** App。
3. 打开兑换码链接或输入兑换码，按提示安装 AGC 即可。
