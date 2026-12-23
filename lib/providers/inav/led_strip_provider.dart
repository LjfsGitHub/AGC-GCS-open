import 'package:flutter/foundation.dart';

import '../../models/inav/inav_led_colors.dart';
import '../../models/inav/inav_led_strip.dart';
import '../../models/inav/inav_led_strip_presets.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/led_strip_service.dart';

class InavLedStripProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavLedStripService _service = InavLedStripService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;

  List<InavLedStripLed>? _leds;
  List<InavLedStripLed>? get leds => _leds;

  /// 固件上报的可配置颜色表（16 项 HSV）。读不到时用官方固件默认表兜底。
  List<InavLedHsvColor> _palette = InavLedColorTables.defaultPalette;
  List<InavLedHsvColor> get palette => _palette;

  /// 是否真的从飞控读到了颜色表（false = 用默认表显示，保存时仍会整表下发）。
  bool _paletteFromFc = false;

  /// 读回来时已配置的槽位（官方 `initialConfiguredSlots`）。
  Set<int> _initialConfiguredSlots = <int>{};

  /// 官方 `isLedSlotConfigured`：`functions` 字符串非空。
  /// 我方把 functions 拆成 base/overlay/direction 三个位域，任一非零即已配置。
  static bool _isSlotConfigured(InavLedStripLed led) =>
      led.baseFunctionId != 0 ||
      led.overlayMask != 0 ||
      led.directionMask != 0;
  bool get paletteFromFc => _paletteFromFc;

  /// 模式颜色（`MSP_LED_STRIP_MODECOLOR`）。空 = 未读到，UI 隐藏该区块。
  List<InavLedModeColor> _modeColors = const <InavLedModeColor>[];
  List<InavLedModeColor> get modeColors => _modeColors;

  bool _dirty = false;
  bool get isDirty => _dirty;

  /// 撤销栈（官方 `ledStripTab.undoStack`，`tabs/led_strip.js:12`、
  /// `saveUndoState()`/`restoreUndoState()` `:74-84`）。
  final List<List<InavLedStripLed>> _undoStack = <List<InavLedStripLed>>[];

  InavLedStripProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _leds = await _service.loadLedStripConfigEx();
      // 官方 `led_strip.js:216-218` 记下「读回来时已配置」的槽位，
      // 保存时发「初始 ∪ 当前」的并集（`:770-778`）。
      _initialConfiguredSlots = <int>{
        for (var i = 0; i < _leds!.length; i++)
          if (_isSlotConfigured(_leds![i])) i,
      };
      // 颜色表与模式颜色是「读不到也能用」的附属数据，失败不阻断页面
      // （官方四级嵌套回调任一失败后面全不执行，但那样老固件整页空白，代价太大）。
      try {
        final colors = await _service.readLedColors();
        if (colors.isNotEmpty) {
          _palette = colors;
          _paletteFromFc = true;
        }
      } catch (_) {
        _palette = InavLedColorTables.defaultPalette;
        _paletteFromFc = false;
      }
      try {
        _modeColors = await _service.readModeColors();
      } catch (_) {
        _modeColors = const <InavLedModeColor>[];
      }
      _dirty = false;
      _undoStack.clear();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  InavLedStripLed? byIndex(int index) {
    final leds = _leds;
    if (leds == null) return null;
    if (index < 0 || index >= leds.length) return null;
    return leds[index];
  }

  InavLedStripLed? byXY(int x, int y) {
    final leds = _leds;
    if (leds == null) return null;
    for (final led in leds) {
      if (led.x == x && led.y == y) return led;
    }
    return null;
  }

  void updateLed(InavLedStripLed led) {
    final leds = _leds;
    if (leds == null) return;
    final idx = led.index;
    if (idx < 0 || idx >= leds.length) return;
    leds[idx] = led;
    _dirty = true;
    notifyListeners();
  }

  // ───────────────────── R32：布线顺序 / 选择集 / 撤销 ─────────────────────
  //
  // 官方 `tabs/led_strip.js` 的交互模型是「格子 = 导线序号」：每个格子上的
  // `.wire` 文本就是 `FC.LED_STRIP` 的下标（`:66-72` `buildUsedWireNumbers()`、
  // `:829-880` `updateBulkCmd()`）。所以「画布拖拽定位」在官方实现里是：
  //
  // 1. 开「布线模式」（`:435-439`），点/拖过的空格子按**从小到大第一个空缺**
  //    分配导线序号（`:489-515`），并顺手按位置推荐朝向（`:145-162`）；
  // 2. 再点调色板色块给选中的格子赋色（`:355-408`），没基础功能的自动补 `c`；
  // 3. 方向按钮 / 功能下拉 / 叠加勾选框都作用在**多选集合**上（`:281-300`、
  //    `:630-700`），集合由 jQuery UI selectable 的框选产生（`:488`）。

  /// 当前已用的导线序号集合（= 网格上真正放好的灯的下标）。
  Set<int> usedWireNumbers() {
    final leds = _leds;
    if (leds == null) return <int>{};
    final out = <int>{};
    for (final led in leds) {
      if (led.isPlaced) out.add(led.index);
    }
    return out;
  }

  /// 已放置的灯数（官方 `.wires-placed .placed-count`，`:131-134`）。
  int get placedCount => usedWireNumbers().length;

  /// 下一个可用导线序号（官方 `buildUsedWireNumbers()` 之后取最小缺口，
  /// `:497-503`）。没有空槽时返回 -1。
  int nextFreeWireNumber() {
    final leds = _leds;
    if (leds == null) return -1;
    final used = usedWireNumbers();
    for (var i = 0; i < leds.length; i++) {
      if (!used.contains(i)) return i;
    }
    return -1;
  }

  /// 某格上已放置的灯（官方 `findLed(x, y)`，`:800-810`）。
  InavLedStripLed? ledAt(int x, int y) {
    final leds = _leds;
    if (leds == null) return null;
    for (final led in leds) {
      if (led.isPlaced && led.x == x && led.y == y) return led;
    }
    return null;
  }

  /// 布线模式下给一格分配导线序号；成功返回新的灯下标。
  ///
  /// 官方只在「空格子 + 序号 < 灯带长度」时分配（`:497-506`）。
  int? assignWireAt(int x, int y) {
    final leds = _leds;
    if (leds == null) return null;
    if (ledAt(x, y) != null) return null;
    final next = nextFreeWireNumber();
    if (next < 0 || next >= leds.length) return null;
    pushUndo();
    leds[next] = InavLedStripLed(
      index: next,
      x: x,
      y: y,
      baseFunctionId: 0,
      overlayMask: 0,
      // 官方会按格子位置自动推荐朝向（`:506-514`）。
      directionMask: InavLedStripConstants.directionMaskOf(
          InavLedStripConstants.suggestDirections(x, y)),
      color: 0,
      parameters: 0,
    );
    _dirty = true;
    notifyListeners();
    return next;
  }

  /// 框选/多格布线：按传入顺序依次分配（官方 selectable `stop` 里对
  /// `.ui-selected` 逐个取 nextWireNumber，DOM 顺序即格子的阅读顺序）。
  List<int> assignWiresToCells(Iterable<int> cells) {
    final out = <int>[];
    for (final cell in cells) {
      final x = cell % InavLedStripConstants.gridSize;
      final y = cell ~/ InavLedStripConstants.gridSize;
      final idx = assignWireAt(x, y);
      if (idx != null) out.add(idx);
    }
    return out;
  }

  /// 清掉某格（官方 `funcWireClearSelect`：清空 `.wire` 文本 + 去掉所有
  /// 功能/方向/颜色 class，`:441-453`）。
  void clearWireAt(int x, int y) {
    final led = ledAt(x, y);
    if (led == null) return;
    pushUndo();
    _leds![led.index] = InavLedStripLed.empty(led.index);
    _dirty = true;
    notifyListeners();
  }

  /// 清掉若干格（参数是 `y*16+x` 的格子键）。
  void clearCells(Iterable<int> cells) {
    final leds = _leds;
    if (leds == null) return;
    var changed = false;
    for (final cell in cells) {
      final x = cell % InavLedStripConstants.gridSize;
      final y = cell ~/ InavLedStripConstants.gridSize;
      final led = ledAt(x, y);
      if (led == null) continue;
      if (!changed) pushUndo();
      changed = true;
      leds[led.index] = InavLedStripLed.empty(led.index);
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
  }

  /// 清空全部布线（官方 `funcWireClear`，`:454-462`）。
  void clearAllWires() {
    final leds = _leds;
    if (leds == null) return;
    if (usedWireNumbers().isEmpty) return;
    pushUndo();
    for (var i = 0; i < leds.length; i++) {
      leds[i] = InavLedStripLed.empty(i);
    }
    _dirty = true;
    notifyListeners();
  }

  /// 给集合里的灯设基础功能（官方 `applyFunctionToSelectedLeds()`，
  /// `:1103-1126`），并按 `unselectOverlays()`（`:1128-1147`）清掉不兼容叠加。
  void applyBaseFunction(Iterable<int> indices, int functionId) {
    final leds = _leds;
    if (leds == null) return;
    if (functionId < 0 ||
        functionId >= InavLedStripConstants.baseFunctionLetters.length) {
      return;
    }
    final letter = InavLedStripConstants.baseFunctionLetters[functionId];
    var changed = false;
    for (final idx in indices) {
      if (idx < 0 || idx >= leds.length) continue;
      final led = leds[idx];
      if (!led.isPlaced) continue;
      var mask = led.overlayMask;
      // 官方 unselectOverlays：Ring / 无 去掉 t o b n；电池/RSSI/GPS 再去 w t o b n。
      if (letter == 'r') {
        mask &= ~((1 << 0) | (1 << 1) | (1 << 2) | (1 << 3));
      } else if (letter == 'l' || letter == 'g' || letter == 's') {
        mask &= ~((1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 5));
      }
      if (led.baseFunctionId == functionId && led.overlayMask == mask) continue;
      if (!changed) pushUndo();
      changed = true;
      leds[idx] = led.copyWith(baseFunctionId: functionId, overlayMask: mask);
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
  }

  /// 叠加位是否允许加在某基础功能上（官方四个判定函数的合体：
  /// `areModifiersActive`/`areOverlaysActive`/`areBlinkersActive`/
  /// `isWarningActive`，`:938-1000`）。
  static bool overlayAllowed(int baseFunctionId, int bit) {
    const letters = InavLedStripConstants.baseFunctionLetters;
    final letter = (baseFunctionId >= 0 && baseFunctionId < letters.length)
        ? letters[baseFunctionId]
        : 'c';
    final isModifier = letter == 'c' || letter == 'a' || letter == 'f';
    switch (bit) {
      case 0: // t 油门
      case 1: // o Larson
      case 6: // e 闪光灯
        return isModifier;
      case 2: // b 持续闪烁
      case 3: // n 着陆闪烁
        return isModifier;
      case 4: // i 指示灯
        return letter != 'h';
      case 5: // w 警告
        return isModifier;
    }
    return false;
  }

  /// 勾选/取消叠加位（官方 `toggleSwitch()`，`:656-700`）。
  ///
  /// 勾选时受 [overlayAllowed] 约束；取消时无条件去掉。
  /// `b`（持续闪烁）与 `n`（着陆闪烁）互斥（`:700-712`）。
  void toggleOverlay(Iterable<int> indices, int bit, bool on) {
    final leds = _leds;
    if (leds == null) return;
    var changed = false;
    for (final idx in indices) {
      if (idx < 0 || idx >= leds.length) continue;
      final led = leds[idx];
      if (!led.isPlaced) continue;
      var mask = led.overlayMask;
      if (on) {
        if (!overlayAllowed(led.baseFunctionId, bit)) continue;
        mask |= 1 << bit;
        if (bit == 2) mask &= ~(1 << 3);
        if (bit == 3) mask &= ~(1 << 2);
      } else {
        mask &= ~(1 << bit);
      }
      if (mask == led.overlayMask) continue;
      if (!changed) pushUndo();
      changed = true;
      leds[idx] = led.copyWith(overlayMask: mask);
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
  }

  /// 方向位开关（官方 `.directions` 按钮，`:279-299`）。
  void toggleDirection(Iterable<int> indices, int bit, bool on) {
    final leds = _leds;
    if (leds == null) return;
    if (bit < 0 || bit >= InavLedStripConstants.directionLetters.length) return;
    var changed = false;
    for (final idx in indices) {
      if (idx < 0 || idx >= leds.length) continue;
      final led = leds[idx];
      if (!led.isPlaced) continue;
      final mask = on
          ? (led.directionMask | (1 << bit))
          : (led.directionMask & ~(1 << bit));
      if (mask == led.directionMask) continue;
      if (!changed) pushUndo();
      changed = true;
      leds[idx] = led.copyWith(directionMask: mask);
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
  }

  /// 给集合里的灯赋调色板颜色（官方颜色块点击，`:355-408`）。
  ///
  /// 没有基础功能时官方会顺手补 `function-c`（`:377-392`）；本模型里
  /// `baseFunctionId == 0` 就是 `c`，所以只需写颜色。
  void setColorOnLeds(Iterable<int> indices, int color) {
    final leds = _leds;
    if (leds == null) return;
    final c = color.clamp(0, 15);
    var changed = false;
    for (final idx in indices) {
      if (idx < 0 || idx >= leds.length) continue;
      final led = leds[idx];
      if (!led.isPlaced) continue;
      if (led.color == c) continue;
      if (!changed) pushUndo();
      changed = true;
      leds[idx] = led.copyWith(color: c);
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
  }

  /// 撤销（官方 Ctrl+Z 的 `undoStack`，`:74-84`、`:466-471`）。
  bool undo() {
    if (_undoStack.isEmpty) return false;
    _leds = _undoStack.removeLast();
    _dirty = true;
    notifyListeners();
    return true;
  }

  bool get canUndo => _undoStack.isNotEmpty;

  /// 记一次可撤销快照。连续操作各自入栈（官方每个用户动作一次 `saveUndoState`）。
  void pushUndo() {
    final leds = _leds;
    if (leds == null) return;
    _undoStack.add(List<InavLedStripLed>.of(leds));
    if (_undoStack.length > 50) _undoStack.removeAt(0);
  }

  /// 供页面测试注入数据，不连真机。
  void debugSeed({
    required List<InavLedStripLed> leds,
    List<InavLedHsvColor>? palette,
    List<InavLedModeColor>? modeColors,
  }) {
    _leds = List<InavLedStripLed>.of(leds);
    if (palette != null) _palette = List<InavLedHsvColor>.of(palette);
    if (modeColors != null) _modeColors = List<InavLedModeColor>.of(modeColors);
    _error = null;
    _dirty = false;
    notifyListeners();
  }

  /// 改一条调色板颜色（官方第二步：双击/滑块改 `FC.LED_COLORS[i]`，
  /// `tabs/led_strip.js:1120-1160 updateColors()`）。
  void setPaletteColor(int index, InavLedHsvColor color) {
    if (index < 0 || index >= _palette.length) return;
    if (_palette[index] == color) return;
    final next = List<InavLedHsvColor>.of(_palette);
    next[index] = color;
    _palette = next;
    _dirty = true;
    notifyListeners();
  }

  /// 改一条模式颜色（官方 `setModeColor()`，`tabs/led_strip.js:1244-1258`）。
  ///
  /// 官方在 `FC.LED_MODE_COLORS` 里就地改；我方同样就地替换同 `(mode,dir)` 的项。
  void setModeColor(int mode, int direction, int color) {
    if (mode < 0 || direction < 0) return;
    final idx = _modeColors
        .indexWhere((mc) => mc.mode == mode && mc.direction == direction);
    if (idx < 0) return;
    if (_modeColors[idx].color == color) return;
    final next = List<InavLedModeColor>.of(_modeColors);
    next[idx] = next[idx].copyWith(color: color);
    _modeColors = next;
    _dirty = true;
    notifyListeners();
  }

  /// 某条模式颜色当前指向的调色板索引，`-1` = 固件没报这条。
  int modeColorIndexOf(int mode, int direction) {
    for (final mc in _modeColors) {
      if (mc.mode == mode && mc.direction == direction) return mc.color;
    }
    return -1;
  }

  /// 应用官方「快速布局」预设。
  ///
  /// 语义与 `tabs/led_strip.js:155 applyPreset()` 一致：预设按导线顺序覆盖前 N 条，
  /// 剩余槽位补空条目，**不改变灯带总长度**（长度由固件决定，改不了）。
  /// 应用后只是把本地配置改成预设内容，仍需点「保存」才写进飞控。
  bool applyPreset(String presetId) {
    final preset = inavLedStripPresetById(presetId);
    final leds = _leds;
    if (preset == null || leds == null || leds.isEmpty) return false;
    _leds = preset.toLeds(totalCount: leds.length);
    _dirty = true;
    _error = null;
    notifyListeners();
    return true;
  }

  /// 保存链严格照官方 `tabs/led_strip.js:775-795`：
  /// LED_STRIP_CONFIG_EX → SET_LED_COLORS → SET_LED_STRIP_MODECOLOR → EEPROM_WRITE。
  ///
  /// 上一版漏了后两步，导致「改过的调色板/模式颜色保存后丢失」。
  Future<void> save({bool reboot = false}) async {
    if (_isSaving) return;
    final leds = _leds;
    if (leds == null) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      // 只发「初始已配置 ∪ 当前已配置」的槽位：128 颗灯逐条发要 128 次
      // 往返（官方也只发并集，`led_strip.js:770-778`）。
      final slots = <int>{..._initialConfiguredSlots};
      for (var i = 0; i < leds.length; i++) {
        if (_isSlotConfigured(leds[i])) slots.add(i);
      }
      await _service.saveAll(
          [for (final i in slots.toList()..sort()) leds[i]]);
      // 官方 `led_strip.js:780-782` 无条件 `sendLedStripColors`。
      // 之前判 `_paletteFromFc`：读颜色表失败时用户改的调色板会被静默丢弃。
      await _service.writeLedColors(_palette);
      if (_modeColors.isNotEmpty) {
        await _service.writeModeColors(_modeColors);
      }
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
      _undoStack.clear();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
