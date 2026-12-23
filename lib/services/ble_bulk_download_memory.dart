import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 按机型记忆「能不能整包下载参数」。
///
/// 背景：MAVFTP `@PARAM/param.pck` 在 BLE 上不是每台飞控都通（固件版本、
/// 文件系统、FTP 实现差异）。失败时要等满 12 秒预算才回退逐条，
/// 如果这台机器每次连接都试一遍，等于每次白等 12 秒。
///
/// 这里按「设备名前缀」记住上次结果：
/// - 成功过 → 下次直接走整包
/// - 明确失败 → 7 天内直接走逐条（不再探测）
///
/// 只影响策略选择，不影响任何参数值，失败也只是慢一点，不会错。
class BleBulkDownloadMemory {
  BleBulkDownloadMemory._();

  static const String _key = 'ble_bulk_download_support_v1';
  static const Duration _ttl = Duration(days: 7);

  static SharedPreferences? _prefs;
  static Map<String, dynamic>? _cache;

  static Future<void> _ensure() async {
    if (_cache != null) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final raw = _prefs?.getString(_key);
      _cache = raw == null || raw.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (e) {
      debugPrint('⚠️ [BLE机型记忆] 读取失败: $e');
      _cache = <String, dynamic>{};
    }
  }

  /// 把设备名收敛成稳定 key（去掉 -spp/-ble 后缀与大小写差异）。
  static String keyOf(String? deviceName) {
    var n = (deviceName ?? '').trim().toUpperCase();
    if (n.isEmpty) return '';
    for (final suffix in ['-SPP', '-BLE', '_SPP', '_BLE', ' SPP', ' BLE']) {
      if (n.endsWith(suffix)) {
        n = n.substring(0, n.length - suffix.length);
      }
    }
    return n;
  }

  /// null = 没记录过（应该探测一次）；true/false = 上次结果。
  static Future<bool?> supports(String? deviceName) async {
    final key = keyOf(deviceName);
    if (key.isEmpty) return null;
    await _ensure();
    final entry = _cache?[key];
    if (entry is! Map) return null;
    final at = (entry['at'] as num?)?.toInt() ?? 0;
    if (at <= 0) return null;
    final age = DateTime.now().millisecondsSinceEpoch - at;
    if (age > _ttl.inMilliseconds) return null;
    return entry['ok'] == true;
  }

  static Future<void> remember(String? deviceName, bool ok) async {
    final key = keyOf(deviceName);
    if (key.isEmpty) return;
    await _ensure();
    _cache?[key] = {
      'ok': ok,
      'at': DateTime.now().millisecondsSinceEpoch,
    };
    try {
      await _prefs?.setString(_key, jsonEncode(_cache));
    } catch (e) {
      debugPrint('⚠️ [BLE机型记忆] 写入失败: $e');
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _cache = <String, dynamic>{};
    _prefs = null;
  }
}
