import 'dart:convert';

import '../../../services/storage_service.dart';
import '../rtk_models.dart';

class BaseStationRepository {
  static const String _kBaseList = 'rtk_base_position_list_v2';
  static const String _kCurrentBase = 'rtk_base_position_current_v2';

  final StorageService _storage;
  BaseStationRepository(this._storage);

  Future<void> init() => _storage.init();

  List<BasePosition> loadAll() {
    final raw = _storage.getString(_kBaseList);
    if (raw == null || raw.isEmpty) return <BasePosition>[];
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BasePosition.fromJson)
          .toList();
      return list;
    } catch (_) {
      return <BasePosition>[];
    }
  }

  Future<void> saveAll(List<BasePosition> list) async {
    final payload = jsonEncode(list.map((e) => e.toJson()).toList());
    await _storage.setString(_kBaseList, payload);
  }

  BasePosition? loadCurrent() {
    final raw = _storage.getString(_kCurrentBase);
    if (raw == null || raw.isEmpty) return null;
    try {
      return BasePosition.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCurrent(BasePosition value) async {
    await _storage.setString(_kCurrentBase, jsonEncode(value.toJson()));
  }

  Future<void> upsert(BasePosition position) async {
    final list = loadAll();
    final idx = list.indexWhere((e) => e.name == position.name);
    if (idx >= 0) {
      list[idx] = position;
    } else {
      list.add(position);
    }
    await saveAll(list);
  }

  Future<void> removeByName(String name) async {
    final list = loadAll()..removeWhere((e) => e.name == name);
    await saveAll(list);
  }
}
