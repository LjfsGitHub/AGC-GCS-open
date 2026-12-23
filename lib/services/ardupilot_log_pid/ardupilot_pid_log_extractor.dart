import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../protocol/mp_style/raw_mav_frame.dart';
import '../dataflash_parser.dart' show DataFlashEntry, DataFlashParser;
import 'ardupilot_pid_tune_models.dart';
import 'ardupilot_tlog_parser.dart';
import '../../utils/app_text.dart';

/// 从 DataFlash `.bin` 提取 PARM 终值与 RATE 序列，供 PID 离线分析。
class ArdupilotPidLogExtractor {
  ArdupilotPidLogExtractor._();

  /// 流式解析全文件，只累积 PARM 与 RATE，不把全部 DataFlash 消息载入内存。
  /// 同步收集 ATT/CTUN，便于在 RATE 不足时用姿态角数值微分近似角速率（固定翼等场景）。
  /// [maxScanMessages] 非空时仅处理前 N 条成功解析的消息（调试用；RATE 若在此之后会被截断）。
  static Future<ArdupilotPidExtractResult> extractFromFile(
    File file, {
    int? maxScanMessages,
    bool collectFlightContext = false,
  }) async {
    if (await ArdupilotTlogParser.fileLooksLikeTlog(file)) {
      return extractFromTlogFile(
        file,
        maxScanMessages: maxScanMessages,
        collectFlightContext: collectFlightContext,
      );
    }
    return _extractFromDataFlashFile(
      file,
      maxScanMessages: maxScanMessages,
      collectFlightContext: collectFlightContext,
    );
  }

  static Future<ArdupilotPidExtractResult> extractFromTlogFile(
    File file, {
    int? maxScanMessages,
    bool collectFlightContext = false,
  }) async {
    final parms = <String, double>{};
    final rates = <ArdupilotRateSample>[];
    final attRows = <_AttNavRow>[];
    final ctunRows = <_CtunNavRow>[];
    final fc = collectFlightContext ? _FlightContextAgg() : null;
    var truncated = false;
    var n = 0;
    var lastDesR = 0.0, lastDesP = 0.0, lastDesY = 0.0;
    var lastDesBootMs = -1;
    var lastMavType = 0;
    var lastAutopilot = 0;
    final statusTexts = <String>[];

    await ArdupilotTlogParser.forEachFrame(
      file,
      maxFrames: maxScanMessages,
      onFrame: (wallUs, frame) {
        n++;
        if (maxScanMessages != null && n > maxScanMessages) {
          truncated = true;
          return;
        }
        _ingestTlogFrame(
          frame,
          wallUs: wallUs,
          parms: parms,
          rates: rates,
          attRows: attRows,
          ctunRows: ctunRows,
          fc: fc,
          lastDes: (r, p, y, bootMs) {
            lastDesR = r;
            lastDesP = p;
            lastDesY = y;
            lastDesBootMs = bootMs;
          },
          lastDesRates: () => (lastDesR, lastDesP, lastDesY, lastDesBootMs),
          onHeartbeat: (type, autopilot, customMode) {
            lastMavType = type;
            lastAutopilot = autopilot;
            fc?.onMode({'ModeNum': customMode});
          },
          onStatus: (text) {
            if (!collectFlightContext) return;
            if (text.isEmpty || statusTexts.length >= 40) return;
            if (!statusTexts.contains(text)) statusTexts.add(text);
          },
        );
      },
    );
    if (maxScanMessages != null && n >= maxScanMessages) {
      truncated = true;
    }

    var useRates = rates;
    var fromAttProxy = false;
    if (useRates.length < 10) {
      final alt = _synthesizeRatesFromAttCtun(attRows, ctunRows);
      if (alt.length >= 10) {
        useRates = alt;
        fromAttProxy = true;
      }
    }
    if (useRates.length > 80000) {
      final step = (useRates.length / 80000).ceil();
      useRates = [
        for (var i = 0; i < useRates.length; i += step) useRates[i],
      ];
    }

    final fcJson = fc?.toJson();
    if (fcJson != null) {
      fcJson['source'] = 'tlog';
      fcJson['mav_type'] = lastMavType;
      fcJson['autopilot'] = lastAutopilot;
      if (statusTexts.isNotEmpty) {
        fcJson['statustext'] = statusTexts;
      }
    }

    return _buildResult(
      parms,
      useRates,
      truncated,
      truncatedAtMessageCap: maxScanMessages,
      flightContextSummary: fcJson,
      rateFromAttProxy: fromAttProxy,
      sourceIsTlog: true,
      heartbeatMavType: lastMavType,
    );
  }

  static void _ingestTlogFrame(
    RawMavFrame frame, {
    required int wallUs,
    required Map<String, double> parms,
    required List<ArdupilotRateSample> rates,
    required List<_AttNavRow> attRows,
    required List<_CtunNavRow> ctunRows,
    required _FlightContextAgg? fc,
    required void Function(double r, double p, double y, int bootMs) lastDes,
    required (double, double, double, int) Function() lastDesRates,
    required void Function(int type, int autopilot, int customMode) onHeartbeat,
    required void Function(String text) onStatus,
  }) {
    final p = frame.payload;
    if (p.isEmpty) return;
    final bd = ByteData.sublistView(Uint8List.fromList(p));
    switch (frame.messageId) {
      case 22: // PARAM_VALUE
        if (p.length < 25) return;
        final value = bd.getFloat32(0, Endian.little);
        final idBytes = p.sublist(8, 24);
        final name =
            String.fromCharCodes(idBytes.where((b) => b != 0)).trim();
        if (name.isNotEmpty && value.isFinite) {
          parms[name] = value;
        }
        break;
      case 30: // ATTITUDE
        if (p.length < 28) return;
        final bootMs = bd.getUint32(0, Endian.little);
        final roll = bd.getFloat32(4, Endian.little) * 180 / math.pi;
        final pitch = bd.getFloat32(8, Endian.little) * 180 / math.pi;
        final yaw = bd.getFloat32(12, Endian.little) * 180 / math.pi;
        final rs = bd.getFloat32(16, Endian.little) * 180 / math.pi;
        final ps = bd.getFloat32(20, Endian.little) * 180 / math.pi;
        final ys = bd.getFloat32(24, Endian.little) * 180 / math.pi;
        final tUs = wallUs > 0 ? wallUs : bootMs * 1000;
        attRows.add(_AttNavRow(
          timeUs: tUs,
          roll: roll,
          pitch: pitch,
          yaw: yaw,
        ));
        final des = lastDesRates();
        final haveDes = des.$4 >= 0 && (bootMs - des.$4).abs() <= 250;
        if (haveDes) {
          rates.add(ArdupilotRateSample(
            timeUs: tUs,
            roll: rs,
            pitch: ps,
            yaw: ys,
            desRoll: des.$1,
            desPitch: des.$2,
            desYaw: des.$3,
          ));
        }
        break;
      case 83: // ATTITUDE_TARGET
        if (p.length < 37) return;
        final bootMs = bd.getUint32(0, Endian.little);
        lastDes(
          bd.getFloat32(21, Endian.little) * 180 / math.pi,
          bd.getFloat32(25, Endian.little) * 180 / math.pi,
          bd.getFloat32(29, Endian.little) * 180 / math.pi,
          bootMs,
        );
        break;
      case 0: // HEARTBEAT
        if (p.length < 9) return;
        onHeartbeat(
          p[0],
          p[1],
          bd.getUint32(3, Endian.little),
        );
        break;
      case 241: // VIBRATION
        if (p.length < 32) return;
        fc?.onVibe({
          'VibeX': bd.getFloat32(8, Endian.little),
          'VibeY': bd.getFloat32(12, Endian.little),
          'VibeZ': bd.getFloat32(16, Endian.little),
        });
        break;
      case 62: // NAV_CONTROLLER_OUTPUT
        if (p.length < 26) return;
        final tUs = wallUs > 0 ? wallUs : 0;
        ctunRows.add(_CtunNavRow(
          timeUs: tUs,
          navR: bd.getFloat32(0, Endian.little),
          navP: bd.getFloat32(4, Endian.little),
        ));
        fc?.onCtun({
          'NavRoll': bd.getFloat32(0, Endian.little),
          'NavPitch': bd.getFloat32(4, Endian.little),
          'Alt': bd.getInt16(8, Endian.little).toDouble(),
          'Aspd': bd.getInt16(10, Endian.little).toDouble(),
        });
        break;
      case 74: // VFR_HUD
        if (p.length < 20) return;
        fc?.onCtun({
          'Aspd': bd.getFloat32(0, Endian.little),
          'Alt': bd.getFloat32(12, Endian.little),
          'Thr': bd.getUint16(10, Endian.little).toDouble(),
        });
        break;
      case 253: // STATUSTEXT
        if (p.length < 2) return;
        final text = String.fromCharCodes(
          p.sublist(1).take(50).where((b) => b != 0),
        ).trim();
        onStatus(text);
        break;
    }
  }

  static Future<ArdupilotPidExtractResult> _extractFromDataFlashFile(
    File file, {
    int? maxScanMessages,
    bool collectFlightContext = false,
  }) async {
    final parms = <String, double>{};
    final rates = <ArdupilotRateSample>[];
    final attRows = <_AttNavRow>[];
    final ctunRows = <_CtunNavRow>[];
    final fc = collectFlightContext ? _FlightContextAgg() : null;
    var truncated = false;
    var n = 0;

    await DataFlashParser.forEachParsedEntry(
      file,
      onParsed: (e) {
        n++;
        if (maxScanMessages != null && n > maxScanMessages) {
          truncated = true;
          return;
        }
        switch (e.messageType.toUpperCase()) {
          case 'PARM':
            _applyParm(parms, e.data);
            break;
          case 'RATE':
            final s = _parseRate(e);
            if (s != null) {
              rates.add(s);
            }
            break;
          case 'ATT':
            final a = _parseAttNavRow(e);
            if (a != null) attRows.add(a);
            break;
          case 'MODE':
            fc?.onMode(e.data);
            break;
          case 'VIBE':
            fc?.onVibe(e.data);
            break;
          case 'CTUN':
            fc?.onCtun(e.data);
            final c = _parseCtunNavRow(e);
            if (c != null) ctunRows.add(c);
            break;
          default:
            break;
        }
      },
    );

    var useRates = rates;
    var fromAttProxy = false;
    if (useRates.length < 10) {
      final alt = _synthesizeRatesFromAttCtun(attRows, ctunRows);
      if (alt.length >= 10) {
        useRates = alt;
        fromAttProxy = true;
      }
    }

    return _buildResult(
      parms,
      useRates,
      truncated,
      truncatedAtMessageCap: maxScanMessages,
      flightContextSummary: fc?.toJson(),
      rateFromAttProxy: fromAttProxy,
    );
  }

  /// 从已解析的 [entries] 抽取（测试或回放路径）；[maxEntries] 非空时只读前 N 条。
  static ArdupilotPidExtractResult extractFromEntries(
    List<DataFlashEntry> entries, {
    int? maxEntries,
    bool collectFlightContext = false,
  }) {
    final parms = <String, double>{};
    final rates = <ArdupilotRateSample>[];
    final attRows = <_AttNavRow>[];
    final ctunRows = <_CtunNavRow>[];
    final fc = collectFlightContext ? _FlightContextAgg() : null;
    var truncated = false;
    var n = 0;
    for (final e in entries) {
      n++;
      if (maxEntries != null && n > maxEntries) {
        truncated = true;
        break;
      }
      switch (e.messageType.toUpperCase()) {
        case 'PARM':
          _applyParm(parms, e.data);
          break;
        case 'RATE':
          final s = _parseRate(e);
          if (s != null) {
            rates.add(s);
          }
          break;
        case 'ATT':
          final a = _parseAttNavRow(e);
          if (a != null) attRows.add(a);
          break;
        case 'MODE':
          fc?.onMode(e.data);
          break;
        case 'VIBE':
          fc?.onVibe(e.data);
          break;
        case 'CTUN':
          fc?.onCtun(e.data);
          final c = _parseCtunNavRow(e);
          if (c != null) ctunRows.add(c);
          break;
        default:
          break;
      }
    }
    var useRates = rates;
    var fromAttProxy = false;
    if (maxEntries == null && useRates.length < 10) {
      final alt = _synthesizeRatesFromAttCtun(attRows, ctunRows);
      if (alt.length >= 10) {
        useRates = alt;
        fromAttProxy = true;
      }
    }
    return _buildResult(
      parms,
      useRates,
      truncated,
      truncatedAtMessageCap: maxEntries,
      flightContextSummary: fc?.toJson(),
      rateFromAttProxy: fromAttProxy,
    );
  }

  static ArdupilotPidExtractResult _buildResult(
    Map<String, double> parms,
    List<ArdupilotRateSample> rates,
    bool truncated, {
    int? truncatedAtMessageCap,
    Map<String, dynamic>? flightContextSummary,
    bool rateFromAttProxy = false,
    bool sourceIsTlog = false,
    int heartbeatMavType = 0,
  }) {
    var isQuadplaneDualRatePid = inferQuadplaneDualRatePid(parms);
    var isCopter = _inferIsCopter(parms, isQuadplaneDualRatePid);
    if (!isQuadplaneDualRatePid &&
        !_hasPidTuningKeysForQArat(parms) &&
        !_hasPidTuningKeysForPlaneRate(parms) &&
        !_hasAtcRateKeys(parms) &&
        heartbeatMavType > 0) {
      isCopter = _mavTypeIsCopter(heartbeatMavType);
      if (_mavTypeIsVtol(heartbeatMavType)) {
        isCopter = false;
      }
    }
    final warnings = <String>[];
    if (truncated && truncatedAtMessageCap != null) {
      warnings.add(
        '${AppText.ui('日志消息过多，已截断至前 ')}${truncatedAtMessageCap}${AppText.ui(' 条，PARM/RATE 可能不完整。')}',
      );
    }
    if (rates.isEmpty) {
      warnings.add(
        sourceIsTlog
            ? AppText.ui('未从 tlog 解析到 ATTITUDE 角速率：请确认日志含 ATTITUDE（必要时含 ATTITUDE_TARGET / PARAM_VALUE）。')
            : AppText.ui('未解析到 RATE 消息：请确认 .bin 为 ArduPilot DataFlash，且飞控已记录 RATE（多旋翼常见；固定翼纯平飞模式可能无 RATE）。请在参数中检查 LOG_BITMASK / 日志选项。'),
      );
    } else if (rateFromAttProxy) {
      warnings.add(
        AppText.ui('未记录到足够 RATE：已用 ATT 姿态角与 CTUN 导航角（如有）做数值微分，得到近似角速率曲线。其与飞控内 RATE 日志项不等价，仅作无 RATE 时的趋势参考，勿与角速率环调参直接等同。'),
      );
      if (rates.length < 200) {
        warnings.add('${AppText.ui('ATT 近似角速率采样 ')}${rates.length}${AppText.ui(' 条，可信度有限。')}');
      }
    } else if (rates.length < 200) {
      warnings.add('${AppText.ui('RATE 采样过少（')}${rates.length}${AppText.ui('），分析可信度低。')}');
    }
    if (parms.isEmpty) {
      warnings.add(
        sourceIsTlog
            ? AppText.ui('tlog 中未解析到 PARAM_VALUE。地面站若未拉过参，将无法给出数值建议；图表仍可参考姿态跟踪。')
            : AppText.ui('未解析到 PARM，无法关联当前 PID 参数名。'),
      );
    }
    if (isQuadplaneDualRatePid &&
        (!_hasPidTuningKeysForQArat(parms) ||
            !_hasPidTuningKeysForPlaneRate(parms))) {
      warnings.add(
        AppText.ui('检测到垂起固定翼相关参数，但日志中固定翼角速率环（RLL_RATE_/PTCH_RATE_*）与 Q 模式（Q_A_RAT_*）未同时齐全，参数表可能一侧为空。'),
      );
    }
    return ArdupilotPidExtractResult(
      parms: parms,
      rateSamples: rates,
      isCopter: isCopter,
      isQuadplaneDualRatePid: isQuadplaneDualRatePid,
      warnings: warnings,
      flightContextSummary: flightContextSummary,
      rateFromAttProxy: rateFromAttProxy,
    );
  }

  static void _applyParm(Map<String, double> parms, Map<String, dynamic> data) {
    final name = (data['Name'] ?? data['name'])?.toString();
    if (name == null || name.isEmpty) return;
    final v = data['Value'] ?? data['value'] ?? data['Val'];
    final d = _toDouble(v);
    if (d != null) {
      parms[name] = d;
    }
  }

  static ArdupilotRateSample? _parseRate(DataFlashEntry e) {
    final d = e.data;
    final t = _timeUs(e);
    // ArduPilot 官方 RATE 字段为 RDes/PDes/YDes 与 R/P/Y（deg/s），部分固件或脚本曾用 DR/DP/DY
    final r = _pickNum(d, const ['R', 'Roll', 'RollRate', 'RollRt']);
    final p = _pickNum(d, const ['P', 'Pitch', 'PitchRate', 'PitchRt']);
    final y = _pickNum(d, const ['Y', 'Yaw', 'YawRate', 'YawRt']);
    final dr =
        _pickNum(d, const ['RDes', 'DR', 'DesR', 'RD', 'DRO', 'RollDes']);
    final dp =
        _pickNum(d, const ['PDes', 'DP', 'DesP', 'PD', 'DPO', 'PitchDes']);
    final dy = _pickNum(d, const ['YDes', 'DY', 'DesY', 'YD', 'DYO', 'YawDes']);
    if (r == null && p == null && y == null) return null;
    return ArdupilotRateSample(
      timeUs: t,
      roll: r ?? 0,
      pitch: p ?? 0,
      yaw: y ?? 0,
      desRoll: dr ?? 0,
      desPitch: dp ?? 0,
      desYaw: dy ?? 0,
    );
  }

  static int _timeUs(DataFlashEntry e) {
    final d = e.data;
    final tu = d['TimeUS'];
    if (tu is int) return tu;
    if (tu is num) return tu.toInt();
    final tm = d['TimeMS'];
    if (tm is int) return tm * 1000;
    if (tm is num) return (tm * 1000).toInt();
    return e.timestamp;
  }

  static double? _pickNum(Map<String, dynamic> d, List<String> keys) {
    for (final k in keys) {
      if (d.containsKey(k)) {
        return _toDouble(d[k]);
      }
    }
    return null;
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  /// 日志 PARM 中同时存在固定翼角速率环与 Q 模式 `Q_A_RAT_*` 时视为垂起固定翼（QuadPlane）双套 PID。
  static bool inferQuadplaneDualRatePid(Map<String, double> parms) {
    var hasQ = false;
    var hasFw = false;
    for (final k in parms.keys) {
      if (k.startsWith('Q_A_RAT_RLL_') ||
          k.startsWith('Q_A_RAT_PIT_') ||
          k.startsWith('Q_A_RAT_YAW_')) {
        hasQ = true;
        break;
      }
    }
    for (final k in parms.keys) {
      if (k.startsWith('RLL_RATE_') ||
          k.startsWith('PTCH_RATE_') ||
          k.startsWith('YAW_RATE_')) {
        hasFw = true;
        break;
      }
    }
    return hasQ && hasFw;
  }

  static bool _isRateTuningKey(String k) {
    return k.endsWith('_P') ||
        k.endsWith('_I') ||
        k.endsWith('_D') ||
        k.endsWith('_FF') ||
        k.endsWith('_IMAX');
  }

  static bool _hasAtcRateKeys(Map<String, double> parms) {
    for (final k in parms.keys) {
      if (k.startsWith('ATC_RAT_')) return true;
    }
    return false;
  }

  static bool _mavTypeIsCopter(int t) =>
      t == 2 || t == 3 || t == 4 || t == 13 || t == 14 || t == 15;

  static bool _mavTypeIsVtol(int t) => t >= 19 && t <= 23;

  static bool _hasPidTuningKeysForQArat(Map<String, double> parms) {
    for (final k in parms.keys) {
      if ((k.startsWith('Q_A_RAT_RLL_') ||
              k.startsWith('Q_A_RAT_PIT_') ||
              k.startsWith('Q_A_RAT_YAW_')) &&
          _isRateTuningKey(k)) {
        return true;
      }
    }
    return false;
  }

  static bool _hasPidTuningKeysForPlaneRate(Map<String, double> parms) {
    for (final k in parms.keys) {
      if ((k.startsWith('RLL_RATE_') ||
              k.startsWith('PTCH_RATE_') ||
              k.startsWith('YAW_RATE_')) &&
          (k.endsWith('_P') ||
              k.endsWith('_I') ||
              k.endsWith('_D') ||
              k.endsWith('_FF'))) {
        return true;
      }
    }
    return false;
  }

  static bool _inferIsCopter(
      Map<String, double> parms, bool isQuadplaneDualRatePid) {
    if (isQuadplaneDualRatePid) {
      return false;
    }
    for (final k in parms.keys) {
      if (k.startsWith('ATC_RAT_')) return true;
    }
    for (final k in parms.keys) {
      if (k.startsWith('RLL_RATE_') ||
          k.startsWith('PTCH_RATE_') ||
          k.startsWith('YAW_RATE_')) {
        return false;
      }
    }
    return true;
  }

  /// 部分日志以 centi-deg 存角；粗判归一化到度。
  static double _normAngleDeg(double x) {
    if (x.abs() > 360) return x / 100.0;
    return x;
  }

  static double _unwrapDiffDeg(double a2, double a1) {
    var d = a2 - a1;
    while (d > 180.0) {
      d -= 360.0;
    }
    while (d < -180.0) {
      d += 360.0;
    }
    return d;
  }

  static _AttNavRow? _parseAttNavRow(DataFlashEntry e) {
    final d = e.data;
    final roll = _pickNum(d, const ['Roll', 'roll']);
    final pitch = _pickNum(d, const ['Pitch', 'pitch']);
    final yaw = _pickNum(d, const ['Yaw', 'yaw']);
    if (roll == null && pitch == null && yaw == null) return null;
    final desR = _pickNum(d, const ['DesRoll', 'DesR', 'DRoll', 'DR']);
    final desP = _pickNum(d, const ['DesPitch', 'DesP', 'DPitch', 'DP']);
    final desY = _pickNum(d, const ['DesYaw', 'DesY', 'DYaw', 'DY']);
    return _AttNavRow(
      timeUs: _timeUs(e),
      roll: _normAngleDeg(roll ?? 0),
      pitch: _normAngleDeg(pitch ?? 0),
      yaw: _normAngleDeg(yaw ?? 0),
      desRoll: desR != null ? _normAngleDeg(desR) : null,
      desPitch: desP != null ? _normAngleDeg(desP) : null,
      desYaw: desY != null ? _normAngleDeg(desY) : null,
    );
  }

  static _CtunNavRow? _parseCtunNavRow(DataFlashEntry e) {
    final d = e.data;
    final navR = _pickNum(d, const ['NavRoll', 'NavR', 'NR']);
    final navP = _pickNum(d, const ['NavPitch', 'NavP', 'NP']);
    if (navR == null && navP == null) return null;
    return _CtunNavRow(
      timeUs: _timeUs(e),
      navR: navR != null ? _normAngleDeg(navR) : null,
      navP: navP != null ? _normAngleDeg(navP) : null,
    );
  }

  /// 将 CTUN 导航角对齐到每条 ATT（最近邻），再对姿态角做中心差分得到近似角速率（deg/s）。
  static List<ArdupilotRateSample> _synthesizeRatesFromAttCtun(
    List<_AttNavRow> attIn,
    List<_CtunNavRow> ctunIn,
  ) {
    if (attIn.length < 12) return [];
    final att = List<_AttNavRow>.from(attIn)
      ..sort((a, b) => a.timeUs.compareTo(b.timeUs));
    final ctun = List<_CtunNavRow>.from(ctunIn)
      ..sort((a, b) => a.timeUs.compareTo(b.timeUs));

    var cj = 0;
    ({double cmdR, double cmdP, double cmdY}) cmdFor(int tUs, _AttNavRow a) {
      double? nr;
      double? np;
      if (ctun.isNotEmpty) {
        while (cj + 1 < ctun.length && ctun[cj + 1].timeUs <= tUs) {
          cj++;
        }
        var b = cj.clamp(0, ctun.length - 1);
        if (cj > 0 &&
            (ctun[cj - 1].timeUs - tUs).abs() < (ctun[cj].timeUs - tUs).abs()) {
          b = cj - 1;
        }
        if (cj + 1 < ctun.length &&
            (ctun[cj + 1].timeUs - tUs).abs() < (ctun[b].timeUs - tUs).abs()) {
          b = cj + 1;
        }
        nr = ctun[b].navR;
        np = ctun[b].navP;
      }
      final cmdR = a.desRoll ?? nr ?? a.roll;
      final cmdP = a.desPitch ?? np ?? a.pitch;
      final cmdY = a.desYaw ?? a.yaw;
      return (cmdR: cmdR, cmdP: cmdP, cmdY: cmdY);
    }

    final cmdRR = <double>[];
    final cmdPP = <double>[];
    final cmdYY = <double>[];
    for (var i = 0; i < att.length; i++) {
      final c = cmdFor(att[i].timeUs, att[i]);
      cmdRR.add(c.cmdR);
      cmdPP.add(c.cmdP);
      cmdYY.add(c.cmdY);
    }

    final out = <ArdupilotRateSample>[];
    for (var i = 1; i < att.length - 1; i++) {
      final t0 = att[i - 1].timeUs;
      final t1 = att[i + 1].timeUs;
      final dt = (t1 - t0) / 1e6;
      if (dt < 0.002 || dt > 1.2) continue;

      final ar = _unwrapDiffDeg(att[i + 1].roll, att[i - 1].roll) / dt;
      final ap = _unwrapDiffDeg(att[i + 1].pitch, att[i - 1].pitch) / dt;
      final ay = _unwrapDiffDeg(att[i + 1].yaw, att[i - 1].yaw) / dt;

      final dr = _unwrapDiffDeg(cmdRR[i + 1], cmdRR[i - 1]) / dt;
      final dp = _unwrapDiffDeg(cmdPP[i + 1], cmdPP[i - 1]) / dt;
      final dy = _unwrapDiffDeg(cmdYY[i + 1], cmdYY[i - 1]) / dt;

      out.add(
        ArdupilotRateSample(
          timeUs: att[i].timeUs,
          roll: ar,
          pitch: ap,
          yaw: ay,
          desRoll: dr,
          desPitch: dp,
          desYaw: dy,
        ),
      );
    }
    return out;
  }
}

class _AttNavRow {
  _AttNavRow({
    required this.timeUs,
    required this.roll,
    required this.pitch,
    required this.yaw,
    this.desRoll,
    this.desPitch,
    this.desYaw,
  });
  final int timeUs;
  final double roll;
  final double pitch;
  final double yaw;
  final double? desRoll;
  final double? desPitch;
  final double? desYaw;
}

class _CtunNavRow {
  _CtunNavRow({required this.timeUs, this.navR, this.navP});
  final int timeUs;
  final double? navR;
  final double? navP;
}

/// MODE / VIBE / CTUN 单次扫描聚合（供 AI flight_context，非全量日志）。
class _FlightContextAgg {
  final Map<String, int> _modeCounts = {};
  double _vibeMaxX = 0, _vibeMaxY = 0, _vibeMaxZ = 0;
  int _vibeSamples = 0;

  int _ctunRows = 0;
  int _thrN = 0;
  double _thrSum = 0,
      _thrMin = double.infinity,
      _thrMax = double.negativeInfinity;
  int _altN = 0;
  double _altSum = 0,
      _altMin = double.infinity,
      _altMax = double.negativeInfinity;
  double _aspdSum = 0;
  int _aspdN = 0;

  void onMode(Map<String, dynamic> d) {
    final mn = d['ModeNum'] ?? d['Mode'] ?? d['Mod'];
    int? code;
    if (mn is int) {
      code = mn;
    } else if (mn is num) {
      code = mn.toInt();
    } else if (mn is String) {
      code = int.tryParse(mn);
    }
    if (code == null) return;
    final k = code.toString();
    _modeCounts[k] = (_modeCounts[k] ?? 0) + 1;
  }

  void onVibe(Map<String, dynamic> d) {
    final vx = _num(d['VibeX'] ?? d['VIBEX'] ?? d['Clip0']);
    final vy = _num(d['VibeY'] ?? d['VIBEY'] ?? d['Clip1']);
    final vz = _num(d['VibeZ'] ?? d['VIBEZ'] ?? d['Clip2']);
    if (vx == null && vy == null && vz == null) return;
    _vibeSamples++;
    if (vx != null) {
      final a = vx.abs();
      if (a > _vibeMaxX) _vibeMaxX = a;
    }
    if (vy != null) {
      final a = vy.abs();
      if (a > _vibeMaxY) _vibeMaxY = a;
    }
    if (vz != null) {
      final a = vz.abs();
      if (a > _vibeMaxZ) _vibeMaxZ = a;
    }
  }

  void onCtun(Map<String, dynamic> d) {
    _ctunRows++;
    final thr = _num(d['ThO'] ?? d['ThrOut'] ?? d['Thr'] ?? d['CRt']);
    if (thr != null) {
      _thrN++;
      _thrSum += thr;
      if (thr < _thrMin) _thrMin = thr;
      if (thr > _thrMax) _thrMax = thr;
    }
    final alt = _num(d['Alt'] ?? d['DAlt'] ?? d['SAlt']);
    if (alt != null) {
      _altN++;
      _altSum += alt;
      if (alt < _altMin) _altMin = alt;
      if (alt > _altMax) _altMax = alt;
    }
    final aspd = _num(d['Aspd'] ?? d['As'] ?? d['SAs']);
    if (aspd != null) {
      _aspdSum += aspd;
      _aspdN++;
    }
  }

  Map<String, dynamic> toJson() {
    final modeTotal = _modeCounts.values.fold<int>(0, (a, b) => a + b);
    return <String, dynamic>{
      'mode_counts': Map<String, int>.from(_modeCounts),
      'mode_total_messages': modeTotal,
      'vibe': <String, dynamic>{
        'sample_count': _vibeSamples,
        'max_abs': <String, double>{
          'x': _vibeMaxX,
          'y': _vibeMaxY,
          'z': _vibeMaxZ,
        },
      },
      'ctun': <String, dynamic>{
        'message_rows': _ctunRows,
        'thr_samples': _thrN,
        if (_thrN > 0) ...<String, dynamic>{
          'thr_mean': _thrSum / _thrN,
          'thr_min': _thrMin,
          'thr_max': _thrMax,
        },
        'alt_samples': _altN,
        if (_altN > 0) ...<String, dynamic>{
          'alt_mean_m': _altSum / _altN,
          'alt_min_m': _altMin.isFinite ? _altMin : null,
          'alt_max_m': _altMax.isFinite ? _altMax : null,
        },
        'aspd_samples': _aspdN,
        if (_aspdN > 0) 'aspd_mean': _aspdSum / _aspdN,
      },
    };
  }

  static double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }
}

class ArdupilotPidExtractResult {
  ArdupilotPidExtractResult({
    required this.parms,
    required this.rateSamples,
    required this.isCopter,
    this.isQuadplaneDualRatePid = false,
    required this.warnings,
    this.flightContextSummary,
    this.rateFromAttProxy = false,
  });

  final Map<String, double> parms;
  final List<ArdupilotRateSample> rateSamples;
  final bool isCopter;
  final bool isQuadplaneDualRatePid;
  final List<String> warnings;

  /// 由 MODE/VIBE/CTUN 聚合；仅当提取时 `collectFlightContext` 为 true 时有值。
  final Map<String, dynamic>? flightContextSummary;

  /// 为真表示 [rateSamples] 由 ATT/CTUN 数值微分近似，而非原始 RATE 消息。
  final bool rateFromAttProxy;
}
