import 'dart:async';

import 'package:flutter/foundation.dart';

import 'msp_setting_cache_store.dart';
import 'msp_settings_models.dart';

/// 固件 setting 元信息缓存。
///
/// 背景：INAV 的 setting 读写是「两条命令一组」——先 `MSP2_COMMON_SETTING_INFO`
/// 拿到 index/min/max/lookup，再 `MSPV2_SETTING` 读值；写入同理。官方配置器在
/// `js/settingsCache.js` + `MSPHelper.js:3367` 里把这段元信息缓存起来，
/// 第二次进同一个页面时 101 个字段只需要 101 次往返而不是 202 次。
///
/// 官方还把它**落盘**（`localStorage`，key 前缀
/// `target_flightControllerVersion_buildInfo`），所以关掉配置器再打开，
/// 元信息依然命中。这里用同样的策略：
///
/// - 内存表：按「固件作用域」切换，断链时清空（[clear]）。
/// - 磁盘表：`inav_setting_cache.json`，最多保留 4 个作用域，写入去抖。
///
/// 作用域由 [configureScope] 设置，形如 `INAV_9.0.0_2026-01-01 12:00:00`。
class MspSettingInfoCache {
  MspSettingInfoCache._();

  /// name -> 元信息；值为 null 表示「这块固件上没有这个 setting」（负缓存）。
  static final Map<String, MspSettingInfo?> _cache = {};

  /// index -> 元信息。INAV 的设置目录是按 index 逐个问的
  /// （MSP2_COMMON_SETTING_INFO，一次一个往返），600 条约 30 秒。
  /// 这里按固件作用域把结果按索引也留一份，第二次进同一块飞控直接命中，
  /// 0 往返。
  static final Map<int, MspSettingInfo> _byIndex = {};

  /// 当前固件作用域；null 表示还没读到版本信息（此时不落盘）。
  static String? _scope;

  /// 磁盘上已有的作用域名（按最近使用排序），用于淘汰。
  static final List<String> _knownScopes = <String>[];

  static Timer? _flushTimer;
  static bool _restoring = false;

  static bool contains(String name) => _cache.containsKey(name);

  static MspSettingInfo? get(String name) => _cache[name];

  static void put(String name, MspSettingInfo? info) {
    _cache[name] = info;
    if (info != null && info.index >= 0) {
      _byIndex[info.index] = info;
    }
    _scheduleFlush();
  }

  /// 按 setting index 命中缓存（INAV 目录加载用）。
  static MspSettingInfo? getByIndex(int index) => _byIndex[index];

  static int get indexSize => _byIndex.length;

  static int get size => _cache.length;

  static String? get scope => _scope;

  /// 断链时调用：先把增量写盘，再清空内存表。
  ///
  /// 磁盘**保留**——下次连同一块飞控（同 target/版本/构建号）依然命中。
  static void clear() {
    final hadPending = _scope != null && _cache.isNotEmpty;
    _flushTimer?.cancel();
    _flushTimer = null;
    // _flushNow 在第一个 await 之前同步快照 scope 与 entries，随后清表是安全的。
    if (hadPending) unawaited(_flushNow());
    _cache.clear();
    _byIndex.clear();
    _scope = null;
  }

  /// 设置固件作用域，并把磁盘上该作用域的历史元信息还原进内存。
  ///
  /// 版本信息在 `MspProvider.refreshBasicInfo()` 里读到，之后每次连接都会调用一次。
  /// 已经处于同一作用域时不重复读盘。
  static Future<void> configureScope(String? scope) async {
    final next = (scope == null || scope.isEmpty) ? null : scope;
    if (next == _scope) return;
    _flushTimer?.cancel();
    _flushTimer = null;
    // 切换作用域前先把旧作用域的增量写回磁盘。
    await _flushNow();
    _cache.clear();
    _byIndex.clear();
    _scope = next;
    if (next == null) return;
    if (!_knownScopes.contains(next)) _knownScopes.insert(0, next);
    await _restore(next);
  }

  static Future<void> _restore(String scope) async {
    if (_restoring) return;
    _restoring = true;
    try {
      final all = await MspSettingCacheStore.loadAll();
      final entries = all[scope];
      if (entries == null || entries.isEmpty) return;
      // 读盘期间可能已经切换了作用域，避免把旧数据塞进新表。
      if (_scope != scope) return;
      entries.forEach((name, raw) {
        if (_cache.containsKey(name)) return; // 新读到的优先
        final info = raw == null ? null : MspSettingInfo.fromJson(raw);
        _cache[name] = info;
        if (info != null && info.index >= 0) {
          _byIndex[info.index] = info;
        }
      });
    } finally {
      _restoring = false;
    }
  }

  static void _scheduleFlush() {
    if (_scope == null) return;
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 900), () {
      unawaited(_flushNow());
    });
  }

  /// 立即写盘（去抖到期、切作用域、退出配置器时调用）。
  static Future<void> flush() => _flushNow();

  static Future<void> _flushNow() async {
    final scope = _scope;
    if (scope == null || _cache.isEmpty) return;
    final entries = <String, dynamic>{};
    _cache.forEach((name, info) {
      entries[name] = info?.toJson();
    });
    if (!_knownScopes.contains(scope)) _knownScopes.insert(0, scope);
    await MspSettingCacheStore.saveScope(
      scope,
      entries,
      keepOrder: List<String>.from(_knownScopes),
    );
  }

  /// 清空磁盘缓存（版本升级/排障用）。
  @visibleForTesting
  static Future<void> wipeDisk() async {
    clear();
    _knownScopes.clear();
    await MspSettingCacheStore.wipe();
  }
}
