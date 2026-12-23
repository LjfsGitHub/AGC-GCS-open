import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/msp/msp_settings_models.dart';
import '../services/msp/msp_settings_service.dart';
import '../services/msp/msp_setting_info_cache.dart';
import 'msp_provider.dart';

class InavSettingsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final MspSettingsService _service = MspSettingsService(_msp.client);

  bool _isLoadingCatalog = false;
  double _catalogProgress = 0.0;
  String? _error;

  List<MspParameterGroup> _groups = const [];
  final Map<int, MspSettingInfo> _settingsByIndex = {};

  InavSettingsProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  bool get isLoadingCatalog => _isLoadingCatalog;
  double get catalogProgress => _catalogProgress;
  String? get error => _error;

  List<MspParameterGroup> get groups => _groups;
  List<MspSettingInfo> get settings => _settingsByIndex.values.toList()
    ..sort((a, b) => a.index.compareTo(b.index));

  Future<void> loadCatalog({int maxItems = 800}) async {
    if (_isLoadingCatalog) return;
    _isLoadingCatalog = true;
    _catalogProgress = 0.0;
    _error = null;
    notifyListeners();

    try {
      if (!_msp.isConnected) throw Exception('Not connected');
      _msp.client.start();

      _groups = await _service.loadParameterGroups();
      _settingsByIndex.clear();

      final totalPlanned = _estimateTotalToLoad(maxItems);
      var loaded = 0;

      for (final g in _groups) {
        for (var idx = g.startIndex; idx <= g.endIndex; idx++) {
          if (loaded >= maxItems) break;
          // 先看「按索引」持久化缓存：同一块飞控（同 target/版本/构建号）
          // 第二次进配置器时 0 往返，600 条从 ~30s 变成立即完成。
          final cached = MspSettingInfoCache.getByIndex(idx);
          if (cached != null) {
            _settingsByIndex[cached.index] = cached;
          } else {
            final info = await _service.getSettingInfoByIndex(idx);
            if (info != null) {
              _settingsByIndex[info.index] = info;
              // 写入缓存（同时也会进 name 维度和磁盘）
              MspSettingInfoCache.put(info.name, info);
            }
          }
          loaded++;

          if (loaded % 10 == 0) {
            _catalogProgress = totalPlanned == 0
                ? 0.0
                : (loaded / totalPlanned).clamp(0.0, 1.0);
            notifyListeners();
          }
        }
        if (loaded >= maxItems) break;
      }

      _catalogProgress = 1.0;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingCatalog = false;
      notifyListeners();
    }
  }

  int _estimateTotalToLoad(int maxItems) {
    var total = 0;
    for (final g in _groups) {
      total += g.count;
      if (total >= maxItems) return maxItems;
    }
    return total.clamp(0, maxItems);
  }

  Future<dynamic> readValue(MspSettingInfo info) =>
      _service.getSettingValue(info);
  Future<void> writeValue(MspSettingInfo info, dynamic value) =>
      _service.setSettingValue(info, value);
  Future<void> commit() => _service.commitToEeprom();
  Future<void> reboot() => _service.reboot();
}
