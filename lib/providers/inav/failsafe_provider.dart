import 'package:flutter/foundation.dart';

import '../../models/inav/inav_failsafe_config.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/failsafe_service.dart';

class InavFailsafeProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavFailsafeService _service = InavFailsafeService(_msp.client);

  bool _isLoading = false;
  String? _error;
  bool _dirty = false;
  int _loadEpoch = 0;

  InavFailsafeConfig? _config;

  InavFailsafeProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isDirty => _dirty;
  int get loadEpoch => _loadEpoch;
  InavFailsafeConfig? get config => _config;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _config = await _service.read();
      _loadEpoch++;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void update(InavFailsafeConfig cfg) {
    _config = cfg;
    _dirty = true;
    notifyListeners();
  }

  Future<void> save({bool reboot = true}) async {
    final cfg = _config;
    if (cfg == null) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _service.write(cfg);
      await _service.commit();
      if (reboot) {
        await _service.reboot();
        await _msp.reconnectAfterReboot();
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
