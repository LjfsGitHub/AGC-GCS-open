import 'package:flutter/foundation.dart';

import '../../models/inav/inav_output_mapping.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/output_mapping_service.dart';

class InavOutputMappingProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavOutputMappingService _service =
      InavOutputMappingService(_msp.client);

  bool _isLoading = false;
  String? _error;

  InavOutputMapping? _mapping;
  InavOutputMapping? get mapping => _mapping;

  Map<int, int> _timerOverrides = const {};
  Map<int, int> get timerOverrides => _timerOverrides;

  bool _dirty = false;
  bool get isDirty => _dirty;

  bool get isLoading => _isLoading;
  String? get error => _error;

  InavOutputMappingProvider({required MspProvider mspProvider})
      : _msp = mspProvider;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _mapping = await _service.loadOutputMappingExt2();
      _timerOverrides = await _service.loadTimerOutputModes();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  int overrideOf(int timerId) =>
      _timerOverrides[timerId] ?? InavOutputMapping.timerOutputModeAuto;

  void setOverride(int timerId, int mode) {
    final m = Map<int, int>.from(_timerOverrides);
    m[timerId] = mode;
    _timerOverrides = m;
    _dirty = true;
    notifyListeners();
  }

  Future<void> saveOverrides({bool commit = true, bool reboot = false}) async {
    if (_mapping == null) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final used = _mapping!.getUsedTimerIds();
      for (final timerId in used) {
        final mode = overrideOf(timerId);
        await _service.setTimerOutputMode(timerId: timerId, mode: mode);
      }
      if (commit) await _service.commit();
      if (reboot) {
        // 重启的 ACK 常常收不到（飞控直接复位），不是失败，别因此跳过重连。
        try {
          await _service.reboot();
        } catch (_) {}
        // 重启后立刻重连并重载本页（官方 INAV 同行为），别等「无数据」兜底。
        await _msp.reconnectAfterReboot();
        await load();
      }
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
