import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 已屏蔽用户的本地记录。
class BlockedUserRecord {
  const BlockedUserRecord({
    required this.id,
    required this.nickname,
    required this.blockedAt,
  });

  final int id;
  final String nickname;
  final DateTime blockedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nickname': nickname,
        'blocked_at': blockedAt.millisecondsSinceEpoch,
      };

  static BlockedUserRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! num) return null;
    final at = raw['blocked_at'];
    return BlockedUserRecord(
      id: id.toInt(),
      nickname: raw['nickname']?.toString() ?? '',
      blockedAt: DateTime.fromMillisecondsSinceEpoch(
        at is num ? at.toInt() : 0,
      ),
    );
  }
}

/// 用户屏蔽（本地黑名单）。
///
/// App Store 审核 Guideline 1.2 要求 UGC 应用提供「屏蔽滥用用户」的能力，
/// 且屏蔽后必须立刻把该用户的内容从信息流里移除。这里用本地持久化实现，
/// 不依赖服务端改造：
///  - [block] 写入黑名单后立即 notifyListeners，[ForumProvider] 随即过滤 feed；
///  - 同时由 ForumProvider 调 /forum/report 通知开发者（苹果括号里的要求）。
///
/// 单例：论坛列表、帖子详情、评论树、设置页共用同一份状态。
class UserBlockService extends ChangeNotifier {
  UserBlockService._();

  static final UserBlockService instance = UserBlockService._();

  static const _kRecordsKey = 'forum_blocked_users_v1';

  final Map<int, BlockedUserRecord> _records = {};
  bool _loaded = false;
  Future<void>? _loading;

  bool get isLoaded => _loaded;

  /// 按屏蔽时间倒序，最近屏蔽的排前面。
  List<BlockedUserRecord> get blockedUsers {
    final out = _records.values.toList()
      ..sort((a, b) => b.blockedAt.compareTo(a.blockedAt));
    return out;
  }

  Set<int> get blockedIds => _records.keys.toSet();

  int get count => _records.length;

  bool isBlocked(int? userId) {
    if (userId == null) return false;
    return _records.containsKey(userId);
  }

  /// 幂等：多次调用只会加载一次。
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final inFlight = _loading;
    if (inFlight != null) return inFlight;
    _loading = _load();
    try {
      await _loading;
    } finally {
      _loading = null;
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kRecordsKey);
      _records.clear();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final record = BlockedUserRecord.fromJson(item);
            if (record != null) _records[record.id] = record;
          }
        }
      }
    } catch (e) {
      debugPrint('UserBlockService load: $e');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        _records.values.map((e) => e.toJson()).toList(),
      );
      await prefs.setString(_kRecordsKey, encoded);
    } catch (e) {
      debugPrint('UserBlockService persist: $e');
    }
  }

  /// 屏蔽用户。写入后立即通知，feed 立刻剔除其内容。
  Future<void> block({required int userId, required String nickname}) async {
    if (userId <= 0) return;
    await ensureLoaded();
    if (_records.containsKey(userId)) return;
    _records[userId] = BlockedUserRecord(
      id: userId,
      nickname: nickname.trim(),
      blockedAt: DateTime.now(),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> unblock(int userId) async {
    await ensureLoaded();
    if (_records.remove(userId) == null) return;
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    if (_records.isEmpty) return;
    _records.clear();
    notifyListeners();
    await _persist();
  }
}
