import 'dart:convert';

import '../models/dtu_speed_session.dart';
import 'storage_service.dart';

/// 未上传测速会话的本地持久化（SharedPreferences）。
class DtuSpeedSessionStore {
  static final DtuSpeedSessionStore _instance = DtuSpeedSessionStore._();
  factory DtuSpeedSessionStore() => _instance;
  DtuSpeedSessionStore._();

  static const _keyPending = 'dtu_speed_pending_sessions';

  final StorageService _storage = StorageService();

  Future<List<DtuSpeedSession>> listPending() async {
    await _storage.init();
    final raw = _storage.getString(_keyPending);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => DtuSpeedSession.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => !s.uploaded && s.localId.isNotEmpty && s.maxSpeedKmh > 0)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<DtuSpeedSession> addPending({
    required String imei,
    required double maxSpeedKmh,
    Duration? duration,
    DateTime? testedAt,
  }) async {
    final session = DtuSpeedSession(
      localId: '${DateTime.now().millisecondsSinceEpoch}_${imei.hashCode}',
      imei: imei,
      maxSpeedKmh: maxSpeedKmh,
      duration: duration,
      testedAt: testedAt ?? DateTime.now(),
    );
    final all = await listPending();
    all.insert(0, session);
    await _savePending(all);
    return session;
  }

  Future<void> removePending(String localId) async {
    final all = await listPending();
    all.removeWhere((s) => s.localId == localId);
    await _savePending(all);
  }

  Future<void> _savePending(List<DtuSpeedSession> sessions) async {
    await _storage.init();
    final encoded = jsonEncode(sessions.map((s) => s.toJson()).toList());
    await _storage.setString(_keyPending, encoded);
  }
}
