/// 固定翼机架Parameter configuration数据模型
///
/// 根据 docs/FIXED_WING_FRAME_PARAMETERS.md 文档定义
/// 支持不同飞控型号、机架类型和翼展的参数预设

import '../utils/ap_copter_preset_adapter.dart';
import '../utils/ap_firmware_version.dart';

/// 飞控型号
enum FlightControllerModel {
  aetH743Basic('AET-H743-Basic'),
  // 兼容：旧名称 AET-405A-WING（早期文档/固件文本中可能出现）
  // 新名称：AET-AT405A（STATUSTEXT 中实际输出）
  /// 固件 STATUSTEXT / 本地存储仍用 `AET-AT405A`；界面展示为 [displayName] `AET-405A-WING`。
  aet405AWing('AET-AT405A'),
  aetU7('AET-U7'),
  aetH743Air('AET-H743-Air'),
  // AET-H743-Air pro：与 Air 同平台，实际飞控名形如 AET-H743-air-45685
  aetH743AirPro('AET-H743-Air pro'),
  /// AET-405-Mini：9 路 PWM（S1-S9），定时器分组 12 | 34 | 56 | 789（4 组）。
  aet405Mini('AET-405-MINI');

  final String name;
  const FlightControllerModel(this.name);

  /// 下拉框、提示等界面用名；持久化与 [fromString] 仍以 [name] 为准。
  String get displayName {
    switch (this) {
      case FlightControllerModel.aet405AWing:
        return 'AET-405A-WING';
      case FlightControllerModel.aet405Mini:
        return 'AET-405-Mini';
      default:
        return name;
    }
  }

  /// 从字符串检测飞控型号
  /// 支持精确匹配和模糊匹配
  static FlightControllerModel? fromString(String? name) {
    if (name == null) return null;

    // 精确匹配
    for (var model in FlightControllerModel.values) {
      if (model.name == name) return model;
    }

    // 兼容旧字符串：早期版本可能存/传 AET-405A-WING
    if (name == 'AET-405A-WING') {
      return FlightControllerModel.aet405AWing;
    }

    // 模糊匹配（处理可能的格式差异）
    final nameLower = name.toLowerCase();
    // Mini 必须先于 405A 的宽泛匹配，避免 "405-mini" 被误判成 405A
    if (nameLower.contains('405') && nameLower.contains('mini')) {
      return FlightControllerModel.aet405Mini;
    }
    if (nameLower.contains('h743') && nameLower.contains('basic')) {
      return FlightControllerModel.aetH743Basic;
    } else if (nameLower.contains('at405a') ||
        nameLower.contains('405a') ||
        (nameLower.contains('405') && nameLower.contains('wing'))) {
      return FlightControllerModel.aet405AWing;
    } else if (nameLower.contains('u7')) {
      return FlightControllerModel.aetU7;
    } else if (nameLower.contains('45685') ||
        (nameLower.contains('air') && nameLower.contains('pro'))) {
      // AET-H743-Air pro 实际飞控名形如 AET-H743-air-45685
      return FlightControllerModel.aetH743AirPro;
    } else if (nameLower.contains('h743') && nameLower.contains('air')) {
      return FlightControllerModel.aetH743Air;
    }

    return null;
  }

  /// 检查是否为相同通道配置的飞控（前三个飞控通道配置相同）
  static bool hasSameChannelConfig(FlightControllerModel? model) {
    return model == FlightControllerModel.aetH743Basic ||
        model == FlightControllerModel.aet405AWing ||
        model == FlightControllerModel.aetU7;
  }

  /// 是否已实现机架参数预设（快速设置里可选中并能套用预设）。
  /// 与 [hasSameChannelConfig] 分开：Mini 有独立通道配置，但同样支持预设。
  static bool supportsFrameProfile(FlightControllerModel? model) {
    return model == FlightControllerModel.aetH743Air ||
        model == FlightControllerModel.aetH743AirPro ||
        model == FlightControllerModel.aet405Mini ||
        hasSameChannelConfig(model);
  }

  /// 接线示意图文档 URL（飞蛋科技文档中心）
  /// 无则返回 null，后续可扩展其他飞控
  String? get wiringDiagramUrl {
    switch (this) {
      case FlightControllerModel.aetH743Basic:
        return 'https://doc.example.com/books/aet-h743basicagc';
      case FlightControllerModel.aet405AWing:
        return 'https://doc.example.com/books/aet-f405agc';
      case FlightControllerModel.aetU7:
        return 'https://doc.example.com/books/aet-u7agc';
      case FlightControllerModel.aetH743Air:
      case FlightControllerModel.aetH743AirPro:
        return 'https://doc.example.com/books/aet-h743-airagc';
      case FlightControllerModel.aet405Mini:
        // 待厂商提供 Mini 专用接线图文档地址；未配置时界面会提示手册暂不可用。
        return null;
    }
  }

  /// 物理 PWM 输出路数（S1..Sn）。
  int get servoOutputCount {
    switch (this) {
      case FlightControllerModel.aet405Mini:
        return 9;
      case FlightControllerModel.aetH743Air:
      case FlightControllerModel.aetH743AirPro:
        return 10;
      default:
        return 12;
    }
  }

  /// 定时器分组（元素为 S 编号）。同组内不得混用电机/电调与舵机。
  /// AET-405-Mini 硬件映射（均为 3.3V TTL）：
  /// S1/S2 = TIMER8_CH3/CH4 (PC8/PC9)，S3/S4 = TIMER1_CH1/CH2 (PA8/PA9)，
  /// S5/S6 = TIMER2_CH1/CH2 (PA15/PB3)，S7/S8/S9 共用 TIMER3（PB4/PB5/PB1）。
  /// 即分组为 12 | 34 | 56 | 789，**S7/S8/S9 必须同为电机或同为舵机**。
  List<List<int>> get timerGroups {
    switch (this) {
      case FlightControllerModel.aet405AWing:
        return const [
          [1, 2],
          [3, 4, 5, 6],
          [7, 8],
          [9, 10],
          [11, 12]
        ];
      case FlightControllerModel.aet405Mini:
        return const [
          [1, 2],
          [3, 4],
          [5, 6],
          [7, 8, 9]
        ];
      case FlightControllerModel.aetH743Air:
      case FlightControllerModel.aetH743AirPro:
        return const [
          [1],
          [2, 3],
          [4, 5, 6],
          [7, 8, 9, 10]
        ];
      default:
        return const [
          [1, 2],
          [3, 4, 5, 6],
          [7, 8, 9, 10],
          [11, 12]
        ];
    }
  }
}

/// 翼展类别
enum WingspanCategory {
  small('小型', '< 1.5米'),
  medium('中型', '1.5-2.5米'),
  large('大型', '> 2.5米');

  final String label;
  final String range;
  const WingspanCategory(this.label, this.range);
}

/// 机架类型标识
enum FrameType {
  singleEngineTail('单发平尾'),
  singleEngineVTail('单发V尾'),
  singleEngineFlyingWing('单发飞翼'),
  twinEngineTail('双发平尾'),
  twinEngineVTail('双发V尾'),
  y3VtolTail('Y3垂起(平尾)'),
  y3VtolVTail('Y3垂起(V尾)'),
  fourPlusOneVtol('4+1垂起（平尾）'),
  fourPlusTwoTilt('4+2倾转（平尾）'),
  twoAxisTilt('两轴倾转');

  final String name;
  const FrameType(this.name);
}

/// 舵机通道配置
class ServoChannelConfig {
  final int servoNumber;
  final int function;
  final String description;
  final String physicalConnection; // 物理连接：电调或舵机

  const ServoChannelConfig({
    required this.servoNumber,
    required this.function,
    required this.description,
    required this.physicalConnection,
  });
}

/// 参数值类型
class ParameterValue {
  final String name;
  final double value;
  final String? unit;
  final String? description;

  const ParameterValue({
    required this.name,
    required this.value,
    this.unit,
    this.description,
  });
}

/// 机架Parameter configuration
class FrameParameterConfig {
  final FrameType frameType;
  final Map<String, dynamic>
      baseParameters; // Q_ENABLE, FRAME_TYPE, FRAME_CLASS等
  final List<ServoChannelConfig>
      servoChannels; // SERVO1到SERVO12配置（默认配置，用于AET-405A-WING和AET-U7）
  final Map<WingspanCategory, Map<String, double>> wingspanParameters; // 翼展相关参数
  final Map<WingspanCategory, Map<String, double>>?
      flightModeParameters; // 飞行模式预设
  final Map<WingspanCategory, Map<String, double>>? powerParameters; // 电源设置预设
  final Map<WingspanCategory, Map<String, double>>?
      failsafeParameters; // 失控保护预设
  final Map<WingspanCategory, Map<String, double>>? pidParameters; // PID参数预设
  final Map<WingspanCategory, Map<String, double>>?
      armingParameters; // 解锁安全参数预设
  final Map<WingspanCategory, Map<String, double>>?
      navigationParameters; // 导航参数预设
  final Map<WingspanCategory, Map<String, double>>? vtolParameters; // 垂起参数预设
  final Map<WingspanCategory, Map<String, double>>? launchParameters; // 抛飞参数预设

  const FrameParameterConfig({
    required this.frameType,
    required this.baseParameters,
    required this.servoChannels,
    required this.wingspanParameters,
    this.flightModeParameters,
    this.powerParameters,
    this.failsafeParameters,
    this.pidParameters,
    this.armingParameters,
    this.navigationParameters,
    this.vtolParameters,
    this.launchParameters,
  });

  /// 根据飞控型号获取舵机通道配置
  /// AET-H743-Basic的S1、S2不能接舵机，需要调整配置
  /// AET-H743-Air只有10个通道（S1-S10），需要过滤掉S11和S12
  /// AET-H743-Basic和AET-U7的Y3平尾/V尾：Motor4从S9移至S11
  List<ServoChannelConfig> getServoChannelsForFC(
      FlightControllerModel fcModel) {
    List<ServoChannelConfig> channels;
    if (fcModel == FlightControllerModel.aetH743Basic) {
      // AET-H743-Basic: S1、S2不能接舵机，需要将舵机功能移到其他通道
      channels = _adjustServoChannelsForH743Basic(servoChannels);
    } else if (fcModel == FlightControllerModel.aetH743Air ||
        fcModel == FlightControllerModel.aetH743AirPro ||
        fcModel == FlightControllerModel.aet405Mini) {
      // Air 10 路 / Mini 9 路：裁掉板上不存在的 PWM 输出通道
      final maxChannel = fcModel.servoOutputCount;
      channels = servoChannels
          .where((channel) => channel.servoNumber <= maxChannel)
          .toList();
    } else {
      // AET-405A-WING和AET-U7保持原配置（12个通道）
      channels = List<ServoChannelConfig>.from(servoChannels);
    }
    // AET-H743-Basic和AET-U7的Y3平尾/V尾：Motor4从S9移至S11
    if ((fcModel == FlightControllerModel.aetH743Basic ||
            fcModel == FlightControllerModel.aetU7) &&
        (frameType == FrameType.y3VtolTail ||
            frameType == FrameType.y3VtolVTail)) {
      channels = _adjustY3Motor4ToS11(channels);
    }
    // AET-H743-Basic和AET-U7的4+2倾转：S9/S10与Motor3/4同属 78910 组，
    // 升降/方向舵移至 S11/S12，避免同组混用电机与舵机
    if ((fcModel == FlightControllerModel.aetH743Basic ||
            fcModel == FlightControllerModel.aetU7) &&
        frameType == FrameType.fourPlusTwoTilt) {
      channels = _adjust4Plus2ElevRudderToS11S12(channels);
    }
    return channels;
  }

  /// 将 4+2 倾转的升降/方向舵从 S9/S10 移至 S11/S12（仅 Basic/U7）。
  /// 12 路板 S11/S12 空闲，而 S9/S10 与 Motor3/Motor4 同属 78910 定时器组。
  List<ServoChannelConfig> _adjust4Plus2ElevRudderToS11S12(
      List<ServoChannelConfig> channels) {
    return channels.map((ch) {
      if (ch.servoNumber == 9) {
        return const ServoChannelConfig(
          servoNumber: 9,
          function: 0,
          description: 'None（禁用）',
          physicalConnection: '-',
        );
      }
      if (ch.servoNumber == 10) {
        return const ServoChannelConfig(
          servoNumber: 10,
          function: 0,
          description: 'None（禁用）',
          physicalConnection: '-',
        );
      }
      if (ch.servoNumber == 11) {
        return const ServoChannelConfig(
          servoNumber: 11,
          function: 19,
          description: 'Elevator（升降舵）',
          physicalConnection: '舵机',
        );
      }
      if (ch.servoNumber == 12) {
        return const ServoChannelConfig(
          servoNumber: 12,
          function: 21,
          description: 'Rudder（方向舵）',
          physicalConnection: '舵机',
        );
      }
      return ch;
    }).toList();
  }

  /// 将Y3的Motor4从S9移至S11（仅用于AET-H743-Basic/AET-U7的Y3平尾/V尾）
  /// S9置为禁用，S11配置为Motor4（Y3尾部固定电机）
  List<ServoChannelConfig> _adjustY3Motor4ToS11(
      List<ServoChannelConfig> channels) {
    return channels.map((ch) {
      if (ch.servoNumber == 9) {
        return ServoChannelConfig(
          servoNumber: 9,
          function: 0,
          description: 'None（禁用）',
          physicalConnection: '-',
        );
      }
      if (ch.servoNumber == 11) {
        return const ServoChannelConfig(
          servoNumber: 11,
          function: 36,
          description: 'Motor4（Y3尾部固定电机）',
          physicalConnection: '电调',
        );
      }
      return ch;
    }).toList();
  }

  /// 为AET-H743-Basic调整舵机通道配置
  /// AET-H743-Basic的S1、S2不能接舵机，但可以接电调（如Throttle）
  /// 如果S1或S2配置了舵机功能，需要禁用；如果配置了电调，保持原配置
  List<ServoChannelConfig> _adjustServoChannelsForH743Basic(
      List<ServoChannelConfig> originalChannels) {
    final adjustedChannels = <ServoChannelConfig>[];

    for (final channel in originalChannels) {
      if (channel.servoNumber == 1 || channel.servoNumber == 2) {
        // S1和S2在AET-H743-Basic上不能接舵机
        // 如果配置了舵机功能，需要禁用；如果配置了电调（Throttle），保持原配置
        if (channel.function != 0 && channel.physicalConnection == '舵机') {
          // 舵机功能需要禁用
          adjustedChannels.add(ServoChannelConfig(
            servoNumber: channel.servoNumber,
            function: 0,
            // 保持为静态文案，便于 cfgText() 命中英文表；通道号在行首已展示
            description: 'None（禁用，AET-H743-Basic该通道不支持舵机）',
            physicalConnection: '-',
          ));
          continue;
        }
        // 电调功能（如Throttle）保持原配置
      }
      adjustedChannels.add(channel);
    }

    return adjustedChannels;
  }

  /// 检查定时器冲突
  /// ArduPilot中，同一定时器组不能同时用于电机（Motor/Throttle）和舵机（Servo）。
  /// 分组取自 [FlightControllerModel.timerGroups]：
  /// AET-405-Mini 为 12 | 34 | 56 | 789（4 组），
  /// AET-405A-WING 为 12 | 3456 | 78 | 9和10 | 11和12（5 组），其余按各自硬件分组。
  /// 板上不存在的输出通道（如 Mini 的 S10-S12）不参与检查。
  /// 返回冲突列表，如果没有冲突返回空列表
  List<String> checkTimerConflicts({FlightControllerModel? fcModel}) {
    final conflicts = <String>[];
    final model = fcModel ?? FlightControllerModel.aetH743Basic;
    final groups = model.timerGroups;
    final maxChannel = model.servoOutputCount;
    // 必须按该型号「实际下发」的通道表检查：Basic/U7 的 Y3 会把 Motor4 挪到 S11，
    // 用原始 servoChannels 检查会误报 S9 与升降/方向同组。
    final fcChannels = getServoChannelsForFC(model);
    // 静态字面量，保证 cfgText()/kConfigDataEn 能命中英文表（守门测试约束）
    const groupLabels = <String>[
      'Timer组1',
      'Timer组2',
      'Timer组3',
      'Timer组4',
      'Timer组5',
    ];

    // 检查每个定时器组
    for (var g = 0; g < groups.length; g++) {
      final channels = groups[g].where((n) => n <= maxChannel).toList();
      if (channels.isEmpty) continue;
      final timerGroupName = g < groupLabels.length
          ? groupLabels[g]
          : groupLabels.last;

      // 收集该组内所有通道的配置
      final groupChannels = <ServoChannelConfig>[];
      for (final chNum in channels) {
        final channel = fcChannels.firstWhere(
          (ch) => ch.servoNumber == chNum,
          orElse: () => ServoChannelConfig(
              servoNumber: chNum,
              function: 0,
              description: 'None',
              physicalConnection: '-'),
        );
        groupChannels.add(channel);
      }

      // 检查该组内是否有电机和舵机混用
      bool hasMotor = false;
      bool hasServo = false;
      final activeChannels = <String>[];

      for (final channel in groupChannels) {
        if (channel.function != 0) {
          // 忽略None通道
          if (_isMotorFunction(channel.function)) {
            hasMotor = true;
            activeChannels.add(
                'S${channel.servoNumber}=${channel.description}(${channel.physicalConnection})');
          } else if (_isServoFunction(channel.function)) {
            hasServo = true;
            activeChannels.add(
                'S${channel.servoNumber}=${channel.description}(${channel.physicalConnection})');
          }
        }
      }

      // 如果同一定时器组内同时有电机和舵机，则冲突
      if (hasMotor && hasServo) {
        conflicts.add(
          '$timerGroupName (S${channels.join(', S')}): ${activeChannels.join(', ')}',
        );
      }
    }

    return conflicts;
  }

  /// 判断是否为电机/电调功能
  /// function 33-36: Motor1-4
  /// function 70: Throttle
  bool _isMotorFunction(int function) {
    return function == 33 ||
        function == 34 ||
        function == 35 ||
        function == 36 ||
        function == 70;
  }

  /// 判断是否为舵机功能
  /// function 4: Aileron
  /// function 19: Elevator
  /// function 21: Rudder
  /// function 75: TiltMotorLeft
  /// function 76: TiltMotorRight
  /// function 77: ElevonLeft
  /// function 78: ElevonRight
  /// function 79: VTailLeft
  /// function 80: VTailRight
  bool _isServoFunction(int function) {
    return function == 4 ||
        function == 19 ||
        function == 21 ||
        function == 75 ||
        function == 76 ||
        function == 77 ||
        function == 78 ||
        function == 79 ||
        function == 80;
  }

  /// 获取指定翼展的参数值
  Map<String, double> getParametersForWingspan(WingspanCategory wingspan) {
    return wingspanParameters[wingspan] ?? {};
  }

  /// 获取所有参数（基本参数 + 翼展相关参数）
  Map<String, double> getAllParameters(WingspanCategory wingspan) {
    final allParams = <String, double>{};

    // 添加基本参数
    baseParameters.forEach((key, value) {
      if (value is num) {
        allParams[key] = value.toDouble();
      }
    });

    // 添加翼展相关参数
    final wingspanParams = getParametersForWingspan(wingspan);
    allParams.addAll(wingspanParams);

    // 添加舵机通道配置
    for (final servo in servoChannels) {
      allParams['SERVO${servo.servoNumber}_FUNCTION'] =
          servo.function.toDouble();
      // 倾转舵机（TiltMotorLeft=75, TiltMotorRight=76）预设 1000/2000，与手动设置一致，避免预设导入后实际输出达不到最大/最小
      if (servo.function == 75 || servo.function == 76) {
        allParams['SERVO${servo.servoNumber}_MIN'] = 1000.0;
        allParams['SERVO${servo.servoNumber}_MAX'] = 2000.0;
      }
    }

    return allParams;
  }
}

/// 参数预设管理器
class FrameParameterPreset {
  /// 根据飞控型号、机架类型、翼展获取Parameter configuration
  static FrameParameterConfig? getConfig({
    required FlightControllerModel fcModel,
    required FrameType frameType,
  }) {
    // 根据飞控型号选择不同的配置方法
    FrameParameterConfig baseConfig;
    if (fcModel == FlightControllerModel.aetH743Air ||
        fcModel == FlightControllerModel.aetH743AirPro) {
      // AET-H743-Air 定时器分配：组1(S1), 组2(S2-S3), 组3(S4-S6), 组4(S7-S10)
      baseConfig = _getConfigForAirChannelConfig(frameType);
    } else if (fcModel == FlightControllerModel.aet405Mini) {
      // AET-405-Mini 定时器分配：12 | 34 | 56 | 78 | 9，仅 9 路 PWM 输出
      baseConfig = _getConfigForMiniChannelConfig(frameType);
    } else if (FlightControllerModel.hasSameChannelConfig(fcModel)) {
      // AET-H743-Basic、AET-405A-WING、AET-U7 定时器分配：组1(S1-S2), 组2(S3-S6), 组3(S7-S10), 组4(S11-S12)
      baseConfig = _getConfigForBasicChannelConfig(frameType);
      // Basic/U7 有型号专属通道调整（Y3 的 Motor4→S11、4+2 的升降/方向→S11/S12），
      // 直接落进 config，保证「预览编辑表」与「实际写参」看到的是同一张表。
      baseConfig = FrameParameterConfig(
        frameType: baseConfig.frameType,
        baseParameters: baseConfig.baseParameters,
        servoChannels: baseConfig.getServoChannelsForFC(fcModel),
        wingspanParameters: baseConfig.wingspanParameters,
      );
    } else {
      return null;
    }

    // 添加预设参数（飞行模式、失控保护、PID 等；电源由用户自行配置）
    return _addPresetParameters(baseConfig, frameType);
  }

  /// 添加预设参数（飞行模式、失控保护、PID、解锁安全、导航、垂起、抛飞；不含电源）
  static FrameParameterConfig _addPresetParameters(
    FrameParameterConfig baseConfig,
    FrameType frameType,
  ) {
    return FrameParameterConfig(
      frameType: baseConfig.frameType,
      baseParameters: baseConfig.baseParameters,
      servoChannels: baseConfig.servoChannels,
      wingspanParameters: baseConfig.wingspanParameters,
      flightModeParameters: _getFlightModePresets(frameType),
      powerParameters: null, // 本地预设不写电源参数，由用户在电源/故障保护界面按实际电池配置
      failsafeParameters: _getFailsafePresets(frameType),
      pidParameters: _getPidPresets(frameType),
      armingParameters: _getArmingPresets(),
      navigationParameters: _getNavigationPresets(frameType),
      vtolParameters: _getVtolPresets(frameType),
      launchParameters: _getLaunchPresets(frameType),
    );
  }

  /// 获取基础通道配置的参数（AET-H743-Basic、AET-405A-WING、AET-U7）
  /// 定时器分配：Basic/U7 为 组1(S1-S2), 组2(S3-S6), 组3(S7-S10), 组4(S11-S12)；
  /// AET-405A-WING 为 12 | 3456 | 78 | 9和10 | 11和12（5 组）。预设中 S11/S12 不配置，从源头避免组5冲突。
  static FrameParameterConfig _getConfigForBasicChannelConfig(
      FrameType frameType) {
    switch (frameType) {
      case FrameType.singleEngineTail:
        return _getSingleEngineTailConfig();
      case FrameType.singleEngineVTail:
        return _getSingleEngineVTailConfig();
      case FrameType.singleEngineFlyingWing:
        return _getSingleEngineFlyingWingConfig();
      case FrameType.twinEngineTail:
        return _getTwinEngineTailConfig();
      case FrameType.twinEngineVTail:
        return _getTwinEngineVTailConfig();
      case FrameType.y3VtolTail:
        return _getY3VtolTailConfig();
      case FrameType.y3VtolVTail:
        return _getY3VtolVTailConfig();
      case FrameType.fourPlusOneVtol:
        return _get4Plus1VtolTailConfig();
      case FrameType.fourPlusTwoTilt:
        return _get4Plus2TiltConfig();
      case FrameType.twoAxisTilt:
        return _get2AxisTiltConfig();
    }
  }

  /// 获取Air通道配置的参数（AET-H743-Air）
  /// 定时器分配：组1(S1), 组2(S2-S3), 组3(S4-S6), 组4(S7-S10)
  /// 注意：Air只有10个通道，没有S11和S12
  static FrameParameterConfig _getConfigForAirChannelConfig(
      FrameType frameType) {
    switch (frameType) {
      case FrameType.singleEngineTail:
        return _getSingleEngineTailConfigForAir();
      case FrameType.singleEngineVTail:
        return _getSingleEngineVTailConfigForAir();
      case FrameType.singleEngineFlyingWing:
        return _getSingleEngineFlyingWingConfigForAir();
      case FrameType.twinEngineTail:
        return _getTwinEngineTailConfigForAir();
      case FrameType.twinEngineVTail:
        return _getTwinEngineVTailConfigForAir();
      case FrameType.y3VtolTail:
        return _getY3VtolTailConfigForAir();
      case FrameType.y3VtolVTail:
        return _getY3VtolVTailConfigForAir();
      case FrameType.fourPlusOneVtol:
        return _get4Plus1VtolTailConfigForAir();
      case FrameType.fourPlusTwoTilt:
        return _get4Plus2TiltConfigForAir();
      case FrameType.twoAxisTilt:
        return _get2AxisTiltConfigForAir();
    }
  }

  /// 获取 AET-405-Mini 通道配置：仅 9 路输出（S1-S9）。
  ///
  /// 硬件定时器（均为 3.3V TTL）：
  /// S1/S2 = TIMER8_CH3/CH4，S3/S4 = TIMER1_CH1/CH2，
  /// S5/S6 = TIMER2_CH1/CH2，S7/S8/S9 共用 TIMER3。
  /// 即定时器分组为 12 | 34 | 56 | 789（4 组），**S7/S8/S9 不能混用电机与舵机**。
  ///
  /// 通用机架预设按 S1/S2 电调、S3/S4 舵机、S5/S6 舵机、S7/S8 电机或舵机、
  /// S9 独立排布编写，与本板 789 同组不符，需分两类处理：
  /// - 单发/双发固定翼、4+1 垂起、两轴倾转：S7/S8/S9 已经是「全电机」或「全舵机」，
  ///   只裁掉板上不存在的 S10-S12。
  /// - Y3 垂起、4+2 倾转：789 组会被电机+舵机混用，必须重排通道，
  ///   把电机收进同一定时器组、舵机放到 12 | 34 | 56 三组内（见下方两个专用表）。
  static FrameParameterConfig _getConfigForMiniChannelConfig(
      FrameType frameType) {
    final base = _getConfigForBasicChannelConfig(frameType);
    const maxChannel = 9;
    final List<ServoChannelConfig> channels;
    switch (frameType) {
      case FrameType.y3VtolTail:
        channels = _miniY3Channels(vTail: false);
        break;
      case FrameType.y3VtolVTail:
        channels = _miniY3Channels(vTail: true);
        break;
      case FrameType.fourPlusTwoTilt:
        channels = _mini4Plus2TiltChannels;
        break;
      default:
        channels = base.servoChannels
            .where((ch) => ch.servoNumber <= maxChannel)
            .toList();
    }
    return FrameParameterConfig(
      frameType: base.frameType,
      baseParameters: base.baseParameters,
      servoChannels: channels,
      wingspanParameters: base.wingspanParameters,
    );
  }

  /// AET-405-Mini 的 Y3 垂起通道表（平尾 / V 尾）。
  ///
  /// 3 个电机（M1/M2/尾电机 M4）全部放在 789 组，避免与舵机同组；
  /// 6 个舵机正好占满 12 | 34 | 56 三组：
  /// S1/S2 倾转舵机，S3/S4 副翼，S5/S6 升降+方向（V 尾则为 VTail 左右）。
  static List<ServoChannelConfig> _miniY3Channels({required bool vTail}) {
    return [
      const ServoChannelConfig(
          servoNumber: 1,
          function: 75,
          description: 'TiltMotorLeft（倾转左舵机）',
          physicalConnection: '舵机'),
      const ServoChannelConfig(
          servoNumber: 2,
          function: 76,
          description: 'TiltMotorRight（倾转右舵机）',
          physicalConnection: '舵机'),
      const ServoChannelConfig(
          servoNumber: 3,
          function: 4,
          description: 'Aileron（副翼左）',
          physicalConnection: '舵机'),
      const ServoChannelConfig(
          servoNumber: 4,
          function: 4,
          description: 'Aileron（副翼右）',
          physicalConnection: '舵机'),
      if (vTail)
        const ServoChannelConfig(
            servoNumber: 5,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机')
      else
        const ServoChannelConfig(
            servoNumber: 5,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
      if (vTail)
        const ServoChannelConfig(
            servoNumber: 6,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机')
      else
        const ServoChannelConfig(
            servoNumber: 6,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
      const ServoChannelConfig(
          servoNumber: 7,
          function: 34,
          description: 'Motor2（Y3左电机）',
          physicalConnection: '电调'),
      const ServoChannelConfig(
          servoNumber: 8,
          function: 33,
          description: 'Motor1（Y3右电机）',
          physicalConnection: '电调'),
      const ServoChannelConfig(
          servoNumber: 9,
          function: 36,
          description: 'Motor4（Y3尾部固定电机）',
          physicalConnection: '电调'),
    ];
  }

  /// AET-405-Mini 的 4+2 倾转通道表。
  ///
  /// 4 个电机占满 12 与 34 两组（同组内全是电机），
  /// 舵机放在 56（两个倾转舵机）与 789（副翼+升降）；
  /// 9 路无空余通道，方向舵沿用既有策略停用。
  static const List<ServoChannelConfig> _mini4Plus2TiltChannels = [
    ServoChannelConfig(
        servoNumber: 1,
        function: 33,
        description: 'Motor1（右前，倾转）',
        physicalConnection: '电调'),
    ServoChannelConfig(
        servoNumber: 2,
        function: 34,
        description: 'Motor2（左后，固定）',
        physicalConnection: '电调'),
    ServoChannelConfig(
        servoNumber: 3,
        function: 35,
        description: 'Motor3（左前，倾转）',
        physicalConnection: '电调'),
    ServoChannelConfig(
        servoNumber: 4,
        function: 36,
        description: 'Motor4（右后，固定）',
        physicalConnection: '电调'),
    ServoChannelConfig(
        servoNumber: 5,
        function: 75,
        description: 'TiltMotorLeft（倾转左舵机）',
        physicalConnection: '舵机'),
    ServoChannelConfig(
        servoNumber: 6,
        function: 76,
        description: 'TiltMotorRight（倾转右舵机）',
        physicalConnection: '舵机'),
    ServoChannelConfig(
        servoNumber: 7,
        function: 4,
        description: 'Aileron（副翼左）',
        physicalConnection: '舵机'),
    ServoChannelConfig(
        servoNumber: 8,
        function: 4,
        description: 'Aileron（副翼右）',
        physicalConnection: '舵机'),
    ServoChannelConfig(
        servoNumber: 9,
        function: 19,
        description: 'Elevator（升降舵）',
        physicalConnection: '舵机'),
  ];

  /// 获取通用固定翼参数（非垂起机型，根据翼展大小）
  static Map<String, double> _getCommonFixedWingParameters(
      WingspanCategory wingspan) {
    // 根据翼展大小设置不同的参数值
    final Map<String, double> commonParams;

    switch (wingspan) {
      case WingspanCategory.small:
        // 小型固定翼（<1.5m）- 根据 ARWING-h743-air-ap463.param 实测飞行无问题参数
        commonParams = {
          // TECS参数（通用值）
          'TECS_TIME_CONST': 5.0,
          'TECS_SPDWEIGHT': 1.0,
          'TECS_PITCH_MAX': 15.0,
          'TECS_PITCH_MIN': 0.0,
          'TECS_CLMB_MAX': 5.0,
          'TECS_SINK_MAX': 5.0,
          'TECS_HGT_OMEGA': 3.0,
          // 导航参数（ARWING 实测）
          'NAVL1_PERIOD': 40.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
          // 角度限制参数（ARWING 实测）
          'PTCH_LIM_MAX_DEG': 35.0,
          'PTCH_LIM_MIN_DEG': -25.0,
          'ROLL_LIMIT_DEG': 50.0,
          // PID速率参数（ARWING 实测）
          'PTCH_RATE_P': 0.04,
          'PTCH_RATE_I': 0.15,
          'PTCH_RATE_D': 0.0,
          'PTCH_RATE_FF': 0.345,
          'PTCH_RATE_IMAX': 0.666,
          'RLL_RATE_P': 0.08,
          'RLL_RATE_I': 0.15,
          'RLL_RATE_D': 0.0,
          'RLL_RATE_FF': 0.345,
          'RLL_RATE_IMAX': 0.666,
          // 舵机到控制面参数（ARWING 实测：RMAX=0 表示不限制舵机速率）
          'PTCH2SRV_P': 0.90,
          'PTCH2SRV_TCONST': 0.5,
          'PTCH2SRV_RMAX_UP': 0.0,
          'PTCH2SRV_RMAX_DN': 0.0,
          'RLL2SRV_P': 0.90,
          'RLL2SRV_TCONST': 0.5,
          'RLL2SRV_RMAX': 0.0,
          // 偏航到舵机参数（ARWING 实测）
          'YAW2SRV_RLL': 1.0,
          'YAW2SRV_INT': 0.0,
          'YAW2SRV_DAMP': 0.0,
          'YAW2SRV_IMAX': 1500.0,
        };
        break;
      case WingspanCategory.medium:
        // 中型固定翼（1.5-2.5m）- 在小型 ARWING 实测基础上按翼展递进
        commonParams = {
          // TECS参数（通用值）
          'TECS_TIME_CONST': 5.0,
          'TECS_SPDWEIGHT': 1.0,
          'TECS_PITCH_MAX': 15.0,
          'TECS_PITCH_MIN': 0.0,
          'TECS_CLMB_MAX': 5.0,
          'TECS_SINK_MAX': 5.0,
          'TECS_HGT_OMEGA': 3.0,
          // 导航参数（递进：惯性更大，转弯更缓和）
          'NAVL1_PERIOD': 42.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
          // 角度限制参数（递进）
          'PTCH_LIM_MAX_DEG': 35.0,
          'PTCH_LIM_MIN_DEG': -25.0,
          'ROLL_LIMIT_DEG': 52.0,
          // PID速率参数（递进：P 略降适应更大惯性）
          'PTCH_RATE_P': 0.035,
          'PTCH_RATE_I': 0.15,
          'PTCH_RATE_D': 0.0,
          'PTCH_RATE_FF': 0.345,
          'PTCH_RATE_IMAX': 0.666,
          'RLL_RATE_P': 0.07,
          'RLL_RATE_I': 0.15,
          'RLL_RATE_D': 0.0,
          'RLL_RATE_FF': 0.345,
          'RLL_RATE_IMAX': 0.666,
          // 舵机到控制面参数（递进：与小型保持一致结构）
          'PTCH2SRV_P': 0.75,
          'PTCH2SRV_TCONST': 0.5,
          'PTCH2SRV_RMAX_UP': 0.0,
          'PTCH2SRV_RMAX_DN': 0.0,
          'RLL2SRV_P': 0.75,
          'RLL2SRV_TCONST': 0.5,
          'RLL2SRV_RMAX': 0.0,
          // 偏航到舵机参数
          'YAW2SRV_RLL': 1.0,
          'YAW2SRV_INT': 0.0,
          'YAW2SRV_DAMP': 0.0,
          'YAW2SRV_IMAX': 1500.0,
        };
        break;
      case WingspanCategory.large:
        // 大型固定翼（>2.5m）- 在中小型基础上按翼展递进
        commonParams = {
          // TECS参数（通用值）
          'TECS_TIME_CONST': 5.0,
          'TECS_SPDWEIGHT': 1.0,
          'TECS_PITCH_MAX': 15.0,
          'TECS_PITCH_MIN': 0.0,
          'TECS_CLMB_MAX': 5.0,
          'TECS_SINK_MAX': 5.0,
          'TECS_HGT_OMEGA': 3.0,
          // 导航参数（递进：惯性最大，转弯最缓和）
          'NAVL1_PERIOD': 48.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
          // 角度限制参数（递进：更保守）
          'PTCH_LIM_MAX_DEG': 35.0,
          'PTCH_LIM_MIN_DEG': -22.0,
          'ROLL_LIMIT_DEG': 52.0,
          // PID速率参数（递进：P 进一步降低避免振荡）
          'PTCH_RATE_P': 0.03,
          'PTCH_RATE_I': 0.15,
          'PTCH_RATE_D': 0.0,
          'PTCH_RATE_FF': 0.345,
          'PTCH_RATE_IMAX': 0.666,
          'RLL_RATE_P': 0.06,
          'RLL_RATE_I': 0.15,
          'RLL_RATE_D': 0.0,
          'RLL_RATE_FF': 0.345,
          'RLL_RATE_IMAX': 0.666,
          // 舵机到控制面参数（递进）
          'PTCH2SRV_P': 0.60,
          'PTCH2SRV_TCONST': 0.5,
          'PTCH2SRV_RMAX_UP': 0.0,
          'PTCH2SRV_RMAX_DN': 0.0,
          'RLL2SRV_P': 0.60,
          'RLL2SRV_TCONST': 0.5,
          'RLL2SRV_RMAX': 0.0,
          // 偏航到舵机参数
          'YAW2SRV_RLL': 1.0,
          'YAW2SRV_INT': 0.0,
          'YAW2SRV_DAMP': 0.0,
          'YAW2SRV_IMAX': 1500.0,
        };
        break;
    }

    return commonParams;
  }

  /// 单发平尾配置
  static FrameParameterConfig _getSingleEngineTailConfig() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        for (int i = 7; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 9.0,
          'LAUNCH_ALT': 18.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 12.0,
          'LAUNCH_ALT': 25.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 15.0,
          'LAUNCH_ALT': 35.0,
        },
      },
    );
  }

  /// 单发V尾配置
  static FrameParameterConfig _getSingleEngineVTailConfig() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineVTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
        for (int i = 7; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 9.0,
          'LAUNCH_ALT': 18.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 12.0,
          'LAUNCH_ALT': 25.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 15.0,
          'LAUNCH_ALT': 35.0,
        },
      },
    );
  }

  /// 单发飞翼配置
  static FrameParameterConfig _getSingleEngineFlyingWingConfig() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineFlyingWing,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 1, // Flying Wing
        'ELEVON_OUTPUT': 1,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 77,
            description: 'Elevon左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 78,
            description: 'Elevon右',
            physicalConnection: '舵机'),
        for (int i = 5; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 8.0,
          'LAUNCH_ALT': 15.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 11.0,
          'LAUNCH_ALT': 22.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 14.0,
          'LAUNCH_ALT': 30.0,
        },
      },
    );
  }

  /// 双发平尾配置
  static FrameParameterConfig _getTwinEngineTailConfig() {
    return FrameParameterConfig(
      frameType: FrameType.twinEngineTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle左（左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 70,
            description: 'Throttle右（右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        for (int i = 7; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
        },
      },
    );
  }

  /// 双发V尾配置
  static FrameParameterConfig _getTwinEngineVTailConfig() {
    return FrameParameterConfig(
      frameType: FrameType.twinEngineVTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle左（左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 70,
            description: 'Throttle右（右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
        for (int i = 7; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
        },
      },
    );
  }

  /// Y3垂起(平尾)配置 - 前双发倾转，尾部电机固定
  static FrameParameterConfig _getY3VtolTailConfig() {
    return const FrameParameterConfig(
      frameType: FrameType.y3VtolTail,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 7, // Y3型（根据实际参数文件）
        'Q_FRAME_TYPE': 1, // Y3型
        'Q_TILT_TYPE': 2, // 可变倾斜（Y3倾转类型）
        'Q_TILT_MASK':
            3, // 仅Motor1(Function 33)和Motor2(Function 34)可倾转（二进制0011 = 1+2 = 3，基于Function编号而非通道编号）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        ServoChannelConfig(
            servoNumber: 1,
            function: 34,
            description: 'Motor2（Y3左电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 2,
            function: 33,
            description: 'Motor1（Y3右电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 3,
            function: 75,
            description: 'TiltMotorLeft（倾转左舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 4,
            function: 76,
            description: 'TiltMotorRight（倾转右舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 6,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 7,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 8,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 9,
            function: 36,
            description: 'Motor4（Y3尾部固定电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 10,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 11,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 12,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0, // 最大倾转角度（度）
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 3500.0, // 根据实际参数文件从5000调整为3500
          'Q_TILT_MAX': 80.0, // 最大倾转角度（度），根据实际参数文件从60调整为80
          'PTCH2SRV_TCONST': 0.75, // 俯仰到舵机时间常数，根据实际参数文件添加
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0, // 最大倾转角度（度）
        },
      },
    );
  }

  /// Y3垂起(V尾)配置 - 前双发倾转，尾部电机固定
  static FrameParameterConfig _getY3VtolVTailConfig() {
    return const FrameParameterConfig(
      frameType: FrameType.y3VtolVTail,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
        'Q_FRAME_CLASS': 7, // Y3型（根据实际参数文件）
        'Q_FRAME_TYPE': 1, // Y3型
        'Q_TILT_TYPE': 2, // 可变倾斜（Y3倾转类型）
        'Q_TILT_MASK':
            3, // 仅Motor1(Function 33)和Motor2(Function 34)可倾转（二进制0011 = 1+2 = 3，基于Function编号而非通道编号）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        ServoChannelConfig(
            servoNumber: 1,
            function: 34,
            description: 'Motor2（Y3左电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 2,
            function: 33,
            description: 'Motor1（Y3右电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 3,
            function: 75,
            description: 'TiltMotorLeft（倾转左舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 4,
            function: 76,
            description: 'TiltMotorRight（倾转右舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 6,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 7,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 8,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 9,
            function: 36,
            description: 'Motor4（Y3尾部固定电机）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 10,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 11,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 12,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 3500.0, // 根据实际参数文件从5000调整为3500
          'Q_TILT_MAX': 80.0, // 最大倾转角度（度），根据实际参数文件从60调整为80
          'PTCH2SRV_TCONST': 0.75, // 俯仰到舵机时间常数，根据实际参数文件添加
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }

  /// 4+1垂起（平尾）配置
  static FrameParameterConfig _get4Plus1VtolTailConfig() {
    return const FrameParameterConfig(
      frameType: FrameType.fourPlusOneVtol,
      baseParameters: {
        'Q_ENABLE': 1,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼
        'Q_FRAME_TYPE': 1, // X型
      },
      servoChannels: [
        ServoChannelConfig(
            servoNumber: 1,
            function: 33,
            description: 'Motor1（四旋翼右前）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 2,
            function: 34,
            description: 'Motor2（四旋翼左后）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 3,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 4,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 6,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 7,
            function: 35,
            description: 'Motor3（四旋翼左前）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 8,
            function: 36,
            description: 'Motor4（四旋翼右后）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 9,
            function: 70,
            description: 'Throttle（尾部推进）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 10,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 11,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 12,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
        },
      },
    );
  }

  /// 4+2倾转（平尾）配置
  static FrameParameterConfig _get4Plus2TiltConfig() {
    return const FrameParameterConfig(
      frameType: FrameType.fourPlusTwoTilt,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼
        'Q_FRAME_TYPE': 1, // X型
        'Q_TILT_TYPE': 0, // 连续可变倾斜（Continuous）
        'Q_TILT_MASK': 5, // 电机1与3可倾转（右前+左前，二进制0101）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        ServoChannelConfig(
            servoNumber: 1,
            function: 33,
            description: 'Motor1（右前，倾转）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 2,
            function: 34,
            description: 'Motor2（左后，固定）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 3,
            function: 75,
            description: 'TiltMotorLeft（倾转左舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 4,
            function: 76,
            description: 'TiltMotorRight（倾转右舵机）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 6,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 7,
            function: 35,
            description: 'Motor3（左前，倾转）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 8,
            function: 36,
            description: 'Motor4（右后，固定）',
            physicalConnection: '电调'),
        ServoChannelConfig(
            servoNumber: 9,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 10,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        ServoChannelConfig(
            servoNumber: 11,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        ServoChannelConfig(
            servoNumber: 12,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
          'Q_TILT_MAX': 60.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }

  /// 两轴倾转配置
  static FrameParameterConfig _get2AxisTiltConfig() {
    return FrameParameterConfig(
      frameType: FrameType.twoAxisTilt,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼（两轴倾转基于四旋翼布局）
        'Q_FRAME_TYPE': 1, // X型
        'Q_TILT_TYPE': 0, // 连续可变倾斜（Continuous）
        'Q_TILT_MASK': 3, // 电机1和2可倾转
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 33,
            description: 'Motor1（左倾转电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 34,
            description: 'Motor2（右倾转电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 75,
            description: 'TiltMotorLeft（左倾转舵机）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 76,
            description: 'TiltMotorRight（右倾转舵机）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        for (int i = 9; i <= 12; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
          'Q_TILT_MAX': 60.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }

  /// 获取飞行模式预设（根据机架类型）
  /// 注意：同时设置 FLIGHT_MODE_X 和 FLTMODEX 参数，确保兼容性
  static Map<WingspanCategory, Map<String, double>> _getFlightModePresets(
      FrameType frameType) {
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    if (isQuadPlane) {
      // QuadPlane飞行模式预设
      // 同时设置 FLIGHT_MODE_X 和 FLTMODEX 参数，确保兼容性
      return {
        WingspanCategory.small: {
          'FLIGHT_MODE_1': 17.0, // QSTABILIZE（垂起自稳）
          'FLIGHT_MODE_2': 5.0, // AUTO（自动/航点）
          'FLIGHT_MODE_3': 19.0, // QLOITER（垂起悬停）
          'FLIGHT_MODE_4': 20.0, // QLAND（垂起降落）
          'FLIGHT_MODE_5': 21.0, // QRTL（垂起返航）
          'FLIGHT_MODE_6': 5.0, // AUTO（自动模式，固定翼）
          'FLTMODE1': 17.0, // 兼容旧版本参数名
          'FLTMODE2': 5.0,
          'FLTMODE3': 19.0,
          'FLTMODE4': 20.0,
          'FLTMODE5': 21.0,
          'FLTMODE6': 5.0,
        },
        WingspanCategory.medium: {
          'FLIGHT_MODE_1': 17.0, // QSTABILIZE
          'FLIGHT_MODE_2': 5.0, // AUTO（自动/航点）
          'FLIGHT_MODE_3': 19.0, // QLOITER
          'FLIGHT_MODE_4': 20.0, // QLAND
          'FLIGHT_MODE_5': 21.0, // QRTL
          'FLIGHT_MODE_6': 5.0, // AUTO
          'FLTMODE1': 17.0,
          'FLTMODE2': 5.0,
          'FLTMODE3': 19.0,
          'FLTMODE4': 20.0,
          'FLTMODE5': 21.0,
          'FLTMODE6': 5.0,
        },
        WingspanCategory.large: {
          'FLIGHT_MODE_1': 17.0, // QSTABILIZE
          'FLIGHT_MODE_2': 5.0, // AUTO（自动/航点）
          'FLIGHT_MODE_3': 19.0, // QLOITER
          'FLIGHT_MODE_4': 20.0, // QLAND
          'FLIGHT_MODE_5': 21.0, // QRTL
          'FLIGHT_MODE_6': 5.0, // AUTO
          'FLTMODE1': 17.0,
          'FLTMODE2': 5.0,
          'FLTMODE3': 19.0,
          'FLTMODE4': 20.0,
          'FLTMODE5': 21.0,
          'FLTMODE6': 5.0,
        },
      };
    } else {
      // 固定翼飞行模式预设
      // 同时设置 FLIGHT_MODE_X 和 FLTMODEX 参数，确保兼容性
      return {
        WingspanCategory.small: {
          'FLIGHT_MODE_1': 0.0, // MANUAL（手动）
          'FLIGHT_MODE_2': 1.0, // STABILIZE（自稳）
          'FLIGHT_MODE_3': 2.0, // FBWA（前飞自稳）
          'FLIGHT_MODE_4': 5.0, // AUTO（自动）
          'FLIGHT_MODE_5': 4.0, // RTL（返航）
          'FLIGHT_MODE_6': 3.0, // LOITER（盘旋）
          'FLTMODE1': 0.0, // 兼容旧版本参数名
          'FLTMODE2': 1.0,
          'FLTMODE3': 2.0,
          'FLTMODE4': 5.0,
          'FLTMODE5': 4.0,
          'FLTMODE6': 3.0,
        },
        WingspanCategory.medium: {
          'FLIGHT_MODE_1': 0.0, // MANUAL
          'FLIGHT_MODE_2': 1.0, // STABILIZE
          'FLIGHT_MODE_3': 2.0, // FBWA
          'FLIGHT_MODE_4': 5.0, // AUTO
          'FLIGHT_MODE_5': 4.0, // RTL
          'FLIGHT_MODE_6': 3.0, // LOITER
          'FLTMODE1': 0.0,
          'FLTMODE2': 1.0,
          'FLTMODE3': 2.0,
          'FLTMODE4': 5.0,
          'FLTMODE5': 4.0,
          'FLTMODE6': 3.0,
        },
        WingspanCategory.large: {
          'FLIGHT_MODE_1': 0.0, // MANUAL
          'FLIGHT_MODE_2': 1.0, // STABILIZE
          'FLIGHT_MODE_3': 2.0, // FBWA
          'FLIGHT_MODE_4': 5.0, // AUTO
          'FLIGHT_MODE_5': 4.0, // RTL
          'FLIGHT_MODE_6': 3.0, // LOITER
          'FLTMODE1': 0.0,
          'FLTMODE2': 1.0,
          'FLTMODE3': 2.0,
          'FLTMODE4': 5.0,
          'FLTMODE5': 4.0,
          'FLTMODE6': 3.0,
        },
      };
    }
  }

  /// 获取失控保护预设（根据机架类型和翼展）
  static Map<WingspanCategory, Map<String, double>> _getFailsafePresets(
      FrameType frameType) {
    return {
      WingspanCategory.small: {
        'FS_THR_ENABLE': 2.0, // 启用油门故障保护：2=启用返航
        'FS_THR_VALUE': 950.0, // 油门PWM阈值
        'FS_GCS_ENABLE': 2.0, // 启用地面站连接故障保护：2=启用返航
        'FS_GCS_TIMEOUT': 5.0, // 地面站连接超时（秒）
        'FS_SHORT_ACTN': 1.0, // 短时间故障保护动作：1=CIRCLE盘旋等待
        'FS_SHORT_TIMEOUT': 1.5, // 短时间故障保护超时（秒）：失去接收机油门输出信号1.5秒后执行第一阶段失控保护
        'FS_LONG_ACTN': 1.0, // 长时间故障保护动作：1=RTH返航
        'FS_LONG_TIMEOUT': 5.0, // 长时间故障保护超时（秒）：执行第一阶段失控保护动作5秒内没有接收到信号，执行第二阶段
      },
      WingspanCategory.medium: {
        'FS_THR_ENABLE': 2.0, // 启用油门故障保护：2=启用返航
        'FS_THR_VALUE': 950.0,
        'FS_GCS_ENABLE': 2.0, // 启用地面站连接故障保护：2=启用返航
        'FS_GCS_TIMEOUT': 5.0,
        'FS_SHORT_ACTN': 1.0, // 短时间故障保护动作：1=CIRCLE盘旋等待
        'FS_SHORT_TIMEOUT': 1.5, // 短时间故障保护超时（秒）：失去接收机油门输出信号1.5秒后执行第一阶段失控保护
        'FS_LONG_ACTN': 1.0, // 长时间故障保护动作：1=RTH返航
        'FS_LONG_TIMEOUT': 5.0, // 长时间故障保护超时（秒）：执行第一阶段失控保护动作5秒内没有接收到信号，执行第二阶段
      },
      WingspanCategory.large: {
        'FS_THR_ENABLE': 2.0, // 启用油门故障保护：2=启用返航
        'FS_THR_VALUE': 950.0,
        'FS_GCS_ENABLE': 2.0, // 启用地面站连接故障保护：2=启用返航
        'FS_GCS_TIMEOUT': 5.0,
        'FS_SHORT_ACTN': 1.0, // 短时间故障保护动作：1=CIRCLE盘旋等待
        'FS_SHORT_TIMEOUT': 1.5, // 短时间故障保护超时（秒）：失去接收机油门输出信号1.5秒后执行第一阶段失控保护
        'FS_LONG_ACTN': 1.0, // 长时间故障保护动作：1=RTH返航
        'FS_LONG_TIMEOUT': 5.0, // 长时间故障保护超时（秒）：执行第一阶段失控保护动作5秒内没有接收到信号，执行第二阶段
      },
    };
  }

  /// 获取PID参数预设（根据机架类型和翼展）
  static Map<WingspanCategory, Map<String, double>> _getPidPresets(
      FrameType frameType) {
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    final isY3Vtol =
        frameType == FrameType.y3VtolTail || frameType == FrameType.y3VtolVTail;

    if (isQuadPlane) {
      // QuadPlane PID预设（固定翼PID已在wingspanParameters中）
      if (isY3Vtol) {
        // Y3垂起PID预设（根据实际飞行参数文件）
        return {
          WingspanCategory.small: {
            // VTOL速率PID（根据实际参数文件调整）
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_RLL_D': 0.003, // 根据实际参数文件从0.01调整为0.003
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.8, // 根据实际参数文件从0.25调整为0.8
            'Q_A_RAT_YAW_I': 0.6, // 根据实际参数文件从0.15调整为0.6
            'Q_A_RAT_YAW_D': 0.05, // 根据实际参数文件从0.01调整为0.05
          },
          WingspanCategory.medium: {
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_RLL_D': 0.003, // 根据实际参数文件从0.01调整为0.003
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.8, // 根据实际参数文件从0.25调整为0.8
            'Q_A_RAT_YAW_I': 0.6, // 根据实际参数文件从0.15调整为0.6
            'Q_A_RAT_YAW_D': 0.05, // 根据实际参数文件从0.01调整为0.05
          },
          WingspanCategory.large: {
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_RLL_D': 0.003, // 根据实际参数文件从0.01调整为0.003
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.26, // 根据实际参数文件从0.15调整为0.26
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.8, // 根据实际参数文件从0.25调整为0.8
            'Q_A_RAT_YAW_I': 0.6, // 根据实际参数文件从0.15调整为0.6
            'Q_A_RAT_YAW_D': 0.05, // 根据实际参数文件从0.01调整为0.05
          },
        };
      } else {
        // 其他QuadPlane机型使用默认PID
        return {
          WingspanCategory.small: {
            // VTOL速率PID
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.15,
            'Q_A_RAT_RLL_D': 0.01,
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.15,
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.25,
            'Q_A_RAT_YAW_I': 0.15,
            'Q_A_RAT_YAW_D': 0.01,
          },
          WingspanCategory.medium: {
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.15,
            'Q_A_RAT_RLL_D': 0.01,
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.15,
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.25,
            'Q_A_RAT_YAW_I': 0.15,
            'Q_A_RAT_YAW_D': 0.01,
          },
          WingspanCategory.large: {
            'Q_A_RAT_RLL_P': 0.25,
            'Q_A_RAT_RLL_I': 0.15,
            'Q_A_RAT_RLL_D': 0.01,
            'Q_A_RAT_PIT_P': 0.25,
            'Q_A_RAT_PIT_I': 0.15,
            'Q_A_RAT_PIT_D': 0.01,
            'Q_A_RAT_YAW_P': 0.25,
            'Q_A_RAT_YAW_I': 0.15,
            'Q_A_RAT_YAW_D': 0.01,
          },
        };
      }
    } else {
      // 固定翼PID预设（已在wingspanParameters中，这里返回空）
      return {};
    }
  }

  /// 获取解锁安全参数预设（根据翼展）
  /// 各机型均预设 ARMING_RUDDER=2（方向舵向右解锁、向左上锁），与 ArduPilot 推荐一致
  static Map<WingspanCategory, Map<String, double>> _getArmingPresets() {
    return {
      WingspanCategory.small: {
        'ARMING_CHECK': 1.0, // 所有检查（1=所有检查，65535=所有检查项）
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
      WingspanCategory.medium: {
        'ARMING_CHECK': 1.0,
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
      WingspanCategory.large: {
        'ARMING_CHECK': 1.0,
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
    };
  }

  /// 获取导航参数预设（根据机架类型和翼展）
  static Map<WingspanCategory, Map<String, double>> _getNavigationPresets(
      FrameType frameType) {
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    if (isQuadPlane) {
      // QuadPlane导航参数（固定翼模式使用）
      return {
        WingspanCategory.small: {
          // WP_RADIUS 建议≈巡航速度下2秒航程；这里给一个随翼展递增的保守默认
          'WP_RADIUS': 20.0,
        },
        WingspanCategory.medium: {
          'WP_RADIUS': 30.0,
        },
        WingspanCategory.large: {
          'WP_RADIUS': 40.0,
        },
      };
    } else {
      // 固定翼导航参数
      return {
        WingspanCategory.small: {
          'WP_RADIUS': 20.0,
        },
        WingspanCategory.medium: {
          'WP_RADIUS': 30.0,
        },
        WingspanCategory.large: {
          'WP_RADIUS': 40.0,
        },
      };
    }
  }

  /// 获取垂起参数预设（根据机架类型和翼展）
  /// 根据ArduPilot官方文档和docs/ARDUPILOT_Y3_QUADPLANE_SETUP_GUIDE.md等文档设置
  static Map<WingspanCategory, Map<String, double>>? _getVtolPresets(
      FrameType frameType) {
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    if (!isQuadPlane) {
      // 非垂起机型，不返回垂起参数预设
      return null;
    }

    final isTiltRotor = frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    final isY3Vtol =
        frameType == FrameType.y3VtolTail || frameType == FrameType.y3VtolVTail;

    // 根据官方文档和验证参数文件设置预设参数
    if (isTiltRotor) {
      // 倾转旋翼机型（4+2倾转、两轴倾转）
      // 根据 h743-f80四转二垂起.param 验证参数进行微调
      return {
        WingspanCategory.small: {
          // 转换相关参数
          'Q_TRANSITION_MS': 4000.0, // 转换时间（毫秒）
          'Q_BACKTRANS_MS': 2500.0, // 反向转换时间（毫秒，小型飞机适当减小）
          'Q_TRAN_PIT_MAX': 2.0, // 转换最大俯仰角（度，小型飞机适当减小）
          'Q_TRANS_DECEL': 1.5, // 转换减速度（小型飞机适当减小）
          // 倾转相关参数
          'Q_TILT_MAX': 40.0, // 最大倾转角度（度，小型飞机适当减小）
          'Q_TILT_RATE_UP': 35.0, // 向上倾转速率（度/秒，小型飞机适当减小）
          'Q_TILT_RATE_DN': 20.0, // 向下倾转速率（度/秒），AI 校验建议 15–25 以利平稳与应急恢复
          'Q_TILT_FIX_ANGLE': 10.0, // 固定翼模式矢量控制角度（度），AI 校验建议 5–15 以提升推力效率
          'Q_TILT_YAW_ANGLE': 12.0, // 倾转偏航角度（度，小型飞机适当减小）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 15.0, // 辅助高度（米，小型飞机）
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.10, // 解锁后电机怠速转速（10%），必须小于Q_M_SPIN_MIN
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 6.0, // 最终降落高度（米，小型飞机适当减小）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_MODE': 1.0, // 返航模式（1=多旋翼返航，根据验证参数）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米，根据验证参数为0）
          'Q_VFWD_GAIN': 0.05, // 垂直前飞增益（根据验证参数）
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.4, // 悬停油门值（40%，官方推荐0.3-0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.medium: {
          // 转换相关参数（根据验证参数文件 h743-f80四转二垂起.param）
          'Q_TRANSITION_MS': 5000.0, // 转换时间（毫秒，根据验证参数）
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒，根据验证参数）
          'Q_TRAN_PIT_MAX': 3.0, // 转换最大俯仰角（度，根据验证参数）
          'Q_TRANS_DECEL': 2.0, // 转换减速度（根据验证参数）
          // 倾转相关参数（根据验证参数文件）
          'Q_TILT_MAX': 45.0, // 最大倾转角度（度，根据验证参数）
          'Q_TILT_RATE_UP': 40.0, // 向上倾转速率（度/秒，根据验证参数）
          'Q_TILT_RATE_DN': 20.0, // 向下倾转速率（度/秒），AI 校验建议 15–25 以利平稳与应急恢复
          'Q_TILT_FIX_ANGLE': 10.0, // 固定翼模式矢量控制角度（度），AI 校验建议 5–15 以提升推力效率
          'Q_TILT_YAW_ANGLE': 14.0, // 倾转偏航角度（度，根据验证参数）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米，中型飞机）
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.10, // 解锁后电机怠速转速（10%），必须小于Q_M_SPIN_MIN
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 8.0, // 最终降落高度（米）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_MODE': 1.0, // 返航模式（1=多旋翼返航，根据验证参数）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米，根据验证参数为0）
          'Q_VFWD_GAIN': 0.05, // 垂直前飞增益（根据验证参数）
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.5, // 悬停油门值（50%，官方推荐0.3-0.5，多旋翼默认0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.large: {
          // 转换相关参数
          'Q_TRANSITION_MS': 6000.0, // 转换时间（毫秒）
          'Q_BACKTRANS_MS': 3500.0, // 反向转换时间（毫秒，大型飞机适当增大）
          'Q_TRAN_PIT_MAX': 4.0, // 转换最大俯仰角（度，大型飞机适当增大）
          'Q_TRANS_DECEL': 2.5, // 转换减速度（大型飞机适当增大）
          // 倾转相关参数
          'Q_TILT_MAX': 50.0, // 最大倾转角度（度，大型飞机适当增大但不超过60）
          'Q_TILT_RATE_UP': 45.0, // 向上倾转速率（度/秒，大型飞机适当增大）
          'Q_TILT_RATE_DN': 20.0, // 向下倾转速率（度/秒），AI 校验建议 15–25 以利平稳与应急恢复
          'Q_TILT_FIX_ANGLE': 10.0, // 固定翼模式矢量控制角度（度），AI 校验建议 5–15 以提升推力效率
          'Q_TILT_YAW_ANGLE': 16.0, // 倾转偏航角度（度，大型飞机适当增大）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 25.0, // 辅助高度（米，大型飞机）
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.10, // 解锁后电机怠速转速（10%），必须小于Q_M_SPIN_MIN
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 10.0, // 最终降落高度（米，大型飞机适当增大）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 80.0, // 返航高度（米）
          'Q_RTL_MODE': 1.0, // 返航模式（1=多旋翼返航，根据验证参数）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米，根据验证参数为0）
          'Q_VFWD_GAIN': 0.05, // 垂直前飞增益（根据验证参数）
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.5, // 悬停油门值（50%，官方推荐0.3-0.5，多旋翼默认0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
      };
    } else if (isY3Vtol) {
      // Y3垂起机型（根据实际飞行参数文件更新）
      return {
        WingspanCategory.small: {
          // 转换相关参数
          'Q_TRANSITION_MS': 4000.0, // 转换时间（毫秒）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），模式转换高度保护
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.17, // 解锁后电机怠速转速（17%），必须小于Q_M_SPIN_MIN（0.2 - 0.03）
          'Q_M_SPIN_MIN': 0.20, // 飞行中电机最小转速（20%），必须大于Q_M_SPIN_ARM
          // 电机PWM参数
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值（根据实际参数文件从1100调整为1000）
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值（根据实际参数文件从1900调整为2000）
          // 倾转相关参数（Y3垂起使用倾转）
          'Q_TILT_RATE_DN': 45.0, // 向下倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_RATE_UP': 45.0, // 向上倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_FIX_ANGLE': 5.0, // 固定倾转角度（度，根据实际参数文件）
          'Q_TILT_FIX_GAIN': 0.5, // 固定倾转增益（根据实际参数文件）
          'Q_TILT_YAW_ANGLE': 10.0, // 倾转偏航角度（度，根据实际参数文件）
          // 转换相关参数
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒，根据实际参数文件）
          'Q_TRAN_PIT_MAX': 5.0, // 转换最大俯仰角（度，根据实际参数文件）
          'Q_TRANS_DECEL': 1.0, // 转换减速度（根据实际参数文件）
          'Q_VFWD_ALT': 3.0, // 垂直前飞高度（米，根据实际参数文件）
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益（根据实际参数文件）
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 8.0, // 最终降落高度（米）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.4, // 悬停油门值（40%，官方推荐0.3-0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒，根据实际参数文件）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.medium: {
          // 转换相关参数
          'Q_TRANSITION_MS': 3500.0, // 转换时间（毫秒，根据实际参数文件从5000调整为3500）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），模式转换高度保护
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.17, // 解锁后电机怠速转速（17%），必须小于Q_M_SPIN_MIN（0.2 - 0.03）
          'Q_M_SPIN_MIN': 0.20, // 飞行中电机最小转速（20%），必须大于Q_M_SPIN_ARM
          // 电机PWM参数
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值（根据实际参数文件从1100调整为1000）
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值（根据实际参数文件从1900调整为2000）
          // 倾转相关参数（Y3垂起使用倾转）
          'Q_TILT_RATE_DN': 45.0, // 向下倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_RATE_UP': 45.0, // 向上倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_FIX_ANGLE': 5.0, // 固定倾转角度（度，根据实际参数文件）
          'Q_TILT_FIX_GAIN': 0.5, // 固定倾转增益（根据实际参数文件）
          'Q_TILT_YAW_ANGLE': 10.0, // 倾转偏航角度（度，根据实际参数文件）
          // 转换相关参数
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒，根据实际参数文件）
          'Q_TRAN_PIT_MAX': 5.0, // 转换最大俯仰角（度，根据实际参数文件）
          'Q_TRANS_DECEL': 1.0, // 转换减速度（根据实际参数文件）
          'Q_VFWD_ALT': 3.0, // 垂直前飞高度（米，根据实际参数文件）
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益（根据实际参数文件）
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 8.0, // 最终降落高度（米）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.5, // 悬停油门值（50%，官方推荐0.3-0.5，多旋翼默认0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒，根据实际参数文件）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.large: {
          // 转换相关参数
          'Q_TRANSITION_MS': 6000.0, // 转换时间（毫秒）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），模式转换高度保护
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.17, // 解锁后电机怠速转速（17%），必须小于Q_M_SPIN_MIN（0.2 - 0.03）
          'Q_M_SPIN_MIN': 0.20, // 飞行中电机最小转速（20%），必须大于Q_M_SPIN_ARM
          // 电机PWM参数
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值（根据实际参数文件从1100调整为1000）
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值（根据实际参数文件从1900调整为2000）
          // 倾转相关参数（Y3垂起使用倾转）
          'Q_TILT_RATE_DN': 45.0, // 向下倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_RATE_UP': 45.0, // 向上倾转速率（度/秒，根据实际参数文件）
          'Q_TILT_FIX_ANGLE': 5.0, // 固定倾转角度（度，根据实际参数文件）
          'Q_TILT_FIX_GAIN': 0.5, // 固定倾转增益（根据实际参数文件）
          'Q_TILT_YAW_ANGLE': 10.0, // 倾转偏航角度（度，根据实际参数文件）
          // 转换相关参数
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒，根据实际参数文件）
          'Q_TRAN_PIT_MAX': 5.0, // 转换最大俯仰角（度，根据实际参数文件）
          'Q_TRANS_DECEL': 1.0, // 转换减速度（根据实际参数文件）
          'Q_VFWD_ALT': 3.0, // 垂直前飞高度（米，根据实际参数文件）
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益（根据实际参数文件）
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.3, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 8.0, // 最终降落高度（米）
          // 盘旋相关参数
          'Q_LOIT_SPEED': 300.0, // 盘旋速度（厘米/秒，3 m/s）
          // 返航相关参数
          'Q_RTL_ALT': 100.0, // 返航高度（米）
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.5, // 悬停油门值（50%，官方推荐0.3-0.5，多旋翼默认0.5）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒，根据实际参数文件）
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
      };
    } else {
      // 标准QuadPlane机型（4+1垂起等）
      return {
        WingspanCategory.small: {
          // 转换相关参数
          'Q_TRANSITION_MS': 5000.0, // 转换时间（毫秒），根据验证文件调整为5000
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒），根据验证文件
          'Q_TRANS_DECEL': 2.0, // 转换减速度，根据验证文件从3调整为2
          'Q_TRAN_PIT_MAX': 3.0, // 转换最大俯仰角（度），根据验证文件
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 8.0, // 辅助速度（m/s），根据验证文件从10调整为8
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），AI 校验建议 15–20 以提供转换高度保护
          'Q_ASSIST_DELAY': 0.5, // 辅助延迟（秒），根据验证文件
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.12, // 解锁后电机怠速转速（12%），必须小于Q_M_SPIN_MIN（0.15 - 0.03）
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.5, // 最终降落速度（m/s），根据验证文件
          'Q_LAND_FINAL_ALT': 6.0, // 最终降落高度（米），根据验证文件从8调整为6
          'Q_LAND_ALTCHG': 0.2, // 降落高度变化率，根据验证文件
          'Q_LAND_ICE_CUT': 1.0, // 降落ICE切断，根据验证文件
          // 盘旋相关参数
          'Q_LOIT_SPEED': 500.0, // 盘旋速度（厘米/秒，5 m/s），根据验证文件从300调整为500
          'Q_LOIT_ACC_MAX': 250.0, // 盘旋最大加速度（厘米/秒²），根据验证文件
          'Q_LOIT_ANG_MAX': 15.0, // 盘旋最大角度（度），根据验证文件
          'Q_LOIT_BRK_ACCEL': 50.0, // 盘旋制动加速度（厘米/秒²），根据验证文件
          'Q_LOIT_BRK_DELAY': 1.0, // 盘旋制动延迟（秒），根据验证文件
          'Q_LOIT_BRK_JERK': 250.0, // 盘旋制动急动度，根据验证文件
          // 航点导航参数（新增）
          'Q_WP_SPEED': 500.0, // 航点导航速度（厘米/秒，5 m/s），根据验证文件
          'Q_WP_SPEED_UP': 250.0, // 航点上升速度（厘米/秒，2.5 m/s），根据验证文件
          'Q_WP_SPEED_DN': 150.0, // 航点下降速度（厘米/秒，1.5 m/s），根据验证文件
          'Q_WP_RADIUS': 200.0, // 航点半径（厘米，2米），根据验证文件
          'Q_WP_ACCEL': 100.0, // 航点加速度（厘米/秒²），根据验证文件
          'Q_WP_ACCEL_Z': 100.0, // 航点Z轴加速度（厘米/秒²），根据验证文件
          'Q_WP_JERK': 1.0, // 航点急动度，根据验证文件
          'Q_WP_TER_MARGIN': 10.0, // 航点地形边距（米），根据验证文件
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_ALT_MIN': 45.0, // 返航最小高度（米），根据验证文件
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米），根据验证文件从3调整为0
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益，根据验证文件保持0
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.253, // 悬停油门值（25.3%），根据验证文件精细调校值从0.4调整为0.253
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值，根据验证文件
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值，根据验证文件
          'Q_M_PWM_TYPE': 5.0, // 电机PWM类型，根据验证文件
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.medium: {
          // 转换相关参数
          'Q_TRANSITION_MS': 5000.0, // 转换时间（毫秒）
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒）
          'Q_TRANS_DECEL': 2.0, // 转换减速度
          'Q_TRAN_PIT_MAX': 3.0, // 转换最大俯仰角（度）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 8.0, // 辅助速度（m/s），根据验证文件调整为8
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），AI 校验建议 15–20 以提供转换高度保护
          'Q_ASSIST_DELAY': 0.5, // 辅助延迟（秒）
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.12, // 解锁后电机怠速转速（12%），必须小于Q_M_SPIN_MIN（0.15 - 0.03）
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.5, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 6.0, // 最终降落高度（米），根据验证文件调整为6
          'Q_LAND_ALTCHG': 0.2, // 降落高度变化率
          'Q_LAND_ICE_CUT': 1.0, // 降落ICE切断
          // 盘旋相关参数
          'Q_LOIT_SPEED': 500.0, // 盘旋速度（厘米/秒，5 m/s），根据验证文件调整为500
          'Q_LOIT_ACC_MAX': 250.0, // 盘旋最大加速度（厘米/秒²）
          'Q_LOIT_ANG_MAX': 15.0, // 盘旋最大角度（度）
          'Q_LOIT_BRK_ACCEL': 50.0, // 盘旋制动加速度（厘米/秒²）
          'Q_LOIT_BRK_DELAY': 1.0, // 盘旋制动延迟（秒）
          'Q_LOIT_BRK_JERK': 250.0, // 盘旋制动急动度
          // 航点导航参数（新增）
          'Q_WP_SPEED': 500.0, // 航点导航速度（厘米/秒，5 m/s）
          'Q_WP_SPEED_UP': 250.0, // 航点上升速度（厘米/秒，2.5 m/s）
          'Q_WP_SPEED_DN': 150.0, // 航点下降速度（厘米/秒，1.5 m/s）
          'Q_WP_RADIUS': 200.0, // 航点半径（厘米，2米）
          'Q_WP_ACCEL': 100.0, // 航点加速度（厘米/秒²）
          'Q_WP_ACCEL_Z': 100.0, // 航点Z轴加速度（厘米/秒²）
          'Q_WP_JERK': 1.0, // 航点急动度
          'Q_WP_TER_MARGIN': 10.0, // 航点地形边距（米）
          // 返航相关参数
          'Q_RTL_ALT': 50.0, // 返航高度（米）
          'Q_RTL_ALT_MIN': 45.0, // 返航最小高度（米），根据验证文件
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米）
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.3, // 悬停油门值（30%，中型机型适中值）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值
          'Q_M_PWM_TYPE': 5.0, // 电机PWM类型
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
        WingspanCategory.large: {
          // 转换相关参数
          'Q_TRANSITION_MS': 6000.0, // 转换时间（毫秒）
          'Q_BACKTRANS_MS': 3000.0, // 反向转换时间（毫秒）
          'Q_TRANS_DECEL': 2.0, // 转换减速度
          'Q_TRAN_PIT_MAX': 3.0, // 转换最大俯仰角（度）
          // 辅助相关参数
          'Q_ASSIST_ANGLE': 30.0, // 辅助角度（度）
          'Q_ASSIST_SPEED': 10.0, // 辅助速度（m/s）
          'Q_ASSIST_ALT': 20.0, // 辅助高度（米），AI 校验建议 15–20 以提供转换高度保护
          'Q_ASSIST_DELAY': 0.5, // 辅助延迟（秒）
          // PreArm必需参数
          'Q_M_SPIN_ARM': 0.12, // 解锁后电机怠速转速（12%），必须小于Q_M_SPIN_MIN（0.15 - 0.03）
          'Q_M_SPIN_MIN': 0.15, // 飞行中电机最小转速（15%），必须大于Q_M_SPIN_ARM
          // 降落相关参数
          'Q_LAND_FINAL_SPD': 0.5, // 最终降落速度（m/s）
          'Q_LAND_FINAL_ALT': 6.0, // 最终降落高度（米），根据验证文件调整为6
          'Q_LAND_ALTCHG': 0.2, // 降落高度变化率
          'Q_LAND_ICE_CUT': 1.0, // 降落ICE切断
          // 盘旋相关参数
          'Q_LOIT_SPEED': 500.0, // 盘旋速度（厘米/秒，5 m/s），根据验证文件调整为500
          'Q_LOIT_ACC_MAX': 250.0, // 盘旋最大加速度（厘米/秒²）
          'Q_LOIT_ANG_MAX': 15.0, // 盘旋最大角度（度）
          'Q_LOIT_BRK_ACCEL': 50.0, // 盘旋制动加速度（厘米/秒²）
          'Q_LOIT_BRK_DELAY': 1.0, // 盘旋制动延迟（秒）
          'Q_LOIT_BRK_JERK': 250.0, // 盘旋制动急动度
          // 航点导航参数（新增）
          'Q_WP_SPEED': 500.0, // 航点导航速度（厘米/秒，5 m/s）
          'Q_WP_SPEED_UP': 250.0, // 航点上升速度（厘米/秒，2.5 m/s）
          'Q_WP_SPEED_DN': 150.0, // 航点下降速度（厘米/秒，1.5 m/s）
          'Q_WP_RADIUS': 200.0, // 航点半径（厘米，2米）
          'Q_WP_ACCEL': 100.0, // 航点加速度（厘米/秒²）
          'Q_WP_ACCEL_Z': 100.0, // 航点Z轴加速度（厘米/秒²）
          'Q_WP_JERK': 1.0, // 航点急动度
          'Q_WP_TER_MARGIN': 10.0, // 航点地形边距（米）
          // 返航相关参数
          'Q_RTL_ALT': 100.0, // 返航高度（米）
          'Q_RTL_ALT_MIN': 45.0, // 返航最小高度（米），根据验证文件
          'Q_RTL_MODE': 2.0, // 返航模式（2=自动选择）
          // 垂直速度相关参数
          // 前向速度相关参数
          'Q_VFWD_ALT': 0.0, // 垂直前飞高度（米）
          'Q_VFWD_GAIN': 0.0, // 垂直前飞增益
          // 电机相关参数
          'Q_M_SPIN_MAX': 0.95, // 电机最大转速（95%）
          'Q_M_THST_HOVER': 0.4, // 悬停油门值（40%，大型机型）
          'Q_M_HOVER_LEARN': 2.0, // 悬停学习（2秒）
          'Q_M_PWM_MIN': 1000.0, // 电机最小PWM值
          'Q_M_PWM_MAX': 2000.0, // 电机最大PWM值
          'Q_M_PWM_TYPE': 5.0, // 电机PWM类型
          // 角度相关参数
          'Q_ANGLE_MAX': 4500.0, // 多旋翼模式最大角度（度×100，45度）
        },
      };
    }
  }

  /// 获取抛飞参数预设（根据机架类型和翼展）
  /// 根据ArduPilot官方文档和docs/ARDUPILOT_FRAME_PARAMETERS.md等文档设置
  static Map<WingspanCategory, Map<String, double>>? _getLaunchPresets(
      FrameType frameType) {
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    if (isQuadPlane) {
      // 垂起固定翼使用垂起相关的抛飞参数，这里返回null（垂起参数已在vtolParameters中）
      return null;
    }

    // 普通固定翼抛飞/起飞/返航/降落参数预设
    return {
      WingspanCategory.small: {
        // 小型翼展：根据 ARWING-h743-air-ap463.param 实测飞行无问题参数
        'LAUNCH_SPEED': 9.0, // 抛飞速度（m/s）
        'LAUNCH_ALT': 18.0, // 抛飞高度（米）
        // 起飞相关参数（ARWING 实测）
        'TKOFF_ALT': 100.0,
        'TKOFF_DIST': 200.0,
        'TKOFF_LVL_ALT': 50.0,
        'TKOFF_LVL_PITCH': 20.0,
        'TKOFF_THR_MAX': 85.0,
        'TKOFF_THR_MINACC': 3.0,
        // 返航相关参数（ARWING 实测）
        'RTL_ALTITUDE': 110.0,
        'RTL_AUTOLAND': 0.0,
        'RTL_RADIUS': 0.0,
        // 降落相关参数（ARWING 实测）
        'TECS_LAND_ARSPD': -1.0,
        'TECS_LAND_THR': -1.0,
        'LAND_PF_ARSPD': 0.0,
        // 导航相关参数（ARWING 实测）
        'WP_LOITER_RAD': 80.0,
        'NAVL1_PERIOD': 40.0,
      },
      WingspanCategory.medium: {
        // 中型翼展：按翼展递进（基于 ARWING 小型实测）
        'LAUNCH_SPEED': 12.0,
        'LAUNCH_ALT': 25.0,
        // 起飞相关参数（递进）
        'TKOFF_ALT': 100.0,
        'TKOFF_DIST': 250.0,
        'TKOFF_LVL_ALT': 50.0,
        'TKOFF_LVL_PITCH': 20.0,
        'TKOFF_THR_MAX': 88.0,
        'TKOFF_THR_MINACC': 6.0,
        // 返航相关参数（递进）
        'RTL_ALTITUDE': 115.0,
        'RTL_AUTOLAND': 0.0,
        'RTL_RADIUS': 0.0,
        // 降落相关参数（与小型一致：无空速计方案）
        'TECS_LAND_ARSPD': -1.0,
        'TECS_LAND_THR': -1.0,
        'LAND_PF_ARSPD': 0.0,
        // 导航相关参数（递进）
        'WP_LOITER_RAD': 80.0,
        'NAVL1_PERIOD': 42.0,
      },
      WingspanCategory.large: {
        // 大型翼展：按翼展递进（基于 ARWING 小型实测）
        'LAUNCH_SPEED': 15.0,
        'LAUNCH_ALT': 35.0,
        // 起飞相关参数（递进）
        'TKOFF_ALT': 100.0,
        'TKOFF_DIST': 300.0,
        'TKOFF_LVL_ALT': 50.0,
        'TKOFF_LVL_PITCH': 20.0,
        'TKOFF_THR_MAX': 90.0,
        'TKOFF_THR_MINACC': 10.0,
        // 返航相关参数（递进）
        'RTL_ALTITUDE': 130.0,
        'RTL_AUTOLAND': 0.0,
        'RTL_RADIUS': 0.0,
        // 降落相关参数（与中小型一致：无空速计方案）
        'TECS_LAND_ARSPD': -1.0,
        'TECS_LAND_THR': -1.0,
        'LAND_PF_ARSPD': 0.0,
        // 导航相关参数（递进）
        'WP_LOITER_RAD': 80.0,
        'NAVL1_PERIOD': 48.0,
      },
    };
  }

  // ============ AET-H743-Air 配置方法（定时器分配：组1(S1), 组2(S2-S3), 组3(S4-S6), 组4(S7-S10)） ============

  /// 单发平尾配置（Air版本）
  /// 定时器组1(S1): Throttle(电调)
  /// 定时器组2(S2-S3): 副翼左、副翼右(舵机)
  /// 定时器组3(S4-S6): 升降舵、方向舵(舵机), None
  /// 定时器组4(S7-S10): None(禁用)
  static FrameParameterConfig _getSingleEngineTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        for (int i = 7; i <= 10; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 9.0,
          'LAUNCH_ALT': 18.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 12.0,
          'LAUNCH_ALT': 25.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 15.0,
          'LAUNCH_ALT': 35.0,
        },
      },
    );
  }

  /// 单发V尾配置（Air版本）
  /// 定时器组1(S1): Throttle(电调)
  /// 定时器组2(S2-S3): 副翼左、副翼右(舵机)
  /// 定时器组3(S4-S6): VTail左、VTail右(舵机), None
  /// 定时器组4(S7-S10): None(禁用)
  static FrameParameterConfig _getSingleEngineVTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineVTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        for (int i = 7; i <= 10; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 9.0,
          'LAUNCH_ALT': 18.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 12.0,
          'LAUNCH_ALT': 25.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 15.0,
          'LAUNCH_ALT': 35.0,
        },
      },
    );
  }

  /// 单发飞翼配置（Air版本）
  /// 定时器组1(S1): Throttle(电调)
  /// 定时器组2(S2-S3): Elevon左、Elevon右(舵机)
  /// 定时器组3(S4-S6): None(禁用)
  /// 定时器组4(S7-S10): None(禁用)
  static FrameParameterConfig _getSingleEngineFlyingWingConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.singleEngineFlyingWing,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 1, // Flying Wing
        'ELEVON_OUTPUT': 1,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle（油门）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 77,
            description: 'Elevon左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 78,
            description: 'Elevon右',
            physicalConnection: '舵机'),
        for (int i = 4; i <= 10; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 8.0,
          'LAUNCH_ALT': 15.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 11.0,
          'LAUNCH_ALT': 22.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 14.0,
          'LAUNCH_ALT': 30.0,
        },
      },
    );
  }

  /// 双发平尾配置（Air版本）
  /// 定时器组1(S1): Throttle左(电调)
  /// 定时器组2(S2-S3): Throttle右(电调), None(保持同组为电调)
  /// 定时器组3(S4-S6): 副翼左(舵机), 副翼右(舵机), 升降舵(舵机)
  /// 定时器组4(S7-S10): 方向舵(舵机), None, None, None
  static FrameParameterConfig _getTwinEngineTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.twinEngineTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle左（左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 70,
            description: 'Throttle右（右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 0,
            description: 'None（禁用，组2必须同协议）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        for (int i = 8; i <= 10; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
        },
      },
    );
  }

  /// 双发V尾配置（Air版本）
  /// 定时器组1(S1): Throttle左(电调)
  /// 定时器组2(S2-S3): Throttle右(电调), None(保持同组为电调)
  /// 定时器组3(S4-S6): 副翼左(舵机), 副翼右(舵机), VTail左(舵机)
  /// 定时器组4(S7-S10): VTail右(舵机), None, None, None
  static FrameParameterConfig _getTwinEngineVTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.twinEngineVTail,
      baseParameters: {
        'Q_ENABLE': 0,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 70,
            description: 'Throttle左（左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 70,
            description: 'Throttle右（右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 0,
            description: 'None（禁用，组2必须同协议）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
        for (int i = 8; i <= 10; i++)
          ServoChannelConfig(
              servoNumber: i,
              function: 0,
              description: 'None（禁用）',
              physicalConnection: '-'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          ..._getCommonFixedWingParameters(WingspanCategory.small),
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
        },
        WingspanCategory.medium: {
          ..._getCommonFixedWingParameters(WingspanCategory.medium),
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
        },
        WingspanCategory.large: {
          ..._getCommonFixedWingParameters(WingspanCategory.large),
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
        },
      },
    );
  }

  /// Y3垂起配置（Air版本）- 前双发倾转，尾部电机固定
  /// 定时器组1(S1): Motor4(电调) - Y3的第三个电机（尾部固定，Function 36）
  /// 定时器组2(S2-S3): Motor1(电调), Motor2(电调) - Y3的前两个电机（可倾转）
  /// 定时器组3(S4-S6): 倾转舵机左(舵机), 倾转舵机右(舵机), None(空)
  /// 定时器组4(S7-S10): 副翼左(舵机), 副翼右(舵机), 尾翼左(舵机), 尾翼右(舵机) - V尾和平尾自行调配
  static FrameParameterConfig _getY3VtolTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.y3VtolTail,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 7, // Y3型（根据实际参数文件）
        'Q_FRAME_TYPE': 1, // Y3型
        'Q_TILT_TYPE': 2, // 可变倾斜（根据实际参数文件）
        'Q_TILT_MASK':
            3, // 仅Motor1(Function 33)和Motor2(Function 34)可倾转（二进制0011 = 1+2 = 3，基于Function编号而非通道编号）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 36,
            description: 'Motor4（Y3尾部固定电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 33,
            description: 'Motor1（Y3右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 34,
            description: 'Motor2（Y3左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 75,
            description: 'TiltMotorLeft（倾转舵机左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 76,
            description: 'TiltMotorRight（倾转舵机右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（空）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 9,
            function: 19,
            description: 'Elevator（升降舵）/VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 10,
            function: 21,
            description: 'Rudder（方向舵）/VTail右',
            physicalConnection: '舵机'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
        },
      },
    );
  }

  /// Y3垂起(V尾)配置（Air版本）- 前双发倾转，尾部电机固定
  /// 定时器组1(S1): Motor4(电调) - Y3的第三个电机（尾部固定，Function 36）
  /// 定时器组2(S2-S3): Motor1(电调), Motor2(电调) - Y3的前两个电机（可倾转）
  /// 定时器组3(S4-S6): 倾转舵机左(舵机), 倾转舵机右(舵机), None(空)
  /// 定时器组4(S7-S10): 副翼左(舵机), 副翼右(舵机), VTail左(舵机), VTail右(舵机)
  static FrameParameterConfig _getY3VtolVTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.y3VtolVTail,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 2, // V-Tail
        'Q_FRAME_CLASS': 7, // Y3型（根据实际参数文件）
        'Q_FRAME_TYPE': 1, // Y3型
        'Q_TILT_TYPE': 2, // 可变倾斜（根据实际参数文件）
        'Q_TILT_MASK':
            3, // 仅Motor1(Function 33)和Motor2(Function 34)可倾转（二进制0011 = 1+2 = 3，基于Function编号而非通道编号）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 36,
            description: 'Motor4（Y3尾部固定电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 33,
            description: 'Motor1（Y3右电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 34,
            description: 'Motor2（Y3左电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 75,
            description: 'TiltMotorLeft（倾转舵机左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 76,
            description: 'TiltMotorRight（倾转舵机右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（空）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 9,
            function: 79,
            description: 'VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 10,
            function: 80,
            description: 'VTail右',
            physicalConnection: '舵机'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
          'Q_TILT_MAX': 60.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }

  /// 4+1垂起（平尾）配置（Air版本）
  /// 定时器组1(S1): Motor1(电调)
  /// 定时器组2(S2-S3): Motor2(电调), Motor3(电调)
  /// 定时器组3(S4-S6): Motor4(电调), Throttle尾部推进(电调), None(保持同组为电调)
  /// 定时器组4(S7-S10): 升降舵(舵机), 方向舵(舵机), 副翼左(舵机), 副翼右(舵机)
  static FrameParameterConfig _get4Plus1VtolTailConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.fourPlusOneVtol,
      baseParameters: {
        'Q_ENABLE': 1,
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼
        'Q_FRAME_TYPE': 1, // X型
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 33,
            description: 'Motor1（四旋翼右前）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 34,
            description: 'Motor2（四旋翼左后）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 35,
            description: 'Motor3（四旋翼左前）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 36,
            description: 'Motor4（四旋翼右后）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 70,
            description: 'Throttle（尾部推进）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（禁用，组3必须同协议）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 9,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 10,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
        },
      },
    );
  }

  /// 4+2倾转配置（Air版本）
  /// 定时器组1(S1): 副翼左(舵机)
  /// 定时器组2(S2-S3): 倾转舵机左(舵机), 倾转舵机右(舵机)
  /// 定时器组3(S4-S6): 副翼右(舵机), 尾翼(舵机), None(空) - V尾和平尾自行调配
  /// 定时器组4(S7-S10): Motor1(电调), Motor2(电调), Motor3(电调), Motor4(电调)
  static FrameParameterConfig _get4Plus2TiltConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.fourPlusTwoTilt,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼
        'Q_FRAME_TYPE': 1, // X型
        'Q_TILT_TYPE': 0, // 连续可变倾斜（Continuous）
        'Q_TILT_MASK': 5, // 电机1与3可倾转（右前+左前，二进制0101）
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 75,
            description: 'TiltMotorLeft（倾转舵机左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 76,
            description: 'TiltMotorRight（倾转舵机右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 19,
            description: 'Elevator（升降舵）/VTail左',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（空）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 33,
            description: 'Motor1（电机1）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 34,
            description: 'Motor2（电机2）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 9,
            function: 35,
            description: 'Motor3（电机3）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 10,
            function: 36,
            description: 'Motor4（电机4）',
            physicalConnection: '电调'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
          'Q_TILT_MAX': 60.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }

  /// 两轴倾转配置（Air版本）
  /// 定时器组1(S1): Motor1左倾转(电调)
  /// 定时器组2(S2-S3): Motor2右倾转(电调), None(保持同组为电调)
  /// 定时器组3(S4-S6): 副翼左(舵机), 副翼右(舵机), None
  /// 定时器组4(S7-S10): 倾转左舵机(舵机), 倾转右舵机(舵机), None, None
  static FrameParameterConfig _get2AxisTiltConfigForAir() {
    return FrameParameterConfig(
      frameType: FrameType.twoAxisTilt,
      baseParameters: {
        'Q_ENABLE': 1,
        'Q_TILT_ENABLE': 1, // 启用倾转功能（ArduPilot官方参数）
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 0,
        'Q_FRAME_CLASS': 1, // X型四旋翼（两轴倾转基于四旋翼布局）
        'Q_FRAME_TYPE': 1, // X型
        'Q_TILT_TYPE': 0, // 连续可变倾斜（Continuous）
        'Q_TILT_MASK': 3, // 电机1和2可倾转
        'Q_TILT_YAW_ANGLE': 10,
      },
      servoChannels: [
        const ServoChannelConfig(
            servoNumber: 1,
            function: 33,
            description: 'Motor1（左倾转电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 2,
            function: 34,
            description: 'Motor2（右倾转电机）',
            physicalConnection: '电调'),
        const ServoChannelConfig(
            servoNumber: 3,
            function: 0,
            description: 'None（禁用，组2必须同协议）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 4,
            function: 4,
            description: 'Aileron（副翼左）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 5,
            function: 4,
            description: 'Aileron（副翼右）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 6,
            function: 0,
            description: 'None（禁用）',
            physicalConnection: '-'),
        const ServoChannelConfig(
            servoNumber: 7,
            function: 75,
            description: 'TiltMotorLeft（左倾转舵机）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 8,
            function: 76,
            description: 'TiltMotorRight（右倾转舵机）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 9,
            function: 19,
            description: 'Elevator（升降舵）',
            physicalConnection: '舵机'),
        const ServoChannelConfig(
            servoNumber: 10,
            function: 21,
            description: 'Rudder（方向舵）',
            physicalConnection: '舵机'),
      ],
      wingspanParameters: {
        WingspanCategory.small: {
          'LAUNCH_SPEED': 10.0,
          'LAUNCH_ALT': 20.0,
          'Q_TRANSITION_MS': 4000.0,
          'Q_TILT_MAX': 45.0,
        },
        WingspanCategory.medium: {
          'LAUNCH_SPEED': 13.0,
          'LAUNCH_ALT': 28.0,
          'Q_TRANSITION_MS': 5000.0,
          'Q_TILT_MAX': 60.0,
        },
        WingspanCategory.large: {
          'LAUNCH_SPEED': 16.0,
          'LAUNCH_ALT': 38.0,
          'Q_TRANSITION_MS': 6000.0,
          'Q_TILT_MAX': 90.0,
        },
      },
    );
  }
}

/// Rover/Boat机架类型
/// 参考QGC的APMAirframeComponentController.h和ArduPilot参数定义
enum RoverFrameType {
  rover('地面车辆', 1, -1, 'assets/images/frames/rover.svg'),
  boat('水面船只', 2, -1, 'assets/images/frames/boat.svg'),
  balanceBot('平衡机器人', 3, -1, null);

  final String name;
  final int frameClass; // FRAME_CLASS值 (1=Rover, 2=Boat, 3=BalanceBot)
  final int frameType; // FRAME_TYPE值 (-1表示该固件类型不区分FRAME_TYPE)
  final String? imageAsset; // 图片资源路径

  const RoverFrameType(
      this.name, this.frameClass, this.frameType, this.imageAsset);

  /// 从FRAME_CLASS推断Rover机架类型
  static RoverFrameType? fromFrameClass(int? frameClass) {
    if (frameClass == null) return null;

    for (var type in RoverFrameType.values) {
      if (type.frameClass == frameClass) {
        return type;
      }
    }
    return null;
  }

  /// 获取机架类型显示名称
  String get displayName => name;

  /// 获取图片资源路径
  String? get imagePath => imageAsset;
}

/// Rover/Boat `FRAME_TYPE`，与 ArduPilot `AP_MotorsUGV::frame_type` 一致
/// （libraries/AR_Motors/AP_MotorsUGV.h）。
/// 阿克曼/舵机转向、差速履带等 **不是** 单独的 `FRAME_TYPE` 取值，使用 **0（默认）**
/// 并在输出页配置 `SERVOn_FUNCTION`（如 GroundSteering、Throttle、Throttle Left/Right）。
enum RoverFrameMode {
  undefined(0, '未定义'),
  omni3(1, '三轮全向 (Omni3)'),
  omniX(2, '四轮全向 X (OmniX)'),
  omniPlus(3, '四轮全向 Plus (OmniPlus)'),
  omni3Mecanum(4, '三轮麦克纳姆 (Omni3Mecanum)');

  final int value;
  final String name;
  const RoverFrameMode(this.value, this.name);

  /// 从值获取转向类型
  static RoverFrameMode? fromValue(int? value) {
    if (value == null) return null;
    for (var mode in RoverFrameMode.values) {
      if (mode.value == value) return mode;
    }
    return null;
  }

  /// 获取显示名称
  String get displayName => name;
}

/// 多轴机架类型
enum CopterFrameType {
  quadPlus('四轴Plus型', 0, 1),
  quadX('四轴X型', 1, 1),
  quadWide('四轴宽V型', 2, 1),
  quadHTail('四轴H尾', 3, 1),
  quadVTail('四轴V尾', 4, 1),
  quadATail('四轴A尾', 5, 1),
  hexPlus('六轴Plus型', 0, 2),
  hexX('六轴X型', 1, 2),
  octa('八轴Plus型', 0, 3),
  octaX('八轴X型', 1, 3),
  octaQuad('八轴同轴Plus型', 0, 4),
  octaQuadX('八轴同轴X型', 1, 4),
  y6('Y6A型', 0, 5),
  y6B('Y6B型', 10, 5),
  y6F('Y6F型', 11, 5),
  tri('三轴', 0, 7);

  final String name;
  final int frameType; // FRAME_TYPE值
  final int frameClass; // FRAME_CLASS值

  const CopterFrameType(this.name, this.frameType, this.frameClass);

  /// 从FRAME_CLASS和FRAME_TYPE推断机架类型
  static CopterFrameType? fromFrameParams(int? frameClass, int? frameType) {
    if (frameClass == null || frameType == null) return null;

    // ArduPilot Tri 主要通过 FRAME_CLASS=7 区分，FRAME_TYPE 常不参与。
    if (frameClass == CopterFrameType.tri.frameClass) {
      return CopterFrameType.tri;
    }

    for (var type in CopterFrameType.values) {
      if (type.frameClass == frameClass && type.frameType == frameType) {
        return type;
      }
    }
    return null;
  }
}

/// 多轴尺寸分类
enum CopterSizeCategory {
  small('小型', '< 1kg, < 300mm'),
  medium('中型', '1-3kg, 300-600mm'),
  large('大型', '> 3kg, > 600mm');

  final String label;
  final String range;
  const CopterSizeCategory(this.label, this.range);
}

/// 多轴预设舵机通道：S1-S8 对应 Motor1-8，function 33-40
List<({int servoNumber, int function})> _getCopterServoChannelsForFrame(
  CopterFrameType frameType,
) {
  final motorCount = switch (frameType) {
    CopterFrameType.quadPlus ||
    CopterFrameType.quadX ||
    CopterFrameType.quadWide ||
    CopterFrameType.quadATail ||
    CopterFrameType.quadVTail ||
    CopterFrameType.quadHTail =>
      4,
    CopterFrameType.y6 ||
    CopterFrameType.y6B ||
    CopterFrameType.y6F ||
    CopterFrameType.hexPlus ||
    CopterFrameType.hexX =>
      6,
    CopterFrameType.octa ||
    CopterFrameType.octaX ||
    CopterFrameType.octaQuad ||
    CopterFrameType.octaQuadX =>
      8,
    CopterFrameType.tri => 3,
  };
  return List.generate(
    motorCount,
    (i) => (servoNumber: i + 1, function: 33 + i), // 33=Motor1, 34=Motor2...
  );
}

/// 多轴机架Parameter configuration
class CopterFrameParameterConfig {
  final CopterFrameType frameType;
  final Map<String, dynamic> baseParameters; // FRAME_CLASS, FRAME_TYPE
  final Map<CopterSizeCategory, Map<String, double>> sizeParameters; // 尺寸相关参数
  final Map<CopterSizeCategory, Map<String, double>>? motorParameters; // 电机参数
  final Map<CopterSizeCategory, Map<String, double>>? pidParameters; // PID参数
  final Map<CopterSizeCategory, Map<String, double>>? filterParameters; // 滤波器参数
  final Map<CopterSizeCategory, Map<String, double>>? safetyParameters; // 安全参数
  final Map<CopterSizeCategory, Map<String, double>>?
      navigationParameters; // 导航参数
  final Map<CopterSizeCategory, Map<String, double>>? armingParameters; // 解锁参数

  const CopterFrameParameterConfig({
    required this.frameType,
    required this.baseParameters,
    required this.sizeParameters,
    this.motorParameters,
    this.pidParameters,
    this.filterParameters,
    this.safetyParameters,
    this.navigationParameters,
    this.armingParameters,
  });

  /// 预设电机通道分配（Motor1→S1, Motor2→S2...）
  List<({int servoNumber, int function})> get servoChannels =>
      _getCopterServoChannelsForFrame(frameType);

  /// 获取指定尺寸的参数值
  Map<String, double> getParametersForSize(CopterSizeCategory size) {
    return sizeParameters[size] ?? {};
  }

  /// 获取所有参数（基本参数 + 尺寸相关参数 + 预设舵机通道）。
  /// [firmwareVersion] 如 `V4.6.3`；[fcParameters] 用于过滤飞控不存在的参数名。
  Map<String, double> getAllParameters(
    CopterSizeCategory size, {
    String? firmwareVersion,
    Map<String, dynamic>? fcParameters,
  }) {
    final allParams = <String, double>{};

    // 添加预设舵机通道（Motor1→S1, Motor2→S2...）
    for (final ch in servoChannels) {
      allParams['SERVO${ch.servoNumber}_FUNCTION'] = ch.function.toDouble();
    }

    // 添加基本参数
    baseParameters.forEach((key, value) {
      if (value is num) {
        allParams[key] = value.toDouble();
      }
    });

    // 添加尺寸相关参数
    final sizeParams = getParametersForSize(size);
    allParams.addAll(sizeParams);

    // 添加电机参数
    if (motorParameters != null) {
      final motorParams = motorParameters![size] ?? {};
      allParams.addAll(motorParams);
    }

    // 添加PID参数
    if (pidParameters != null) {
      final pidParams = pidParameters![size] ?? {};
      allParams.addAll(pidParams);
    }

    // 添加滤波器参数
    if (filterParameters != null) {
      final filterParams = filterParameters![size] ?? {};
      allParams.addAll(filterParams);
    }

    // 添加安全参数
    if (safetyParameters != null) {
      final safetyParams = safetyParameters![size] ?? {};
      allParams.addAll(safetyParams);
    }

    // 添加导航参数
    if (navigationParameters != null) {
      final navParams = navigationParameters![size] ?? {};
      allParams.addAll(navParams);
    }

    // 添加解锁参数
    if (armingParameters != null) {
      final armingParams = armingParameters![size] ?? {};
      allParams.addAll(armingParams);
    }

    return ApCopterPresetAdapter.adapt(
      canonical: allParams,
      version: ApFirmwareVersion.parse(firmwareVersion),
      fcParameters: fcParameters,
    );
  }
}

/// 多轴参数预设管理�?
class CopterFrameParameterPreset {
  /// 根据飞控型号、机架类型获取参数配�?
  static CopterFrameParameterConfig? getConfig({
    required FlightControllerModel fcModel,
    required CopterFrameType frameType,
  }) {
    // 根据机架类型获取基础配置
    final baseConfig = _getBaseConfig(frameType);

    // 添加预设参数
    return _addPresetParameters(baseConfig, frameType);
  }

  /// 获取基础配置
  static CopterFrameParameterConfig _getBaseConfig(CopterFrameType frameType) {
    return CopterFrameParameterConfig(
      frameType: frameType,
      baseParameters: {
        'FRAME_CLASS': frameType.frameClass,
        'FRAME_TYPE': frameType.frameType,
      },
      sizeParameters: {
        CopterSizeCategory.small: {},
        CopterSizeCategory.medium: {},
        CopterSizeCategory.large: {},
      },
    );
  }

  /// 添加预设参数
  static CopterFrameParameterConfig _addPresetParameters(
    CopterFrameParameterConfig baseConfig,
    CopterFrameType frameType,
  ) {
    return CopterFrameParameterConfig(
      frameType: baseConfig.frameType,
      baseParameters: baseConfig.baseParameters,
      sizeParameters: baseConfig.sizeParameters,
      motorParameters: _getMotorPresets(frameType),
      pidParameters: _getPidPresets(frameType),
      filterParameters: _getFilterPresets(frameType),
      safetyParameters: _getSafetyPresets(frameType),
      navigationParameters: _getNavigationPresets(frameType),
      armingParameters: _getArmingPresets(),
    );
  }

  /// 获取电机参数预设
  static Map<CopterSizeCategory, Map<String, double>> _getMotorPresets(
      CopterFrameType frameType) {
    return {
      CopterSizeCategory.small: {
        'MOT_PWM_MIN': 1000.0,
        'MOT_PWM_MAX': 2000.0,
        'MOT_THST_EXPO': 0.35,
        'MOT_YAW_HEADROOM': 80.0,
      },
      CopterSizeCategory.medium: {
        'MOT_PWM_MIN': 1000.0,
        'MOT_PWM_MAX': 2000.0,
        'MOT_THST_EXPO': 0.4,
        'MOT_YAW_HEADROOM': 100.0,
      },
      CopterSizeCategory.large: {
        'MOT_PWM_MIN': 1000.0,
        'MOT_PWM_MAX': 2000.0,
        'MOT_THST_EXPO': 0.5,
        'MOT_YAW_HEADROOM': 120.0,
      },
    };
  }

  /// 获取PID参数预设（根据尺寸，ArduCopter ATC_RAT_*）
  static Map<CopterSizeCategory, Map<String, double>> _getPidPresets(
      CopterFrameType frameType) {
    return {
      CopterSizeCategory.small: {
        'ATC_RAT_RLL_P': 0.12,
        'ATC_RAT_RLL_I': 0.12,
        'ATC_RAT_RLL_D': 0.003,
        'ATC_RAT_PIT_P': 0.12,
        'ATC_RAT_PIT_I': 0.12,
        'ATC_RAT_PIT_D': 0.003,
        'ATC_RAT_YAW_P': 0.2,
        'ATC_RAT_YAW_I': 0.02,
      },
      CopterSizeCategory.medium: {
        'ATC_RAT_RLL_P': 0.1,
        'ATC_RAT_RLL_I': 0.1,
        'ATC_RAT_RLL_D': 0.003,
        'ATC_RAT_PIT_P': 0.1,
        'ATC_RAT_PIT_I': 0.1,
        'ATC_RAT_PIT_D': 0.003,
        'ATC_RAT_YAW_P': 0.18,
        'ATC_RAT_YAW_I': 0.02,
      },
      CopterSizeCategory.large: {
        'ATC_RAT_RLL_P': 0.08,
        'ATC_RAT_RLL_I': 0.08,
        'ATC_RAT_RLL_D': 0.002,
        'ATC_RAT_PIT_P': 0.08,
        'ATC_RAT_PIT_I': 0.08,
        'ATC_RAT_PIT_D': 0.002,
        'ATC_RAT_YAW_P': 0.15,
        'ATC_RAT_YAW_I': 0.015,
      },
    };
  }

  /// 获取滤波器参数预设（根据螺旋桨大小）
  static Map<CopterSizeCategory, Map<String, double>> _getFilterPresets(
      CopterFrameType frameType) {
    return {
      CopterSizeCategory.small: {
        'ATC_RAT_RLL_FLTT': 20.0,
        'ATC_RAT_PIT_FLTT': 20.0,
        'INS_GYRO_FILTER': 40.0,
        'INS_ACCEL_FILTER': 20.0,
      },
      CopterSizeCategory.medium: {
        'ATC_RAT_RLL_FLTT': 15.0,
        'ATC_RAT_PIT_FLTT': 15.0,
        'INS_GYRO_FILTER': 30.0,
        'INS_ACCEL_FILTER': 15.0,
      },
      CopterSizeCategory.large: {
        'ATC_RAT_RLL_FLTT': 10.0,
        'ATC_RAT_PIT_FLTT': 10.0,
        'INS_GYRO_FILTER': 20.0,
        'INS_ACCEL_FILTER': 10.0,
      },
    };
  }

  /// 获取安全参数预设
  static Map<CopterSizeCategory, Map<String, double>> _getSafetyPresets(
      CopterFrameType frameType) {
    return {
      CopterSizeCategory.small: {
        'ANGLE_MAX': 4500.0, // 度×100，45°
        'PILOT_SPEED_UP': 300.0, // cm/s
        'PILOT_SPEED_DN': 200.0,
      },
      CopterSizeCategory.medium: {
        'ANGLE_MAX': 4000.0, // 度×100，40°
        'PILOT_SPEED_UP': 250.0,
        'PILOT_SPEED_DN': 150.0,
      },
      CopterSizeCategory.large: {
        'ANGLE_MAX': 3500.0, // 度×100，35°
        'PILOT_SPEED_UP': 200.0,
        'PILOT_SPEED_DN': 100.0,
      },
    };
  }

  /// 获取导航参数预设
  static Map<CopterSizeCategory, Map<String, double>> _getNavigationPresets(
      CopterFrameType frameType) {
    return {
      CopterSizeCategory.small: {
        'WPNAV_SPEED': 500.0, // cm/s
        'WPNAV_RADIUS': 200.0, // cm
        'RTL_ALT': 1000.0, // cm
      },
      CopterSizeCategory.medium: {
        'WPNAV_SPEED': 800.0,
        'WPNAV_RADIUS': 300.0,
        'RTL_ALT': 1500.0,
      },
      CopterSizeCategory.large: {
        'WPNAV_SPEED': 1000.0,
        'WPNAV_RADIUS': 400.0,
        'RTL_ALT': 2000.0,
      },
    };
  }

  /// 获取解锁参数预设（通用，不区分尺寸�?
  /// 各机型均预设 ARMING_RUDDER=2（方向舵向右解锁、向左上锁），与 ArduPilot 推荐一致
  static Map<CopterSizeCategory, Map<String, double>> _getArmingPresets() {
    return {
      CopterSizeCategory.small: {
        'ARMING_CHECK': 1.0, // 所有检�?
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
      CopterSizeCategory.medium: {
        'ARMING_CHECK': 1.0,
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
      CopterSizeCategory.large: {
        'ARMING_CHECK': 1.0,
        'ARMING_RUDDER': 2.0, // 预设：2=方向舵向右解锁，向左上锁（各机型统一）
      },
    };
  }
}
