# 参与贡献

感谢你参与 AGC GCS open 的共建。本项目采用 GPL-3.0 协议（见 [LICENSE](LICENSE)），提交 PR 即表示同意你的贡献以 GPL-3.0 发布。

## 一、贡献者：如何提交代码

仓库不直接向所有人开放写入权限，统一通过 **Fork + Pull Request** 协作，这样每个人的改动都能被审核后再合并进主仓库。

### 1. Fork 并克隆

在 GitHub 仓库页右上角点 **Fork**，把仓库复制到自己的账号下，然后：

```bash
git clone https://github.com/<你的用户名>/AGC-GCS-open.git
cd AGC-GCS-open
git remote add upstream https://github.com/LjfsGitHub/AGC-GCS-open.git
```

### 2. 准备本地环境

```bash
flutter pub get
flutter run
```

- 服务器地址、地图 Key、Bot Key 等在 `lib/config/app_config.dart` 中均为 `YOUR_*` / `example.com` 占位符，按需在本地填写。
- Windows 构建需要自行准备 `nuget.exe`（放到 `tools/` 或加入 PATH），该文件不随仓库分发。
- **提交前请确认没有把真实服务器地址、密钥、账号密码、本机绝对路径、签名证书或构建产物带进 commit**。

### 3. 建分支并修改

```bash
git checkout -b feat/your-feature     # 新功能
# 或 git checkout -b fix/your-bug     # 修复
```

一个分支只做一件事，改动尽量小而集中；涉及界面文案时同步更新 `lib/l10n/` 下的中英文词条。

### 4. 本地自查

```bash
flutter analyze --no-pub lib       # 应为 0 error
flutter test                       # 不引入新的失败用例
flutter build windows --debug      # 涉及构建/原生代码时建议执行
```

> 注：仓库当前存在若干历史遗留的测试失败（golden 布局、计时仿真等），贡献时只需保证**不新增失败**，并说明自己改动相关测试的结果。

### 5. 提交并同步上游

提交信息建议用约定前缀：`feat:` 新功能、`fix:` 修复、`docs:` 文档、`refactor:` 重构、`test:` 测试、`chore:` 杂项。

```bash
git add <改动文件>
git commit -m "fix: 修复xxx"
git push origin feat/your-feature
```

如果主仓库已有新提交，先同步再提 PR：

```bash
git fetch upstream
git rebase upstream/main
git push --force-with-lease origin feat/your-feature
```

### 6. 发起 Pull Request

在 GitHub 上从你的分支向 `LjfsGitHub/AGC-GCS-open` 的 `main` 发起 PR，并写清楚：

- 解决了什么问题 / 新增了什么能力（关联 Issue 如有）
- 改动范围与实现方式
- 本地验证结果（命令与结论）
- 界面改动附截图

## 二、维护者：审核、合并与发布

### 审核清单

- 改动范围是否聚焦，是否引入无关文件
- 是否包含真实服务器地址、密钥、密码、本机路径或私有数据
- `flutter analyze --no-pub lib` 是否 0 error，测试是否无新增失败
- 公开 API / 参数解析 / 协议改动是否影响既有飞控兼容性

### 合并方式

- 使用 **Squash and merge** 合并到 `main`，保持主分支历史线性、每个 PR 一个提交；合并后删除临时分支。
- 建议为 `main` 开启分支保护：要求 PR 审核通过、禁止直接 push，发布只从 `main` 打 tag。

### 发布流程

1. 确认 `main` 已包含本次发布的所有 PR，且本地构建验证通过。
2. 同步版本号（两处必须一致）：
   - `pubspec.yaml` 的 `version: X.Y.Z+NNN`
   - `lib/config/app_version.dart` 中的 `version` 与 `buildNumber`
3. 在 `main` 上打语义化版本标签：`git tag vX.Y.Z && git push origin vX.Y.Z`。
4. 在 GitHub **Releases** 基于该标签创建发行版，填写变更摘要并上传各平台安装包（安装包产物不入库）。
5. 若后续启用自动更新检查，服务端的更新清单与安装包在发布服务器单独维护，不放入本仓库。

## 三、其他

- 提 Bug 建议附带：复现步骤、飞控型号与固件版本、连接方式、日志片段。
- 大问题或涉及架构调整，建议先开 Issue 讨论方案再动手，避免返工。
