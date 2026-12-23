import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_configuration_models.dart';
import '../../models/inav/inav_pid_tuning_models.dart';
import '../../models/inav/inav_receiver_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/configuration_service.dart';
import '../../services/inav/receiver_service.dart';
import '../../services/inav/pid_tuning_service.dart';
import '../../services/msp/msp_codes.dart';
import '../../services/msp/msp_settings_service.dart';

class InavReceiverProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavReceiverService _service = InavReceiverService(_msp.client);
  late final InavConfigurationService _configService =
      InavConfigurationService(_msp.client);
  late final InavPidTuningService _pidService =
      InavPidTuningService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);

  bool _isLoading = false;
  String? _error;

  InavRxConfig? _rxConfig;
  InavRcMap? _rcMap;
  InavRcDeadband? _rcDeadband;
  InavRcChannels _rc = const InavRcChannels([]);
  InavMiscConfig? _misc;
  InavRateProfile? _rateProfile;
  int? _rssiSource;
  int? _rcFilterSmoothingFactor;
  int _rcFilterSmoothingMin = 0;
  int _rcFilterSmoothingMax = 255;
  List<String>? _rssiSourceLookup;
  List<String>? _receiverTypeLookup;
  int? _receiverTypeIndex;
  List<String>? _serialRxProviderLookup;
  int? _serialRxProviderIndex;
  int? _serialRxInverted;
  int? _serialRxHalfduplex;
  List<String>? _serialRxInvertedLookup;
  List<String>? _serialRxHalfduplexLookup;
  bool _serialRxInvertedDirty = false;
  bool _serialRxHalfduplexDirty = false;
  bool? _frskyPitchRoll;
  int? _smartportFuelUnit;
  List<String>? _smartportFuelUnitLookup;
  bool _frskyDirty = false;
  bool _miscDirty = false;
  bool _rateProfileDirty = false;
  bool _settingsDirty = false;
  bool _receiverTypeDirty = false;
  bool _serialRxProviderDirty = false;

  Timer? _pollTimer;
  bool _rcBusy = false;
  bool _disposed = false;

  InavReceiverProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：不可见时跳过这一拍 RC 轮询。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('receiver');

  bool get isLoading => _isLoading;
  String? get error => _error;
  InavRxConfig? get rxConfig => _rxConfig;
  InavRcMap? get rcMap => _rcMap;
  InavRcDeadband? get rcDeadband => _rcDeadband;
  InavRcChannels get rc => _rc;
  InavMiscConfig? get misc => _misc;
  InavRateProfile? get rateProfile => _rateProfile;
  int? get rssiSource => _rssiSource;
  int? get rcFilterSmoothingFactor => _rcFilterSmoothingFactor;
  int get rcFilterSmoothingMin => _rcFilterSmoothingMin;
  int get rcFilterSmoothingMax => _rcFilterSmoothingMax;
  List<String>? get rssiSourceLookup => _rssiSourceLookup;
  List<String>? get receiverTypeLookup => _receiverTypeLookup;
  int? get receiverTypeIndex => _receiverTypeIndex;
  List<String>? get serialRxProviderLookup => _serialRxProviderLookup;
  int? get serialRxProviderIndex => _serialRxProviderIndex;
  int? get serialRxInverted => _serialRxInverted;
  int? get serialRxHalfduplex => _serialRxHalfduplex;
  List<String>? get serialRxInvertedLookup => _serialRxInvertedLookup;
  List<String>? get serialRxHalfduplexLookup => _serialRxHalfduplexLookup;
  bool? get frskyPitchRoll => _frskyPitchRoll;
  int? get smartportFuelUnit => _smartportFuelUnit;
  List<String>? get smartportFuelUnitLookup => _smartportFuelUnitLookup;
  bool _deadbandDirty = false;
  bool get isDeadbandDirty => _deadbandDirty;
  bool get isDirty =>
      _rcMapDirty ||
      _deadbandDirty ||
      _miscDirty ||
      _rateProfileDirty ||
      _settingsDirty ||
      _receiverTypeDirty ||
      _serialRxProviderDirty ||
      _serialRxInvertedDirty ||
      _serialRxHalfduplexDirty ||
      _frskyDirty;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _rxConfig = await _service.readRxConfig();
      _rcMap = await _service.readRcMap();
      _rcDeadband = await _service.readRcDeadband();
      try {
        _misc = await _configService.readMisc();
      } catch (_) {}
      try {
        _rateProfile = await _pidService.readRateProfile();
      } catch (_) {}
      _rcMapDirty = _deadbandDirty = _miscDirty = _rateProfileDirty =
          _settingsDirty = _receiverTypeDirty = _serialRxProviderDirty =
              _serialRxInvertedDirty =
                  _serialRxHalfduplexDirty = _frskyDirty = false;

      try {
        final rssiInfo = await _settings.getSettingInfoByName('rssi_source');
        if (rssiInfo != null) {
          final v = await _settings.getSettingValue(rssiInfo);
          _rssiSource = v is int ? v : (v is num ? v.toInt() : 0);
          _rssiSourceLookup = rssiInfo.lookupValues;
        }
      } catch (_) {}
      try {
        final rxTypeInfo =
            await _settings.getSettingInfoByName('receiver_type');
        if (rxTypeInfo != null) {
          final v = await _settings.getSettingValue(rxTypeInfo);
          _receiverTypeIndex = v is int
              ? v
              : (v is num ? v.toInt() : _rxConfig?.receiverType ?? 0);
          _receiverTypeLookup = rxTypeInfo.lookupValues;
        }
      } catch (_) {}
      try {
        final serialInfo =
            await _settings.getSettingInfoByName('serialrx_provider');
        if (serialInfo != null) {
          final v = await _settings.getSettingValue(serialInfo);
          _serialRxProviderIndex = v is int
              ? v
              : (v is num ? v.toInt() : _rxConfig?.serialRxProvider ?? 0);
          _serialRxProviderLookup = serialInfo.lookupValues;
        }
      } catch (_) {}
      try {
        final invInfo =
            await _settings.getSettingInfoByName('serialrx_inverted');
        if (invInfo != null) {
          final v = await _settings.getSettingValue(invInfo);
          _serialRxInverted = v is int ? v : (v is num ? v.toInt() : 0);
          _serialRxInvertedLookup = invInfo.lookupValues;
        }
      } catch (_) {}
      try {
        final hdInfo =
            await _settings.getSettingInfoByName('serialrx_halfduplex');
        if (hdInfo != null) {
          final v = await _settings.getSettingValue(hdInfo);
          _serialRxHalfduplex = v is int ? v : (v is num ? v.toInt() : 0);
          _serialRxHalfduplexLookup = hdInfo.lookupValues;
        }
      } catch (_) {}
      try {
        final smoothInfo =
            await _settings.getSettingInfoByName('rc_filter_smoothing_factor');
        if (smoothInfo != null) {
          final v = await _settings.getSettingValue(smoothInfo);
          _rcFilterSmoothingFactor =
              v is int ? v : (v is num ? v.toInt() : null);
          // 官方该行带 `data-presentation="range"`（`tabs/receiver.html:96`），
          // 由 `sliderize()`（`js/gui.js:371-460`）按 setting 自身的 min/max
          // 插一根线性滑杆 —— 这里把量程一起存下来，页面才能画出同一条滑杆。
          _rcFilterSmoothingMin = smoothInfo.min;
          _rcFilterSmoothingMax = smoothInfo.max;
        }
      } catch (_) {}
      try {
        final frskyInfo =
            await _settings.getSettingInfoByName('frsky_pitch_roll');
        if (frskyInfo != null) {
          final v = await _settings.getSettingValue(frskyInfo);
          _frskyPitchRoll = v is int ? (v != 0) : (v is bool ? v : false);
        }
      } catch (_) {}
      try {
        final fuelInfo =
            await _settings.getSettingInfoByName('smartport_fuel_unit');
        if (fuelInfo != null) {
          final v = await _settings.getSettingValue(fuelInfo);
          _smartportFuelUnit = v is int ? v : (v is num ? v.toInt() : 0);
          _smartportFuelUnitLookup = fuelInfo.lookupValues;
        }
      } catch (_) {}
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void startPolling({Duration interval = const Duration(milliseconds: 25)}) {
    _pollTimer?.cancel();
    // 对齐官方 tabs/receiver.js:347 —— RC 通道 25ms(40Hz)，摇杆条才跟手
    _pollTimer = Timer.periodic(interval, (_) async {
      if (_rcBusy || _disposed || !_visible) return;
      _rcBusy = true;
      try {
        final rc = await _service.readRc(
          realtime: true,
          timeout: const Duration(milliseconds: 200),
          retries: 0,
        );
        if (_disposed) return;
        _rc = rc;
        notifyListeners();
      } catch (_) {
        // ignore
      } finally {
        _rcBusy = false;
      }
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  bool _rcMapDirty = false;

  void updateRcMap(List<int> map) {
    _rcMap = InavRcMap(map);
    _rcMapDirty = true;
    notifyListeners();
  }

  void updateRcDeadband(InavRcDeadband d) {
    _rcDeadband = d;
    _deadbandDirty = true;
    notifyListeners();
  }

  void updateMiscRssiChannel(int channel) {
    final m = _misc;
    if (m == null) return;
    _misc = m.copyWith(rssiChannel: channel);
    _miscDirty = true;
    notifyListeners();
  }

  void updateRateProfileThrottle(int midPercent, int expoPercent) {
    final r = _rateProfile;
    if (r == null) return;
    _rateProfile = r.copyWith(
        throttleMidPercent: midPercent, throttleExpoPercent: expoPercent);
    _rateProfileDirty = true;
    notifyListeners();
  }

  void updateRssiSource(int? v) {
    _rssiSource = v;
    _settingsDirty = true;
    notifyListeners();
  }

  void updateRcFilterSmoothingFactor(int? v) {
    _rcFilterSmoothingFactor = v;
    _settingsDirty = true;
    notifyListeners();
  }

  void updateReceiverType(int index) {
    _receiverTypeIndex = index;
    _receiverTypeDirty = true;
    notifyListeners();
  }

  void updateSerialRxProvider(int index) {
    _serialRxProviderIndex = index;
    _serialRxProviderDirty = true;
    notifyListeners();
  }

  void updateSerialRxInverted(int index) {
    _serialRxInverted = index;
    _serialRxInvertedDirty = true;
    notifyListeners();
  }

  void updateSerialRxHalfduplex(int index) {
    _serialRxHalfduplex = index;
    _serialRxHalfduplexDirty = true;
    notifyListeners();
  }

  void updateFrskyPitchRoll(bool v) {
    _frskyPitchRoll = v;
    _frskyDirty = true;
    notifyListeners();
  }

  void updateSmartportFuelUnit(int index) {
    _smartportFuelUnit = index;
    _frskyDirty = true;
    notifyListeners();
  }

  bool get isFrSkyProtocol {
    final lookup = _serialRxProviderLookup;
    final idx = _serialRxProviderIndex;
    if (lookup == null || idx == null || idx < 0 || idx >= lookup.length)
      return false;
    // 官方 tabs/receiver.js:69 用的是精确集合 includes(selected option text)，
    // 不是 contains 子串（否则会误伤名字里带 SBUS 的其它协议）。
    const frSkyProviders = <String>{'SBUS', 'FPORT', 'FPORT2', 'FBUS'};
    return frSkyProviders.contains(lookup[idx].trim().toUpperCase());
  }

  /// 当前接收机类型是否为串口接收机（SERIAL）。
  ///
  /// 官方判定用的是**选项文本**而不是索引：
  /// `tabs/receiver.js:86` `if ($(this).find("option:selected").text() == "SERIAL")`。
  /// 这很重要 —— `receiver_type` 的 lookup 表由固件下发，条目顺序随固件版本变化
  /// （`NONE/PWM/PPM/SERIAL/MSP/SIM/SPI` 只是其中一种），用 `== 1` 之类的硬编码
  /// 索引一旦对不上，串口接收机的那一组选项会整组消失或错显。
  bool get isSerialReceiver {
    final lookup = _receiverTypeLookup;
    final idx = _receiverTypeIndex;
    if (lookup != null && idx != null && idx >= 0 && idx < lookup.length) {
      return lookup[idx].trim().toUpperCase() == 'SERIAL';
    }
    // 拿不到 lookup（老固件不支持 MSP2_SETTING_INFO）时退回协议里的
    // RX_TYPE_SERIAL = 1（`inav/src/main/rx/rx.h` 的 rxReceiverType_e）。
    return _rxConfig?.receiverType == 1;
  }

  /// 串口接收机协议候选，**按文本字母序**（官方 `tabs/receiver.js:63-73`
  /// 对 `<option>` 集合做了 `sort` 再原样 append 回去，选中值保持不变）。
  ///
  /// 返回 `(原始索引, 文本)` 对：下拉显示排序后的顺序，但回写时仍然按
  /// `lookupValues` 的**原始下标**取值，否则排序会把协议写错。
  List<({int index, String label})> get serialRxProviderOptionsSorted {
    final lookup = _serialRxProviderLookup;
    if (lookup == null || lookup.isEmpty) return const [];
    final list = [
      for (var i = 0; i < lookup.length; i++) (index: i, label: lookup[i]),
    ];
    list.sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  /// 虚拟摇杆下发：官方 `tabs/receiver_msp.js:53-70` → `mspHelper.setRawRx`。
  ///
  /// 载荷为 12 个通道的 uint16 小端（`MSP_SET_RAW_RC`，v1 帧）。
  /// 走 `sendNoReply` 直写串口：飞控不回应，任何等待都会把队列堵死。
  /// 返回 false 表示链路已断（官方行为：调用方立刻关闭摇杆窗口）。
  Future<bool> sendRawRc(List<int> channels) async {
    if (_disposed) return false;
    final payload = Uint8List(channels.length * 2);
    for (var i = 0; i < channels.length; i++) {
      final v = channels[i].clamp(0, 65535);
      payload[i * 2] = v & 0xFF;
      payload[i * 2 + 1] = (v >> 8) & 0xFF;
    }
    return _msp.client.sendNoReply(
      code: MspCodes.mspSetRawRc,
      payload: payload,
    );
  }

  Future<void> saveRcMap() async {
    if (!isDirty && _rcMap == null) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      if (_rcMap != null) await _service.writeRcMap(_rcMap!);
      if (_rcDeadband != null) await _service.writeRcDeadband(_rcDeadband!);
      if (_misc != null && _miscDirty) {
        await _configService.writeMisc(_misc!);
      }
      if (_rateProfile != null && _rateProfileDirty) {
        await _pidService.writeRateProfile(_rateProfile!);
      }
      if (_settingsDirty ||
          _receiverTypeDirty ||
          _serialRxProviderDirty ||
          _serialRxInvertedDirty ||
          _serialRxHalfduplexDirty ||
          _frskyDirty) {
        if (_rssiSource != null)
          await _settings.setValueByName('rssi_source', _rssiSource);
        if (_rcFilterSmoothingFactor != null)
          await _settings.setValueByName(
              'rc_filter_smoothing_factor', _rcFilterSmoothingFactor);
        if (_receiverTypeLookup != null && _receiverTypeIndex != null) {
          await _settings.setValueByName(
              'receiver_type',
              _receiverTypeLookup![_receiverTypeIndex!
                  .clamp(0, _receiverTypeLookup!.length - 1)]);
        }
        if (_serialRxProviderLookup != null && _serialRxProviderIndex != null) {
          await _settings.setValueByName(
              'serialrx_provider',
              _serialRxProviderLookup![_serialRxProviderIndex!
                  .clamp(0, _serialRxProviderLookup!.length - 1)]);
        }
        if (_serialRxInvertedLookup != null && _serialRxInverted != null) {
          await _settings.setValueByName(
              'serialrx_inverted',
              _serialRxInvertedLookup![_serialRxInverted!
                  .clamp(0, _serialRxInvertedLookup!.length - 1)]);
        }
        if (_serialRxHalfduplexLookup != null && _serialRxHalfduplex != null) {
          await _settings.setValueByName(
              'serialrx_halfduplex',
              _serialRxHalfduplexLookup![_serialRxHalfduplex!
                  .clamp(0, _serialRxHalfduplexLookup!.length - 1)]);
        }
        if (_frskyPitchRoll != null) {
          await _settings.setValueByName(
              'frsky_pitch_roll', _frskyPitchRoll! ? 1 : 0);
        }
        if (_smartportFuelUnitLookup != null && _smartportFuelUnit != null) {
          await _settings.setValueByName(
              'smartport_fuel_unit',
              _smartportFuelUnitLookup![_smartportFuelUnit!
                  .clamp(0, _smartportFuelUnitLookup!.length - 1)]);
        }
      }
      await _service.commit();
      await _service.reboot();
      _rcMapDirty = _deadbandDirty = _miscDirty = _rateProfileDirty =
          _settingsDirty = _receiverTypeDirty = _serialRxProviderDirty =
              _serialRxInvertedDirty =
                  _serialRxHalfduplexDirty = _frskyDirty = false;
      await _msp.reconnectAfterReboot();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 无真机的结构与判定回归用：直接把「设置系统会返回什么」灌进来。
  ///
  /// 之所以需要它：`isSerialReceiver` 和串口协议排序都依赖固件下发的
  /// `receiver_type` / `serialrx_provider` lookup 表，而这两张表只有连上飞控
  /// 才会出现。回归测试要能覆盖「lookup 里 SERIAL 不在索引 1」这种致命情形。
  @visibleForTesting
  void debugSeed({
    List<String>? receiverTypeLookup,
    int? receiverTypeIndex,
    List<String>? serialRxProviderLookup,
    int? serialRxProviderIndex,
    int? rcFilterSmoothingFactor,
    int rcFilterSmoothingMin = 0,
    int rcFilterSmoothingMax = 255,
  }) {
    if (receiverTypeLookup != null) _receiverTypeLookup = receiverTypeLookup;
    if (receiverTypeIndex != null) _receiverTypeIndex = receiverTypeIndex;
    if (serialRxProviderLookup != null) {
      _serialRxProviderLookup = serialRxProviderLookup;
    }
    if (serialRxProviderIndex != null) {
      _serialRxProviderIndex = serialRxProviderIndex;
    }
    if (rcFilterSmoothingFactor != null) {
      _rcFilterSmoothingFactor = rcFilterSmoothingFactor;
    }
    _rcFilterSmoothingMin = rcFilterSmoothingMin;
    _rcFilterSmoothingMax = rcFilterSmoothingMax;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
