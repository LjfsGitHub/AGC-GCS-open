import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_storage_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/blackbox_service.dart';

/// 官方 `tabs/onboard_logging.js:24-39` 的 `blackBoxFields`，**顺序即位序**：
/// 第 i 项对应 `blackboxIncludeFlags` 的第 i 位（`JS:139` `1 << i`）。
/// 界面文案由 `blackbox_page.dart` 按 key 做三语映射，这里只保留结构。
const List<String> kInavBlackboxFieldKeys = <String>[
  'BLACKBOX_FEATURE_NAV_ACC',
  'BLACKBOX_FEATURE_NAV_POS',
  'BLACKBOX_FEATURE_NAV_PID',
  'BLACKBOX_FEATURE_MAG',
  'BLACKBOX_FEATURE_ACC',
  'BLACKBOX_FEATURE_ATTITUDE',
  'BLACKBOX_FEATURE_RC_DATA',
  'BLACKBOX_FEATURE_RC_COMMAND',
  'BLACKBOX_FEATURE_MOTORS',
  'BLACKBOX_FEATURE_GYRO_RAW',
  'BLACKBOX_FEATURE_GYRO_PEAKS_ROLL',
  'BLACKBOX_FEATURE_GYRO_PEAKS_PITCH',
  'BLACKBOX_FEATURE_GYRO_PEAKS_YAW',
  'BLACKBOX_FEATURE_SERVOS',
];

/// 日志速率选项（官方 `onboard_logging.js:189-202` 的 12 档预设）。
class InavBlackboxRateOption {
  final int num;
  final int denom;

  const InavBlackboxRateOption(this.num, this.denom);

  String get value => '$num/$denom';

  /// 官方标签即 `1/2 (50%)` 这种形式（`JS:212/218`）。
  String get label => '$num/$denom (${(num / denom * 100).round()}%)';
}

class InavBlackboxProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavBlackboxService _service = InavBlackboxService(_msp.client);

  /// BLACKBOX 特性位：官方 `onboard_logging.html:16` `data-bit="19"`。
  static const int blackboxFeatureBit = 19;

  /// 官方 `onboard_logging.js:189-202` 的预设档位（分母 32 → 1）。
  static const List<InavBlackboxRateOption> _presetRates =
      <InavBlackboxRateOption>[
    InavBlackboxRateOption(1, 32),
    InavBlackboxRateOption(1, 16),
    InavBlackboxRateOption(1, 8),
    InavBlackboxRateOption(1, 5),
    InavBlackboxRateOption(1, 4),
    InavBlackboxRateOption(1, 3),
    InavBlackboxRateOption(1, 2),
    InavBlackboxRateOption(2, 3),
    InavBlackboxRateOption(3, 4),
    InavBlackboxRateOption(4, 5),
    InavBlackboxRateOption(7, 8),
    InavBlackboxRateOption(1, 1),
  ];

  bool _isLoading = false;
  bool _isSaving = false;
  bool _isErasing = false;
  bool _eraseCancelled = false;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  bool _downloadDone = false;
  bool _downloadCancelled = false;
  String? _error;
  bool _dirty = false;

  int _features = 0;
  InavDataflashSummary? _dataflash;
  InavSdcardSummary? _sdcard;
  InavBlackboxConfig? _config;

  Timer? _sdcardTimer;

  InavBlackboxProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：2s 的 SD 卡状态轮询不可见时跳拍。
  final InavPageActivity? activity;
  bool get _visible =>
      activity == null || activity!.isActive('onboard_logging');

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isErasing => _isErasing;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  bool get downloadDone => _downloadDone;
  bool get isBusy => _isLoading || _isSaving || _isErasing || _isDownloading;
  String? get error => _error;
  bool get isDirty => _dirty;

  int get features => _features;
  InavDataflashSummary? get dataflash => _dataflash;
  InavSdcardSummary? get sdcard => _sdcard;
  InavBlackboxConfig? get config => _config;

  /// 官方 `FC.BLACKBOX.supported`（`onboard_logging.js:97` 用它切
  /// `blackbox-config-supported`，即第一块用哪一套 HTML）。
  bool get blackboxConfigSupported => _config?.supported ?? false;

  /// 官方 `onboard_logging.js:88`：`(BLACKBOX.supported || DATAFLASH.supported)
  /// && bit_check(FEATURES, 19)` —— 特性位没开时整页只剩「去开启」的那块。
  bool get blackboxSupported =>
      (blackboxConfigSupported || dataflashSupported) &&
      isFeatureEnabled(blackboxFeatureBit);

  bool isFeatureEnabled(int bit) => ((_features >> bit) & 1) == 1;

  bool get dataflashSupported =>
      _dataflash != null && (_dataflash!.supported || _dataflash!.ready);

  /// 官方 `dataflashPresent = FC.DATAFLASH.totalSize > 0`（`JS:85`）。
  bool get dataflashPresent => (_dataflash?.totalSize ?? 0) > 0;

  bool get dataflashReady => _dataflash?.ready ?? false;

  int get dataflashUsed => _dataflash?.usedSize ?? 0;
  int get dataflashTotal => _dataflash?.totalSize ?? 0;

  bool get sdcardSupported => _sdcard?.supported ?? false;

  /// 取值语义同 `js/msp.js:76-80`：
  /// 0 未插卡 / 1 致命错误 / 2 卡初始化 / 3 文件系统初始化 / 4 就绪。
  int get sdcardState => _sdcard?.state ?? 0;
  int get sdcardFreeKb => _sdcard?.freeSizeKb ?? 0;
  int get sdcardTotalKb => _sdcard?.totalSizeKb ?? 0;

  /// 设备下拉：官方 `onboard_logging.js:167-180` 只给
  /// Serial(0) / Dataflash(1，且 `DATAFLASH.ready`) / SD(2，且 `SDCARD.supported`)。
  /// 我们额外保留「当前配置值」这一项：固件里存的 device 若是 1/2 但硬件此刻未就绪，
  /// 官方下拉会选不中（DOM 里没有该 option，`val()` 变空），Flutter 的 DropdownButton
  /// 则直接断言崩溃，所以必须补一项占位。
  List<int> get deviceOptions {
    final list = <int>[0];
    if (dataflashReady) list.add(1);
    if (sdcardSupported) list.add(2);
    final cur = _config?.device;
    if (cur != null && cur != 0 && !list.contains(cur)) list.add(cur);
    return list;
  }

  String deviceLabel(int device, String Function(String zh, String en) t) {
    switch (device) {
      case 0:
        return t('串口', 'Serial port');
      case 1:
        return t('板载 Dataflash 芯片', 'On-board dataflash chip');
      case 2:
        return t('板载 SD 卡槽', 'On-board SD card slot');
      default:
        return t('未知设备 $device', 'Unknown device $device');
    }
  }

  /// 官方 `onboard_logging.js:182-222`：把当前值按 gcd 约分，若不在预设档里
  /// 就插到第一个不小于它的档位之前，标签带百分比。
  List<InavBlackboxRateOption> get rateOptions {
    final cfg = _config;
    if (cfg == null) return const <InavBlackboxRateOption>[];
    final gcd = _gcd(cfg.rateNum, cfg.rateDenom);
    final num = gcd == 0 ? cfg.rateNum : cfg.rateNum ~/ gcd;
    final denom = gcd == 0 ? cfg.rateDenom : cfg.rateDenom ~/ gcd;
    final userRate = InavBlackboxRateOption(num, denom < 1 ? 1 : denom);
    final out = <InavBlackboxRateOption>[];
    var added = false;
    for (final r in _presetRates) {
      if (!added && userRate.num / userRate.denom <= r.num / r.denom) {
        if (userRate.num / userRate.denom < r.num / r.denom) out.add(userRate);
        added = true;
      }
      out.add(r);
    }
    if (!added) out.add(userRate);
    return out;
  }

  String get currentRateValue {
    final cfg = _config;
    if (cfg == null) return '';
    final gcd = _gcd(cfg.rateNum, cfg.rateDenom);
    if (gcd == 0) return '${cfg.rateNum}/${cfg.rateDenom}';
    return '${cfg.rateNum ~/ gcd}/${cfg.rateDenom ~/ gcd}';
  }

  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  bool isFieldEnabled(int index) {
    final flags = _config?.includeFlags ?? 0;
    return ((flags >> index) & 1) != 0;
  }

  /// 读取顺序严格照官方 `onboard_logging.js:45-52`：
  /// `MSP_FEATURE` → `MSP_DATAFLASH_SUMMARY` → `MSP_SDCARD_SUMMARY`
  /// → `MSP2_BLACKBOX_CONFIG`。
  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    final errors = <String>[];
    try {
      _msp.client.start();
      try {
        _features = await _service.readFeatures();
      } catch (e) {
        errors.add('FEATURE: $e');
      }
      try {
        _dataflash = await _service.readDataflashSummary();
      } catch (e) {
        errors.add('DATAFLASH: $e');
      }
      try {
        _sdcard = await _service.readSdcardSummary();
      } catch (e) {
        errors.add('SDCARD: $e');
      }
      try {
        _config = await _service.readBlackboxConfigV2();
      } catch (e) {
        errors.add('BLACKBOX: $e');
      }
      // 四项全失败才算页面级错误；单项失败（例如没有 dataflash 的板子回
      // MSP_RESULT_ERROR）只当作「不支持」，与官方 `.toggleClass` 行为一致。
      if (errors.length == 4) _error = errors.join(' / ');
      _dirty = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setFeatureEnabled(int bit, bool on) {
    final mask = 1 << bit;
    _features = on ? (_features | mask) : (_features & ~mask);
    _dirty = true;
    notifyListeners();
  }

  void setDevice(int device) {
    final cfg = _config;
    if (cfg == null) return;
    _config = cfg.copyWith(device: device);
    _dirty = true;
    notifyListeners();
  }

  void setRate(InavBlackboxRateOption rate) {
    final cfg = _config;
    if (cfg == null) return;
    _config = cfg.copyWith(rateNum: rate.num, rateDenom: rate.denom);
    _dirty = true;
    notifyListeners();
  }

  void setField(int index, bool on) {
    final cfg = _config;
    if (cfg == null) return;
    final mask = 1 << index;
    final flags =
        on ? (cfg.includeFlags | mask) : (cfg.includeFlags & ~mask);
    _config = cfg.copyWith(includeFlags: flags);
    _dirty = true;
    notifyListeners();
  }

  /// 保存链完全照官方 `onboard_logging.js:120-133` + `62-77`：
  /// `features.execute`（= `MSP_SET_FEATURE`）→ `sendBlackboxConfiguration`
  /// （= `MSP_SET_BLACKBOX_CONFIG`）→ `MSP_EEPROM_WRITE` → `MSP_SET_REBOOT`。
  Future<void> save() async {
    final cfg = _config;
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      await _service.writeFeatures(_features);
      if (cfg != null) await _service.writeBlackboxConfigV2(cfg);
      await _service.commit();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
    if (_error == null) await _reboot();
  }

  /// 官方「firmware 不支持 blackbox 配置」分支里那颗按钮
  /// （`onboard_logging.html:22` `.save-blackbox-feature`，`JS:113-117`）：
  /// 只写 feature 位然后存 EEPROM + 重启。
  Future<void> saveFeatureOnly() async {
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      await _service.writeFeatures(_features);
      await _service.commit();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
    if (_error == null) await _reboot();
  }

  /// 重启会让链路断开，官方也不检查结果（`JS:66-72`），这里同样吞掉异常。
  Future<void> _reboot() async {
    try {
      await _service.reboot();
    } catch (_) {
      // 重启后首帧必然超时/断连，属预期
    }
    // 官方重启后由后台自动重连并重载本页；以前这里只重启，只能等连接监控
    // 的「无数据」兜底（USB+MSP 是 180s），看起来就是「点了重启再也连不上」。
    await _msp.reconnectAfterReboot();
    await load();
  }

  /// 擦除：官方 `onboard_logging.js:440-438` 发 `MSP_DATAFLASH_ERASE`
  /// 后每 500ms 轮询 `MSP_DATAFLASH_SUMMARY`，直到 `DATAFLASH.ready` 为真。
  /// 擦除：官方 `onboard_logging.js:440-438` 发 `MSP_DATAFLASH_ERASE`
  /// 后每 500ms 轮询 `MSP_DATAFLASH_SUMMARY`，直到 `DATAFLASH.ready` 为真。
  ///
  /// 官方 `:428-438` 的取消按钮会把 `eraseCancelled` 置真、`killAll` 掉轮询；
  /// 这里同样支持 [cancelErase] —— 之前取消按钮根本不存在，点下去要空等
  /// 120×500ms ≈ 1 分钟，期间整条 MSP 链路被占住。
  Future<void> eraseDataflash() async {
    if (_isErasing) return;
    _isErasing = true;
    _eraseCancelled = false;
    _error = null;
    notifyListeners();
    try {
      await _service.eraseDataflash();
      for (var i = 0; i < 120; i++) {
        if (_eraseCancelled) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (_eraseCancelled) break;
        try {
          _dataflash = await _service.readDataflashSummary();
          notifyListeners();
          // 官方只看 `ready`（`onboard_logging.js:431`）；这里多判一次
          // usedSize 只是为了少等一拍，不影响语义。
          if (_dataflash?.ready == true && (_dataflash?.usedSize ?? 0) == 0) {
            break;
          }
        } catch (_) {
          // 擦除中飞控可能短暂不应答，继续轮询
        }
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isErasing = false;
      notifyListeners();
    }
  }

  /// 中止擦除轮询（擦除本身在飞控上继续，只是不再等结果）。
  void cancelErase() {
    _eraseCancelled = true;
  }

  /// 官方 `onboard_logging.js:322-324` 的 `saveCancelled`：取消只是置标志，
  /// 当前块写完后就停（`JS:373-375`），不会硬中断串口事务。
  void cancelDownload() {
    _downloadCancelled = true;
  }

  /// 导出 dataflash 到文件：官方 `onboard_logging.js:352-402` 按 4096 字节
  /// 分块读 `MSP_DATAFLASH_READ`，边读边写盘，进度 = 已读/`usedSize`。
  /// 地址不匹配（回 null）时重试同一地址，正是官方 `JS:391-394` 的处理。
  Future<bool> downloadToFile(String path) async {
    if (_isDownloading) return false;
    _isDownloading = true;
    _downloadDone = false;
    _downloadCancelled = false;
    _downloadProgress = 0;
    _error = null;
    notifyListeners();
    IOSink? sink;
    var ok = false;
    try {
      // 先刷新占用大小，避免页面停留期间又写了新日志（官方 `JS:355`）
      _dataflash = await _service.readDataflashSummary();
      final maxBytes = _dataflash?.usedSize ?? 0;
      if (maxBytes <= 0) throw StateError('dataflash is empty');
      sink = File(path).openWrite();
      var address = 0;
      var retries = 0;
      while (address < maxBytes) {
        if (_downloadCancelled) break;
        final chunk = await _service.readDataflashChunk(address);
        if (chunk.data == null) {
          // 官方同样重试同一地址；这里限次避免死循环
          if (++retries > 6) throw StateError('dataflash read failed');
          continue;
        }
        retries = 0;
        if (chunk.length == 0) break; // 零字节 = 读到末尾
        sink.add(chunk.data!);
        address += chunk.length;
        _downloadProgress = (address / maxBytes).clamp(0.0, 1.0);
        notifyListeners();
      }
      ok = !_downloadCancelled;
      _downloadDone = ok;
    } catch (e) {
      _error = e.toString();
    } finally {
      try {
        await sink?.flush();
        await sink?.close();
      } catch (_) {}
      _isDownloading = false;
      notifyListeners();
    }
    return ok;
  }

  /// 官方 `onboard_logging.js:298-308`：SD 卡状态每 2s 轮询一次。
  void startSdcardPolling() {
    _sdcardTimer?.cancel();
    _sdcardTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!sdcardSupported || !_msp.client.isConnected || !_visible) return;
      try {
        _sdcard = await _service.readSdcardSummary();
        notifyListeners();
      } catch (_) {
        // 轮询失败静默，等下一拍
      }
    });
  }

  void stopPolling() {
    _sdcardTimer?.cancel();
    _sdcardTimer = null;
  }

  /// 仅供测试：注入一份「已连上飞控」的页面状态。
  /// 测试环境没有串口，`load()` 必然四项全失败，走不到完整版面，
  /// 所以布局回归测试用这个直接铺数据（生产代码不调用）。
  @visibleForTesting
  void debugSeed({
    int features = 0,
    InavDataflashSummary? dataflash,
    InavSdcardSummary? sdcard,
    InavBlackboxConfig? config,
  }) {
    _features = features;
    _dataflash = dataflash;
    _sdcard = sdcard;
    _config = config;
    _dirty = false;
    notifyListeners();
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}