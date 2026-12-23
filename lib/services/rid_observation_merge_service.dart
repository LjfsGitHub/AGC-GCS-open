import 'package:flutter/foundation.dart';

import '../models/rid_detected_aircraft.dart';

/// 合并 BLE + Wi‑Fi 多路径观测：按射频地址（MAC / BSSID）归并一条，累积各路径与 Basic ID 双槽。
class RidObservationMergeService extends ChangeNotifier {
  RidObservationMergeService({Duration staleTtl = const Duration(seconds: 20)})
      : _staleTtl = staleTtl;

  final Duration _staleTtl;
  final Map<String, RidDetectedAircraft> _byKey = {};
  List<RidDetectedAircraft> get aircraft {
    final list = List<RidDetectedAircraft>.from(_byKey.values);
    list.sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    return list;
  }

  void ingest(RidDetectedAircraft obs) {
    pruneStale(now: obs.lastSeen, notify: false);
    final key = obs.mergeKey;
    final prev = _byKey[key];
    final merged = prev == null ? obs : prev.mergePreferNewer(obs);
    _byKey[key] = merged;
    notifyListeners();
  }

  bool pruneStale({DateTime? now, bool notify = true}) {
    final base = now ?? DateTime.now();
    if (_byKey.isEmpty) return false;
    final staleKeys = <String>[];
    for (final e in _byKey.entries) {
      if (base.difference(e.value.lastSeen) > _staleTtl) {
        staleKeys.add(e.key);
      }
    }
    if (staleKeys.isEmpty) return false;
    for (final key in staleKeys) {
      _byKey.remove(key);
    }
    if (notify) {
      notifyListeners();
    }
    return true;
  }

  void clear() {
    _byKey.clear();
    notifyListeners();
  }

  RidDetectedAircraft? aircraftForMergeKey(String key) => _byKey[key];
}
