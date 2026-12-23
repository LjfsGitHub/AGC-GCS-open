/// ROVER/车船Parameter configuration数据模型
///
/// 参考 ArduPilot Rover 4.6.x 固件参数定义
/// 支持类型：阿克曼转向车、差速履带车、全向轮车、船艇

import '../utils/app_text.dart';
import '../utils/config_data_i18n.dart';

/// 车船主类型（第一级选择）
enum RoverMainType {
  ackermann('阿克曼转向车', 'Ackermann Steering', '前轮转向+后驱/四驱，常见RC车和真车'),
  skidSteering('差速履带车', 'Skid Steering', '左右独立驱动，原地转向，如坦克/挖掘机'),
  omni('全向轮车', 'Omni/Mecanum', '麦克纳姆轮/全向轮，可横向移动'),
  boat('船艇', 'Boat', '水上船只，舵机控制方向');

  final String labelZh;
  final String labelEn;
  final String description;

  const RoverMainType(this.labelZh, this.labelEn, this.description);
}

/// 转向/驱动方式（阿克曼和差速履带用）
enum RoverSteeringType {
  frontWheel('前轮转向', 'Front Steering', 0, '前轮转向，操控稳定'),
  rearWheel('后轮转向', 'Rear Steering', 1, '后轮转向，转弯半径小'),
  fourWheel('四轮转向', '4WS', 2, '四轮均可转向，机动性强'),
  tracked('履带差速', 'Tracked', 3, '履带差速转向，越野能力强');

  final String labelZh;
  final String labelEn;
  final int typeValue;
  final String description;

  const RoverSteeringType(
      this.labelZh, this.labelEn, this.typeValue, this.description);
}

/// 全向轮类型
enum OmniFrameType {
  omni3('Omni3 三轮全向', 'Omni3', 1, '三轮全向布局，转弯半径小，可原地掉头'),
  omniX('OmniX 四轮X型', 'OmniX', 2, '四轮麦克纳姆X型布置，可横移、斜行并旋转'),
  omniPlus('OmniPlus 四轮Plus型', 'OmniPlus', 3, '四轮麦克纳姆Plus型，与X型辊子方向组合不同'),
  omni3Mecanum('Omni3Mecanum 三轮麦克纳姆', 'Omni3Mecanum', 4, '三轮麦克纳姆/全向组合');

  final String labelZh;
  final String labelEn;
  final int frameTypeValue;
  final String description;

  const OmniFrameType(
      this.labelZh, this.labelEn, this.frameTypeValue, this.description);
}

/// 尺寸分类
enum RoverSizeCategory {
  small('小型', 'Small', '1/16-1/18 RC车', '2-5kg', '电动', '高速灵活\n适合3-5m/s'),
  medium('中型', 'Medium', '1/8-1/10 RC车', '5-15kg', '电动/油动', '平衡型\n适合5-8m/s'),
  large('大型', 'Large', '工业车/农用', '50kg+', '油动/电动', '低速高扭矩\n适合1-3m/s'),
  boatSmall('小型船', 'Small Boat', '1-5kg船', '电动', '快速响应', '适合5-10m/s'),
  boatLarge('大型船', 'Large Boat', '5kg+船', '油动/电动', '稳定型', '适合3-8m/s');

  final String labelZh;
  final String labelEn;
  final String sizeRange;
  final String weightRange;
  final String powerType;
  final String characteristics;

  const RoverSizeCategory(
    this.labelZh,
    this.labelEn,
    this.sizeRange,
    this.weightRange,
    this.powerType,
    this.characteristics,
  );

  bool get isBoat => this == boatSmall || this == boatLarge;
}

/// 驱动方式（阿克曼转向车用）
enum RoverDriveType {
  frontDrive('前驱', 'Front Drive', '前轮驱动，转向精准'),
  rearDrive('后驱', 'Rear Drive', '后轮驱动，操控灵活'),
  fourDrive('四驱', '4WD', '四轮驱动，抓地力强');

  final String labelZh;
  final String labelEn;
  final String description;

  const RoverDriveType(this.labelZh, this.labelEn, this.description);
}

/// 舵机通道配置
class ServoChannelConfig {
  final int servoNumber;
  final int function;
  final String description;
  final String physicalConnection;

  const ServoChannelConfig({
    required this.servoNumber,
    required this.function,
    required this.description,
    required this.physicalConnection,
  });
}

/// 完整机型配置标识
class RoverConfigKey {
  final RoverMainType mainType;
  final RoverSizeCategory sizeCategory;
  final RoverSteeringType? steeringType; // 阿克曼和差速用
  final RoverDriveType? driveType; // 阿克曼用
  final OmniFrameType? omniType; // 全向轮用

  const RoverConfigKey.ackermann(
      this.sizeCategory, this.steeringType, this.driveType)
      : mainType = RoverMainType.ackermann,
        omniType = null;

  const RoverConfigKey.skidSteering(this.sizeCategory)
      : mainType = RoverMainType.skidSteering,
        steeringType = null,
        driveType = null,
        omniType = null;

  const RoverConfigKey.omni(this.omniType, this.sizeCategory)
      : mainType = RoverMainType.omni,
        steeringType = null,
        driveType = null;

  const RoverConfigKey.boat(this.sizeCategory)
      : mainType = RoverMainType.boat,
        steeringType = null,
        driveType = null,
        omniType = null;

  String get displayName {
    switch (mainType) {
      case RoverMainType.ackermann:
        final steering = steeringType?.labelZh ?? '前轮转向';
        final steeringEn = steeringType?.labelEn ?? 'Front steering';
        final drive = driveType?.labelZh ?? '后驱';
        final driveEn = driveType?.labelEn ?? 'Rear drive';
        return AppText.tr(
          '${sizeCategory.labelZh}阿克曼($steering/$drive)',
          '${sizeCategory.labelEn} Ackermann ($steeringEn / $driveEn)',
        );
      case RoverMainType.skidSteering:
        return AppText.tr(
          '${sizeCategory.labelZh}履带/差速',
          '${sizeCategory.labelEn} Skid steering',
        );
      case RoverMainType.omni:
        return AppText.tr(
          '${sizeCategory.labelZh}${omniType?.labelZh ?? '全向轮'}',
          '${sizeCategory.labelEn} ${omniType?.labelEn ?? 'Omni'}',
        );
      case RoverMainType.boat:
        return AppText.tr(
          '${sizeCategory.labelZh}艇',
          '${sizeCategory.labelEn} boat',
        );
    }
  }

  String get detailedDescription {
    final baseZh = '${sizeCategory.sizeRange} | ${sizeCategory.weightRange} | '
        '${sizeCategory.powerType}';
    final baseEn = '${cfgText(sizeCategory.sizeRange)} | '
        '${sizeCategory.weightRange} | ${cfgText(sizeCategory.powerType)}';
    switch (mainType) {
      case RoverMainType.ackermann:
        return AppText.tr(
          '$baseZh\n${steeringType?.description ?? ''}\n'
              '${driveType?.description ?? ''}',
          '$baseEn\n${cfgText(steeringType?.description) ?? ''}\n'
              '${cfgText(driveType?.description) ?? ''}',
        );
      case RoverMainType.skidSteering:
        return AppText.tr(
          '$baseZh\n${mainType.description}',
          '$baseEn\n${cfgText(mainType.description)}',
        );
      case RoverMainType.omni:
        return AppText.tr(
          '$baseZh\n${omniType?.description ?? ''}',
          '$baseEn\n${cfgText(omniType?.description) ?? ''}',
        );
      case RoverMainType.boat:
        return AppText.tr(
          '$baseZh\n${sizeCategory.characteristics}',
          '$baseEn\n${cfgText(sizeCategory.characteristics)}',
        );
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RoverConfigKey &&
        other.mainType == mainType &&
        other.sizeCategory == sizeCategory &&
        other.steeringType == steeringType &&
        other.driveType == driveType &&
        other.omniType == omniType;
  }

  @override
  int get hashCode =>
      Object.hash(mainType, sizeCategory, steeringType, driveType, omniType);
}

/// ROVERParameter configuration（完整版）
class RoverParameterConfig {
  final RoverConfigKey key;

  // 所有参数分类存储
  final Map<String, double> baseParams; // FRAME_CLASS, FRAME_TYPE
  final Map<String, double> pidParams; // ATC_STR_RAT_*, ATC_SPEED_*
  final Map<String, double> filterParams; // ATC_*_FLTT, INS_GYRO_FILTER
  final Map<String, double> navigationParams; // NAVL1_*
  final Map<String, double>
      throttleParams; // TRIM_THROTTLE, CRUISE_THROTTLE, MOT_THR_*
  final Map<String, double>
      speedParams; // WP_SPEED, CRUISE_SPEED, ATC_ACCEL_MAX, ATC_DECEL_MAX
  final Map<String, double> turnParams; // TURN_RADIUS, ATC_TURN_MAX_G
  final Map<String, double> servoParams; // SERVO*_FUNCTION, SERVO*_MIN/MAX/TRIM
  final Map<String, double> failsafeParams; // FS_THR_VALUE, FS_ACTION
  final Map<String, double> brakeParams; // ATC_BRAKE, BRAKE_RATE
  final Map<String, double> otherParams; // WP_RADIUS, WP_OVERSHOOT等

  final List<ServoChannelConfig> servoChannels;

  const RoverParameterConfig({
    required this.key,
    required this.baseParams,
    required this.pidParams,
    required this.filterParams,
    required this.navigationParams,
    required this.throttleParams,
    required this.speedParams,
    required this.turnParams,
    required this.servoParams,
    required this.failsafeParams,
    required this.brakeParams,
    required this.otherParams,
    required this.servoChannels,
  });

  /// 获取指定配置的完整参数
  static RoverParameterConfig? getConfig(RoverConfigKey key) {
    switch (key.mainType) {
      case RoverMainType.ackermann:
        return _getAckermannConfig(
            key.sizeCategory, key.steeringType!, key.driveType!);
      case RoverMainType.skidSteering:
        return _getSkidSteeringConfig(key.sizeCategory);
      case RoverMainType.omni:
        return _getOmniConfig(key.omniType!, key.sizeCategory);
      case RoverMainType.boat:
        return _getBoatConfig(key.sizeCategory);
    }
  }

  /// 获取所有参数的扁平映射（用于Apply）
  Map<String, double> get allParams {
    return {
      ...baseParams,
      ...pidParams,
      ...filterParams,
      ...navigationParams,
      ...throttleParams,
      ...speedParams,
      ...turnParams,
      ...servoParams,
      ...failsafeParams,
      ...brakeParams,
      ...otherParams,
    };
  }

  /// 获取参数数量
  int get paramCount => allParams.length;

  // ==================== 阿克曼转向车配置 ====================
  static RoverParameterConfig _getAckermannConfig(
    RoverSizeCategory size,
    RoverSteeringType steering,
    RoverDriveType drive,
  ) {
    return RoverParameterConfig(
      key: RoverConfigKey.ackermann(size, steering, drive),
      baseParams: _getAckermannBaseParams(size, steering),
      pidParams: _getAckermannPidParams(size),
      filterParams: _getAckermannFilterParams(size),
      navigationParams: _getAckermannNavigationParams(size),
      throttleParams: _getAckermannThrottleParams(size),
      speedParams: _getAckermannSpeedParams(size),
      turnParams: _getAckermannTurnParams(size),
      servoParams: _getAckermannServoParams(steering),
      failsafeParams: _getAckermannFailsafeParams(size),
      brakeParams: _getAckermannBrakeParams(size),
      otherParams: _getAckermannOtherParams(size),
      servoChannels: _getAckermannServoChannels(steering, drive),
    );
  }

  // ==================== 差速履带车配置 ====================
  static RoverParameterConfig _getSkidSteeringConfig(RoverSizeCategory size) {
    return RoverParameterConfig(
      key: RoverConfigKey.skidSteering(size),
      baseParams: _getSkidBaseParams(size),
      pidParams: _getSkidPidParams(size),
      filterParams: _getSkidFilterParams(size),
      navigationParams: _getSkidNavigationParams(size),
      throttleParams: _getSkidThrottleParams(size),
      speedParams: _getSkidSpeedParams(size),
      turnParams: _getSkidTurnParams(size),
      servoParams: _getSkidServoParams(),
      failsafeParams: _getSkidFailsafeParams(size),
      brakeParams: _getSkidBrakeParams(size),
      otherParams: _getSkidOtherParams(size),
      servoChannels: _getSkidServoChannels(),
    );
  }

  // ==================== 全向轮车配置 ====================
  static RoverParameterConfig _getOmniConfig(
      OmniFrameType omniType, RoverSizeCategory size) {
    return RoverParameterConfig(
      key: RoverConfigKey.omni(omniType, size),
      baseParams: _getOmniBaseParams(omniType),
      pidParams: _getOmniPidParams(size),
      filterParams: _getOmniFilterParams(size),
      navigationParams: _getOmniNavigationParams(size),
      throttleParams: _getOmniThrottleParams(size),
      speedParams: _getOmniSpeedParams(size),
      turnParams: _getOmniTurnParams(size),
      servoParams: _getOmniServoParams(),
      failsafeParams: _getOmniFailsafeParams(size),
      brakeParams: _getOmniBrakeParams(size),
      otherParams: _getOmniOtherParams(size),
      servoChannels: _getOmniServoChannels(omniType),
    );
  }

  // ==================== 船艇配置 ====================
  static RoverParameterConfig _getBoatConfig(RoverSizeCategory size) {
    return RoverParameterConfig(
      key: RoverConfigKey.boat(size),
      baseParams: _getBoatBaseParams(size),
      pidParams: _getBoatPidParams(size),
      filterParams: _getBoatFilterParams(size),
      navigationParams: _getBoatNavigationParams(size),
      throttleParams: _getBoatThrottleParams(size),
      speedParams: _getBoatSpeedParams(size),
      turnParams: _getBoatTurnParams(size),
      servoParams: _getBoatServoParams(),
      failsafeParams: _getBoatFailsafeParams(size),
      brakeParams: {}, // 船无刹车
      otherParams: _getBoatOtherParams(size),
      servoChannels: _getBoatServoChannels(),
    );
  }

  // ==================== 阿克曼 - 基础参数 ====================
  static Map<String, double> _getAckermannBaseParams(
    RoverSizeCategory size,
    RoverSteeringType steering,
  ) {
    return {
      'FRAME_CLASS': 1.0, // Ground Rover
      'FRAME_TYPE': 0.0, // 阿克曼用0
      'WHEEL_TRACK': size == RoverSizeCategory.small
          ? 0.25
          : size == RoverSizeCategory.medium
              ? 0.35
              : 1.2,
      'WHEELBASE': size == RoverSizeCategory.small
          ? 0.35
          : size == RoverSizeCategory.medium
              ? 0.5
              : 2.0,
    };
  }

  // ==================== 阿克曼 - PID参数 ====================
  static Map<String, double> _getAckermannPidParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          // 转向PID - 小型车响应快
          'ATC_STR_RAT_P': 1.5,
          'ATC_STR_RAT_I': 0.5,
          'ATC_STR_RAT_D': 0.0,
          'ATC_STR_RAT_IMAX': 1.0,
          'ATC_STR_RAT_FF': 0.0,
          // 速度PID
          'ATC_SPEED_P': 0.2,
          'ATC_SPEED_I': 0.2,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 1.0,
          // 角度P
          'ATC_ANG_LIM_TC': 1.0,
        };
      case RoverSizeCategory.medium:
        return {
          'ATC_STR_RAT_P': 1.0,
          'ATC_STR_RAT_I': 0.3,
          'ATC_STR_RAT_D': 0.01,
          'ATC_STR_RAT_IMAX': 1.0,
          'ATC_STR_RAT_FF': 0.0,
          'ATC_SPEED_P': 0.15,
          'ATC_SPEED_I': 0.15,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 1.0,
          'ATC_ANG_LIM_TC': 1.0,
        };
      case RoverSizeCategory.large:
        return {
          'ATC_STR_RAT_P': 0.8,
          'ATC_STR_RAT_I': 0.2,
          'ATC_STR_RAT_D': 0.01,
          'ATC_STR_RAT_IMAX': 0.8,
          'ATC_STR_RAT_FF': 0.0,
          'ATC_SPEED_P': 0.1,
          'ATC_SPEED_I': 0.1,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 0.8,
          'ATC_ANG_LIM_TC': 2.0,
        };
      default:
        return {
          'ATC_STR_RAT_P': 1.0,
          'ATC_STR_RAT_I': 0.3,
          'ATC_STR_RAT_D': 0.0,
          'ATC_STR_RAT_IMAX': 1.0,
          'ATC_SPEED_P': 0.15,
          'ATC_SPEED_I': 0.15,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 1.0,
        };
    }
  }

  // ==================== 阿克曼 - 滤波器参数 ====================
  static Map<String, double> _getAckermannFilterParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'ATC_STR_RAT_FLTT': 10.0,
          'ATC_STR_RAT_FLTE': 10.0,
          'ATC_STR_RAT_FLTD': 10.0,
          'INS_GYRO_FILTER': 40.0,
        };
      case RoverSizeCategory.medium:
        return {
          'ATC_STR_RAT_FLTT': 8.0,
          'ATC_STR_RAT_FLTE': 8.0,
          'ATC_STR_RAT_FLTD': 8.0,
          'INS_GYRO_FILTER': 30.0,
        };
      case RoverSizeCategory.large:
        return {
          'ATC_STR_RAT_FLTT': 5.0,
          'ATC_STR_RAT_FLTE': 5.0,
          'ATC_STR_RAT_FLTD': 5.0,
          'INS_GYRO_FILTER': 20.0,
        };
      default:
        return {
          'ATC_STR_RAT_FLTT': 8.0,
          'ATC_STR_RAT_FLTE': 8.0,
          'ATC_STR_RAT_FLTD': 8.0,
          'INS_GYRO_FILTER': 30.0,
        };
    }
  }

  // ==================== 阿克曼 - 导航参数 ====================
  static Map<String, double> _getAckermannNavigationParams(
      RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'NAVL1_PERIOD': 8.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
        };
      case RoverSizeCategory.medium:
        return {
          'NAVL1_PERIOD': 10.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
        };
      case RoverSizeCategory.large:
        return {
          'NAVL1_PERIOD': 15.0,
          'NAVL1_DAMPING': 0.8,
          'NAVL1_XTRACK_I': 0.015,
        };
      default:
        return {
          'NAVL1_PERIOD': 10.0,
          'NAVL1_DAMPING': 0.75,
          'NAVL1_XTRACK_I': 0.02,
        };
    }
  }

  // ==================== 阿克曼 - 油门参数 ====================
  static Map<String, double> _getAckermannThrottleParams(
      RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'TRIM_THROTTLE': 0.0,
          'CRUISE_THROTTLE': 30.0,
          'MOT_THR_MIN': 0.0,
          'MOT_THR_MAX': 100.0,
        };
      case RoverSizeCategory.medium:
        return {
          'TRIM_THROTTLE': 0.0,
          'CRUISE_THROTTLE': 35.0,
          'MOT_THR_MIN': 0.0,
          'MOT_THR_MAX': 100.0,
        };
      case RoverSizeCategory.large:
        return {
          'TRIM_THROTTLE': 5.0,
          'CRUISE_THROTTLE': 40.0,
          'MOT_THR_MIN': 0.0,
          'MOT_THR_MAX': 100.0,
        };
      default:
        return {
          'TRIM_THROTTLE': 0.0,
          'CRUISE_THROTTLE': 35.0,
          'MOT_THR_MIN': 0.0,
          'MOT_THR_MAX': 100.0,
        };
    }
  }

  // ==================== 阿克曼 - 速度参数 ====================
  static Map<String, double> _getAckermannSpeedParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'WP_SPEED': 4.0,
          'CRUISE_SPEED': 5.0,
          'ATC_ACCEL_MAX': 5.0,
          'ATC_DECEL_MAX': 8.0,
        };
      case RoverSizeCategory.medium:
        return {
          'WP_SPEED': 6.0,
          'CRUISE_SPEED': 8.0,
          'ATC_ACCEL_MAX': 4.0,
          'ATC_DECEL_MAX': 6.0,
        };
      case RoverSizeCategory.large:
        return {
          'WP_SPEED': 3.0,
          'CRUISE_SPEED': 4.0,
          'ATC_ACCEL_MAX': 2.0,
          'ATC_DECEL_MAX': 3.0,
        };
      default:
        return {
          'WP_SPEED': 5.0,
          'CRUISE_SPEED': 6.0,
          'ATC_ACCEL_MAX': 3.0,
          'ATC_DECEL_MAX': 5.0,
        };
    }
  }

  // ==================== 阿克曼 - 转向参数 ====================
  static Map<String, double> _getAckermannTurnParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'TURN_RADIUS': 0.6,
          'ATC_TURN_MAX_G': 1.0,
        };
      case RoverSizeCategory.medium:
        return {
          'TURN_RADIUS': 0.8,
          'ATC_TURN_MAX_G': 0.8,
        };
      case RoverSizeCategory.large:
        return {
          'TURN_RADIUS': 3.0,
          'ATC_TURN_MAX_G': 0.5,
        };
      default:
        return {
          'TURN_RADIUS': 1.0,
          'ATC_TURN_MAX_G': 0.8,
        };
    }
  }

  // ==================== 阿克曼 - SERVO参数 ====================
  static Map<String, double> _getAckermannServoParams(
      RoverSteeringType steering) {
    // 阿克曼：SERVO1=GroundSteering(26), SERVO3=Throttle(70)
    return {
      'SERVO1_FUNCTION': 26.0, // GroundSteering
      'SERVO3_FUNCTION': 70.0, // Throttle
    };
  }

  // ==================== 阿克曼 - 失控保护参数 ====================
  static Map<String, double> _getAckermannFailsafeParams(
      RoverSizeCategory size) {
    return {
      'FS_THR_VALUE': 950.0,
      'FS_ACTION': 1.0, // RTL
      'FS_TIMEOUT': 5.0,
    };
  }

  // ==================== 阿克曼 - 刹车参数 ====================
  static Map<String, double> _getAckermannBrakeParams(RoverSizeCategory size) {
    return {
      'ATC_BRAKE': 1.0, // 启用刹车
      'BRAKE_RATE': size == RoverSizeCategory.large ? 30.0 : 50.0,
    };
  }

  // ==================== 阿克曼 - 其他参数 ====================
  static Map<String, double> _getAckermannOtherParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'WP_RADIUS': 1.0,
          'WP_OVERSHOOT': 0.5,
          'PIVOT_TURN_ANGLE': 60.0,
        };
      case RoverSizeCategory.medium:
        return {
          'WP_RADIUS': 1.5,
          'WP_OVERSHOOT': 1.0,
          'PIVOT_TURN_ANGLE': 60.0,
        };
      case RoverSizeCategory.large:
        return {
          'WP_RADIUS': 3.0,
          'WP_OVERSHOOT': 2.0,
          'PIVOT_TURN_ANGLE': 90.0,
        };
      default:
        return {
          'WP_RADIUS': 2.0,
          'WP_OVERSHOOT': 1.0,
          'PIVOT_TURN_ANGLE': 60.0,
        };
    }
  }

  // ==================== 阿克曼 - 舵机通道配置 ====================
  static List<ServoChannelConfig> _getAckermannServoChannels(
    RoverSteeringType steering,
    RoverDriveType drive,
  ) {
    return const [
      ServoChannelConfig(
        servoNumber: 1,
        function: 26,
        description: '转向舵机 (GroundSteering)',
        physicalConnection: '连接转向舵机/转向器',
      ),
      ServoChannelConfig(
        servoNumber: 2,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
      ServoChannelConfig(
        servoNumber: 3,
        function: 70,
        description: '油门/电机 (Throttle)',
        physicalConnection: '连接ESC电调',
      ),
      ServoChannelConfig(
        servoNumber: 4,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
    ];
  }

  // ==================== 差速履带车配置方法 ====================
  static Map<String, double> _getSkidBaseParams(RoverSizeCategory size) {
    return {
      'FRAME_CLASS': 1.0,
      'FRAME_TYPE': 0.0,
      'WHEEL_TRACK': size == RoverSizeCategory.small
          ? 0.2
          : size == RoverSizeCategory.medium
              ? 0.3
              : 1.0,
      'PIVOT_TURN_RATE': 90.0,
    };
  }

  static Map<String, double> _getSkidPidParams(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
        return {
          'ATC_STR_RAT_P': 1.8,
          'ATC_STR_RAT_I': 0.6,
          'ATC_STR_RAT_D': 0.0,
          'ATC_STR_RAT_IMAX': 1.0,
          'ATC_STR_RAT_FF': 0.0,
          'ATC_SPEED_P': 0.25,
          'ATC_SPEED_I': 0.25,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 1.0,
        };
      case RoverSizeCategory.medium:
        return {
          'ATC_STR_RAT_P': 1.2,
          'ATC_STR_RAT_I': 0.4,
          'ATC_STR_RAT_D': 0.01,
          'ATC_STR_RAT_IMAX': 1.0,
          'ATC_STR_RAT_FF': 0.0,
          'ATC_SPEED_P': 0.2,
          'ATC_SPEED_I': 0.2,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 1.0,
        };
      case RoverSizeCategory.large:
        return {
          'ATC_STR_RAT_P': 1.0,
          'ATC_STR_RAT_I': 0.3,
          'ATC_STR_RAT_D': 0.01,
          'ATC_STR_RAT_IMAX': 0.8,
          'ATC_STR_RAT_FF': 0.0,
          'ATC_SPEED_P': 0.15,
          'ATC_SPEED_I': 0.15,
          'ATC_SPEED_D': 0.0,
          'ATC_SPEED_IMAX': 0.8,
        };
      default:
        return {
          'ATC_STR_RAT_P': 1.2,
          'ATC_STR_RAT_I': 0.4,
          'ATC_STR_RAT_D': 0.0,
          'ATC_SPEED_P': 0.2,
          'ATC_SPEED_I': 0.2,
        };
    }
  }

  static Map<String, double> _getSkidFilterParams(RoverSizeCategory size) {
    return _getAckermannFilterParams(size);
  }

  static Map<String, double> _getSkidNavigationParams(RoverSizeCategory size) {
    // 差速转向可以原地转，导航参数更激进
    return {
      'NAVL1_PERIOD': size == RoverSizeCategory.small
          ? 6.0
          : size == RoverSizeCategory.medium
              ? 8.0
              : 12.0,
      'NAVL1_DAMPING': 0.7,
      'NAVL1_XTRACK_I': 0.03,
    };
  }

  static Map<String, double> _getSkidThrottleParams(RoverSizeCategory size) {
    return _getAckermannThrottleParams(size);
  }

  static Map<String, double> _getSkidSpeedParams(RoverSizeCategory size) {
    return _getAckermannSpeedParams(size);
  }

  static Map<String, double> _getSkidTurnParams(RoverSizeCategory size) {
    return {
      'TURN_RADIUS': 0.1, // 可原地转
      'ATC_TURN_MAX_G': size == RoverSizeCategory.small
          ? 2.0
          : size == RoverSizeCategory.medium
              ? 1.5
              : 1.0,
    };
  }

  static Map<String, double> _getSkidServoParams() {
    // 差速：SERVO1=ThrottleLeft(73), SERVO3=ThrottleRight(74)
    return {
      'SERVO1_FUNCTION': 73.0, // ThrottleLeft
      'SERVO3_FUNCTION': 74.0, // ThrottleRight
    };
  }

  static Map<String, double> _getSkidFailsafeParams(RoverSizeCategory size) {
    return _getAckermannFailsafeParams(size);
  }

  static Map<String, double> _getSkidBrakeParams(RoverSizeCategory size) {
    return _getAckermannBrakeParams(size);
  }

  static Map<String, double> _getSkidOtherParams(RoverSizeCategory size) {
    return {
      'WP_RADIUS': size == RoverSizeCategory.small
          ? 0.8
          : size == RoverSizeCategory.medium
              ? 1.2
              : 2.5,
      'WP_OVERSHOOT': size == RoverSizeCategory.small
          ? 0.3
          : size == RoverSizeCategory.medium
              ? 0.5
              : 1.0,
    };
  }

  static List<ServoChannelConfig> _getSkidServoChannels() {
    return const [
      ServoChannelConfig(
        servoNumber: 1,
        function: 73,
        description: '左电机 (ThrottleLeft)',
        physicalConnection: '连接左电机ESC',
      ),
      ServoChannelConfig(
        servoNumber: 2,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
      ServoChannelConfig(
        servoNumber: 3,
        function: 74,
        description: '右电机 (ThrottleRight)',
        physicalConnection: '连接右电机ESC',
      ),
      ServoChannelConfig(
        servoNumber: 4,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
    ];
  }

  // ==================== 全向轮车配置方法 ====================
  static Map<String, double> _getOmniBaseParams(OmniFrameType omniType) {
    return {
      'FRAME_CLASS': 1.0,
      'FRAME_TYPE': omniType.frameTypeValue.toDouble(),
    };
  }

  static Map<String, double> _getOmniPidParams(RoverSizeCategory size) {
    // 全向轮需要更快的响应
    return {
      'ATC_STR_RAT_P': 1.5,
      'ATC_STR_RAT_I': 0.5,
      'ATC_STR_RAT_D': 0.0,
      'ATC_STR_RAT_IMAX': 1.0,
      'ATC_SPEED_P': 0.25,
      'ATC_SPEED_I': 0.25,
      'ATC_SPEED_D': 0.0,
      'ATC_SPEED_IMAX': 1.0,
    };
  }

  static Map<String, double> _getOmniFilterParams(RoverSizeCategory size) {
    return {
      'ATC_STR_RAT_FLTT': 15.0,
      'ATC_STR_RAT_FLTE': 15.0,
      'ATC_STR_RAT_FLTD': 15.0,
      'INS_GYRO_FILTER': 40.0,
    };
  }

  static Map<String, double> _getOmniNavigationParams(RoverSizeCategory size) {
    return {
      'NAVL1_PERIOD': 6.0,
      'NAVL1_DAMPING': 0.65,
      'NAVL1_XTRACK_I': 0.04,
    };
  }

  static Map<String, double> _getOmniThrottleParams(RoverSizeCategory size) {
    return {
      'TRIM_THROTTLE': 0.0,
      'CRUISE_THROTTLE': 25.0,
      'MOT_THR_MIN': 0.0,
      'MOT_THR_MAX': 100.0,
    };
  }

  static Map<String, double> _getOmniSpeedParams(RoverSizeCategory size) {
    return {
      'WP_SPEED': 3.0,
      'CRUISE_SPEED': 4.0,
      'ATC_ACCEL_MAX': 4.0,
      'ATC_DECEL_MAX': 6.0,
    };
  }

  static Map<String, double> _getOmniTurnParams(RoverSizeCategory size) {
    return {
      'TURN_RADIUS': 0.05, // 可原地旋转
      'ATC_TURN_MAX_G': 2.0,
    };
  }

  static Map<String, double> _getOmniServoParams() {
    // 全向轮：SERVO1=Motor1(33), SERVO2=Motor2(34), SERVO3=Motor3(35), SERVO4=Motor4(36)
    return {
      'SERVO1_FUNCTION': 33.0, // Motor1
      'SERVO2_FUNCTION': 34.0, // Motor2
      'SERVO3_FUNCTION': 35.0, // Motor3
      'SERVO4_FUNCTION': 36.0, // Motor4
    };
  }

  static Map<String, double> _getOmniFailsafeParams(RoverSizeCategory size) {
    return {
      'FS_THR_VALUE': 950.0,
      'FS_ACTION': 1.0,
      'FS_TIMEOUT': 3.0,
    };
  }

  static Map<String, double> _getOmniBrakeParams(RoverSizeCategory size) {
    return {
      'ATC_BRAKE': 1.0,
      'BRAKE_RATE': 60.0,
    };
  }

  static Map<String, double> _getOmniOtherParams(RoverSizeCategory size) {
    return {
      'WP_RADIUS': 0.5,
      'WP_OVERSHOOT': 0.2,
    };
  }

  static List<ServoChannelConfig> _getOmniServoChannels(
      OmniFrameType omniType) {
    final isOmni3 = omniType == OmniFrameType.omni3 ||
        omniType == OmniFrameType.omni3Mecanum;

    return [
      const ServoChannelConfig(
        servoNumber: 1,
        function: 33,
        description: '电机1 (Motor1)',
        physicalConnection: '连接1号电机ESC',
      ),
      const ServoChannelConfig(
        servoNumber: 2,
        function: 34,
        description: '电机2 (Motor2)',
        physicalConnection: '连接2号电机ESC',
      ),
      const ServoChannelConfig(
        servoNumber: 3,
        function: 35,
        description: '电机3 (Motor3)',
        physicalConnection: '连接3号电机ESC',
      ),
      ServoChannelConfig(
        servoNumber: 4,
        function: isOmni3 ? 0 : 36, // Omni3不用第4个电机
        description: isOmni3 ? '未使用' : '电机4 (Motor4)',
        physicalConnection: isOmni3 ? '-' : '连接4号电机ESC',
      ),
    ];
  }

  // ==================== 船艇配置方法 ====================
  static Map<String, double> _getBoatBaseParams(RoverSizeCategory size) {
    return {
      'FRAME_CLASS': 1.0, // 地面车辆类，船也用
      'FRAME_TYPE': 0.0,
      'WHEEL_TRACK': 0.5, // 船用舵效近似
      'WHEELBASE': 1.0,
    };
  }

  static Map<String, double> _getBoatPidParams(RoverSizeCategory size) {
    // 船惯性大，响应慢，PID要保守
    final isSmall = size == RoverSizeCategory.boatSmall;
    return {
      'ATC_STR_RAT_P': isSmall ? 1.0 : 0.7,
      'ATC_STR_RAT_I': isSmall ? 0.3 : 0.2,
      'ATC_STR_RAT_D': 0.0,
      'ATC_STR_RAT_IMAX': 0.8,
      'ATC_SPEED_P': isSmall ? 0.15 : 0.1,
      'ATC_SPEED_I': isSmall ? 0.15 : 0.1,
      'ATC_SPEED_D': 0.0,
      'ATC_SPEED_IMAX': 0.8,
    };
  }

  static Map<String, double> _getBoatFilterParams(RoverSizeCategory size) {
    return {
      'ATC_STR_RAT_FLTT': 5.0,
      'ATC_STR_RAT_FLTE': 5.0,
      'ATC_STR_RAT_FLTD': 5.0,
      'INS_GYRO_FILTER': 20.0,
    };
  }

  static Map<String, double> _getBoatNavigationParams(RoverSizeCategory size) {
    return {
      'NAVL1_PERIOD': size == RoverSizeCategory.boatSmall ? 12.0 : 18.0,
      'NAVL1_DAMPING': 0.85,
      'NAVL1_XTRACK_I': 0.01,
    };
  }

  static Map<String, double> _getBoatThrottleParams(RoverSizeCategory size) {
    final isSmall = size == RoverSizeCategory.boatSmall;
    return {
      'TRIM_THROTTLE': 0.0,
      'CRUISE_THROTTLE': isSmall ? 35.0 : 40.0,
      'MOT_THR_MIN': 0.0,
      'MOT_THR_MAX': 100.0,
    };
  }

  static Map<String, double> _getBoatSpeedParams(RoverSizeCategory size) {
    final isSmall = size == RoverSizeCategory.boatSmall;
    return {
      'WP_SPEED': isSmall ? 8.0 : 5.0,
      'CRUISE_SPEED': isSmall ? 10.0 : 6.0,
      'ATC_ACCEL_MAX': isSmall ? 3.0 : 1.5,
      'ATC_DECEL_MAX': isSmall ? 5.0 : 2.5,
    };
  }

  static Map<String, double> _getBoatTurnParams(RoverSizeCategory size) {
    final isSmall = size == RoverSizeCategory.boatSmall;
    return {
      'TURN_RADIUS': isSmall ? 3.0 : 8.0,
      'ATC_TURN_MAX_G': 0.3, // 船不能急转弯
    };
  }

  static Map<String, double> _getBoatServoParams() {
    // 船：SERVO1=GroundSteering(26)舵机, SERVO3=Throttle(70)油门
    return {
      'SERVO1_FUNCTION': 26.0, // GroundSteering（舵机控制方向）
      'SERVO3_FUNCTION': 70.0, // Throttle（电调控制动力）
    };
  }

  static Map<String, double> _getBoatFailsafeParams(RoverSizeCategory size) {
    return {
      'FS_THR_VALUE': 950.0,
      'FS_ACTION': 1.0, // RTL
      'FS_TIMEOUT': 5.0,
    };
  }

  static Map<String, double> _getBoatOtherParams(RoverSizeCategory size) {
    final isSmall = size == RoverSizeCategory.boatSmall;
    return {
      'WP_RADIUS': isSmall ? 2.0 : 5.0,
      'WP_OVERSHOOT': isSmall ? 1.0 : 3.0,
    };
  }

  static List<ServoChannelConfig> _getBoatServoChannels() {
    return const [
      ServoChannelConfig(
        servoNumber: 1,
        function: 26,
        description: '舵机 (GroundSteering)',
        physicalConnection: '连接舵机控制方向',
      ),
      ServoChannelConfig(
        servoNumber: 2,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
      ServoChannelConfig(
        servoNumber: 3,
        function: 70,
        description: '油门/电调 (Throttle)',
        physicalConnection: '连接电调控制电机/螺旋桨',
      ),
      ServoChannelConfig(
        servoNumber: 4,
        function: 0,
        description: '未使用',
        physicalConnection: '-',
      ),
    ];
  }
}

/// ROVER预设参数工具类
class RoverParameterPreset {
  /// 获取所有阿克曼配置
  static List<RoverConfigKey> get availableAckermannConfigs => [
        for (final size in [
          RoverSizeCategory.small,
          RoverSizeCategory.medium,
          RoverSizeCategory.large
        ])
          for (final steering in [
            RoverSteeringType.frontWheel,
            RoverSteeringType.fourWheel
          ])
            for (final drive in [
              RoverDriveType.frontDrive,
              RoverDriveType.rearDrive,
              RoverDriveType.fourDrive
            ])
              RoverConfigKey.ackermann(size, steering, drive),
      ];

  /// 获取所有差速履带配置
  static List<RoverConfigKey> get availableSkidSteeringConfigs => [
        for (final size in [
          RoverSizeCategory.small,
          RoverSizeCategory.medium,
          RoverSizeCategory.large
        ])
          RoverConfigKey.skidSteering(size),
      ];

  /// 获取所有全向轮配置
  static List<RoverConfigKey> get availableOmniConfigs => [
        for (final omniType in OmniFrameType.values)
          for (final size in [
            RoverSizeCategory.small,
            RoverSizeCategory.medium
          ])
            RoverConfigKey.omni(omniType, size),
      ];

  /// 获取所有船艇配置
  static List<RoverConfigKey> get availableBoatConfigs => [
        RoverConfigKey.boat(RoverSizeCategory.boatSmall),
        RoverConfigKey.boat(RoverSizeCategory.boatLarge),
      ];

  /// 获取所有可用配置
  static List<RoverConfigKey> get allAvailableConfigs => [
        ...availableAckermannConfigs,
        ...availableSkidSteeringConfigs,
        ...availableOmniConfigs,
        ...availableBoatConfigs,
      ];

  /// 获取指定配置的完整参数
  static RoverParameterConfig? getConfig(RoverConfigKey key) {
    return RoverParameterConfig.getConfig(key);
  }

  /// 获取SERVO功能名称
  static String getServoFunctionName(int function) {
    final names = {
      0: '禁用 (Disabled)',
      26: '转向 (GroundSteering)',
      33: '电机1 (Motor1)',
      34: '电机2 (Motor2)',
      35: '电机3 (Motor3)',
      36: '电机4 (Motor4)',
      70: '油门 (Throttle)',
      73: '左电机 (ThrottleLeft)',
      74: '右电机 (ThrottleRight)',
    };
    return names[function] != null
        ? cfgText(names[function])
        : AppText.tr('功能 $function', 'Function $function');
  }

  /// 获取SERVO功能说明
  static String getServoFunctionDescription(int function) {
    final descriptions = {
      26: '控制前轮转向舵机',
      33: '全向轮1号电机',
      34: '全向轮2号电机',
      35: '全向轮3号电机',
      36: '全向轮4号电机',
      70: '控制电调油门',
      73: '差速履带左电机',
      74: '差速履带右电机',
    };
    return cfgText(descriptions[function] ?? '');
  }

  /// 获取参数说明
  static String getParameterDescription(String paramName) {
    final descriptions = {
      // 基础参数
      'FRAME_CLASS': '机架分类 1=地面车辆',
      'FRAME_TYPE': '机架类型 0=默认 1=Omni3 2=OmniX 3=OmniPlus 4=Omni3Mecanum',
      'WHEEL_TRACK': '轮距/履带宽度 (m)',
      'WHEELBASE': '轴距 (m)',
      'PIVOT_TURN_ANGLE': '原地转向阈值角度',
      'PIVOT_TURN_RATE': '原地转向速度 (°/s)',

      // 转向PID
      'ATC_STR_RAT_P': '转向速率P增益',
      'ATC_STR_RAT_I': '转向速率I增益',
      'ATC_STR_RAT_D': '转向速率D增益',
      'ATC_STR_RAT_IMAX': '转向积分上限',
      'ATC_STR_RAT_FF': '转向前馈增益',
      'ATC_STR_RAT_FLTT': '转向目标滤波',
      'ATC_STR_RAT_FLTE': '转向误差滤波',
      'ATC_STR_RAT_FLTD': '转向微分滤波',

      // 速度PID
      'ATC_SPEED_P': '速度P增益',
      'ATC_SPEED_I': '速度I增益',
      'ATC_SPEED_D': '速度D增益',
      'ATC_SPEED_IMAX': '速度积分上限',

      // 角度限制
      'ATC_ANG_LIM_TC': '角度限制时间常数',

      // 导航参数
      'NAVL1_PERIOD': 'L1导航周期 (s)',
      'NAVL1_DAMPING': 'L1阻尼系数',
      'NAVL1_XTRACK_I': '横向跟踪积分增益',

      // 油门参数
      'TRIM_THROTTLE': '怠速油门 (%)',
      'CRUISE_THROTTLE': '巡航油门 (%)',
      'MOT_THR_MIN': '最小油门 (%)',
      'MOT_THR_MAX': '最大油门 (%)',

      // 速度参数
      'WP_SPEED': '航点速度 (m/s)',
      'CRUISE_SPEED': '巡航速度 (m/s)',
      'ATC_ACCEL_MAX': '最大加速度 (m/s²)',
      'ATC_DECEL_MAX': '最大减速度 (m/s²)',

      // 转向参数
      'TURN_RADIUS': '转弯半径 (m)',
      'ATC_TURN_MAX_G': '最大转弯G力',

      // 失控保护
      'FS_THR_VALUE': '失控油门阈值 (PWM)',
      'FS_ACTION': '失控保护动作 0=无 1=RTL 2=Hold 3=SmartRTL',
      'FS_TIMEOUT': '失控超时 (s)',

      // 刹车
      'ATC_BRAKE': '刹车开关 0=禁用 1=启用',
      'BRAKE_RATE': '刹车速率',

      // 其他
      'WP_RADIUS': '航点半径 (m)',
      'WP_OVERSHOOT': '航点超调距离 (m)',

      // 滤波器
      'INS_GYRO_FILTER': '陀螺仪滤波器 (Hz)',

      // SERVO功能
      'SERVO1_FUNCTION': 'SERVO1功能',
      'SERVO2_FUNCTION': 'SERVO2功能',
      'SERVO3_FUNCTION': 'SERVO3功能',
      'SERVO4_FUNCTION': 'SERVO4功能',
    };
    final desc = descriptions[paramName];
    return desc == null ? paramName : cfgText(desc);
  }

  /// 获取参数单位
  static String? getParameterUnit(String paramName) {
    if (paramName.contains('_P') ||
        paramName.contains('_I') ||
        paramName.contains('_D') ||
        paramName.contains('_FF') ||
        paramName.contains('_IMAX')) {
      return null; // PID无量纲
    }
    if (paramName.contains('THROTTLE') ||
        paramName.contains('_MIN') && paramName.contains('THR') ||
        paramName.contains('_MAX') && paramName.contains('THR')) {
      return '%';
    }
    if (paramName.contains('SPEED') && paramName.startsWith('WP_') ||
        paramName == 'CRUISE_SPEED') {
      return 'm/s';
    }
    if (paramName.contains('ACCEL')) {
      return 'm/s²';
    }
    if (paramName == 'TURN_RADIUS' ||
        paramName == 'WP_RADIUS' ||
        paramName == 'WP_OVERSHOOT' ||
        paramName == 'WHEEL_TRACK' ||
        paramName == 'WHEELBASE') {
      return 'm';
    }
    if (paramName.contains('_PERIOD') || paramName.contains('TIMEOUT')) {
      return 's';
    }
    if (paramName.contains('_FREQ') ||
        paramName.contains('_FLTT') ||
        paramName.contains('_FLTE') ||
        paramName.contains('_FLTD') ||
        paramName.contains('FILTER')) {
      return 'Hz';
    }
    if (paramName == 'FS_THR_VALUE') {
      return 'PWM';
    }
    if (paramName.contains('ANGLE') ||
        paramName.contains('_RATE') && !paramName.contains('_RAT')) {
      return '°';
    }
    if (paramName == 'ATC_TURN_MAX_G') {
      return 'g';
    }
    if (paramName == 'NAVL1_DAMPING') {
      return null; // 无量纲
    }
    if (paramName.contains('XTRACK_I')) {
      return null; // 无量纲
    }
    return null;
  }

  /// 获取机型接线说明
  static String getWiringInstructions(RoverConfigKey key) {
    switch (key.mainType) {
      case RoverMainType.ackermann:
        return AppText.tr(
          '阿克曼转向车接线说明：\n'
              '1. SERVO1 (MainOut1): 连接转向舵机 → 控制前轮转向\n'
              '2. SERVO3 (MainOut3): 连接电调(ESC) → 控制电机转速\n'
              '3. 如需后驱/四驱，按实际驱动方式连接电调至相应通道\n'
              '注意：转向舵机中位需校准，电调需学习油门行程',
          'Ackermann steering wiring:\n'
              '1. SERVO1 (MainOut1): steering servo → front wheel steering\n'
              '2. SERVO3 (MainOut3): ESC → motor speed\n'
              '3. For RWD/4WD, wire the remaining ESCs to the matching channels\n'
              'Note: calibrate the steering servo centre and teach the ESC the '
              'throttle range',
        );

      case RoverMainType.skidSteering:
        return AppText.tr(
          '差速履带车接线说明：\n'
              '1. SERVO1 (MainOut1): 连接左电机电调 → 控制左侧履带\n'
              '2. SERVO3 (MainOut3): 连接右电机电调 → 控制右侧履带\n'
              '3. 两个电机独立控制，通过差速实现转向\n'
              '注意：左右电机方向需测试确认，确保同向前进',
          'Skid steering wiring:\n'
              '1. SERVO1 (MainOut1): left motor ESC → left track\n'
              '2. SERVO3 (MainOut3): right motor ESC → right track\n'
              '3. Both motors run independently; steering comes from the '
              'speed difference\n'
              'Note: verify left/right motor directions so both drive forward',
        );

      case RoverMainType.omni:
        final omniType = key.omniType!;
        final motorCount = omniType == OmniFrameType.omni3 ||
                omniType == OmniFrameType.omni3Mecanum
            ? 3
            : 4;
        final en = '${omniType.labelEn} wiring:\n'
            '1. SERVO1 (MainOut1): motor ${motorCount >= 1 ? 1 : ''} ESC\n'
            '2. SERVO2 (MainOut2): motor ${motorCount >= 2 ? 2 : ''} ESC\n'
            '3. SERVO3 (MainOut3): motor ${motorCount >= 3 ? 3 : ''} ESC\n'
            '${motorCount >= 4 ? '4. SERVO4 (MainOut4): motor 4 ESC' : ''}\n'
            'Note: test each motor\'s rotation direction after wiring to match '
            'the layout';
        return AppText.tr(
          '${omniType.labelZh}接线说明：\n'
              '1. SERVO1 (MainOut1): 连接${motorCount >= 1 ? '1号' : ''}电机电调\n'
              '2. SERVO2 (MainOut2): 连接${motorCount >= 2 ? '2号' : ''}电机电调\n'
              '3. SERVO3 (MainOut3): 连接${motorCount >= 3 ? '3号' : ''}电机电调\n'
              '${motorCount >= 4 ? '4. SERVO4 (MainOut4): 连接4号电机电调' : ''}\n'
              '注意：各电机接线后需测试旋转方向，确保与布局图一致',
          en,
        );

      case RoverMainType.boat:
        return AppText.tr(
          '船艇接线说明：\n'
              '1. SERVO1 (MainOut1): 连接舵机 → 控制船舵方向\n'
              '2. SERVO3 (MainOut3): 连接电调 → 控制电机/螺旋桨\n'
              '3. 如使用双电机船，可配置SERVO2为Motor2\n'
              '注意：舵机中位需校准确保直线航行，水冷电调注意防水',
          'Boat wiring:\n'
              '1. SERVO1 (MainOut1): rudder servo → steering\n'
              '2. SERVO3 (MainOut3): ESC → motor/propeller\n'
              '3. For twin-motor boats, map SERVO2 to Motor2\n'
              'Note: calibrate the servo centre for straight running; '
              'waterproof the water-cooled ESC',
        );
    }
  }

  /// 获取接线提示图标
  static String getWiringDiagramType(RoverConfigKey key) {
    switch (key.mainType) {
      case RoverMainType.ackermann:
        return 'ackermann';
      case RoverMainType.skidSteering:
        return 'skid';
      case RoverMainType.omni:
        return 'omni_${key.omniType?.frameTypeValue ?? 1}';
      case RoverMainType.boat:
        return 'boat';
    }
  }
}
