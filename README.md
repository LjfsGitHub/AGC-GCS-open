# AGC GCS open（AGC 地面站客户端）

AGC 无人机地面站客户端，基于 Flutter，支持 MAVLink / INAV / ArduPilot / PX4 等飞控协议与配置器。本仓库仅包含客户端源码与编译依赖，不包含后端服务、管理端、经销商端或任何私有业务数据。

## 目录概览

| 目录 | 说明 |
|---|---|
| `lib/` | Flutter 客户端主程序 |
| `assets/` | 图标、字体、模型与多语言资源 |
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

## 使用前配置

- `lib/config/app_config.dart`：按需填写地图 Key 等第三方服务配置（仓库中均为 `YOUR_*` 占位符）。
- Android / iOS 签名配置：keystore 与密钥文件不应提交到仓库。

## 开源协议

本项目采用 [GNU General Public License v3.0](LICENSE)（GPL-3.0）开源，Copyright (c) 2026 AGC GCS open contributors。你可以自由使用、修改与分发，但基于本项目衍生的分发版本须同样以 GPL-3.0 开源。仓库内第三方组件（WFB-NG、spdlog、libsodium、dart_mavlink 等）保留各自原有许可证，详见对应目录下的 LICENSE 文件。

## 贡献

欢迎提交 Issue 反馈问题，或提交 PR 参与改进。完整提交流程（Fork、分支、自查、PR、合并与发布）见 [CONTRIBUTING.md](CONTRIBUTING.md)。提交前请确认不包含任何真实服务器地址、密钥、账号密码或私有数据。
