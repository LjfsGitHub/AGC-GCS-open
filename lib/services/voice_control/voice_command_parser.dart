import 'dart:math' show max, min;

import 'package:flutter/foundation.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../protocol/mavlink_data_decoder.dart' as md;
import 'voice_text_normalizer.dart';

/// 中文模式词与 STT 片段的编辑距离（字符级），用于 [_fuzzyPickModeKeyword]。
int _levenshteinRune(String a, String b) {
  if (a == b) return 0;
  final ar = a.runes.toList();
  final br = b.runes.toList();
  if (ar.isEmpty) return br.length;
  if (br.isEmpty) return ar.length;
  final d = List.generate(
    ar.length + 1,
    (_) => List<int>.filled(br.length + 1, 0),
  );
  for (var i = 0; i <= ar.length; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= br.length; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= ar.length; i++) {
    for (var j = 1; j <= br.length; j++) {
      final cost = ar[i - 1] == br[j - 1] ? 0 : 1;
      d[i][j] = min(
        d[i - 1][j] + 1,
        min(d[i][j - 1] + 1, d[i - 1][j - 1] + cost),
      );
    }
  }
  return d[ar.length][br.length];
}

bool _isAsciiSttModeToken(String s) {
  if (s.isEmpty) return true;
  for (final r in s.runes) {
    if (r >= 0x4e00 && r <= 0x9fff) return false;
  }
  return true;
}

/// 在 [hay] 中查找与 [needle] 编辑距离不超过 [maxDist] 的子串（长度在 [needle.length-1, needle.length+1]）。
bool _containsFuzzyChineseSubstring(String hay, String needle, int maxDist) {
  if (needle.isEmpty || hay.isEmpty) return false;
  final h = hay.runes.toList();
  final n = needle.runes.length;
  final needleStr = String.fromCharCodes(needle.runes);
  final lo = max(1, n - 1);
  final hi = n + 1;
  for (var len = lo; len <= hi; len++) {
    if (len > h.length) continue;
    for (var i = 0; i + len <= h.length; i++) {
      final slice = String.fromCharCodes(h.sublist(i, i + len));
      if (_levenshteinRune(slice, needleStr) <= maxDist) {
        return true;
      }
    }
  }
  return false;
}

String? _fuzzyPickModeKeyword(String lower, List<String> modeKeysSorted) {
  for (final kw in modeKeysSorted) {
    if (kw.length < 2) continue;
    if (_isAsciiSttModeToken(kw)) continue;
    if (lower.contains(kw)) return kw;
    final maxDist = kw.runes.length <= 3 ? 1 : 2;
    if (_containsFuzzyChineseSubstring(lower, kw, maxDist)) {
      return kw;
    }
  }
  return null;
}

/// 用户说法中的方向（正北为 0°，顺时针）。
enum VoiceCardinal {
  north(0),
  east(90),
  south(180),
  west(270);

  const VoiceCardinal(this.headingDegrees);
  final double headingDegrees;
}

/// 相对机头/航向的前后左右（在执行层用当前 [TelemetryData.yaw] 换算绝对方位角）。
enum VoiceRelativeNav {
  none,
  forward,
  right,
  back,
  left,
}

/// 语音输入类别：控制指令 vs 状态问答。
enum VoiceInputKind { control, query }

/// 下行问答子类型。
enum VoiceQueryType {
  unknown,
  battery,
  flightMode,
  altitude,
  speed,
  gps,
  armed,
  link,
  summary,

  /// 机头航向（度，正北 0°）
  heading,

  /// 离家/返航点水平距离
  distanceHome,
}

/// 控制类意图（高危动作见 [VoiceControlIntent.arm] 等，受偏好开关约束）。
enum VoiceControlIntent {
  unknown,
  rtl,
  setFlightMode,
  flyHeadingDistance,
  altitudeRelative,

  /// 目标为相对起飞点高度（米），非增量。
  altitudeAbsolute,
  orbitHere,
  pauseMission,
  resumeMission,
  requestHomeRefresh,

  /// 机头朝向（用 [ParsedVoiceInput.cardinal] 或 [ParsedVoiceInput.numericValue] 度）
  setYawHeading,
  arm,
  disarm,
  takeoff,
  land,
}

/// 解析后的语音输入。
@immutable
class ParsedVoiceInput {
  final VoiceInputKind kind;
  final VoiceQueryType queryType;
  final VoiceControlIntent controlIntent;
  final String originalText;
  final String workingText;
  final double? numericValue;

  /// 模式关键词（小写、去空格），由 [VoiceFlightModeLexicon] 解析。
  final String? modeKeyword;
  final VoiceCardinal? cardinal;
  final VoiceRelativeNav relativeNav;

  const ParsedVoiceInput({
    required this.kind,
    this.queryType = VoiceQueryType.unknown,
    this.controlIntent = VoiceControlIntent.unknown,
    required this.originalText,
    required this.workingText,
    this.numericValue,
    this.modeKeyword,
    this.cardinal,
    this.relativeNav = VoiceRelativeNav.none,
  });

  bool get isQuery => kind == VoiceInputKind.query;
  bool get isControl => kind == VoiceInputKind.control;

  /// 快捷按钮：返航
  factory ParsedVoiceInput.quickRtl(String label) {
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.rtl,
      originalText: label,
      workingText: label,
    );
  }

  /// 快捷按钮：引导模式
  factory ParsedVoiceInput.quickGuided(String label) {
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.setFlightMode,
      originalText: label,
      workingText: label,
      modeKeyword: '引导',
    );
  }

  /// 快捷按钮：定高（多轴定高 / 固定翼 FBWB）
  factory ParsedVoiceInput.quickAltHold(String label, VehicleType vehicleType) {
    final kw =
        vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol
            ? 'fbwb'
            : '定高';
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.setFlightMode,
      originalText: label,
      workingText: label,
      modeKeyword: kw,
    );
  }

  /// 快捷按钮：绕圈（默认半径由偏好设置）
  factory ParsedVoiceInput.quickOrbit(String label) {
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.orbitHere,
      originalText: label,
      workingText: label,
    );
  }
}

/// 中文/英文关键词 → 按机型解析 ArduPilot customMode。
class VoiceFlightModeLexicon {
  VoiceFlightModeLexicon._();

  static int? resolveMode(String keyword, VehicleType vehicleType) {
    final k = keyword.trim().toLowerCase();
    switch (vehicleType) {
      case VehicleType.copter:
      case VehicleType.helicopter:
        return _copter[k];
      case VehicleType.plane:
      case VehicleType.vtol:
        return _plane[k];
      case VehicleType.rover:
      case VehicleType.boat:
        return _rover[k];
      case VehicleType.unknown:
        return _copter[k] ?? _plane[k];
    }
  }

  static const Map<String, int> _copter = {
    '自稳': md.MAVLinkDataDecoder.COPTER_MODE_STABILIZE,
    'stabilize': md.MAVLinkDataDecoder.COPTER_MODE_STABILIZE,
    '定高': md.MAVLinkDataDecoder.COPTER_MODE_ALT_HOLD,
    'alt_hold': md.MAVLinkDataDecoder.COPTER_MODE_ALT_HOLD,
    'althold': md.MAVLinkDataDecoder.COPTER_MODE_ALT_HOLD,
    '盘旋': md.MAVLinkDataDecoder.COPTER_MODE_LOITER,
    '悬停': md.MAVLinkDataDecoder.COPTER_MODE_LOITER,
    'loiter': md.MAVLinkDataDecoder.COPTER_MODE_LOITER,
    '引导': md.MAVLinkDataDecoder.COPTER_MODE_GUIDED,
    'guided': md.MAVLinkDataDecoder.COPTER_MODE_GUIDED,
    '无gps引导': md.MAVLinkDataDecoder.COPTER_MODE_GUIDED_NOGPS,
    'guided nogps': md.MAVLinkDataDecoder.COPTER_MODE_GUIDED_NOGPS,
    '自动': md.MAVLinkDataDecoder.COPTER_MODE_AUTO,
    'auto': md.MAVLinkDataDecoder.COPTER_MODE_AUTO,
    '定点': md.MAVLinkDataDecoder.COPTER_MODE_POSHOLD,
    '位置保持': md.MAVLinkDataDecoder.COPTER_MODE_POSHOLD,
    'poshold': md.MAVLinkDataDecoder.COPTER_MODE_POSHOLD,
    '运动': md.MAVLinkDataDecoder.COPTER_MODE_SPORT,
    'sport': md.MAVLinkDataDecoder.COPTER_MODE_SPORT,
    '特技': md.MAVLinkDataDecoder.COPTER_MODE_ACRO,
    'acro': md.MAVLinkDataDecoder.COPTER_MODE_ACRO,
    '漂移': md.MAVLinkDataDecoder.COPTER_MODE_DRIFT,
    'drift': md.MAVLinkDataDecoder.COPTER_MODE_DRIFT,
    '刹车': md.MAVLinkDataDecoder.COPTER_MODE_BRAKE,
    '制动': md.MAVLinkDataDecoder.COPTER_MODE_BRAKE,
    'brake': md.MAVLinkDataDecoder.COPTER_MODE_BRAKE,
    '自动调参': md.MAVLinkDataDecoder.COPTER_MODE_AUTOTUNE,
    'autotune': md.MAVLinkDataDecoder.COPTER_MODE_AUTOTUNE,
    '智能返航': md.MAVLinkDataDecoder.COPTER_MODE_SMART_RTL,
    'smartrtl': md.MAVLinkDataDecoder.COPTER_MODE_SMART_RTL,
  };

  static const Map<String, int> _plane = {
    '手动': md.MAVLinkDataDecoder.PLANE_MODE_MANUAL,
    'manual': md.MAVLinkDataDecoder.PLANE_MODE_MANUAL,
    '自稳': md.MAVLinkDataDecoder.PLANE_MODE_STABILIZE,
    'stabilize': md.MAVLinkDataDecoder.PLANE_MODE_STABILIZE,
    '训练': md.MAVLinkDataDecoder.PLANE_MODE_TRAINING,
    'training': md.MAVLinkDataDecoder.PLANE_MODE_TRAINING,
    '特技': md.MAVLinkDataDecoder.PLANE_MODE_ACRO,
    'acro': md.MAVLinkDataDecoder.PLANE_MODE_ACRO,
    'fbwa': md.MAVLinkDataDecoder.PLANE_MODE_FLY_BY_WIRE_A,
    'fbwb': md.MAVLinkDataDecoder.PLANE_MODE_FLY_BY_WIRE_B,
    '定高': md.MAVLinkDataDecoder.PLANE_MODE_FLY_BY_WIRE_B,
    '巡航': md.MAVLinkDataDecoder.PLANE_MODE_CRUISE,
    'cruise': md.MAVLinkDataDecoder.PLANE_MODE_CRUISE,
    '盘旋': md.MAVLinkDataDecoder.PLANE_MODE_LOITER,
    'loiter': md.MAVLinkDataDecoder.PLANE_MODE_LOITER,
    '引导': md.MAVLinkDataDecoder.PLANE_MODE_GUIDED,
    'guided': md.MAVLinkDataDecoder.PLANE_MODE_GUIDED,
    '自动': md.MAVLinkDataDecoder.PLANE_MODE_AUTO,
    'auto': md.MAVLinkDataDecoder.PLANE_MODE_AUTO,
    '绕圈': md.MAVLinkDataDecoder.PLANE_MODE_CIRCLE,
    'circle': md.MAVLinkDataDecoder.PLANE_MODE_CIRCLE,
    '自动调参': md.MAVLinkDataDecoder.PLANE_MODE_AUTOTUNE,
    'autotune': md.MAVLinkDataDecoder.PLANE_MODE_AUTOTUNE,
    '热气流': md.MAVLinkDataDecoder.PLANE_MODE_THERMAL,
    'thermal': md.MAVLinkDataDecoder.PLANE_MODE_THERMAL,
    '垂稳': md.MAVLinkDataDecoder.PLANE_MODE_QSTABILIZE,
    'q稳': md.MAVLinkDataDecoder.PLANE_MODE_QSTABILIZE,
    'qstabilize': md.MAVLinkDataDecoder.PLANE_MODE_QSTABILIZE,
    'q悬停': md.MAVLinkDataDecoder.PLANE_MODE_QHOVER,
    'qhover': md.MAVLinkDataDecoder.PLANE_MODE_QHOVER,
    'q盘旋': md.MAVLinkDataDecoder.PLANE_MODE_QLOITER,
    'qloiter': md.MAVLinkDataDecoder.PLANE_MODE_QLOITER,
  };

  static const Map<String, int> _rover = {
    '手动': md.MAVLinkDataDecoder.ROVER_MODE_MANUAL,
    'manual': md.MAVLinkDataDecoder.ROVER_MODE_MANUAL,
    '转向': md.MAVLinkDataDecoder.ROVER_MODE_STEERING,
    'steering': md.MAVLinkDataDecoder.ROVER_MODE_STEERING,
    '保持': md.MAVLinkDataDecoder.ROVER_MODE_HOLD,
    'hold': md.MAVLinkDataDecoder.ROVER_MODE_HOLD,
    '引导': md.MAVLinkDataDecoder.ROVER_MODE_GUIDED,
    'guided': md.MAVLinkDataDecoder.ROVER_MODE_GUIDED,
    '自动': md.MAVLinkDataDecoder.ROVER_MODE_AUTO,
    'auto': md.MAVLinkDataDecoder.ROVER_MODE_AUTO,
    '特技': md.MAVLinkDataDecoder.ROVER_MODE_ACRO,
    'acro': md.MAVLinkDataDecoder.ROVER_MODE_ACRO,
  };
}

/// 语音解析（控制 + 问答）。
class VoiceCommandParser {
  static VoiceCommandParser? _instance;
  static VoiceCommandParser get instance {
    _instance ??= VoiceCommandParser._();
    return _instance!;
  }

  VoiceCommandParser._();

  ParsedVoiceInput parse(String text) {
    final original = text.trim();
    if (original.isEmpty) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.unknown,
        originalText: text,
        workingText: '',
      );
    }

    final cleaned = VoiceTextNormalizer.normalizeStt(original);
    final lower =
        VoiceTextNormalizer.expandChineseNumerals(cleaned).toLowerCase();

    final absAlt = _tryAltitudeAbsolute(lower);
    if (absAlt != null) return absAlt;

    final q = _tryQuery(cleaned, lower);
    if (q != null) return q;

    final rtl = _tryRtl(lower);
    if (rtl != null) return rtl;

    final pause = _tryPause(lower);
    if (pause != null) return pause;

    final resume = _tryResume(lower);
    if (resume != null) return resume;

    final home = _tryHomeRefresh(lower);
    if (home != null) return home;

    final armEtc = _tryArmDisarmTakeoffLand(lower);
    if (armEtc != null) return armEtc;

    final orbit = _tryOrbit(lower);
    if (orbit != null) return orbit;

    final mode = _trySetMode(lower);
    if (mode != null) return mode;

    final altDelta = _tryAltitudeDelta(lower);
    if (altDelta != null) return altDelta;

    final yawCmd = _trySetYawHeading(lower);
    if (yawCmd != null) return yawCmd;

    final fly = _tryFlyCardinalDistance(lower);
    if (fly != null) return fly;

    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.unknown,
      originalText: original,
      workingText: lower,
    );
  }

  ParsedVoiceInput? _tryQuery(String original, String lower) {
    bool hit(Iterable<String> keys) => keys.any(lower.contains);

    if (hit(
        ['电量', '电池', '电压', '还剩多少电', '还有多少电', '剩多少电', 'battery', 'voltage'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.battery,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['飞行模式', '什么模式', '当前模式', '哪个模式', 'flight mode', 'mode'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.flightMode,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit([
      '多高',
      '飞多高',
      '现在多高',
      '高度多少',
      '多少高度',
      '相对高度多少',
      '海拔多少',
      '海拔多高',
      '海拔',
      'altitude',
      'height',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.altitude,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['多快', '地速', '空速', '速度', 'speed'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.speed,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['gps', '卫星', '定位', '几颗星', '搜星', '星数'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.gps,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['解锁了吗', '有没有解锁', '上锁了吗', '解锁没有', '上锁没有', 'armed', 'arm'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.armed,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['链路', '信号', '图传', '遥控', 'rssi', 'link'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.link,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit(['状态怎么样', '报一下状态', '飞行状态', '汇报状态', 'summary', 'status'])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.summary,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit([
      '航向',
      '机头',
      '朝向',
      'yaw',
      'heading',
      '方位角',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.heading,
        originalText: original,
        workingText: lower,
      );
    }
    if (hit([
      '离家多远',
      '离家多少',
      '距家多远',
      '距离返航点',
      '离返航点多远',
      '距 home',
      'distance to home',
      'distance home',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.query,
        queryType: VoiceQueryType.distanceHome,
        originalText: original,
        workingText: lower,
      );
    }
    return null;
  }

  ParsedVoiceInput? _tryRtl(String lower) {
    if (_matches(lower, [
      '返航',
      '回家',
      'rtl',
      'rth',
      'return to launch',
      'go home',
      '一键返航',
      '立即返航',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.rtl,
        originalText: lower,
        workingText: lower,
      );
    }
    return null;
  }

  ParsedVoiceInput? _tryPause(String lower) {
    if (_matches(lower, [
      '暂停任务',
      '暂停航线',
      '暂停飞行',
      '停止任务',
      '任务暂停',
      'pause mission',
      'hold mission',
      'pause',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.pauseMission,
        originalText: lower,
        workingText: lower,
      );
    }
    return null;
  }

  ParsedVoiceInput? _tryResume(String lower) {
    if (_matches(lower, [
      '继续任务',
      '继续飞',
      '继续航线',
      '恢复任务',
      '恢复航线',
      'resume mission',
      'continue mission',
      'continue',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.resumeMission,
        originalText: lower,
        workingText: lower,
      );
    }
    return null;
  }

  ParsedVoiceInput? _tryHomeRefresh(String lower) {
    if (RegExp(r'刷新.*(家|home)|请求.*home|更新.*返航点').hasMatch(lower) ||
        lower.contains('refresh home') ||
        lower.contains('request home')) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.requestHomeRefresh,
        originalText: lower,
        workingText: lower,
      );
    }
    return null;
  }

  ParsedVoiceInput? _tryOrbit(String lower) {
    // 「盘旋」留给模式切换（LOITER）；此处仅强意图绕圈/环绕
    if (!_matches(lower, [
      '绕圈',
      '环绕',
      '绕飞',
      '转圈',
      'orbit',
      'circle here',
      'circle',
    ])) {
      return null;
    }
    final r = _extractFirstNumber(lower);
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.orbitHere,
      originalText: lower,
      workingText: lower,
      numericValue: r,
    );
  }

  ParsedVoiceInput? _trySetMode(String lower) {
    if (!RegExp(r'(切换|切到|切|进入|设为)').hasMatch(lower) &&
        !RegExp(r'(switch to|set mode)').hasMatch(lower)) {
      // 允许单独说模式名：「定高」「引导」
      if (!_isLikelyModeOnly(lower)) return null;
    }

    final modeKeys = {
      ...VoiceFlightModeLexicon._copter.keys,
      ...VoiceFlightModeLexicon._plane.keys,
      ...VoiceFlightModeLexicon._rover.keys,
    }.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final entry in modeKeys) {
      if (lower.contains(entry)) {
        return ParsedVoiceInput(
          kind: VoiceInputKind.control,
          controlIntent: VoiceControlIntent.setFlightMode,
          originalText: lower,
          workingText: lower,
          modeKeyword: entry,
        );
      }
    }
    final fuzzyKw = _fuzzyPickModeKeyword(lower, modeKeys);
    if (fuzzyKw != null) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.setFlightMode,
        originalText: lower,
        workingText: lower,
        modeKeyword: fuzzyKw,
      );
    }
    return null;
  }

  bool _isLikelyModeOnly(String lower) {
    const modeWords = [
      '自稳',
      '定高',
      '盘旋',
      '悬停',
      '引导',
      '自动',
      '定点',
      '运动',
      '特技',
      '手动',
      '巡航',
      'fbwa',
      'fbwb',
      '绕圈',
      '转向',
      '保持',
      'stabilize',
      'alt_hold',
      'loiter',
      'guided',
      'auto',
      '漂移',
      '刹车',
      '制动',
      '自动调参',
      '训练',
      '热气流',
      '垂稳',
      'q悬停',
      'q盘旋',
      '位置保持',
      '无gps引导',
    ];
    return modeWords.any(lower.contains);
  }

  ParsedVoiceInput? _tryAltitudeDelta(String lower) {
    final up = _matches(lower, ['上升', '升高', '爬升', 'ascend', 'climb']);
    final down = _matches(lower, ['下降', '降低', 'descend', 'down']);
    if (!up && !down) return null;
    final n = _extractFirstNumber(lower);
    if (n == null) return null;
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.altitudeRelative,
      originalText: lower,
      workingText: lower,
      numericValue: up ? n : -n,
    );
  }

  ParsedVoiceInput? _tryFlyCardinalDistance(String lower) {
    VoiceRelativeNav rel = VoiceRelativeNav.none;
    if (RegExp(r'(正)?前|前方|前进|往前|朝前|前面').hasMatch(lower)) {
      rel = VoiceRelativeNav.forward;
    } else if (RegExp(r'(正)?后|后方|后退|往后|朝后|后面').hasMatch(lower)) {
      rel = VoiceRelativeNav.back;
    } else if (RegExp(r'左(侧|边)?|往左').hasMatch(lower)) {
      rel = VoiceRelativeNav.left;
    } else if (RegExp(r'右(侧|边)?|往右').hasMatch(lower)) {
      rel = VoiceRelativeNav.right;
    }

    VoiceCardinal? card;
    if (rel == VoiceRelativeNav.none) {
      if (RegExp(r'北|north').hasMatch(lower)) card = VoiceCardinal.north;
      if (RegExp(r'东|east').hasMatch(lower)) card = VoiceCardinal.east;
      if (RegExp(r'南|south').hasMatch(lower)) card = VoiceCardinal.south;
      if (RegExp(r'西|west').hasMatch(lower)) card = VoiceCardinal.west;
    }

    final flyVerb = _matches(lower, ['飞', '前进', '移动', 'fly', 'go', 'move']);
    final hasMetricUnit = _matches(lower, ['米', 'meter', '公尺']) ||
        RegExp(r'\d+(?:\.\d+)?\s*m\b').hasMatch(lower);
    if (rel == VoiceRelativeNav.none && card == null) {
      return null;
    }
    if (rel == VoiceRelativeNav.none &&
        card != null &&
        !flyVerb &&
        !hasMetricUnit) {
      return null;
    }
    if (rel != VoiceRelativeNav.none && !flyVerb && !hasMetricUnit) {
      return null;
    }
    if (rel != VoiceRelativeNav.none && card != null) {
      card = null;
    }

    var n = _extractFirstNumber(lower);
    if (n == null) return null;
    if (_matches(lower, ['公里', '千米', 'km'])) {
      n *= 1000;
    }
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.flyHeadingDistance,
      originalText: lower,
      workingText: lower,
      numericValue: n,
      cardinal: card,
      relativeNav: rel,
    );
  }

  /// 绝对目标高度（相对起飞点），需含明确句式 + 数字 + 单位，避免与高度问答冲突。
  ParsedVoiceInput? _tryAltitudeAbsolute(String lower) {
    if (_matches(lower, [
      '上升',
      '升高',
      '爬升',
      '下降',
      '降低',
      'ascend',
      'climb',
      'descend',
    ])) {
      return null;
    }
    final n = _extractFirstNumber(lower);
    if (n == null) return null;
    if (!_matches(lower, [
      '飞到',
      '飞往',
      '高度设为',
      '高度调到',
      '保持在',
      '定高在',
      '设为高度',
      'fly at',
      'altitude to',
    ])) {
      return null;
    }
    final hasUnit = _matches(lower, ['米', 'meter', '公尺']) ||
        RegExp(r'\d+(?:\.\d+)?\s*m\b').hasMatch(lower);
    if (!hasUnit) return null;
    return ParsedVoiceInput(
      kind: VoiceInputKind.control,
      controlIntent: VoiceControlIntent.altitudeAbsolute,
      originalText: lower,
      workingText: lower,
      numericValue: n,
    );
  }

  /// 高危：仅识别带确认前缀的句式，执行层再校验偏好开关。
  ParsedVoiceInput? _tryArmDisarmTakeoffLand(String lower) {
    if (_matches(lower, [
      '确认降落',
      '执行降落',
      'confirm land',
      'land now',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.land,
        originalText: lower,
        workingText: lower,
      );
    }
    if (_matches(lower, [
      '确认起飞',
      '执行起飞',
      'confirm takeoff',
      'takeoff now',
    ])) {
      double? alt = _extractFirstNumber(lower);
      if (alt == null || alt <= 0) alt = 10;
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.takeoff,
        originalText: lower,
        workingText: lower,
        numericValue: alt,
      );
    }
    if (_matches(lower, [
      '确认上锁',
      '执行上锁',
      'confirm disarm',
      'disarm now',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.disarm,
        originalText: lower,
        workingText: lower,
      );
    }
    if (_matches(lower, [
      '确认解锁',
      '执行解锁',
      'confirm arm',
      'arm now',
    ])) {
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.arm,
        originalText: lower,
        workingText: lower,
      );
    }
    return null;
  }

  /// 机头朝向：方位角（度）或八方位。
  ParsedVoiceInput? _trySetYawHeading(String lower) {
    final degM = RegExp(
      r'(?:转向|转到|航向|heading)\s*(\d+(?:\.\d+)?)\s*(?:度|deg)?',
    ).firstMatch(lower);
    if (degM != null) {
      final v = double.tryParse(degM.group(1)!);
      if (v != null) {
        return ParsedVoiceInput(
          kind: VoiceInputKind.control,
          controlIntent: VoiceControlIntent.setYawHeading,
          originalText: lower,
          workingText: lower,
          numericValue: v % 360,
        );
      }
    }
    VoiceCardinal? c;
    if (RegExp(r'机头朝?北|朝?北(飞|向)?|正北').hasMatch(lower)) {
      c = VoiceCardinal.north;
    } else if (RegExp(r'机头朝?东|朝?东(飞|向)?|正东').hasMatch(lower)) {
      c = VoiceCardinal.east;
    } else if (RegExp(r'机头朝?南|朝?南(飞|向)?|正南').hasMatch(lower)) {
      c = VoiceCardinal.south;
    } else if (RegExp(r'机头朝?西|朝?西(飞|向)?|正西').hasMatch(lower)) {
      c = VoiceCardinal.west;
    }
    if (c != null) {
      // 避免「朝北飞五十米」等引导飞句式被误判为转向（需带机头/转向等明确语义）。
      final explicitHeading = RegExp(
            r'机头\s*朝|转向(?!(\d|.*度))|调整\s*朝向|方位角',
          ).hasMatch(lower) ||
          RegExp(r'\bheading\b').hasMatch(lower) ||
          RegExp(r'\byaw\b').hasMatch(lower);
      if (!explicitHeading) return null;
      return ParsedVoiceInput(
        kind: VoiceInputKind.control,
        controlIntent: VoiceControlIntent.setYawHeading,
        originalText: lower,
        workingText: lower,
        cardinal: c,
      );
    }
    return null;
  }

  bool _matches(String text, List<String> keywords) {
    for (final keyword in keywords) {
      if (text.contains(keyword.toLowerCase())) return true;
    }
    return false;
  }

  double? _extractFirstNumber(String text) {
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(text);
    if (m != null) return double.tryParse(m.group(1)!);
    return null;
  }
}
