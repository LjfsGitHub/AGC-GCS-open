import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_programming_models.dart';
import '../msp_provider.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../services/inav/programming_service.dart';

class InavProgrammingProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavProgrammingService _service =
      InavProgrammingService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  List<InavLogicCondition> _logicConditions = const [];
  List<InavProgrammingPid> _programmingPids = const [];
  List<int> _programmingPidStatus = const [];
  InavGvarStatus _gvarStatus = const InavGvarStatus([]);

  /// 64 条逻辑条件的实时值（固件 int32）。空表示还没读到。
  List<int> _logicConditionValues = const [];

  /// 哪些槽位被配置过（64 位掩码）。null = 固件不支持 0x203C。
  int? _logicConfiguredMask;

  Timer? _statusTimer;
  bool _disposed = false;

  /// 切页保活后本 provider 仍然活着，但只有这一页可见时才值得每 100ms 拉状态。
  final InavPageActivity? activity;

  InavProgrammingProvider({
    required MspProvider mspProvider,
    this.activity,
  }) : _msp = mspProvider;

  bool get _visible => activity == null || activity!.isActive('programming');

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  List<InavLogicCondition> get logicConditions => _logicConditions;
  List<InavProgrammingPid> get programmingPids => _programmingPids;
  List<int> get programmingPidStatus => _programmingPidStatus;
  InavGvarStatus get gvarStatus => _gvarStatus;
  List<int> get logicConditionValues => _logicConditionValues;
  int? get logicConfiguredMask => _logicConfiguredMask;

  /// 第 [index] 条逻辑条件的实时值；没读到返回 null。
  int? logicValueAt(int index) {
    if (index < 0 || index >= _logicConditionValues.length) return null;
    return _logicConditionValues[index];
  }

  /// 该槽位是否「被配置过」。固件不支持掩码时返回 null（UI 按「有启用」兜底）。
  bool? logicConfiguredAt(int index) {
    final mask = _logicConfiguredMask;
    if (mask == null || index < 0 || index >= 64) return null;
    return (mask >> index) & 1 == 1;
  }

  bool _lcDirty = false;
  bool _pidDirty = false;
  bool get isDirty => _lcDirty || _pidDirty;

  /// 测试用：直接注入数据（对齐 `InavBlackboxProvider.debugSeed`）。
  /// 注意 `load()` 失败时不会覆盖已注入的值，所以注入后仍可跑页级冒烟。
  void debugSeed({
    List<InavLogicCondition>? logicConditions,
    List<InavProgrammingPid>? programmingPids,
    List<int>? programmingPidStatus,
    InavGvarStatus? gvarStatus,
    List<int>? logicConditionValues,
    int? logicConfiguredMask,
  }) {
    if (logicConditions != null) _logicConditions = logicConditions;
    if (programmingPids != null) _programmingPids = programmingPids;
    if (programmingPidStatus != null) _programmingPidStatus = programmingPidStatus;
    if (gvarStatus != null) _gvarStatus = gvarStatus;
    if (logicConditionValues != null) _logicConditionValues = logicConditionValues;
    if (logicConfiguredMask != null) _logicConfiguredMask = logicConfiguredMask;
    notifyListeners();
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      // 分块加载 + 到货即通知：先出条件表，再补 PID 与状态。
      _logicConditions = await _service.readLogicConditions();
      notifyListeners();

      try {
        _logicConfiguredMask = await _service.readLogicConditionsConfiguredMask();
      } catch (_) {}

      _programmingPids = await _service.readProgrammingPid();
      notifyListeners();

      _programmingPidStatus = await _service.readProgrammingPidStatus();
      _gvarStatus = await _service.readGvarStatus();
      try {
        _logicConditionValues = await _service.readLogicConditionsStatus();
      } catch (_) {}
      _lcDirty = _pidDirty = false;
      _startStatusPolling();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 状态轮询。官方 `tabs/programming.js:71` 用 `interval.add(..., 100)`，
  /// 每 100ms 拉一次「逻辑条件状态 + 全局变量 + 编程 PID 状态」三条命令。
  ///
  /// 我们之前是 350ms 且**不拉逻辑条件状态**，所以「状态」列一直是空的。
  /// 队列积压时跳过这一拍，避免把链路堵死（丢一帧状态无所谓）。
  void _startStatusPolling() {
    if (_disposed) return;
    _statusTimer?.cancel();
    _statusTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      if (!_visible) return;
      if (_msp.client.pendingRequestCount > 8) return;
      try {
        final lcValues = await _service.readLogicConditionsStatus();
        final pidStatus = await _service.readProgrammingPidStatus();
        final gvar = await _service.readGvarStatus();
        if (_disposed) return;
        _logicConditionValues = lcValues;
        _programmingPidStatus = pidStatus;
        _gvarStatus = gvar;
        notifyListeners();
      } catch (_) {}
    });
  }

  void stopPolling() {
    _statusTimer?.cancel();
    _statusTimer = null;
  }

  void updateLogicCondition(int index, InavLogicCondition cond) {
    if (index < 0 || index >= _logicConditions.length) return;
    final list = List<InavLogicCondition>.from(_logicConditions);
    list[index] = cond;
    _logicConditions = list;
    _lcDirty = true;
    notifyListeners();
  }

  void updateProgrammingPid(int index, InavProgrammingPid pid) {
    if (index < 0 || index >= _programmingPids.length) return;
    final list = List<InavProgrammingPid>.from(_programmingPids);
    list[index] = pid;
    _programmingPids = list;
    _pidDirty = true;
    notifyListeners();
  }

  Future<void> save() async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      if (_lcDirty) {
        for (var i = 0; i < _logicConditions.length; i++) {
          await _service.writeLogicCondition(
              index: i, condition: _logicConditions[i]);
        }
      }
      if (_pidDirty) {
        for (var i = 0; i < _programmingPids.length; i++) {
          await _service.writeProgrammingPid(i, _programmingPids[i]);
        }
      }
      await _service.commitToEeprom();
      _lcDirty = _pidDirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
