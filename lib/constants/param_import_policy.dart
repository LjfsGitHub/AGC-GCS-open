/// 参数导入过滤策略
///
/// 背景：`下载网络配置` 会把别人整份 `.param` 写进本机飞控，其中包含大量
/// **与个体硬件绑定的一次性数据**（罗盘/IMU 校准、遥控器行程、电池分压比、
/// 器件 ID 等）。跨机导入会造成：罗盘异常、等待 GPS 配置、校准卡死、
/// 遥控器"显示已校准却报需校准"、电压电流读数错误。
///
/// 本文件只做纯判断，不涉及任何 IO / MAVLink，便于单元测试。
///
/// 分类：
/// - [ParamImportClass.blocked]     个体校准与器件身份 —— 默认永不导入
/// - [ParamImportClass.conditional] 机型/硬件接线相关 —— 机型一致才导入
/// - [ParamImportClass.safe]        功能与调参 —— 总是导入
library;

import 'ardupilot_root_params.dart';

/// 参数导入档位
enum ParamImportMode {
  /// ① 机型与功能配置（默认，推荐）
  ///
  /// 导入：功能/调参 + 机型/舵机功能分配/串口分配/GPS 类型/遥控通道映射等"接线配置"。
  /// 拦截：个体校准值与器件身份（罗盘/IMU 校准、遥控与舵机行程、电池系数、空速系数）。
  ///
  /// 接线配置会**导入但单独提示**，因为客户导入配置的核心诉求正是复制这套接线分配。
  functional,

  /// ② 完整克隆（工程师）：全量写入，含校准，需二次确认
  fullClone,
}

/// 单个参数的分类结果
enum ParamImportClass { blocked, conditional, safe }

/// 分类详情（含分组名，便于 UI 统计展示）
class ParamImportDecision {
  final ParamImportClass cls;

  /// 分组中文名，如「罗盘校准」「遥控器行程」
  final String category;

  const ParamImportDecision(this.cls, this.category);

  static const safeDecision = ParamImportDecision(ParamImportClass.safe, '功能配置');
}

/// 被跳过的参数及原因
class SkippedParam {
  final String name;
  final double value;
  final String category;
  final String reason;

  const SkippedParam({
    required this.name,
    required this.value,
    required this.category,
    required this.reason,
  });

  @override
  String toString() => '$name=$value（$category：$reason）';
}

/// 会导入、但需要用户知晓"改了接线/机型"的参数
class HighRiskParam {
  final String name;
  final double value;
  final String category;

  const HighRiskParam({
    required this.name,
    required this.value,
    required this.category,
  });
}

/// 过滤结果
class ParamImportFilterResult {
  /// 最终允许写入的参数（已按原顺序）
  final Map<String, double> accepted;

  /// 被跳过的参数
  final List<SkippedParam> skipped;

  /// 会写入、但属于机型/接线配置的参数（需提示用户核对）
  final List<HighRiskParam> highRisk;

  /// 是否检测到机型不一致
  final bool frameMismatch;

  const ParamImportFilterResult({
    required this.accepted,
    required this.skipped,
    required this.highRisk,
    required this.frameMismatch,
  });

  int get acceptedCount => accepted.length;
  int get skippedCount => skipped.length;
  int get highRiskCount => highRisk.length;
  int get totalCount => acceptedCount + skippedCount;

  /// 接线/机型配置按分组统计
  Map<String, int> get highRiskByCategory {
    final map = <String, int>{};
    for (final h in highRisk) {
      map[h.category] = (map[h.category] ?? 0) + 1;
    }
    final entries = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in entries) e.key: e.value};
  }

  /// 按分组统计跳过数量，如 {'罗盘校准': 71, '遥控器行程': 80}
  Map<String, int> get skippedByCategory {
    final map = <String, int>{};
    for (final s in skipped) {
      map[s.category] = (map[s.category] ?? 0) + 1;
    }
    // 数量多的排前面，便于 UI 展示
    final entries = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in entries) e.key: e.value};
  }

  /// 是否存在必须提醒用户的项（有跳过 / 有机型或接线改写 / 机型不一致）
  bool get hasWarning =>
      skipped.isNotEmpty || highRisk.isNotEmpty || frameMismatch;
}

/// 参数导入过滤策略
class ParamImportPolicy {
  /// 判断「未知参数」所需的本机参数表最小规模。
  /// 低于此值说明参数尚未完整拉取（BLE 链路常见），
  /// 此时不剔除"本机没有"的参数，避免误伤。
  static const int minKnownParamsForUnknownCheck = 500;

  // ── 阻断级：个体校准 / 器件身份 ───────────────────────────────────

  /// COMPASS_ 中以这些开头的参数均为器件身份或个体校准值
  static const List<String> _compassBlockedPrefixes = [
    'COMPASS_DEV_ID',
    'COMPASS_PRIO',
    'COMPASS_TYPEMASK',
    'COMPASS_DISBLMSK',
    'COMPASS_ORIENT',
    'COMPASS_USE',
    'COMPASS_ENABLE',
    'COMPASS_CAL',
    'COMPASS_LEARN',
    'COMPASS_OPTIONS',
    'COMPASS_OFS',
    'COMPASS_DIA',
    'COMPASS_ODI',
    'COMPASS_MOT',
    'COMPASS_DEC',
  ];

  /// INS_ 中的个体校准与器件 ID（注意不要误伤 INS_ACCEL_FILTER 等滤波调参）
  static const List<String> _insBlockedPrefixes = [
    'INS_ACCOFFS',
    'INS_ACC2OFFS',
    'INS_ACC3OFFS',
    'INS_ACCSCAL',
    'INS_ACC2SCAL',
    'INS_ACC3SCAL',
    'INS_ACC_ID',
    'INS_ACC2_ID',
    'INS_ACC3_ID',
    'INS_GYROFFS',
    'INS_GYR2OFFS',
    'INS_GYR3OFFS',
    'INS_GYR_ID',
    'INS_GYR2_ID',
    'INS_GYR3_ID',
    'INS_ACCELCAL_',
    'INS_TCAL',
    'INS_STILL_',
  ];

  /// 遥控器行程校准：RC1_MIN / RC1_MAX / RC1_TRIM / RC1_REVERSED / RC1_DZ / RC1_EXPO
  static final RegExp _rcCalibration =
      RegExp(r'^RC(\d{1,2})_(MIN|MAX|TRIM|REVERSED|DZ|EXPO)$');

  /// 舵机机械行程：SERVO1_MIN / MAX / TRIM / REVERSED（不含 SERVOn_FUNCTION）
  static final RegExp _servoTravel =
      RegExp(r'^SERVO(\d{1,2})_(MIN|MAX|TRIM|REVERSED)$');

  /// 电池分压比与电流计标定
  static final RegExp _batteryCalibration =
      RegExp(r'^BATT\d*_(VOLT_MULT|AMP_PERVLT|AMP_OFFSET|VOLT_OFFSET)$');

  /// 空速计标定
  static final RegExp _airspeedCalibration =
      RegExp(r'^ARSPD\d*_(OFFSET|RATIO|TUBE_ORDER|PRIMARY)$');

  /// 气压计地面基准
  static final RegExp _baroCalibration =
      RegExp(r'^BARO\d*_(ALT_OFFSET|GND_PRESS)$');

  /// 测距仪标定
  static final RegExp _rangefinderCalibration =
      RegExp(r'^RNGFND\d*_(OFFSET|SCALING|GNDCLR)$');

  /// USB / 控制台口：改动可能导致再也连不上飞控
  static final RegExp _serialConsole = RegExp(r'^SERIAL0_(PROTOCOL|BAUD|BAUDRTE|OPTIONS)$');

  /// 系统身份：多机同场会冲突，或影响地面站配对
  static const List<String> _systemIdentityParams = [
    'SYSID_THISMAV',
    'SYSID_MYGCS',
    'FORMAT_VERSION',
  ];

  // ── 条件级：机型 / 硬件接线相关 ──────────────────────────────────

  static const List<String> _framePrefixes = [
    'FRAME_CLASS',
    'FRAME_TYPE',
    'FRAME_CONFIG',
    'Q_FRAME_CLASS',
    'Q_FRAME_TYPE',
  ];

  static final RegExp _gpsHardware = RegExp(
      r'^(GPS_TYPE\d*|GPS\d_TYPE|GPS_AUTO_CONFIG|GPS_GNSS_MODE\d*|GPS_PRIMARY|GPS_COM_PORT)$');

  /// GPS / IMU 安装位置偏移（与机体结构相关）
  static final RegExp _sensorPosition = RegExp(r'^(GPS\d*|INS)_POS\d*_[XYZ]$');

  /// 串口功能分配：把别人的接线表套到本机
  static final RegExp _serialAssignment =
      RegExp(r'^SERIAL\d+_(PROTOCOL|BAUD|BAUDRTE|OPTIONS)$');

  /// CAN 总线驱动与协议
  static final RegExp _canConfig =
      RegExp(r'^CAN_[PD]\d_(DRIVER|PROTOCOL|OPTIONS)$');

  static const List<String> _rcMapPrefixes = ['RC_MAP_', 'RCMAP_'];

  static final RegExp _servoFunction = RegExp(r'^SERVO(\d{1,2})_FUNCTION$');

  /// BLHeli / DShot 电调协议配置
  static const List<String> _escProtocolPrefixes = ['SERVO_BLH_', 'SERVO_DSHOT'];

  /// 与电池节数 / 机体配置相关的阈值
  static final RegExp _batteryThreshold =
      RegExp(r'^BATT\d*_(LOW_VOLT|CRT_VOLT|ARM_VOLT|CAPACITY)$');

  /// Q_ENABLE 决定是否启用 QuadPlane：机型不一致时导入会把固定翼变成 VTOL
  static const List<String> _hardwareSwitchParams = [
    'Q_ENABLE',
    'BATT_MONITOR',
    'BATT2_MONITOR',
    'ARSPD_TYPE',
    'ARSPD2_TYPE',
    'MOT_PWM_TYPE',
    'INS_ENABLE_MASK',
    'EK3_ENABLE',
    'RK4_ENABLE',
    'RC_PROTOCOLS',
    'RSSI_TYPE',
  ];

  /// 根参数里属于「硬件开关」的，机型不一致时不能先写后重启
  static const Set<String> hardwareRootParams = {
    'GPS_TYPE',
    'GPS1_TYPE',
    'GPS2_TYPE',
    'CAN_P1_DRIVER',
    'CAN_P2_DRIVER',
    'ARSPD_TYPE',
    'BATT_MONITOR',
  };

  // ── 对外 API ────────────────────────────────────────────────────

  /// 单参数分类
  static ParamImportDecision classify(String name) {
    // 1) 阻断级
    for (final p in _compassBlockedPrefixes) {
      if (name.startsWith(p)) {
        return const ParamImportDecision(ParamImportClass.blocked, '罗盘设置与校准');
      }
    }
    for (final p in _insBlockedPrefixes) {
      if (name.startsWith(p)) {
        return const ParamImportDecision(ParamImportClass.blocked, 'IMU 校准');
      }
    }
    if (_rcCalibration.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '遥控器行程校准');
    }
    if (_servoTravel.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '舵机机械行程');
    }
    if (_batteryCalibration.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '电池校准');
    }
    if (_airspeedCalibration.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '空速计校准');
    }
    if (_baroCalibration.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '气压计校准');
    }
    if (_rangefinderCalibration.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '测距仪校准');
    }
    if (name.startsWith('STAT_')) {
      return const ParamImportDecision(ParamImportClass.blocked, '飞行统计');
    }
    if (_systemIdentityParams.contains(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '系统身份与固件');
    }
    if (_serialConsole.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, 'USB 控制台端口');
    }
    // 传感器安装位置（GPS/IMU 相对机体的偏移）取决于机体结构与安装孔位，
    // 换一台飞机就不同，导入会让定位出现固定偏差。
    if (_sensorPosition.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '传感器安装位置');
    }
    // 电池阈值与电池节数/容量绑定，导入会让低压保护失效或误报。
    if (_batteryThreshold.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.blocked, '电池阈值');
    }
    // BLHeli / DShot 电调参数与具体电调、通道顺序绑定。
    for (final p in _escProtocolPrefixes) {
      if (name.startsWith(p)) {
        return const ParamImportDecision(ParamImportClass.blocked, '电调协议配置');
      }
    }

    // 2) 条件级
    if (_framePrefixes.contains(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, '机型参数');
    }
    if (_gpsHardware.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, 'GPS 硬件配置');
    }
    if (_serialAssignment.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, '串口功能分配');
    }
    if (_canConfig.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, 'CAN 总线配置');
    }
    for (final p in _rcMapPrefixes) {
      if (name.startsWith(p)) {
        return const ParamImportDecision(ParamImportClass.conditional, '遥控通道映射');
      }
    }
    if (_servoFunction.hasMatch(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, '舵机功能分配');
    }
    if (_hardwareSwitchParams.contains(name)) {
      return const ParamImportDecision(ParamImportClass.conditional, '硬件开关');
    }
    if (name.startsWith('EK3_SRC') || name == 'EK3_IMU_MASK') {
      return const ParamImportDecision(ParamImportClass.conditional, 'EKF 传感器源');
    }

    // 3) 安全级
    return ParamImportDecision.safeDecision;
  }

  /// 机型指纹。
  ///
  /// 不同固件表达"机型"的方式不同，不能只看 FRAME_CLASS：
  /// - Copter：`FRAME_CLASS` + `FRAME_TYPE`
  /// - Plane（VTOL）：`Q_ENABLE=1` 时的 `Q_FRAME_CLASS` + `Q_FRAME_TYPE`
  /// - Plane（固定翼）：不存在 FRAME_CLASS，用前 6 路舵机功能组合作为指纹
  ///
  /// 返回 null 表示无法判定。
  static String? frameFingerprint(Map<String, double> p) {
    final frameClass = p['FRAME_CLASS'];
    final frameType = p['FRAME_TYPE'];
    if (frameClass != null && frameType != null) {
      return 'C${frameClass.toInt()}_${frameType.toInt()}';
    }
    final qEnable = (p['Q_ENABLE'] ?? 0).toInt() == 1;
    if (qEnable && p.containsKey('Q_FRAME_CLASS')) {
      final qc = p['Q_FRAME_CLASS']!.toInt();
      final qt = (p['Q_FRAME_TYPE'] ?? 0).toInt();
      return 'V${qc}_$qt';
    }
    final parts = <String>[];
    for (var i = 1; i <= 6; i++) {
      final v = p['SERVO${i}_FUNCTION'];
      if (v != null) parts.add('${v.toInt()}');
    }
    return parts.isEmpty ? null : 'P${parts.join("-")}';
  }

  /// 机型是否一致（用 [frameFingerprint] 比较，兼容 Copter / Plane）。
  static bool isSameFrame(
    Map<String, double> incoming,
    Map<String, double> current,
  ) {
    final a = frameFingerprint(incoming);
    final b = frameFingerprint(current);
    if (a == null || b == null) return false;
    return a == b;
  }

  /// 过滤待导入参数。
  ///
  /// - [incoming]      配置文件解析出的参数
  /// - [currentParams] 本机飞控当前参数（用于机型比对与"本机是否存在"判断）
  /// - [mode]          导入档位
  /// - [forceSameFrame] 用户已确认"同型号"，跳过机型比对（档位 ② 用）
  static ParamImportFilterResult filter({
    required Map<String, double> incoming,
    required Map<String, double> currentParams,
    ParamImportMode mode = ParamImportMode.functional,
    bool forceSameFrame = false,
  }) {
    final accepted = <String, double>{};
    final skipped = <SkippedParam>[];
    final highRisk = <HighRiskParam>[];

    final frameMismatch = !forceSameFrame &&
        currentParams.isNotEmpty &&
        !isSameFrame(incoming, currentParams);

    final checkUnknown = currentParams.length >= minKnownParamsForUnknownCheck;

    // 本次导入若会改写根参数（如 Q_ENABLE 0→1 打开垂起），其子参数在重启前
    // 的本机参数表里尚不存在，不能当"固件不支持"剔除，需放行到二次导入。
    final pendingChildren = checkUnknown
        ? pendingChildPrefixes(
            incoming: incoming, currentParams: currentParams)
        : const <String>{};

    for (final entry in incoming.entries) {
      final name = entry.key;
      final value = entry.value;

      // 档位③：全量写入，仅保留"本机不存在"的剔除
      if (mode == ParamImportMode.fullClone) {
        if (checkUnknown &&
            !currentParams.containsKey(name) &&
            !matchesPendingChild(name, pendingChildren)) {
          skipped.add(SkippedParam(
            name: name,
            value: value,
            category: '本机无此参数',
            reason: '当前固件不支持',
          ));
          continue;
        }
        accepted[name] = value;
        continue;
      }

      final decision = classify(name);

      if (decision.cls == ParamImportClass.blocked) {
        skipped.add(SkippedParam(
          name: name,
          value: value,
          category: decision.category,
          reason: '与个体硬件绑定，需在本机重新校准',
        ));
        continue;
      }

      // 机型/接线配置（舵机功能分配、串口功能分配、GPS 类型、遥控通道映射、
      // CAN、电调协议…）：这是客户导入配置的核心诉求，照常写入，
      // 但记入 highRisk 由界面提示"导入后请核对接线"。真正的校准与机械行程
      // 已在 blocked 拦掉，不会走到这里。
      if (decision.cls == ParamImportClass.conditional) {
        highRisk.add(HighRiskParam(
          name: name,
          value: value,
          category: decision.category,
        ));
      }

      if (checkUnknown &&
          !currentParams.containsKey(name) &&
          !matchesPendingChild(name, pendingChildren)) {
        skipped.add(SkippedParam(
          name: name,
          value: value,
          category: '本机无此参数',
          reason: '当前固件不支持',
        ));
        continue;
      }

      accepted[name] = value;
    }

    return ParamImportFilterResult(
      accepted: accepted,
      skipped: skipped,
      highRisk: highRisk,
      frameMismatch: frameMismatch,
    );
  }

  /// 检查待写参数中是否含有硬件根参数（需先写再重启的那几个）。
  /// 供调用方判断能否走"根参数两轮导入"，机型不一致时应剔除。
  static bool containsHardwareRootParam(Map<String, double> params) {
    for (final key in params.keys) {
      if (hardwareRootParams.contains(key)) return true;
    }
    return false;
  }

  /// 从待写参数中剔除硬件根参数（机型不一致时使用）
  static Map<String, double> stripHardwareRootParams(Map<String, double> params) {
    return Map.fromEntries(
      params.entries.where((e) => !hardwareRootParams.contains(e.key)),
    );
  }

  /// 根参数启用后才会注册的子参数前缀。
  ///
  /// 这类子参数在根参数处于关闭状态时**不会出现在飞控参数表里**。
  /// 导入配置时若根参数的值将被改变（典型：Q_ENABLE 0→1 打开垂起），
  /// 重启前抓到的参数表里自然没有这些子参数，不能据此判定"当前固件不支持"。
  /// 必须放行，等重启注册后由二次导入写入。
  static const Map<String, List<String>> rootChildPrefixes = {
    'Q_ENABLE': ['Q_'],
    'EK3_ENABLE': ['EK3_'],
    'ARSPD_TYPE': ['ARSPD_'],
    'ARSPD2_TYPE': ['ARSPD2_'],
    'BATT_MONITOR': ['BATT_'],
    'GPS_TYPE': ['GPS_'],
    'GPS1_TYPE': ['GPS1_', 'GPS2_'],
    'GPS2_TYPE': ['GPS1_', 'GPS2_'],
    'CAN_P1_DRIVER': ['CAN_P1_', 'CAN_P2_'],
    'CAN_P2_DRIVER': ['CAN_P1_', 'CAN_P2_'],
  };

  /// 本次导入中「值将改变」的根参数所激活的子参数前缀集合。
  ///
  /// 仅当根参数确实要被改写时才豁免——若根参数不变，本机当前参数表
  /// 已反映其真实启用状态，子参数是否存在即可作为固件支持与否的判据。
  static Set<String> pendingChildPrefixes({
    required Map<String, double> incoming,
    required Map<String, double> currentParams,
  }) {
    final prefixes = <String>{};
    for (final entry in incoming.entries) {
      final children = rootChildPrefixes[entry.key];
      if (children == null) continue;
      final current = currentParams[entry.key];
      if (current == null || current != entry.value) {
        prefixes.addAll(children);
      }
    }
    return prefixes;
  }

  /// name 是否命中所激活的子参数前缀（含根参数自身）
  static bool matchesPendingChild(String name, Set<String> prefixes) {
    for (final p in prefixes) {
      if (name.startsWith(p)) return true;
    }
    return false;
  }

  /// 是否根参数（复用 ArduPilot 根参数表）
  static bool isRootParam(String name) => ardupilotRootParameters.contains(name);
}
