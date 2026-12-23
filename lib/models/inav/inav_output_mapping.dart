class InavOutputMappingEntry {
  final int timerId;
  final int usageFlags; // u32
  final int specialLabels; // u8

  const InavOutputMappingEntry({
    required this.timerId,
    required this.usageFlags,
    required this.specialLabels,
  });
}

class InavOutputMapping {
  // Mirrors INAV Configurator `js/outputMapping.js` bit usage.
  static const int _timUseMotor = 2;
  static const int _timUseServo = 3;
  static const int _timUseLed = 24;
  /// INAV 10.0 新增：定时器可用于 PINIO（官方 js/outputMapping.js:31）。
  static const int _timUsePinio = 26;

  // Mirrors INAV Configurator `js/outputMapping.js`.
  static const int _specialLabelLed = 1;

  /// INAV Configurator colorTable (ARGB).
  static const List<int> _timerColorTable = <int>[
    0xFF8ECAE6,
    0xFF2A9D8F,
    0xFFE9C46A,
    0xFFF4A261,
    0xFFE76F51,
    0xFFEF476F,
    0xFFFFC300,
  ];

  static const int timerOutputModeAuto = 0;
  static const int timerOutputModeMotors = 1;
  static const int timerOutputModeServos = 2;
  static const int timerOutputModeLed = 3;
  /// INAV 10.0 新增模式（官方 TIMER_OUTPUT_MODE_PINIO/BEEPER = 4/5）。
  static const int timerOutputModePinio = 4;
  static const int timerOutputModeBeeper = 5;

  /// 官方 10.x 支持的所有定时器输出模式值。UI 下拉框据此构建 items，
  /// 并对固件回传的未知值追加兜底项，避免 DropdownButtonFormField 断言崩溃。
  static const List<int> knownTimerOutputModes = [
    timerOutputModeAuto,
    timerOutputModeMotors,
    timerOutputModeServos,
    timerOutputModeLed,
    timerOutputModePinio,
    timerOutputModeBeeper,
  ];

  final List<InavOutputMappingEntry> entries;

  const InavOutputMapping({required this.entries});

  bool _bitCheck(int flags, int bit) => ((flags >> bit) & 1) != 0;

  bool _isOutputEntry(InavOutputMappingEntry e) =>
      _bitCheck(e.usageFlags, _timUseMotor) ||
      _bitCheck(e.usageFlags, _timUseServo) ||
      _bitCheck(e.usageFlags, _timUseLed) ||
      // INAV 10.x 把 PINIO 也作为一种输出用途；不计入的话，仅用作 PINIO 的
      // 定时器不会出现在输出映射表里，用户也就无法配置/改回它。
      _bitCheck(e.usageFlags, _timUsePinio);

  int get outputCount => entries.where(_isOutputEntry).length;

  /// Find first index that contains motor/servo/led capability.
  int get firstOutputOffset {
    for (var i = 0; i < entries.length; i++) {
      if (_isOutputEntry(entries[i])) return i;
    }
    return 0;
  }

  InavOutputMappingEntry? outputEntryAt(int outputIndex0) {
    final offset = firstOutputOffset;
    final idx = offset + outputIndex0;
    if (idx < 0 || idx >= entries.length) return null;
    final e = entries[idx];
    if (!_isOutputEntry(e)) return null;
    return e;
  }

  int? timerIdForOutput(int outputIndex0) =>
      outputEntryAt(outputIndex0)?.timerId;

  bool isLedPin(int outputIndex0) =>
      outputEntryAt(outputIndex0)?.specialLabels == _specialLabelLed;

  /// Port of INAV Configurator `getTimerColor(timer)` using `usedTimerIds` position.
  int timerColorArgbForTimerId(int timerId) {
    final used = getUsedTimerIds();
    final idx = used.indexOf(timerId);
    final i = idx < 0 ? 0 : idx;
    return _timerColorTable[i % _timerColorTable.length];
  }

  int outputTimerColorArgb(int outputIndex0) {
    final tid = timerIdForOutput(outputIndex0) ?? 0;
    return timerColorArgbForTimerId(tid);
  }

  List<int> getUsedTimerIds() {
    final used = <int>{};
    final offset = firstOutputOffset;
    for (var i = offset; i < entries.length; i++) {
      if (_isOutputEntry(entries[i])) used.add(entries[i].timerId);
    }
    final list = used.toList()..sort();
    return list;
  }

  /// Port of INAV Configurator `getOutputTable(isMR, motors, servos)`.
  ///
  /// Returns `List<String>` mapping each output index (S1..Sn) to labels like:
  /// - `Motor 1`
  /// - `Servo 3`
  /// - `Led`
  /// - `-`
  List<String> buildOutputTable(
      {required bool isMultirotor,
      required int motors,
      required List<int> servos}) {
    final offset = firstOutputOffset;
    final outputCountLocal = outputCount;
    final timerMap = _getTimerMap(
        isMultirotor: isMultirotor, motors: motors, servosToGo: servos.length);

    var currentMotorIndex = 1;
    var currentServoIndex = 0;
    final out = List<String>.filled(outputCountLocal, '-', growable: false);

    for (var i = 0; i < outputCountLocal; i++) {
      final assignment = timerMap[i + offset];
      if (assignment == _OutputType.motor) {
        out[i] = 'Motor $currentMotorIndex';
        currentMotorIndex++;
      } else if (assignment == _OutputType.servo) {
        final servoNumber = currentServoIndex < servos.length
            ? servos[currentServoIndex]
            : (currentServoIndex + 1);
        out[i] = 'Servo $servoNumber';
        currentServoIndex++;
      } else if (assignment == _OutputType.led) {
        out[i] = 'Led';
      } else {
        out[i] = '-';
      }
    }
    return out;
  }

  List<_OutputType?> _getTimerMap(
      {required bool isMultirotor,
      required int motors,
      required int servosToGo}) {
    final timerMap = List<_OutputType?>.filled(entries.length, null);
    var motorsLeft = motors;
    var servosLeft = servosToGo;

    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];

      // Keep behavior aligned with INAV's `outputMapping.js`.
      if (servosLeft > 0 && _bitCheck(e.usageFlags, _timUseLed)) {
        timerMap[i] = _OutputType.led;
      } else if (servosLeft > 0 && _bitCheck(e.usageFlags, _timUseServo)) {
        servosLeft--;
        timerMap[i] = _OutputType.servo;
      } else if (motorsLeft > 0 && _bitCheck(e.usageFlags, _timUseMotor)) {
        motorsLeft--;
        timerMap[i] = _OutputType.motor;
      }
    }
    return timerMap;
  }

  /// Port of INAV Configurator `getOutput(index, bit)` used by `getMrServoOutput/getFwServoOutput`.
  ///
  /// Returns S number (1-based) or null if not found.
  int? _getOutputByBit({required int nth, required int bit}) {
    final offset = firstOutputOffset;
    var lastFound = 0;
    for (var i = offset; i < entries.length; i++) {
      if (_bitCheck(entries[i].usageFlags, bit)) {
        if (lastFound == nth) {
          return i - offset + 1; // S1..Sn
        }
        lastFound++;
      }
    }
    return null;
  }

  int? getServoOutput(int servoIndex) =>
      _getOutputByBit(nth: servoIndex, bit: _timUseServo);
  int? getMotorOutput(int motorIndex) =>
      _getOutputByBit(nth: motorIndex, bit: _timUseMotor);
}

enum _OutputType { motor, servo, led }
