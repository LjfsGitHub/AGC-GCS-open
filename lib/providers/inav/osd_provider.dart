import 'package:flutter/foundation.dart';

import '../../models/inav/inav_osd.dart';
import '../../models/inav/inav_osd_custom_element.dart';
import '../../models/inav/inav_osd_element_names.dart';
import '../../models/inav/inav_osd_extra_settings.dart';
import '../../models/inav/inav_osd_settings.dart';
import '../../models/inav/inav_serial_port_helper.dart';
import '../../protocol/msp/msp_frame.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/osd_service.dart';
import '../../services/inav/ports_service.dart';
import '../../services/msp/msp_codes.dart';
import '../../services/msp/msp_settings_models.dart';
import '../../services/msp/msp_settings_service.dart';

class InavOsdProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavOsdService _service = InavOsdService(_msp.client);
  late final InavPortsService _ports = InavPortsService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;

  InavOsdLayoutCounts? _counts;
  InavOsdLayoutCounts? get counts => _counts;

  List<List<InavOsdItemPosition>>? _layouts;
  List<List<InavOsdItemPosition>>? get layouts => _layouts;

  InavOsdPreferences? _preferences;
  InavOsdPreferences? get preferences => _preferences;

  InavOsdAlarms? _alarms;
  InavOsdAlarms? get alarms => _alarms;

  /// 官方 9.x 的 OSD 偏好/告警/小数位全部是 settings（MSP2_COMMON_SETTING）。
  /// 读到几个就显示几个，固件没有的项自动隐藏。
  final Map<String, MspSettingInfo> _osdSettingInfos = <String, MspSettingInfo>{};
  final Map<String, dynamic> _osdSettingValues = <String, dynamic>{};
  final Set<String> _dirtyOsdSettings = <String>{};

  Map<String, MspSettingInfo> get osdSettingInfos => _osdSettingInfos;
  Map<String, dynamic> get osdSettingValues => _osdSettingValues;

  /// 官方 `osd.html` 里被误当成 settings 的两项，实际都由 `preferences` 承载：
  ///
  /// * `osd_units` 只出现在 `data-setting-placeholder="osd_units"`
  ///   （`osd.html:96`）—— 整个 configurator 里没有任何 JS 读这个属性，
  ///   真正的控件是绑定 `preferences.units` 的 `#unit_mode`；
  /// * `osd_video_system` 同理，官方走 `preferences.video_system` 的
  ///   `.video-types`（`osd.js:2826-2876`）。
  ///
  /// 所以这两项一律不按 setting 渲染，改由「视频制式 / 单位」下拉控制。
  static const Set<String> nonSettingNames = <String>{
    'osd_units',
    'osd_video_system',
  };

  /// 合并后的设置清单（生成清单 + 手写补充项，顺序同官方 DOM）。
  static final List<InavOsdSettingDef> _allDefs = mergeInavOsdSettings();

  /// 按分组返回「该链路真实存在」的设置项。
  List<InavOsdSettingDef> osdSettingsOf(InavOsdSettingGroup group) => _allDefs
      .where((d) =>
          d.group == group &&
          !nonSettingNames.contains(d.name) &&
          _osdSettingInfos.containsKey(d.name))
      .toList();

  bool get hasAnyOsdSettings => _osdSettingInfos.isNotEmpty;

  /// 按名字取设置定义（可跨分组）。
  ///
  /// 官方 `osd.html:307` 在 DJI 块里复用 `data-setting="osd_speed_source"`
  /// （与 `:301` 是同一个 setting，值联动）。生成清单里这一项归 `pref` 组，
  /// 不能再登记一份，所以 DJI 组渲染时按名字取同一个 def。
  InavOsdSettingDef? osdSettingDefByName(String name) {
    for (final d in _allDefs) {
      if (d.name == name) return d;
    }
    return null;
  }

  final Map<int, Set<int>> _dirtyItemsByLayout = <int, Set<int>>{};
  bool _dirtyPrefs = false;
  bool _dirtyAlarms = false;

  bool get isDirty =>
      _dirtyItemsByLayout.isNotEmpty ||
      _dirtyPrefs ||
      _dirtyAlarms ||
      _dirtyOsdSettings.isNotEmpty ||
      _dirtyCeRows.isNotEmpty;

  // ── 硬件能力（官方 `HARDWARE.capabilities`，`osd.js:3537-3575`）──────
  //
  // 官方靠 `MSP2_CF_SERIAL_CONFIG` 的端口功能判断：有 `MSP_DISPLAYPORT`
  // 就是数字图传（视频制式只能从 HD 那 7 项里挑），有 `DJI_FPV` 才有 DJI 块。
  bool _isMspDisplay = false;
  bool _hasDjiFpv = false;
  bool _capabilitiesKnown = false;

  bool get isMspDisplay => _isMspDisplay;
  bool get hasDjiFpv => _hasDjiFpv;
  bool get capabilitiesKnown => _capabilitiesKnown;

  /// 视频制式下拉里可选的制式下标（`OSD.GUI.updateVideoMode`）。
  ///
  /// 端口没读到（`capabilitiesKnown == false`）时**放开全部 9 项**：官方这时会
  /// 按「非数字图传」只给 3 项，但顺手把存着 HDZERO 的机子强制改成 AUTO 并回写
  /// —— 读失败却写固件，风险比多显示几项大得多。
  List<int> get allowedVideoSystems => _capabilitiesKnown
      ? InavOsdConstants.allowedVideoSystems(isMspDisplay: _isMspDisplay)
      : List<int>.generate(InavOsdConstants.videoTypes.length, (i) => i);

  // ── 自定义 OSD 元素 ─────────────────────────────────────────────────
  InavOsdCustomElementsInfo? _ceInfo;
  List<InavOsdCustomElement> _ceItems = <InavOsdCustomElement>[];
  final Set<int> _dirtyCeRows = <int>{};
  int? _lcMask;

  /// 固件声明的自定义元素结构；空实现时 `count == 0`。
  InavOsdCustomElementsInfo? get customElementsInfo => _ceInfo;
  List<InavOsdCustomElement> get customElements => _ceItems;

  /// 已配置的逻辑条件槽位掩码（`0x203C`），读不到为 `null`。
  int? get logicConditionMask => _lcMask;

  bool get hasCustomElements => (_ceInfo?.count ?? 0) > 0;

  /// `CUSTOM_ELEMENT_<n>` 在 OSD 布局里的元素编号（下标 = 自定义元素下标）。
  List<int> get customElementItemIds => _ceItemIds;
  List<int> _ceItemIds = const <int>[];

  /// 按官方枚举名反查元素编号（`kInavOsdElements` 是以编号为键的表）。
  static int _osdItemIdOf(String key) {
    for (final e in kInavOsdElements.entries) {
      if (e.value.key == key) return e.key;
    }
    return -1;
  }

  InavOsdProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  /// 特性位（`MSP_FEATURES`）。官方用 `FC.isFeatureEnabled(...)` 决定哪些
  /// OSD 元素分组可见（`osd.js:1473/1581`：CURRENT_METER / GPS）。
  int? _features;
  int? get features => _features;

  /// 是否启用了某个特性位。
  bool isFeatureEnabled(int bit) => ((_features ?? 0) >> bit) & 1 == 1;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    var stage = 'start';
    try {
      _msp.client.start();
      await _loadCapabilities();
      stage = 'features';
      // 特性位读失败不影响主流程（组显隐退化为全部显示）。
      try {
        final resp = await _msp.client.request(
          // MSP_FEATURES 是 36；110 是 MSP_ANALOG。之前错用 110 会把
          // 电压/电流/RSSI 前 4 字节当成特性位，导致 OSD 电流计/GPS 组随机隐藏。
          code: MspCodes.mspFeature,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 900),
          retries: 1,
        );
        if (resp.payload.length >= 4) {
          _features = ByteData.sublistView(resp.payload)
              .getUint32(0, Endian.little);
        }
      } catch (_) {
        _features = null;
      }

      stage = 'layoutCounts';
      final counts = await _service.loadLayoutCounts();
      _counts = counts;

      final layouts = <List<InavOsdItemPosition>>[];
      for (var i = 0; i < counts.layoutCount; i++) {
        stage = 'layout[$i/${counts.layoutCount}] itemCount=${counts.itemCount}';
        layouts.add(await _service.loadLayout(
            layoutIndex: i, itemCount: counts.itemCount));
      }
      _layouts = layouts;

      stage = 'alarms';
      _alarms = await _service.loadAlarms();
      stage = 'preferences';
      var prefs = await _service.loadPreferences();
      // 官方在 `updateVideoMode` 里发现「数字图传却存着模拟制式」会强制改，
      // 并当场回写（`osd.js:2832-2843`）。这里同样修正，但把回写交给保存按钮，
      // 且只在端口确实读到过能力位时才动 —— 读失败不能当作「模拟图传」。
      if (_capabilitiesKnown) {
        final fixed = prefs.normaliseForCapability(isMspDisplay: _isMspDisplay);
        if (fixed.videoSystem != prefs.videoSystem) {
          prefs = fixed;
          _dirtyPrefs = true;
        }
      }
      _preferences = prefs;

      stage = 'osdSettings';
      await _loadOsdSettings();
      stage = 'customElements';
      await _loadCustomElements();

      _dirtyItemsByLayout.clear();
      _dirtyAlarms = false;
      _dirtyOsdSettings.clear();
      _dirtyCeRows.clear();
    } catch (e, st) {
      _error = e.toString();
      // 现场只有一行 RangeError 无法定位是哪条命令/哪段结构；把阶段与栈打全。
      debugPrint('❌ [INAV OSD] 加载失败于阶段 "$stage": $e\n$st');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 读端口功能位（官方 `HARDWARE.update`，`osd.js:3549-3575`）。
  ///
  /// 失败就当作「模拟图传 + 无 DJI」，不阻塞 OSD 主流程。
  Future<void> _loadCapabilities() async {
    try {
      final ports = await _ports.loadPorts();
      _isMspDisplay = ports.any((p) => inavMaskHas(p.functionMask, 'MSP_DISPLAYPORT'));
      _hasDjiFpv = ports.any((p) => inavMaskHas(p.functionMask, 'DJI_FPV'));
      _capabilitiesKnown = ports.isNotEmpty;
    } catch (_) {
      _isMspDisplay = false;
      _hasDjiFpv = false;
      _capabilitiesKnown = false;
    }
  }

  /// 读 OSD 的 settings。
  ///
  /// 61 项、每项 2 次往返（INFO + GET），所以按 6 路并发 + 每批 notify，
  /// 页面能边读边填，不会像原来那样整页转圈等全部回来。
  Future<void> _loadOsdSettings() async {
    _osdSettingInfos.clear();
    _osdSettingValues.clear();
    const batchSize = 6;
    final names = _allDefs
        .map((d) => d.name)
        .where((n) => !nonSettingNames.contains(n))
        .toList();
    for (var i = 0; i < names.length; i += batchSize) {
      final slice = names.skip(i).take(batchSize);
      await Future.wait(slice.map(_loadOneOsdSetting));
      notifyListeners();
    }
  }

  Future<void> _loadOneOsdSetting(String name) async {
    try {
      final info = await _settings.getSettingInfoByName(name);
      if (info == null) return;
      final value = await _settings.getSettingValue(info);
      _osdSettingInfos[name] = info;
      _osdSettingValues[name] = value;
    } catch (_) {
      // 固件不支持 / 超时：当作不存在，UI 自动隐藏
    }
  }

  /// 读自定义元素（官方 `mspHelper.loadOsdCustomElements`，`MSPHelper.js:2695-2706`）。
  Future<void> _loadCustomElements() async {
    _ceInfo = null;
    _ceItems = <InavOsdCustomElement>[];
    _ceItemIds = const <int>[];
    final info = await _service.loadCustomElementsInfo();
    if (info == null || info.isEmpty || info.parts <= 0) return;

    final items = <InavOsdCustomElement>[];
    for (var i = 0; i < info.count; i++) {
      try {
        items.add(await _service.loadCustomElement(
          i,
          partCount: info.parts,
          textSize: info.textSize,
        ));
      } catch (_) {
        items.add(emptyInavCe(parts: info.parts));
      }
    }
    _ceInfo = info;
    _ceItems = items;
    _ceItemIds = <int>[
      for (var i = 1; i <= info.count; i++) _osdItemIdOf('CUSTOM_ELEMENT_$i'),
    ];
    _lcMask = await _service.loadLogicConditionsMask();
  }

  void setOsdSetting(String name, dynamic value) {
    if (!_osdSettingInfos.containsKey(name)) return;
    _osdSettingValues[name] = value;
    _dirtyOsdSettings.add(name);
    notifyListeners();
  }

  /// 切换视频制式（官方 `.video-types` 的 change，`osd.js:2870-2874`）。
  ///
  /// 官方切完立刻 `saveConfig()`；我方统一走保存按钮，所以只标脏。
  /// 注意元素坐标**不跟着动**：官方 `updateDisplaySize` 只是用新列宽重算
  /// `position` 派生值，x/y 原样保留（`osd.js:2470-2512`）。
  void setVideoSystem(int videoSystem) {
    final prefs = _preferences;
    if (prefs == null || prefs.videoSystem == videoSystem) return;
    _preferences = prefs.copyWith(videoSystem: videoSystem);
    _dirtyPrefs = true;
    notifyListeners();
  }

  /// 切换单位制式（官方 `#unit_mode` 的 change，`osd.js:2903-2908`）。
  void setUnits(int units) {
    final prefs = _preferences;
    if (prefs == null || prefs.units == units) return;
    _preferences = prefs.copyWith(units: units);
    _dirtyPrefs = true;
    notifyListeners();
  }

  void setCustomElement(int index, InavOsdCustomElement element) {
    if (index < 0 || index >= _ceItems.length) return;
    _ceItems = List<InavOsdCustomElement>.from(_ceItems)..[index] = element;
    _dirtyCeRows.add(index);
    notifyListeners();
  }

  /// 预览用的「元素编号 → 自定义元素预览串」覆盖表。
  ///
  /// 官方把自定义元素的 preview 串算进 `ALL_DISPLAY_GROUPS` 的同一份元素表里
  /// （`updateOSDCustomElementsDisplay`，`osd.js:4180-4275`），这里用覆盖表
  /// 交给 `buildInavOsdPreview`。
  Map<int, String> buildCustomElementPreviews() {
    final out = <int, String>{};
    for (var i = 0; i < _ceItems.length; i++) {
      if (i >= _ceItemIds.length) break;
      final id = _ceItemIds[i];
      if (id < 0) continue;
      out[id] = inavCePreviewText(_ceItems[i]);
    }
    return out;
  }

  InavOsdItemPosition? positionOf(
      {required int layoutIndex, required int itemId}) {
    final layouts = _layouts;
    if (layouts == null) return null;
    if (layoutIndex < 0 || layoutIndex >= layouts.length) return null;
    final items = layouts[layoutIndex];
    if (itemId < 0 || itemId >= items.length) return null;
    return items[itemId];
  }

  void updateItemPosition({
    required int layoutIndex,
    required int itemId,
    required InavOsdItemPosition pos,
  }) {
    final layouts = _layouts;
    if (layouts == null) return;
    if (layoutIndex < 0 || layoutIndex >= layouts.length) return;
    final items = layouts[layoutIndex];
    if (itemId < 0 || itemId >= items.length) return;
    items[itemId] = pos;

    final set = _dirtyItemsByLayout.putIfAbsent(layoutIndex, () => <int>{});
    set.add(itemId);
    notifyListeners();
  }

  void updatePreferences(InavOsdPreferences prefs) {
    _preferences = prefs;
    _dirtyPrefs = true;
    notifyListeners();
  }

  void updateAlarms(InavOsdAlarms alarms) {
    _alarms = alarms;
    _dirtyAlarms = true;
    notifyListeners();
  }

  Future<void> save({bool reboot = false}) async {
    if (_isSaving) return;
    final counts = _counts;
    final layouts = _layouts;
    final prefs = _preferences;
    final alarms = _alarms;
    if (counts == null || layouts == null || prefs == null || alarms == null)
      return;

    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      // Save changed layout items (per-layout, per-item).
      for (final entry in _dirtyItemsByLayout.entries) {
        final layoutIndex = entry.key;
        if (layoutIndex < 0 || layoutIndex >= layouts.length) continue;
        final items = layouts[layoutIndex];
        for (final itemId in entry.value) {
          if (itemId < 0 || itemId >= items.length) continue;
          await _service.setLayoutItem(
              layoutIndex: layoutIndex, itemId: itemId, pos: items[itemId]);
        }
      }

      if (_dirtyAlarms) {
        await _service.setAlarms(alarms);
      }
      if (_dirtyPrefs) {
        await _service.setPreferences(prefs);
      }
      for (final name in _dirtyOsdSettings) {
        final info = _osdSettingInfos[name];
        if (info == null) continue;
        try {
          await _settings.setSettingValue(info, _osdSettingValues[name]);
        } catch (e) {
          _error = e.toString();
        }
      }
      final ceInfo = _ceInfo;
      if (ceInfo != null) {
        for (final row in _dirtyCeRows) {
          if (row < 0 || row >= _ceItems.length) continue;
          await _service.setCustomElement(
            index: row,
            element: _ceItems[row],
            textSize: ceInfo.textSize,
          );
        }
      }

      await _service.commit();
      if (reboot) {
        // 重启命令的 ACK 常常来不及发回来（飞控直接复位），这不是写入失败，
        // 不能因为等不到 ACK 就跳过下面的重连。
        try {
          await _service.reboot();
        } catch (_) {}
        // 官方 `osd.js` 保存并重启后由后台自动重连 + 重载当前页。之前这里
        // 只发重启不管重连，界面得等连接监控的「无数据」兜底才会回来
        //（USB+MSP 阈值 180s），表现就是「保存并重启后一直连不上」。
        await _msp.reconnectAfterReboot();
        await load();
      }

      _dirtyItemsByLayout.clear();
      _dirtyPrefs = false;
      _dirtyAlarms = false;
      _dirtyOsdSettings.clear();
      _dirtyCeRows.clear();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// 测试用：直接灌注整页状态，绕开真机往返
  /// （对齐 `InavAdvancedTuningProvider.debugSeed`）。
  void debugSeed({
    InavOsdLayoutCounts? counts,
    List<List<InavOsdItemPosition>>? layouts,
    InavOsdPreferences? preferences,
    InavOsdAlarms? alarms,
    Map<String, MspSettingInfo>? settingInfos,
    Map<String, dynamic>? settingValues,
    InavOsdCustomElementsInfo? customElementsInfo,
    List<InavOsdCustomElement>? customElements,
    int? logicConditionMask,
    bool isMspDisplay = false,
    bool hasDjiFpv = false,
  }) {
    if (counts != null) _counts = counts;
    if (layouts != null) _layouts = layouts;
    if (preferences != null) _preferences = preferences;
    if (alarms != null) _alarms = alarms;
    if (settingInfos != null) {
      _osdSettingInfos
        ..clear()
        ..addAll(settingInfos);
    }
    if (settingValues != null) {
      _osdSettingValues
        ..clear()
        ..addAll(settingValues);
    }
    _ceInfo = customElementsInfo;
    _ceItems = customElements ?? <InavOsdCustomElement>[];
    _ceItemIds = <int>[
      if (customElementsInfo != null)
        for (var i = 1; i <= customElementsInfo.count; i++)
          _osdItemIdOf('CUSTOM_ELEMENT_$i'),
    ];
    _lcMask = logicConditionMask;
    _isMspDisplay = isMspDisplay;
    _hasDjiFpv = hasDjiFpv;
    _capabilitiesKnown = true;
    notifyListeners();
  }
}
