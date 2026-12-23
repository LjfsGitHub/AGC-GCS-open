import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// setting 元信息缓存的磁盘存储。
///
/// 对应官方 `js/settingsCache.js`：官方把整个 setting 元信息表塞进
/// `localStorage` 的一个 key，命名空间是
/// `target_flightControllerVersion_buildInfo_settingName`。
/// 我们的等价物是一个 JSON 文件：
///
/// ```json
/// { "scopes": { "INAV_9.0.0_2026-01-01 12:00:00": { "pid_roll_p": {...}, "no_such": null } } }
/// ```
///
/// `null` 表示「该固件上没有这个 setting」——负缓存，重试也没用。
/// 这样第二次进配置页/PID 页/进阶调整页时，元信息全部命中，往返数直接砍半。
///
/// 落盘失败（测试环境无 path_provider、目录只读）一律静默降级为纯内存缓存，
/// 不影响功能。
class MspSettingCacheStore {
  MspSettingCacheStore._();

  static const String _fileName = 'inav_setting_cache.json';
  static const String _rootKey = 'scopes';

  /// 最多保留的固件作用域数：刷几个版本后自动淘汰最旧的，避免文件无限涨。
  static const int maxScopes = 4;

  static File? _fileCache;

  static Future<File?> _resolveFile() async {
    if (kIsWeb) return null;
    if (_fileCache != null) return _fileCache;
    try {
      final dir = await getApplicationSupportDirectory();
      _fileCache = File('${dir.path}${Platform.pathSeparator}$_fileName');
      return _fileCache;
    } catch (_) {
      return null;
    }
  }

  /// 读整个作用域表：`scope -> (settingName -> json | null)`。
  static Future<Map<String, Map<String, dynamic>>> loadAll() async {
    final file = await _resolveFile();
    if (file == null || !await file.exists()) {
      return <String, Map<String, dynamic>>{};
    }
    try {
      final text = await file.readAsString();
      if (text.trim().isEmpty) return <String, Map<String, dynamic>>{};
      final decoded = jsonDecode(text);
      if (decoded is! Map) return <String, Map<String, dynamic>>{};
      final scopes = decoded[_rootKey];
      if (scopes is! Map) return <String, Map<String, dynamic>>{};
      final out = <String, Map<String, dynamic>>{};
      scopes.forEach((key, value) {
        if (key is String && value is Map) {
          out[key] = value
              .map((k, v) => MapEntry(k.toString(), v as dynamic));
        }
      });
      return out;
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
  }

  /// 写入一个作用域（覆盖），并按 [maxScopes] 淘汰最旧。
  static Future<void> saveScope(
    String scope,
    Map<String, dynamic> entries, {
    List<String> keepOrder = const <String>[],
  }) async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      final all = await loadAll();
      // 先删再插，保证新 scope 排到「最近使用」的位置。
      all.remove(scope);
      final ordered = <String, Map<String, dynamic>>{scope: entries};
      for (final k in keepOrder) {
        if (k == scope) continue;
        final v = all[k];
        if (v != null) ordered[k] = v;
      }
      for (final k in all.keys) {
        if (ordered.length >= maxScopes) break;
        if (!ordered.containsKey(k)) ordered[k] = all[k]!;
      }
      await file.parent.create(recursive: true);
      await file
          .writeAsString(jsonEncode(<String, dynamic>{_rootKey: ordered}));
    } catch (_) {
      // 只读目录 / 磁盘满：降级为纯内存缓存。
    }
  }

  /// 删除整份缓存（换机、调试时用）。
  static Future<void> wipe() async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
