import 'dart:convert';

/// 单轴输入：比例、指数曲线强度、死区（0~0.4）。
class ElrsAxisInput {
  const ElrsAxisInput({
    this.ratio = 1.0,
    this.expo = 0.0,
    this.deadzone = 0.05,
  });

  final double ratio;
  final double expo;
  final double deadzone;

  static ElrsAxisInput fromJson(Map<String, dynamic>? j) {
    if (j == null) return const ElrsAxisInput();
    return ElrsAxisInput(
      ratio: (j['ratio'] as num?)?.toDouble() ?? 1.0,
      expo: (j['expo'] as num?)?.toDouble() ?? 0.0,
      deadzone: (j['deadzone'] as num?)?.toDouble() ?? 0.05,
    );
  }

  Map<String, dynamic> toJson() => {
        'ratio': ratio,
        'expo': expo,
        'deadzone': deadzone,
      };
}

class ElrsChannelInputConfigV1 {
  const ElrsChannelInputConfigV1({
    this.roll = const ElrsAxisInput(),
    this.pitch = const ElrsAxisInput(),
    this.yaw = const ElrsAxisInput(),
    this.throttle = const ElrsAxisInput(),
    this.arm = const ElrsAxisInput(),
  });

  final ElrsAxisInput roll;
  final ElrsAxisInput pitch;
  final ElrsAxisInput yaw;
  final ElrsAxisInput throttle;
  final ElrsAxisInput arm;

  static ElrsChannelInputConfigV1 fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return const ElrsChannelInputConfigV1();
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return ElrsChannelInputConfigV1(
        roll: ElrsAxisInput.fromJson(m['roll'] as Map<String, dynamic>?),
        pitch: ElrsAxisInput.fromJson(m['pitch'] as Map<String, dynamic>?),
        yaw: ElrsAxisInput.fromJson(m['yaw'] as Map<String, dynamic>?),
        throttle:
            ElrsAxisInput.fromJson(m['throttle'] as Map<String, dynamic>?),
        arm: ElrsAxisInput.fromJson(m['arm'] as Map<String, dynamic>?),
      );
    } catch (_) {
      return const ElrsChannelInputConfigV1();
    }
  }

  String toJsonString() => jsonEncode({
        'roll': roll.toJson(),
        'pitch': pitch.toJson(),
        'yaw': yaw.toJson(),
        'throttle': throttle.toJson(),
        'arm': arm.toJson(),
      });
}

/// 混合源：逻辑轴名称 + 权重（-200~200%，存为 double）。
class ElrsMixSource {
  const ElrsMixSource({required this.sourceId, this.weight = 100});

  final String sourceId;
  final double weight;

  Map<String, dynamic> toJson() => {'sourceId': sourceId, 'weight': weight};

  static ElrsMixSource fromJson(Map<String, dynamic> j) => ElrsMixSource(
        sourceId: j['sourceId'] as String? ?? 'roll',
        weight: (j['weight'] as num?)?.toDouble() ?? 100,
      );
}

class ElrsChannelMixConfigV1 {
  ElrsChannelMixConfigV1({Map<int, List<ElrsMixSource>>? perChannel})
      : perChannel = perChannel ?? _defaults();

  final Map<int, List<ElrsMixSource>> perChannel;

  static Map<int, List<ElrsMixSource>> _defaults() => {
        0: [const ElrsMixSource(sourceId: 'roll', weight: 100)],
        1: [const ElrsMixSource(sourceId: 'pitch', weight: 100)],
        2: [const ElrsMixSource(sourceId: 'throttle', weight: 100)],
        3: [const ElrsMixSource(sourceId: 'yaw', weight: 100)],
      };

  static ElrsChannelMixConfigV1 fromJsonString(String? raw) {
    final def = _defaults();
    if (raw == null || raw.isEmpty)
      return ElrsChannelMixConfigV1(perChannel: def);
    try {
      final root = jsonDecode(raw) as Map<String, dynamic>;
      final m = Map<int, List<ElrsMixSource>>.from(def);
      final channels = root['channels'] as Map<String, dynamic>? ?? {};
      for (final e in channels.entries) {
        final idx = int.tryParse(e.key);
        if (idx == null || idx < 0 || idx > 3) continue;
        final list = (e.value as List<dynamic>?)
                ?.map((x) =>
                    ElrsMixSource.fromJson(Map<String, dynamic>.from(x as Map)))
                .toList() ??
            [];
        if (list.isNotEmpty) m[idx] = list;
      }
      return ElrsChannelMixConfigV1(perChannel: m);
    } catch (_) {
      return ElrsChannelMixConfigV1(perChannel: def);
    }
  }

  String toJsonString() {
    final channels = <String, dynamic>{};
    perChannel.forEach((k, v) {
      channels['$k'] = v.map((s) => s.toJson()).toList();
    });
    return jsonEncode({'channels': channels});
  }
}

/// 每路 CRSF 输出端点（脉宽）与反向。
class ElrsChannelOutputRow {
  const ElrsChannelOutputRow({
    this.minUs = 172,
    this.maxUs = 1811,
    this.reverse = false,
  });

  final int minUs;
  final int maxUs;
  final bool reverse;

  Map<String, dynamic> toJson() => {
        'minUs': minUs,
        'maxUs': maxUs,
        'reverse': reverse,
      };

  static ElrsChannelOutputRow fromJson(Map<String, dynamic>? j) {
    if (j == null) return const ElrsChannelOutputRow();
    return ElrsChannelOutputRow(
      minUs: (j['minUs'] as num?)?.round() ?? 172,
      maxUs: (j['maxUs'] as num?)?.round() ?? 1811,
      reverse: j['reverse'] as bool? ?? false,
    );
  }
}

class ElrsChannelOutputConfigV1 {
  ElrsChannelOutputConfigV1({Map<int, ElrsChannelOutputRow>? rows})
      : rows = rows ??
            {
              for (var i = 0; i < 4; i++) i: const ElrsChannelOutputRow(),
            };

  final Map<int, ElrsChannelOutputRow> rows;

  static ElrsChannelOutputConfigV1 fromJsonString(String? raw) {
    final def = {for (var i = 0; i < 4; i++) i: const ElrsChannelOutputRow()};
    if (raw == null || raw.isEmpty) return ElrsChannelOutputConfigV1(rows: def);
    try {
      final root = jsonDecode(raw) as Map<String, dynamic>;
      final m = Map<int, ElrsChannelOutputRow>.from(def);
      final map = root['rows'] as Map<String, dynamic>? ?? {};
      for (final e in map.entries) {
        final idx = int.tryParse(e.key);
        if (idx == null || idx < 0 || idx > 3) continue;
        m[idx] = ElrsChannelOutputRow.fromJson(
            Map<String, dynamic>.from(e.value as Map));
      }
      return ElrsChannelOutputConfigV1(rows: m);
    } catch (_) {
      return ElrsChannelOutputConfigV1(rows: def);
    }
  }

  String toJsonString() {
    final r = <String, dynamic>{};
    rows.forEach((k, v) => r['$k'] = v.toJson());
    return jsonEncode({'rows': r});
  }
}

/// 摇杆微调（叠加在归一化摇杆量上，约 ±0.15）。
class ElrsStickTrimV1 {
  const ElrsStickTrimV1({
    this.leftX = 0,
    this.leftY = 0,
    this.rightX = 0,
    this.rightY = 0,
  });

  final double leftX;
  final double leftY;
  final double rightX;
  final double rightY;

  static ElrsStickTrimV1 fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return const ElrsStickTrimV1();
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return ElrsStickTrimV1(
        leftX: (m['leftX'] as num?)?.toDouble() ?? 0,
        leftY: (m['leftY'] as num?)?.toDouble() ?? 0,
        rightX: (m['rightX'] as num?)?.toDouble() ?? 0,
        rightY: (m['rightY'] as num?)?.toDouble() ?? 0,
      );
    } catch (_) {
      return const ElrsStickTrimV1();
    }
  }

  String toJsonString() => jsonEncode({
        'leftX': leftX,
        'leftY': leftY,
        'rightX': rightX,
        'rightY': rightY,
      });
}

/// 聚合配置（从 [StorageService] 字符串键加载）。
class ElrsRcConfigBundle {
  ElrsRcConfigBundle({
    required this.input,
    required this.mix,
    required this.output,
    required this.trim,
  });

  final ElrsChannelInputConfigV1 input;
  final ElrsChannelMixConfigV1 mix;
  final ElrsChannelOutputConfigV1 output;
  final ElrsStickTrimV1 trim;

  static ElrsRcConfigBundle defaults() => ElrsRcConfigBundle(
        input: const ElrsChannelInputConfigV1(),
        mix: ElrsChannelMixConfigV1(),
        output: ElrsChannelOutputConfigV1(),
        trim: const ElrsStickTrimV1(),
      );

  static ElrsRcConfigBundle fromStorageStrings({
    required String? inputJson,
    required String? mixJson,
    required String? outputJson,
    required String? trimJson,
  }) {
    return ElrsRcConfigBundle(
      input: ElrsChannelInputConfigV1.fromJsonString(inputJson),
      mix: ElrsChannelMixConfigV1.fromJsonString(mixJson),
      output: ElrsChannelOutputConfigV1.fromJsonString(outputJson),
      trim: ElrsStickTrimV1.fromJsonString(trimJson),
    );
  }
}
