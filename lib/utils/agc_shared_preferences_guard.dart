import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 启动自检：确认本地 SharedPreferences 可读。
///
/// 2026-11-28 现场问题：某台 Windows 电脑异常关机后，
/// `shared_preferences.json` 被写成一整串 0，导致所有读取本地配置的地方
/// 直接抛 `FormatException`，首页教程区显示一串 0 的英文报错。
///
/// 桌面端检测到读取失败时，把坏文件改名保留为 `.corrupt-*.bak`，
/// 再重新初始化一次；这样应用可以正常启动，用户设置退回默认值。
/// 移动端不主动删文件，避免破坏沙盒里的既有配置。
Future<SharedPreferences?> ensureSharedPreferencesUsable() async {
  try {
    return await SharedPreferences.getInstance();
  } catch (e) {
    debugPrint('[AGC] SharedPreferences 读取失败: $e');
  }

  if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) {
    return null;
  }

  try {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'shared_preferences.json'));
    if (await file.exists()) {
      final backup = File(
        '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}.bak',
      );
      await file.rename(backup.path);
      debugPrint('[AGC] 已隔离损坏的本地配置: ${backup.path}');
    }
    return await SharedPreferences.getInstance();
  } catch (e) {
    debugPrint('[AGC] SharedPreferences 自动恢复失败: $e');
    return null;
  }
}
