import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/inav/inav_modes_constants.dart';
import '../../models/inav/inav_modes_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/configuration_service.dart';
import '../../services/inav/modes_service.dart';
import '../../services/msp/msp_settings_service.dart';

/// 模式（官方 `tabs/auxiliary.html`）页状态。
///
/// 除配置数据外，本页还要显示**实时**状态，官方在 `auxiliary.js:504` 用
/// `interval.add('aux_data_pull', get_rc_data, 50)` 以 50ms 拉 `MSP_RC`，
/// 并在 `update_ui()`（`:393`）里按 `MSP_ACTIVEBOXES` 位图给每个模式上色。
/// 我方按同样节奏轮询，但 `MSP_ACTIVEBOXES` 降到 200ms 一次（位图变化远慢于
/// 摇杆，且单队列协议下要给它让出带宽）。
class InavModesProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavModesService _service = InavModesService(_msp.client);
  late final InavConfigurationService _configService =
      InavConfigurationService(_msp.client);

  /// 官方 `auto_select_channel` 的模块级 `prevChannelsValues`（auxiliary.js:480）。
  List<int>? _prevRcValues;

  /// 官方 `FC.MISC.rssi_channel`（auxiliary.js:468 传入 auto_select_channel 的第 3 个参数），
  /// 1-based，0 表示未启用；自动选通道时排除 `rssi_channel - 1`。
  int _rssiChannel = 0;

  /// 机型平台（固件 `platform_type`，1 = 固定翼）。
  /// 官方 `js/peripherals.js:18-45` 用它把 mode 11 的名字在固定翼上改成
  /// `NAV LOITER`（多旋翼上仍是 `NAV POSHOLD`）。
  int _platformType = 0;
  int get platformType => _platformType;

  /// 按机型/外设重写模式名。目前只做平台分支；Runcam 相机控制名需要读
  /// 串口功能位，暂未接（见 docs 里的待办）。
  String displayModeName(int modeId) {
    // PLATFORM_AIRPLANE = 1（`target/common.h` / `fc/settings.yaml: platform_type`）
    if (modeId == 11 && _platformType == 1) return 'NAV LOITER';
    return inavModeName(modeId);
  }

  /// 官方 `auxiliary.js:158-169` 插入的 `Auto` 选项 `val(-1)`。
  /// 下拉选中后把 range 的 aux 通道写成 -1，由下方 auto_select 逻辑实时回写真实通道。
  static const int autoChannelIndex = -1;

  static const _kHideUnused = 'inav_aux_hide_unused';

  /// 官方 `interval.add('aux_data_pull', get_rc_data, 50)`（auxiliary.js:504）
  static const _rcPollInterval = Duration(milliseconds: 50);

  /// `MSP_ACTIVEBOXES` 每 4 个周期读一次（~200ms）
  static const _boxPollEvery = 4;

  bool _isLoading = false;
  String? _error;

  List<int> _boxIds = const [];
  List<InavModeRange> _ranges = const [];
  bool _dirty = false;

  /// 官方 `store.get('hideUnusedModes', false)`（auxiliary.js:495）——
  /// 这是配置器本地偏好，存在 localStorage；我方落 SharedPreferences。
  bool _hideUnused = false;

  List<int> _rcChannels = const [];
  List<int> _activeBoxWords = const [];

  Timer? _liveTimer;
  bool _liveBusy = false;
  int _liveTick = 0;
  bool _disposed = false;

  InavModesProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：不可见时不轮询 RC / 模式位。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('auxiliary');

  bool get isLoading => _isLoading;
  String? get error => _error;
  List<int> get boxIds => _boxIds;
  List<InavModeRange> get ranges => _ranges;
  bool get isDirty => _dirty;
  bool get hideUnused => _hideUnused;
  List<int> get rcChannels => _rcChannels;

  /// 官方 `FC.RC.active_channels - 4`：AUX 通道数量即下拉框条目数。
  int get auxChannelCount =>
      _rcChannels.length > 4 ? _rcChannels.length - 4 : 0;

  /// 是否已收到过实时通道数据（决定 marker 是否画）
  bool get hasLiveRc => _rcChannels.isNotEmpty;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _boxIds = await _service.loadBoxIds();
      _ranges = await _service.loadModeRanges();
      _dirty = false;
      // 官方 auto_select_channel 需要 RSSI 通道来排除它（auxiliary.js:468/509）。
      // 这一项读取失败不应让整页加载失败，单独兜底为 0（未启用）。
      try {
        final pv = await MspSettingsService(_msp.client)
            .getValueByName('platform_type');
        _platformType = pv is num ? pv.toInt() : int.tryParse('$pv') ?? 0;
      } catch (_) {
        _platformType = 0;
      }
      try {
        _rssiChannel = (await _configService.readMisc()).rssiChannel;
      } catch (_) {
        _rssiChannel = 0;
      }
      startLive();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 读取本地偏好（隐藏未使用）。
  Future<void> loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _hideUnused = prefs.getBool(_kHideUnused) ?? false;
      notifyListeners();
    } catch (_) {
      // 插件不可用（测试/受限环境）：保持默认 false。
    }
  }

  Future<void> setHideUnused(bool value) async {
    if (_hideUnused == value) return;
    _hideUnused = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kHideUnused, value);
    } catch (_) {}
  }

  /// 该模式是否被飞控激活（官方的 `.on`，蓝色 `#37a8db`）。
  bool isModeActive(int modeId) {
    final bit = _boxIds.indexOf(modeId);
    if (bit < 0) return false;
    final word = bit ~/ 32;
    final shift = bit % 32;
    if (word >= _activeBoxWords.length) return false;
    return ((_activeBoxWords[word] >> shift) & 1) != 0;
  }

  /// 该模式的通道值（clamp 到 900~2100，与 `auxiliary.js:378` 的 update_marker 一致）。
  int channelValueOf(InavModeRange r) {
    // 选中「自动」时还没有真实通道（aux= -1），不画 marker，避免误取 roll 通道。
    if (r.auxChannelIndex < 0) return -1;
    final idx = r.auxChannelIndex + 4;
    if (idx < 0 || idx >= _rcChannels.length) {
      return -1; // 无实时数据
    }
    return _rcChannels[idx].clamp(900, 2100);
  }

  /// 该模式是否处于「滑块落在范围内但飞控未激活」（官方的 `.inRange`，深蓝 `#104156`）。
  ///
  /// 官方把范围与通道值都换算成 0~100 百分比再比较（`auxiliary.js:418-431`），
  /// 一次性消除量纲，这里直接比数值，等价。
  bool isModeInRange(InavModeRange r) {
    final v = channelValueOf(r);
    if (v < 0) return false;
    return v >= r.start && v <= r.end;
  }

  /// 是否为「完全未配置」的模式行（官方：无 `.range` 子元素）。
  bool isModeUnconfigured(int modeId) =>
      !_ranges.any((r) => r.id == modeId && !r.isEmpty);

  /// 官方 `hasUsedMode`：至少有一个模式配了范围，才允许「隐藏未使用」生效。
  bool get hasUsedMode => _ranges.any((r) => !r.isEmpty);

  /// ACRO 可用性（官方 `acroEnabled`，`auxiliary.js:396-449`）。
  ///
  /// 初始 `acroEnabled = true`，只要下面任一「与 ACRO 互斥的飞行模式」被激活或
  /// 处于范围内，就置 false —— 即 ACRO 是「没有其它飞行模式」时的兜底模式。
  static const acroConflictModes = <String>[
    'ANGLE',
    'HORIZON',
    'MANUAL',
    'ANGLE HOLD',
    'NAV RTH',
    'NAV POSHOLD',
    'NAV CRUISE',
    'NAV COURSE HOLD',
    'NAV WP',
    'GCS NAV',
  ];

  bool acroAvailable(List<String> modeNamesById) {
    for (final r in _ranges) {
      if (r.isEmpty) continue;
      final name = r.id < modeNamesById.length ? modeNamesById[r.id] : '';
      if (!acroConflictModes.contains(name)) continue;
      if (isModeActive(r.id) || isModeInRange(r)) return false;
    }
    return true;
  }

  /// 官方 `auto_select_channel(RC_channels, activeChannels, RSSI_channel)`
  /// （`tabs/auxiliary.js:479-511`）：逐帧比较前后通道值，变化最大的 AUX 通道
  /// 差值 ≥100 时把选中「自动」(aux=-1) 的 range 自动切到该通道，并排除 RSSI。
  ///
  /// 「自动」是一次性的：切成真实通道后该 range 不再是 -1，下一帧官方会因为
  /// `option[value="-1"]:selected` 不存在而重置 `prevChannelsValues`（:481-485）。
  /// 这里由 50ms 轮询（:504）驱动，行为等价。
  @visibleForTesting
  void applyAutoSelectChannel(List<int> rc) {
    // 没有任何 range 选「自动」→ 官方清空历史帧并 return。
    if (!_ranges.any((r) => r.auxChannelIndex == autoChannelIndex)) {
      _prevRcValues = null;
      return;
    }
    if (_prevRcValues == null || rc.isEmpty) {
      // 官方 fillPrevChannelsValues = RC_channels.slice(0)（clone）。
      _prevRcValues = List<int>.from(rc);
      return;
    }

    final prev = _prevRcValues!;
    // 官方 diff_array 截到 activeChannels；我方 rc 长度即固件上报的通道数。
    final active = rc.length < prev.length ? rc.length : prev.length;
    var largest = 0;
    var indexOfMax = -1;
    for (var i = 0; i < active; i++) {
      final diff = (prev[i] - rc[i]).abs();
      if (diff > largest) {
        largest = diff;
        indexOfMax = i;
      }
    }
    // 每帧结束都刷新历史帧（官方在三个 return 分支里都会 fillPrev）。
    _prevRcValues = List<int>.from(rc);

    // 最小变化量 100（:499-501）。
    if (largest < 100) return;
    // 只有 AUX 通道（下标 ≥4）可选；排除 RSSI（官方 :507 的 `RSSI_channel - 1`）。
    if (indexOfMax < 4 || indexOfMax == _rssiChannel - 1) return;
    final channel = indexOfMax - 4;

    final list = List<InavModeRange>.from(_ranges);
    var changed = false;
    for (var i = 0; i < list.length; i++) {
      if (list[i].auxChannelIndex == autoChannelIndex) {
        list[i] = list[i].copyWith(auxChannelIndex: channel);
        changed = true;
      }
    }
    if (changed) {
      _ranges = list;
      _dirty = true;
      notifyListeners();
    }
  }

  /// @visibleForTesting 仅用于测试注入 RSSI 通道（官方 FC.MISC.rssi_channel）。
  @visibleForTesting
  void debugSetRssiChannel(int channel) => _rssiChannel = channel;

  /// 开始 50ms 实时刷新（对应官方 `interval.add(..., 50)`）。
  ///
  /// 未连接时不启动：官方这一页只在连上飞控后才存在，而我方页面可以离线打开
  /// （此时展示的是本地结构），没必要空转请求。
  void startLive() {
    if (_liveTimer != null) return;
    if (!_msp.isConnected) return;
    _liveTick = 0;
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
    // 单队列协议：上一帧没回来就跳过本周期，避免请求堆积把链路压死。
    if (_liveBusy || _disposed) return;
    _liveBusy = true;
    try {
      final rc = await _service.readRcChannels(realtime: true);
      if (rc.isNotEmpty) {
        _rcChannels = rc;
        applyAutoSelectChannel(rc);
      }
      if (_liveTick % _boxPollEvery == 0) {
        _activeBoxWords = await _service.readActiveBoxes();
      }
      _liveTick++;
      if (!_disposed) notifyListeners();
    } catch (_) {
      // 轮询失败不打断页面，下一周期继续。
    } finally {
      _liveBusy = false;
    }
  }

  void addRange() {
    addRangeForMode(1);
  }

  void addRangeForMode(int modeId) {
    final list = List<InavModeRange>.from(_ranges);
    final emptyIndex = list.indexWhere((e) => e.isEmpty);
    if (emptyIndex < 0) return;
    // 官方 addRangeToMode 的默认中位：[1300, 1700]（MultiWii 老式 MID 中位），
    // 见 auxiliary.js:171 `var rangeValues = [1300, 1700]`。
    // 通道默认 **Auto(-1)**：官方 `auxiliary.js:294` 传的是 -1
    // （`addRangeToMode(modeElement, -1)` → `.channel.val(-1)`），
    // 由 `:479-511` 的「拨杆后自动选通道」流程决定实际通道。
    // 之前写死 0（CH5），新建范围会直接占用 CH5，可能和已配置的功能撞车。
    list[emptyIndex] = list[emptyIndex].copyWith(
        id: modeId,
        auxChannelIndex: autoChannelIndex,
        start: 1300,
        end: 1700);
    _ranges = list;
    _dirty = true;
    notifyListeners();
  }

  void updateRange(int index, InavModeRange r) {
    if (index < 0 || index >= _ranges.length) return;
    final list = List<InavModeRange>.from(_ranges);
    list[index] = r;
    _ranges = list;
    _dirty = true;
    notifyListeners();
  }

  void removeRange(int index) {
    if (index < 0 || index >= _ranges.length) return;
    final list = List<InavModeRange>.from(_ranges);
    final cur = list[index];
    list[index] = cur.copyWith(id: 0, auxChannelIndex: 0, start: 900, end: 900);
    _ranges = list;
    _dirty = true;
    notifyListeners();
  }

  @visibleForTesting
  void debugSeedRanges(List<InavModeRange> ranges) {
    _ranges = ranges;
    _dirty = false;
    notifyListeners();
  }

  @visibleForTesting
  void debugSeedLive({List<int>? rc, List<int>? boxWords, List<int>? boxIds}) {
    if (rc != null) _rcChannels = rc;
    if (boxWords != null) _activeBoxWords = boxWords;
    if (boxIds != null) _boxIds = boxIds;
    notifyListeners();
  }

  Future<void> save({bool reboot = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _service.saveModeRanges(_ranges);
      await _service.commit();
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

  @override
  void dispose() {
    _disposed = true;
    stopLive();
    super.dispose();
  }
}
