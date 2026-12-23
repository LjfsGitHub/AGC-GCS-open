# AGC GCS open（AGC 地面站客户端）

AGC 无人机地面站客户端，基于 Flutter，支持 MAVLink / INAV / ArduPilot / PX4 等飞控协议与配置器。本仓库仅包含客户端源码与编译依赖，不包含后端服务、管理端、经销商端或任何私有业务数据。

## 界面预览

首页：

![首页界面](screenshots/home.png)

论坛：

![论坛界面](screenshots/forum.png)

工具：

![工具界面](screenshots/tools.png)

设置：

![设置界面](screenshots/settings.png)

## 目录概览

| 目录 | 说明 |
|---|---|
| `lib/` | Flutter 客户端主程序 |
| `assets/` | 图标、字体、模型与多语言资源 |
| `screenshots/` | README 界面截图 |
| `test/`、`integration_test/` | 单元测试与集成测试 |
| `android/`、`ios/`、`windows/`、`linux/`、`macos/`、`ohos/` | 各平台工程 |
| `dart_mavlink/`、`third_party/` | 客户端依赖的本地 Dart / 原生库 |
| `CRSF-SDK/` | Android 端 CRSF SDK（AAR） |
| `tools/media_kit_windows/` | Windows 端 media_kit 预编译库缓存 |
| `installer/` | Windows 客户端与 USB 驱动安装包脚本 |
| `docs/` | 客户端内置教程资产 |

## 本地开发

```bash
flutter pub get
flutter test
flutter run
```

Windows 桌面端构建：`flutter build windows --debug`。部分插件需要 `nuget.exe`，请自行下载放到 `tools/` 或加入 PATH（该文件不随仓库分发）。

### Linux 桌面端构建

1. 安装 Flutter SDK（stable 渠道）并启用 Linux 桌面支持：

   ```bash
   flutter config --enable-linux-desktop
   ```

2. 安装系统编译依赖（Debian / Ubuntu / deepin）：

   ```bash
   sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libstdc++-13-dev
   ```

3. 拉取依赖并编译：

   ```bash
   flutter pub get
   flutter build linux --release
   ```

4. 产物位于 `build/linux/x64/release/bundle/`，直接运行其中的 `agc_flutter` 即可。

注意事项：

- 若链接时报 `找不到 -lstdc++`（例如 `/usr` 为只读 overlay 文件系统、无法创建 `/usr/lib/x86_64-linux-gnu/libstdc++.so` 符号链接），可改用环境变量指向 gcc 的库目录：

  ```bash
  export LIBRARY_PATH=/usr/lib/gcc/x86_64-linux-gnu/12
  flutter build linux --release
  ```

- 若 CMake 报 `file INSTALL cannot copy ... to /usr/local/...` 权限错误，删除 `build/` 目录后重新构建（首次 configure 失败会在缓存中残留默认安装前缀）。
- 已知问题：`pubspec.yaml` 未包含 `media_kit_libs_linux_video`，构建时会输出 `media_kit: WARNING`，Linux 端视频播放功能可能不可用。

## 使用前配置

- `lib/config/app_config.dart`：按需填写地图 Key 等第三方服务配置（仓库中均为 `YOUR_*` 占位符）。
- Android / iOS 签名配置：keystore 与密钥文件不应提交到仓库。

## 开源协议

本项目采用 [GNU General Public License v3.0](LICENSE)（GPL-3.0）开源，Copyright (c) 2026 AGC GCS open contributors。你可以自由使用、修改与分发，但基于本项目衍生的分发版本须同样以 GPL-3.0 开源。仓库内第三方组件（WFB-NG、spdlog、libsodium、dart_mavlink 等）保留各自原有许可证，详见对应目录下的 LICENSE 文件。

## 贡献

欢迎提交 Issue 反馈问题，或提交 PR 参与改进。完整提交流程（Fork、分支、自查、PR、合并与发布）见 [CONTRIBUTING.md](CONTRIBUTING.md)。提交前请确认不包含任何真实服务器地址、密钥、账号密码或私有数据。
