import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../models/inav/inav_adjustment_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/adjustments_service.dart';
import '../../services/inav/modes_service.dart';

class InavAdjustmentsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavAdjustmentsService _service =
      InavAdjustmentsService(_msp.client);
  late final InavModesService _rcService = InavModesService(_msp.client);

  /// 官方 `tabs/adjustments.js:269`：`interval.add('aux_data_pull', get_rc_data, 50)`。
  /// 与 auxiliary 页同频（50ms 拉 `MSP_RC`，见 modes_provider.dart:24）。
  static const _rcPollInterval = Duration(milliseconds: 50);

  bool _isLoading = false;
  String? _error;
  List<InavAdjustmentRange> _ranges = [];
  int _auxChannelCount = 4;
  bool _dirty = false;

  /// 实时 RC 通道（u16 PWM），由 [_pollOnce] 以 50ms 刷新。
  List<int> _rcChannels = const [];
  Timer? _liveTimer;
  bool _liveBusy = false;
  bool _disposed = false;

  InavAdjustmentsProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：50ms 的 RC 游标轮询只在可见时跑。
  final InavPageActivity? activity;
  bool get _visible =>
      activity == null || activity!.isActive('adjustments');

  bool get isLoading => _isLoading;
  String? get error => _error;
  List<InavAdjustmentRange> get ranges => _ranges;
  int get auxChannelCount => _auxChannelCount;
  bool get isDirty => _dirty;

  /// 是否已收到过实时通道数据（决定是否画 marker）。
  bool get hasLiveRc => _rcChannels.isNotEmpty;
  List<int> get rcChannels => _rcChannels;

  /// 该行 AUX 通道的当前 PWM。官方 `adjustments.js:261`：
  /// `FC.RC.channels[auxChannelIndex + 4]`，并由 `update_marker`（`:235-239`）
  /// clamp 到 900~2100。无实时数据时返回 -1。
  int channelValueOf(InavAdjustmentRange r) {
    final idx = r.auxChannelIndex + 4;
    if (idx < 0 || idx >= _rcChannels.length) return -1;
    return _rcChannels[idx].clamp(900, 2100);
  }

  static const _loadTimeout = Duration(seconds: 8);

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      await _loadWithTimeout();
      _dirty = false;
      // 官方 `adjustments.js:269` 加载完立即注册 50ms 通道轮询。
      startLive();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 开始 50ms 实时 RC 轮询（官方 `adjustments.js:269`，同 auxiliary 页）。
  /// 未连接时不启动：官方页面只在连上飞控后存在，我方页面可离线打开。
  void startLive() {
    if (_liveTimer != null || _disposed) return;
    if (!_msp.isConnected) return;
    _liveTimer = Timer.periodic(_rcPollInterval, (_) {
      if (!_visible) return;
      unawaited(_pollOnce());
    });
  }

  void stopLive() {
    _liveTimer?.cancel();
    _liveTimer = null;
    _liveBusy = false;
  }

  Future<void> _pollOnce() async {
    // 单飞 MSP 队列：上一帧没回来就跳过本周期，失败静默、下一周期继续。
    if (_liveBusy || _disposed) return;
    _liveBusy = true;
    try {
      final rc = await _rcService.readRcChannels(realtime: true);
      // 去重：空帧不覆盖上一帧，避免 marker 闪烁回零。
      if (rc.isNotEmpty) _rcChannels = rc;
      if (!_disposed) notifyListeners();
    } catch (_) {
      // 轮询失败不打断配置页面（与 modes_provider.dart:198 同策略）。
    } finally {
      _liveBusy = false;
    }
  }

  @visibleForTesting
  void debugSeedLive(List<int> rc) {
    _rcChannels = List<int>.from(rc);
    notifyListeners();
  }

  @override
  void dispose() {
    stopLive();
    _disposed = true;
    super.dispose();
  }

  Future<void> _loadWithTimeout() async {
    final rangesFuture = _service.loadAdjustmentRanges();
    final auxFuture = _service.getAuxChannelCount();
    // 两个请求并发发起，必须一起等：若只 await 前者，后者先失败时其异常没人消费，
    // 会变成「未捕获的异步错误」（测试直接判失败，实机上刷错误日志）。
    final r = await Future.wait<Object>([
      rangesFuture.timeout(
        _loadTimeout,
        onTimeout: () => throw TimeoutException('加载超时，请检查连接后重试'),
      ),
      auxFuture.timeout(
        _loadTimeout,
        onTimeout: () => throw TimeoutException('加载超时，请检查连接后重试'),
      ),
    ]);
    _ranges = r[0] as List<InavAdjustmentRange>;
    _auxChannelCount = r[1] as int;
  }

  void setAuxChannelCount(int n) {
    if (n == _auxChannelCount) return;
    _auxChannelCount = n;
    notifyListeners();
  }

  /// 测试用：直接注入调整槽数据，绕开真机读取（对齐 `InavPidTuningProvider.debugSeedPid`）。
  @visibleForTesting
  void debugSeedRanges(List<InavAdjustmentRange> ranges, {int auxChannelCount = 4}) {
    _ranges = List<InavAdjustmentRange>.from(ranges);
    _auxChannelCount = auxChannelCount;
    _isLoading = false;
    _dirty = false;
    notifyListeners();
  }

  void updateRange(int index, InavAdjustmentRange r) {
    if (index < 0 || index >= _ranges.length) return;
    final list = List<InavAdjustmentRange>.from(_ranges);
    list[index] = r;
    _ranges = list;
    _dirty = true;
    notifyListeners();
  }

  Future<void> save() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _service.saveAdjustmentRanges(_ranges);
      await _service.commit();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
