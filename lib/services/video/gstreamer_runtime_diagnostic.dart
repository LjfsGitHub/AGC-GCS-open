import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import '../../utils/app_text.dart';

/// Windows / Android GStreamer 运行时探测（原生 `diagnoseRuntime`）
class GStreamerRuntimeDiagnostic {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  static Map<String, dynamic>? _cached;
  static bool _checked = false;

  static Future<Map<String, dynamic>?> fetch({bool force = false}) async {
    if (!Platform.isWindows && !Platform.isAndroid) return null;
    if (_checked && !force) return _cached;
    _checked = true;
    try {
      final raw = await _channel.invokeMethod<dynamic>('diagnoseRuntime');
      if (raw is Map) {
        _cached = raw.map(
          (k, v) => MapEntry(k.toString(), v),
        );
        return _cached;
      }
    } catch (_) {}
    _cached = null;
    return null;
  }

  static Future<bool> isReady() async {
    if (!Platform.isWindows && !Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('isAvailable');
      if (ok == true) return true;
    } catch (_) {}
    final diag = await fetch(force: true);
    return diag?['ready'] == true;
  }

  /// Windows：将系统 GStreamer 插件同步到安装目录（MSI/安装包漏拷后的自愈）
  static Future<bool> attemptAutoRepair() async {
    if (!Platform.isWindows) return false;
    if (await isReady()) return true;
    try {
      final raw = await _channel.invokeMethod<dynamic>('ensureBundledPlugins');
      if (raw is Map) {
        _cached = raw.map((k, v) => MapEntry(k.toString(), v));
      }
      _checked = false;
      return await isReady();
    } catch (_) {
      return false;
    }
  }

  static String formatWindowsUserMessage(Map<String, dynamic>? diag) {
    final exeDir = diag?['exeDir']?.toString() ?? AppText.ui('(未知)');
    final bundledDir = diag?['bundledPluginsDir']?.toString() ?? '';
    final bundledCount = _asInt(diag?['bundledPluginCount']);
    final systemCount = _asInt(diag?['systemPluginCount']);
    final compiled = diag?['compiled'] == true;
    final resolved = diag?['resolvedPluginsDir']?.toString() ?? '';

    if (!compiled) {
      return AppText.ui('当前程序未编入 GStreamer 视频模块（构建时未安装 GStreamer 开发包）。\n') +
          AppText.ui('请向技术支持索取「完整 Release 安装包」并重新安装，勿只复制 agc_flutter.exe。\n') +
          '${AppText.ui('程序目录：')}${exeDir}';
    }

    if (bundledCount < 1 && systemCount < 1) {
      return AppText.ui('视频组件未安装完整：程序目录下缺少 GStreamer 插件。\n\n') +
          '${AppText.ui('程序目录：\n')}${exeDir}${'\n\n'}' +
          AppText.ui('应存在（约 700+ 个插件文件）：\n') +
          '$bundledDir\n\n' +
          AppText.ui('处理办法（任选其一）：\n') +
          AppText.ui('1. 卸载后重新运行官方 AGC Windows 完整安装包（体积通常 >400MB）；\n') +
          AppText.ui('2. 勿只复制 exe，需连同 gstreamer 文件夹整目录部署；\n') +
          AppText.ui('3. 以管理员运行安装目录下的 repair_gstreamer_bundle.ps1；\n') +
          AppText.ui('   或卸载后重装完整安装包（>400MB）；\n') +
          AppText.ui('4. 或安装 GStreamer MSVC x64 运行时后重启本程序。');
    }

    if (bundledCount < 1 && systemCount > 0) {
      return '${AppText.ui('安装目录内未找到随包插件（')}${bundledCount}${AppText.ui(' 个），但检测到系统 GStreamer（')}${systemCount}${AppText.ui(' 个）。\n')}' +
          AppText.ui('若仍无法播放，请重新安装完整安装包，或运行 repair_gstreamer_bundle.ps1。\n') +
          '${AppText.ui('程序目录：')}${exeDir}${'\n'}' +
          '${AppText.ui('当前解析：')}${resolved}';
    }

    return AppText.ui('GStreamer 运行时不可用。\n') +
        '${AppText.ui('程序目录：')}${exeDir}${'\n'}' +
        '${AppText.ui('随包插件：')}${bundledCount}${AppText.ui(' 个\n')}' +
        '${AppText.ui('解析路径：')}${resolved}';
  }

  static int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return 0;
  }
}
