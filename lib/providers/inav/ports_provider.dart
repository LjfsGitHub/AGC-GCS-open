import 'package:flutter/foundation.dart';

import '../../models/inav/inav_serial_port.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/ports_service.dart';
import '../../utils/inav_save_flow.dart';

class InavPortsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavPortsService _service = InavPortsService(_msp.client);

  bool _isLoading = false;
  String? _error;
  bool _disposed = false;
  int _loadGeneration = 0;

  List<InavSerialPort> _ports = const [];
  List<InavSerialPort> get ports => _ports;

  bool _dirty = false;
  bool get isDirty => _dirty;

  bool get isLoading => _isLoading;
  String? get error => _error;

  InavPortsProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  Future<void> ensureLoaded() async {
    if (_isLoading || _ports.isNotEmpty || _dirty) return;
    await load();
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    _isLoading = true;
    _error = null;
    _notifyIfAlive();
    try {
      _msp.client.start();
      final ports = await _service.loadPorts();
      if (_disposed || generation != _loadGeneration) return;
      _ports = ports;
      _dirty = false;
    } catch (e) {
      if (_disposed || generation != _loadGeneration) return;
      _error = e.toString();
    } finally {
      if (_isCurrent(generation)) {
        _isLoading = false;
        _notifyIfAlive();
      }
    }
  }

  void updatePort(int index, InavSerialPort port) {
    if (index < 0 || index >= _ports.length) return;
    final list = List<InavSerialPort>.from(_ports);
    list[index] = port;
    _ports = list;
    _dirty = true;
    _notifyIfAlive();
  }

  void updatePortByIdentifier(int identifier, InavSerialPort port) {
    for (var i = 0; i < _ports.length; i++) {
      if (_ports[i].identifier == identifier) {
        updatePort(i, port);
        return;
      }
    }
  }

  /// 仅供布局/渲染测试注入端口表；真实链路只有 [load]。
  @visibleForTesting
  void debugSetPorts(List<InavSerialPort> ports) {
    _ports = List<InavSerialPort>.unmodifiable(ports);
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  Future<void> save({bool commit = true, bool reboot = false}) async {
    final generation = ++_loadGeneration;
    _isLoading = true;
    _error = null;
    _notifyIfAlive();
    try {
      await _service.savePorts(_ports);
      if (_disposed || generation != _loadGeneration) return;
      if (reboot) {
        // Align with INAV: ports changes require reboot; auto reconnect afterwards.
        await InavSaveFlow.commitAndRebootThenReconnect(
          msp: _msp,
          commitToEeprom: commit ? _service.commit : () async {},
          reboot: _service.reboot,
        );
      } else if (commit) {
        await _service.commit();
      }
      if (_disposed || generation != _loadGeneration) return;
      _dirty = false;
    } catch (e) {
      if (_disposed || generation != _loadGeneration) return;
      _error = e.toString();
    } finally {
      if (_isCurrent(generation)) {
        _isLoading = false;
        _notifyIfAlive();
      }
    }
  }

  bool _isCurrent(int generation) =>
      !_disposed && generation == _loadGeneration;

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _loadGeneration++;
    super.dispose();
  }
}
