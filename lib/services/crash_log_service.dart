import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 轻量崩溃 / 未捕获异常本地落盘服务。
///
/// 背景：项目未集成第三方崩溃监控 SDK，且 Release 下 `PlatformDispatcher.onError`
/// 一律吞掉异常、`debugPrint`/`print` 被置空，导致线上闪退/卡死无法被采集，只能靠
/// 客户口头反馈。本服务把未捕获异常（含 Flutter 框架错误、平台/异步错误）以及关键
/// 生命周期事件写入应用文档目录下的日志文件，带大小上限与一份滚动备份，便于事后
/// 取证（adb pull / 应用内导出），并预留 [readCrashLog] 供可选上传使用。
///
/// 设计要点：
/// - 任何方法都不得抛出（崩溃处理路径必须绝对健壮）。
/// - [recordError] 为同步写入，仅在出错时调用，频率低，开销可忽略。
/// - 目录初始化为异步（依赖 path_provider 平台通道），未初始化完成前调用会安全跳过。
class CrashLogService {
  CrashLogService._();
  static final CrashLogService instance = CrashLogService._();

  /// 单个日志文件大小上限；超过则滚动为 .1 备份后重新开始。
  static const int _maxBytes = 512 * 1024;

  File? _logFile;
  bool _initialized = false;

  /// 初始化日志文件路径。应在 `WidgetsFlutterBinding.ensureInitialized()` 之后调用
  /// （path_provider 依赖平台通道）。可安全重复调用。
  Future<void> init() async {
    if (_initialized) return;
    try {
      final Directory base = await getApplicationDocumentsDirectory();
      final Directory logDir = Directory('${base.path}/crash_logs');
      if (!await logDir.exists()) {
        await logDir.create(recursive: true);
      }
      _logFile = File('${logDir.path}/crash.log');
      _initialized = true;
      // 记录一次启动标记，便于在日志中按启动分段。
      recordEvent('app_launch',
          'platform=${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    } catch (_) {
      // 初始化失败不影响主流程。
    }
  }

  bool get isInitialized => _initialized;

  File? get logFile => _logFile;

  /// 记录一条未捕获错误。[type] 用于区分来源（如 flutter / platform / zone）。
  void recordError(Object error, StackTrace? stack, {String type = 'error'}) {
    final StringBuffer buf = StringBuffer()
      ..writeln(error.toString());
    if (stack != null) {
      final String s = stack.toString();
      if (s.isNotEmpty) buf.writeln(s);
    }
    _write(type, buf.toString());
  }

  /// 记录一条普通事件（启动、关键阶段等），便于还原时间线。
  void recordEvent(String type, String message) {
    _write(type, message);
  }

  void _write(String type, String body) {
    final File? file = _logFile;
    if (file == null) return;
    try {
      _rotateIfNeeded(file);
      final StringBuffer entry = StringBuffer()
        ..writeln(
            '==== ${DateTime.now().toIso8601String()} [$type] (release=$kReleaseMode) ====')
        ..writeln(body.trimRight())
        ..writeln();
      file.writeAsStringSync(
        entry.toString(),
        mode: FileMode.append,
        flush: false,
      );
    } catch (_) {
      // 落盘失败不得影响调用方。
    }
  }

  void _rotateIfNeeded(File file) {
    try {
      if (!file.existsSync()) return;
      if (file.lengthSync() <= _maxBytes) return;
      final File backup = File('${file.path}.1');
      try {
        if (backup.existsSync()) backup.deleteSync();
      } catch (_) {}
      try {
        file.renameSync(backup.path);
      } catch (_) {
        // 某些平台 rename 失败时退化为直接清空当前文件。
        try {
          file.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// 读取当前崩溃日志内容（含上一份备份在前）。供应用内查看 / 可选上传使用。
  Future<String?> readCrashLog() async {
    final File? file = _logFile;
    if (file == null) return null;
    try {
      final StringBuffer out = StringBuffer();
      final File backup = File('${file.path}.1');
      if (await backup.exists()) {
        out.writeln(await backup.readAsString());
      }
      if (await file.exists()) {
        out.writeln(await file.readAsString());
      }
      final String result = out.toString();
      return result.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  /// 记录 Android 设备型号/SDK 等，便于 DJI 控等闪退取证。
  Future<void> recordAndroidDeviceProfile() async {
    if (!Platform.isAndroid) return;
    try {
      final android = await DeviceInfoPlugin().androidInfo;
      recordEvent(
        'device_profile',
        'manufacturer=${android.manufacturer} brand=${android.brand} '
        'model=${android.model} device=${android.device} product=${android.product} '
        'sdk=${android.version.sdkInt} release=${android.version.release} '
        'lowRam=${android.isLowRamDevice}',
      );
    } catch (_) {}
  }

  /// 日志目录路径（供 adb pull / 应用内导出说明）。
  Future<String?> logDirectoryPath() async {
    final File? file = _logFile;
    if (file != null) return file.parent.path;
    try {
      final Directory base = await getApplicationDocumentsDirectory();
      return '${base.path}/crash_logs';
    } catch (_) {
      return null;
    }
  }

  /// 清空崩溃日志（含备份）。
  Future<void> clearCrashLog() async {
    final File? file = _logFile;
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
      final File backup = File('${file.path}.1');
      if (await backup.exists()) await backup.delete();
    } catch (_) {}
  }
}
