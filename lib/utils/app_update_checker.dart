import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../widgets/update_dialog.dart';
import 'agc_user_interaction_gate.dart';
import '../utils/app_text.dart';

bool _appUpdatePromptHandledThisSession = false;

String _tg(BuildContext context, String zh, String en) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

/// 启动时在主界面检查 Apply 更新；同一会话内仅提示一次。
/// 在用户首次交互后再等待 6s，避免与冷启动错峰任务争用 CPU。
Future<void> checkAndShowAppUpdateIfNeeded(BuildContext context) async {
  // iOS 一律不做 App 内更新检查。
  // 原逻辑会在 iOS 上读取 UpdateInfo_IOS.json 并打开 .ipa 直链（Safari 安装），
  // 属于 Guideline 2.5.2「下载/安装可执行代码」的红线；iOS 更新只由 App Store 负责。
  if (Platform.isIOS) return;
  if (_appUpdatePromptHandledThisSession) return;

  AgcUserInteractionGate.runAfterFirstInteraction(
    () {
      unawaited(() async {
      await Future<void>.delayed(const Duration(seconds: 6));
      if (!context.mounted) return;
      await _runUpdateCheck(context);
      }());
    },
    fallbackDelay: const Duration(seconds: 25),
  );
}

Future<void> _runUpdateCheck(BuildContext context) async {
  if (_appUpdatePromptHandledThisSession) return;

  try {
    if (!context.mounted) return;

    final updateService = UpdateService();
    await updateService.init();
    await updateService.loadLastCheckTime();

    final updateInfo = await updateService.checkForUpdate();

    if (!context.mounted) return;

    if (updateInfo == null) {
      _appUpdatePromptHandledThisSession = true;
      return;
    }

    final packageInfo = await updateService.getCurrentVersion();
    if (!context.mounted) return;

    _appUpdatePromptHandledThisSession = true;

    final value = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => UpdateDialog(
        updateInfo: updateInfo,
        currentPackageInfo: packageInfo,
      ),
    );

    if (!context.mounted) return;
    if (value == true && Platform.isWindows) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tg(
            context,
            AppText.ui('安装程序已启动，请在弹出窗口点击“安装”。安装开始后应用会自动关闭。已打开下载目录；若未弹出安装窗口，请手动运行安装包。'),
            'Installer launched. Click Install in the popup window. The app will close automatically after installation starts. The download directory has been opened; if no installer window appears, run the installer package manually.',
          )),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  } catch (e) {
    debugPrint('检查Apply更新失败: $e');
  }
}
