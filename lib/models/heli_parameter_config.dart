/// 直升机Parameter configuration数据模型
///
/// 参考 ArduPilot Helicopter 4.6.x 固件参数定义
/// 支持6种机型：传统单旋翼(小/中/大) + 双旋翼(共轴/纵列式/横列式)

import '../utils/app_text.dart';
import '../utils/config_data_i18n.dart';

/// 直升机主类型（第一级选择）
enum HeliMainType {
  traditional('传统单旋翼带尾桨', 'Traditional Single Rotor', true),
  dualRotor('双旋翼无尾桨', 'Dual Rotor (No Tail)', false);

  final String labelZh;
  final String labelEn;
  final bool hasTailRotor;
  const HeliMainType(this.labelZh, this.labelEn, this.hasTailRotor);
}

/// 传统单旋翼尺寸分类
enum HeliSizeCategory {
  small('小型电动', 'Small Electric', '450-500级', '1-2kg', '2500-3000 RPM',
      '高转速\n高机动性\n适用于3D飞行'),
  medium('中型电/油动', 'Medium Elec/Gas', '600-700级', '3-6kg', '1800-2200 RPM',
      '平衡型\n竞技/航拍通用'),
  large('大型油动/涡轴', 'Large Gas/Turbine', '800+级', '8kg+', '1200-1600 RPM',
      '低转速高扭矩\nGovernor必需');

  final String labelZh;
  final String labelEn;
  final String sizeRange;
  final String weightRange;
  final String rpmRange;
  final String characteristics;

  const HeliSizeCategory(
    this.labelZh,
    this.labelEn,
    this.sizeRange,
    this.weightRange,
    this.rpmRange,
    this.characteristics,
  );
}

/// 双旋翼子类型
enum HeliDualMode {
  coaxial('共轴双旋翼', 'Coaxial', 2, '上下旋翼共轴\n差速控制偏航\n如: K-MAX, 卡-27'),
  tandem('纵列式双旋翼', 'Tandem/Longitudinal', 0, '前后双旋翼布局\n类似CH-47支奴干'),
  transverse('横列式双旋翼', 'Transverse', 1, '左右双旋翼布局\n类似V-22鱼鹰');

  final String labelZh;
  final String labelEn;
  final int modeValue;
  final String description;
  const HeliDualMode(
      this.labelZh, this.labelEn, this.modeValue, this.description);
}

/// 双旋翼尺寸分类
enum HeliDualSizeCategory {
  small('小型共轴', 'Small Coaxial', '250-450级', '0.5-2kg', '3000-4000 RPM'),
  medium('中型双旋翼', 'Medium Dual', '500-700级', '3-8kg', '1800-2500 RPM'),
  large('大型双旋翼', 'Large Dual', '800+级', '10kg+', '1200-1800 RPM');

  final String labelZh;
  final String labelEn;
  final String sizeRange;
  final String weightRange;
  final String rpmRange;
  const HeliDualSizeCategory(this.labelZh, this.labelEn, this.sizeRange,
      this.weightRange, this.rpmRange);
}

/// 完整机型配置标识
class HeliConfigKey {
  final HeliMainType mainType;
  final HeliSizeCategory? sizeCategory; // 传统单旋翼使用
  final HeliDualMode? dualMode; // 双旋翼使用
  final HeliDualSizeCategory? dualSizeCategory; // 双旋翼使用

  const HeliConfigKey.traditional(this.sizeCategory)
      : mainType = HeliMainType.traditional,
        dualMode = null,
        dualSizeCategory = null;

  const HeliConfigKey.dualRotor(this.dualMode, this.dualSizeCategory)
      : mainType = HeliMainType.dualRotor,
        sizeCategory = null;

  String get displayName {
    if (mainType == HeliMainType.traditional && sizeCategory != null) {
      return AppText.tr(
        '${sizeCategory!.labelZh}单旋翼',
        '${sizeCategory!.labelEn} single rotor',
      );
    } else if (mainType == HeliMainType.dualRotor &&
        dualMode != null &&
        dualSizeCategory != null) {
      return AppText.tr(
        '${dualSizeCategory!.labelZh}${dualMode!.labelZh}',
        '${dualSizeCategory!.labelEn} ${dualMode!.labelEn}',
      );
    }
    return AppText.tr('未知机型', 'Unknown frame');
  }

  String get detailedDescription {
    if (mainType == HeliMainType.traditional && sizeCategory != null) {
      final size = sizeCategory!;
      return AppText.tr(
        '${size.sizeRange} | ${size.weightRange} | ${size.rpmRange}\n'
            '${size.characteristics}',
        '${cfgText(size.sizeRange)} | ${size.weightRange} | ${size.rpmRange}\n'
            '${cfgText(size.characteristics)}',
      );
    } else if (mainType == HeliMainType.dualRotor &&
        dualMode != null &&
        dualSizeCategory != null) {
      final size = dualSizeCategory!;
      return AppText.tr(
        '${size.sizeRange} | ${size.weightRange} | ${size.rpmRange}\n'
            '${dualMode!.description}',
        '${cfgText(size.sizeRange)} | ${size.weightRange} | ${size.rpmRange}\n'
            '${cfgText(dualMode!.description)}',
      );
    }
    return '';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HeliConfigKey &&
        other.mainType == mainType &&
        other.sizeCategory == sizeCategory &&
        other.dualMode == dualMode &&
        other.dualSizeCategory == dualSizeCategory;
  }

  @override
  int get hashCode =>
      Object.hash(mainType, sizeCategory, dualMode, dualSizeCategory);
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

/// 直升机Parameter configuration（完整版）
class HeliParameterConfig {
  final HeliConfigKey key;

  // 所有参数分类存储
  final Map<String, double> baseParams; // FRAME_CLASS, H_HELI_TYPE等
  final Map<String, double> pidParams; // ATC_RAT_*
  final Map<String, double> filterParams; // ATC_RAT_*_FLTx
  final Map<String, double> accelParams; // ATC_ACCEL_*
  final Map<String, double> swashParams; // H_COL_*, H_SW_*, H_CYC_MAX
  final Map<String, double> rscParams; // H_RSC_MODE, H_RSC_SETPOINT等
  final Map<String, double> throttleCurveParams; // H_RSC_THRCRV_*
  final Map<String, double> governorParams; // H_RSC_GOV_*
  final Map<String, double> tailParams; // H_TAIL_*, H_GYR_*, H_COL2YAW
  final Map<String, double> ddfpParams; // H_DDFP_*
  final Map<String, double>
      dualRotorParams; // H_DUAL_*, H_DCP_*, H_COL2_*, H_SW2_*, H_YAW_*
  final Map<String, double> hoverParams; // H_HOVER_LEARN, H_COL_HOVER
  final Map<String, double> otherParams; // H_OPTIONS, H_FLYBAR_MODE等
  final Map<String, double> vibrationParams; // INS_HNTCH_*, INS_GYRO_FILTER

  final List<ServoChannelConfig> servoChannels;

  const HeliParameterConfig({
    required this.key,
    required this.baseParams,
    required this.pidParams,
    required this.filterParams,
    required this.accelParams,
    required this.swashParams,
    required this.rscParams,
    required this.throttleCurveParams,
    required this.governorParams,
    required this.tailParams,
    required this.ddfpParams,
    required this.dualRotorParams,
    required this.hoverParams,
    required this.otherParams,
    required this.vibrationParams,
    required this.servoChannels,
  });

  /// 获取指定配置的完整参数
  static HeliParameterConfig? getConfig(HeliConfigKey key) {
    if (key.mainType == HeliMainType.traditional && key.sizeCategory != null) {
      return _getTraditionalConfig(key.sizeCategory!);
    } else if (key.mainType == HeliMainType.dualRotor &&
        key.dualMode != null &&
        key.dualSizeCategory != null) {
      return _getDualRotorConfig(key.dualMode!, key.dualSizeCategory!);
    }
    return null;
  }

  /// 获取所有参数的扁平映射（用于Apply）
  Map<String, double> get allParams {
    return {
      ...baseParams,
      ...pidParams,
      ...filterParams,
      ...accelParams,
      ...swashParams,
      ...rscParams,
      ...throttleCurveParams,
      ...governorParams,
      ...tailParams,
      ...ddfpParams,
      ...dualRotorParams,
      ...hoverParams,
      ...otherParams,
      ...vibrationParams,
    };
  }

  /// 获取参数数量
  int get paramCount => allParams.length;

  // ==================== 传统单旋翼配置生成 ====================
  static HeliParameterConfig _getTraditionalConfig(HeliSizeCategory size) {
    return HeliParameterConfig(
      key: HeliConfigKey.traditional(size),
      baseParams: _getTraditionalBaseParams(size),
      pidParams: _getTraditionalPidParams(size),
      filterParams: _getTraditionalFilterParams(size),
      accelParams: _getTraditionalAccelParams(size),
      swashParams: _getTraditionalSwashParams(size),
      rscParams: _getTraditionalRscParams(size),
      throttleCurveParams: _getTraditionalThrottleCurve(size),
      governorParams: _getTraditionalGovernorParams(size),
      tailParams: _getTraditionalTailParams(size),
      ddfpParams: _getTraditionalDdfpParams(size),
      dualRotorParams: {}, // 单旋翼无此参数
      hoverParams: _getTraditionalHoverParams(size),
      otherParams: _getTraditionalOtherParams(size),
      vibrationParams: _getTraditionalVibrationParams(size),
      servoChannels: _getTraditionalServoChannels(),
    );
  }

  // ==================== 双旋翼配置生成 ====================
  static HeliParameterConfig _getDualRotorConfig(
      HeliDualMode mode, HeliDualSizeCategory size) {
    return HeliParameterConfig(
      key: HeliConfigKey.dualRotor(mode, size),
      baseParams: _getDualRotorBaseParams(mode, size),
      pidParams: _getDualRotorPidParams(mode, size),
      filterParams: _getDualRotorFilterParams(mode, size),
      accelParams: _getDualRotorAccelParams(mode, size),
      swashParams: _getDualRotorSwashParams(mode, size),
      rscParams: _getDualRotorRscParams(mode, size),
      throttleCurveParams: _getDualRotorThrottleCurve(mode, size),
      governorParams: _getDualRotorGovernorParams(mode, size),
      tailParams: {}, // 双旋翼无尾桨
      ddfpParams: {}, // 双旋翼无DDFP尾桨
      dualRotorParams: _getDualRotorSpecificParams(mode, size),
      hoverParams: _getDualRotorHoverParams(mode, size),
      otherParams: _getDualRotorOtherParams(mode, size),
      vibrationParams: _getDualRotorVibrationParams(mode, size),
      servoChannels: _getDualRotorServoChannels(mode, size),
    );
  }

  // ==================== 传统单旋翼 - 基础参数 ====================
  static Map<String, double> _getTraditionalBaseParams(HeliSizeCategory size) {
    return {
      'FRAME_CLASS': 4.0, // 直升机单旋翼
      'H_HELI_TYPE': 0.0, // 传统单旋翼
    };
  }

  // ==================== 传统单旋翼 - PID参数 ====================
  static Map<String, double> _getTraditionalPidParams(HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          // 横滚
          'ATC_RAT_RLL_P': 0.135, 'ATC_RAT_RLL_I': 0.135,
          'ATC_RAT_RLL_D': 0.003,
          'ATC_RAT_RLL_IMAX': 0.5, 'ATC_RAT_RLL_ILMI': 0.05,
          'ATC_RAT_RLL_FF': 0.15,
          // 俯仰
          'ATC_RAT_PIT_P': 0.135, 'ATC_RAT_PIT_I': 0.135,
          'ATC_RAT_PIT_D': 0.003,
          'ATC_RAT_PIT_IMAX': 0.5, 'ATC_RAT_PIT_ILMI': 0.05,
          'ATC_RAT_PIT_FF': 0.15,
          // 偏航（小型响应快，增益较高）
          'ATC_RAT_YAW_P': 0.25, 'ATC_RAT_YAW_I': 0.25, 'ATC_RAT_YAW_D': 0.003,
          'ATC_RAT_YAW_IMAX': 0.5, 'ATC_RAT_YAW_ILMI': 0.05,
          'ATC_RAT_YAW_FF': 0.0,
          // 角度P
          'ATC_ANG_RLL_P': 4.5, 'ATC_ANG_PIT_P': 4.5, 'ATC_ANG_YAW_P': 4.5,
        };
      case HeliSizeCategory.medium:
        return {
          'ATC_RAT_RLL_P': 0.10,
          'ATC_RAT_RLL_I': 0.10,
          'ATC_RAT_RLL_D': 0.002,
          'ATC_RAT_RLL_IMAX': 0.4,
          'ATC_RAT_RLL_ILMI': 0.04,
          'ATC_RAT_RLL_FF': 0.15,
          'ATC_RAT_PIT_P': 0.10,
          'ATC_RAT_PIT_I': 0.10,
          'ATC_RAT_PIT_D': 0.002,
          'ATC_RAT_PIT_IMAX': 0.4,
          'ATC_RAT_PIT_ILMI': 0.04,
          'ATC_RAT_PIT_FF': 0.15,
          'ATC_RAT_YAW_P': 0.18,
          'ATC_RAT_YAW_I': 0.18,
          'ATC_RAT_YAW_D': 0.002,
          'ATC_RAT_YAW_IMAX': 0.4,
          'ATC_RAT_YAW_ILMI': 0.04,
          'ATC_RAT_YAW_FF': 0.0,
          'ATC_ANG_RLL_P': 4.0,
          'ATC_ANG_PIT_P': 4.0,
          'ATC_ANG_YAW_P': 4.0,
        };
      case HeliSizeCategory.large:
        return {
          'ATC_RAT_RLL_P': 0.07,
          'ATC_RAT_RLL_I': 0.07,
          'ATC_RAT_RLL_D': 0.001,
          'ATC_RAT_RLL_IMAX': 0.3,
          'ATC_RAT_RLL_ILMI': 0.03,
          'ATC_RAT_RLL_FF': 0.15,
          'ATC_RAT_PIT_P': 0.07,
          'ATC_RAT_PIT_I': 0.07,
          'ATC_RAT_PIT_D': 0.001,
          'ATC_RAT_PIT_IMAX': 0.3,
          'ATC_RAT_PIT_ILMI': 0.03,
          'ATC_RAT_PIT_FF': 0.15,
          'ATC_RAT_YAW_P': 0.15,
          'ATC_RAT_YAW_I': 0.15,
          'ATC_RAT_YAW_D': 0.001,
          'ATC_RAT_YAW_IMAX': 0.3,
          'ATC_RAT_YAW_ILMI': 0.03,
          'ATC_RAT_YAW_FF': 0.0,
          'ATC_ANG_RLL_P': 3.5,
          'ATC_ANG_PIT_P': 3.5,
          'ATC_ANG_YAW_P': 3.5,
        };
    }
  }

  // ==================== 传统单旋翼 - 滤波器参数 ====================
  static Map<String, double> _getTraditionalFilterParams(
      HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'ATC_RAT_RLL_FLTT': 25.0,
          'ATC_RAT_RLL_FLTE': 20.0,
          'ATC_RAT_RLL_FLTD': 25.0,
          'ATC_RAT_PIT_FLTT': 25.0,
          'ATC_RAT_PIT_FLTE': 20.0,
          'ATC_RAT_PIT_FLTD': 25.0,
          'ATC_RAT_YAW_FLTT': 20.0,
          'ATC_RAT_YAW_FLTE': 15.0,
          'ATC_RAT_YAW_FLTD': 20.0,
        };
      case HeliSizeCategory.medium:
        return {
          'ATC_RAT_RLL_FLTT': 18.0,
          'ATC_RAT_RLL_FLTE': 14.0,
          'ATC_RAT_RLL_FLTD': 18.0,
          'ATC_RAT_PIT_FLTT': 18.0,
          'ATC_RAT_PIT_FLTE': 14.0,
          'ATC_RAT_PIT_FLTD': 18.0,
          'ATC_RAT_YAW_FLTT': 14.0,
          'ATC_RAT_YAW_FLTE': 11.0,
          'ATC_RAT_YAW_FLTD': 14.0,
        };
      case HeliSizeCategory.large:
        return {
          'ATC_RAT_RLL_FLTT': 12.0,
          'ATC_RAT_RLL_FLTE': 10.0,
          'ATC_RAT_RLL_FLTD': 12.0,
          'ATC_RAT_PIT_FLTT': 12.0,
          'ATC_RAT_PIT_FLTE': 10.0,
          'ATC_RAT_PIT_FLTD': 12.0,
          'ATC_RAT_YAW_FLTT': 10.0,
          'ATC_RAT_YAW_FLTE': 8.0,
          'ATC_RAT_YAW_FLTD': 10.0,
        };
    }
  }

  // ==================== 传统单旋翼 - 加速度限制 ====================
  static Map<String, double> _getTraditionalAccelParams(HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'ATC_ACCEL_R_MAX': 110000.0,
          'ATC_ACCEL_P_MAX': 110000.0,
          'ATC_ACCEL_Y_MAX': 40000.0
        };
      case HeliSizeCategory.medium:
        return {
          'ATC_ACCEL_R_MAX': 80000.0,
          'ATC_ACCEL_P_MAX': 80000.0,
          'ATC_ACCEL_Y_MAX': 30000.0
        };
      case HeliSizeCategory.large:
        return {
          'ATC_ACCEL_R_MAX': 50000.0,
          'ATC_ACCEL_P_MAX': 50000.0,
          'ATC_ACCEL_Y_MAX': 20000.0
        };
    }
  }

  // ==================== 传统单旋翼 - 斜盘/总距参数 ====================
  static Map<String, double> _getTraditionalSwashParams(HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'H_COL_MIN': 1250.0,
          'H_COL_MAX': 1750.0,
          'H_COL_MID': 1500.0,
          'H_COL_ANG_MIN': -2.0,
          'H_COL_ANG_MAX': 10.0,
          'H_COL_ZERO_THRST': 0.0,
          'H_COL_LAND_MIN': -2.0,
          'H_CYC_MAX': 650.0,
          'H_SW_TYPE': 3.0,
          'H_SW_COL_DIR': 0.0,
          'H_SW_LIN_SVO': 0.0,
        };
      case HeliSizeCategory.medium:
        return {
          'H_COL_MIN': 1200.0,
          'H_COL_MAX': 1800.0,
          'H_COL_MID': 1500.0,
          'H_COL_ANG_MIN': -3.0,
          'H_COL_ANG_MAX': 12.0,
          'H_COL_ZERO_THRST': -1.0,
          'H_COL_LAND_MIN': -3.0,
          'H_CYC_MAX': 600.0,
          'H_SW_TYPE': 3.0,
          'H_SW_COL_DIR': 0.0,
          'H_SW_LIN_SVO': 0.0,
        };
      case HeliSizeCategory.large:
        return {
          'H_COL_MIN': 1150.0,
          'H_COL_MAX': 1850.0,
          'H_COL_MID': 1500.0,
          'H_COL_ANG_MIN': -4.0,
          'H_COL_ANG_MAX': 14.0,
          'H_COL_ZERO_THRST': -2.0,
          'H_COL_LAND_MIN': -4.0,
          'H_CYC_MAX': 550.0,
          'H_SW_TYPE': 3.0,
          'H_SW_COL_DIR': 0.0,
          'H_SW_LIN_SVO': 0.0,
        };
    }
  }

  // ==================== 传统单旋翼 - RSC参数 ====================
  static Map<String, double> _getTraditionalRscParams(HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'H_RSC_MODE': 3.0, // 电动用油门曲线
          'H_RSC_SETPOINT': 40.0, // % (外部调速器模式)
          'H_RSC_IDLE': 0.0, // 电动怠速0%
          'H_RSC_CRITICAL': 70.0,
          'H_RSC_RAMP_TIME': 1.5,
          'H_RSC_RUNUP_TIME': 6.0,
          'H_RSC_SLEWRATE': 100.0,
          'H_RSC_CLDWN_TIME': 0.0,
        };
      case HeliSizeCategory.medium:
        return {
          'H_RSC_MODE': 3.0, // 电动/油动皆可
          'H_RSC_SETPOINT': 35.0,
          'H_RSC_IDLE': 0.0, // 油动建议手动改为10%
          'H_RSC_CRITICAL': 70.0,
          'H_RSC_RAMP_TIME': 3.0,
          'H_RSC_RUNUP_TIME': 10.0,
          'H_RSC_SLEWRATE': 100.0,
          'H_RSC_CLDWN_TIME': 0.0,
        };
      case HeliSizeCategory.large:
        return {
          'H_RSC_MODE': 4.0, // 大型油动建议Governor
          'H_RSC_SETPOINT': 30.0,
          'H_RSC_IDLE': 12.0, // 油动怠速
          'H_RSC_CRITICAL': 70.0,
          'H_RSC_RAMP_TIME': 6.0,
          'H_RSC_RUNUP_TIME': 18.0,
          'H_RSC_SLEWRATE': 80.0,
          'H_RSC_CLDWN_TIME': 0.0,
        };
    }
  }

  // ==================== 传统单旋翼 - 油门曲线 ====================
  static Map<String, double> _getTraditionalThrottleCurve(
      HeliSizeCategory size) {
    // 常规非对称总距曲线 (-2°~+10°或类似)
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'H_RSC_THRCRV_0': 35.0,
          'H_RSC_THRCRV_25': 42.0,
          'H_RSC_THRCRV_50': 50.0,
          'H_RSC_THRCRV_75': 65.0,
          'H_RSC_THRCRV_100': 85.0,
        };
      case HeliSizeCategory.medium:
        return {
          'H_RSC_THRCRV_0': 32.0,
          'H_RSC_THRCRV_25': 40.0,
          'H_RSC_THRCRV_50': 48.0,
          'H_RSC_THRCRV_75': 62.0,
          'H_RSC_THRCRV_100': 82.0,
        };
      case HeliSizeCategory.large:
        return {
          'H_RSC_THRCRV_0': 30.0,
          'H_RSC_THRCRV_25': 38.0,
          'H_RSC_THRCRV_50': 45.0,
          'H_RSC_THRCRV_75': 60.0,
          'H_RSC_THRCRV_100': 80.0,
        };
    }
  }

  // ==================== 传统单旋翼 - Governor参数 ====================
  static Map<String, double> _getTraditionalGovernorParams(
      HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'H_RSC_GOV_RPM': 2800.0,
          'H_RSC_GOV_RANGE': 125.0,
          'H_RSC_GOV_TORQUE': 35.0,
          'H_RSC_GOV_COMP': 25.0,
          'H_RSC_GOV_DROOP': 50.0,
          'H_RSC_GOV_FF': 40.0,
        };
      case HeliSizeCategory.medium:
        return {
          'H_RSC_GOV_RPM': 2000.0,
          'H_RSC_GOV_RANGE': 100.0,
          'H_RSC_GOV_TORQUE': 30.0,
          'H_RSC_GOV_COMP': 20.0,
          'H_RSC_GOV_DROOP': 40.0,
          'H_RSC_GOV_FF': 32.0,
        };
      case HeliSizeCategory.large:
        return {
          'H_RSC_GOV_RPM': 1400.0,
          'H_RSC_GOV_RANGE': 80.0,
          'H_RSC_GOV_TORQUE': 25.0,
          'H_RSC_GOV_COMP': 15.0,
          'H_RSC_GOV_DROOP': 32.0,
          'H_RSC_GOV_FF': 25.0,
        };
    }
  }

  // ==================== 传统单旋翼 - 尾桨参数 ====================
  static Map<String, double> _getTraditionalTailParams(HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'H_TAIL_TYPE': 0.0, // 仅舵机尾桨（小型常见）
          'H_TAIL_SPEED': 50.0, // DDVP用%
          'H_GYR_GAIN': 600.0, // µs
          'H_GYR_GAIN_ACRO': 500.0,
          'H_COL2YAW': 1.0, // 总距-偏航补偿
        };
      case HeliSizeCategory.medium:
        return {
          'H_TAIL_TYPE': 1.0, // 中型可能用外置陀螺
          'H_TAIL_SPEED': 55.0,
          'H_GYR_GAIN': 650.0,
          'H_GYR_GAIN_ACRO': 550.0,
          'H_COL2YAW': 1.2,
        };
      case HeliSizeCategory.large:
        return {
          'H_TAIL_TYPE': 2.0, // 大型可能用DDVP
          'H_TAIL_SPEED': 60.0,
          'H_GYR_GAIN': 700.0,
          'H_GYR_GAIN_ACRO': 600.0,
          'H_COL2YAW': 1.5,
        };
    }
  }

  // ==================== 传统单旋翼 - DDFP尾桨参数 ====================
  static Map<String, double> _getTraditionalDdfpParams(HeliSizeCategory size) {
    return {
      'H_DDFP_THST_EXPO': 0.65,
      'H_DDFP_SPIN_MIN': 0.20,
      'H_DDFP_SPIN_MAX': 0.98,
      'H_DDFP_BAT_IDX': 0.0,
      'H_DDFP_BAT_V_MAX': 0.0, // 需根据电池设置
      'H_DDFP_BAT_V_MIN': 0.0,
    };
  }

  // ==================== 传统单旋翼 - 悬停参数 ====================
  static Map<String, double> _getTraditionalHoverParams(HeliSizeCategory size) {
    return {
      'H_HOVER_LEARN': 1.0, // 学习模式
      'H_COL_HOVER': 0.5, // 默认中位，会自适应学习
    };
  }

  // ==================== 传统单旋翼 - 其他参数 ====================
  static Map<String, double> _getTraditionalOtherParams(HeliSizeCategory size) {
    return {
      'H_OPTIONS': 0.0,
      'H_FLYBAR_MODE': 0.0, // 默认无副翼
      'H_SV_MAN': 0.0,
      'H_SV_TEST': 0.0,
    };
  }

  // ==================== 传统单旋翼 - 振动抑制参数 ====================
  static Map<String, double> _getTraditionalVibrationParams(
      HeliSizeCategory size) {
    switch (size) {
      case HeliSizeCategory.small:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 125.0,
          'INS_HNTCH_BW': 62.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 50.0,
        };
      case HeliSizeCategory.medium:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 80.0,
          'INS_HNTCH_BW': 40.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 35.0,
        };
      case HeliSizeCategory.large:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 50.0,
          'INS_HNTCH_BW': 25.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 25.0,
        };
    }
  }

  // ==================== 传统单旋翼 - 舵机通道配置 ====================
  static List<ServoChannelConfig> _getTraditionalServoChannels() {
    return const [
      ServoChannelConfig(
          servoNumber: 1,
          function: 33,
          description: '主旋翼电机/电调',
          physicalConnection: '电调信号线'),
      ServoChannelConfig(
          servoNumber: 2,
          function: 0,
          description: '未使用',
          physicalConnection: '-'),
      ServoChannelConfig(
          servoNumber: 3,
          function: 12,
          description: '斜盘舵机1',
          physicalConnection: '斜盘舵机1'),
      ServoChannelConfig(
          servoNumber: 4,
          function: 13,
          description: '斜盘舵机2',
          physicalConnection: '斜盘舵机2'),
      ServoChannelConfig(
          servoNumber: 5,
          function: 14,
          description: '斜盘舵机3',
          physicalConnection: '斜盘舵机3'),
      ServoChannelConfig(
          servoNumber: 6,
          function: 15,
          description: '尾桨舵机',
          physicalConnection: '尾桨舵机'),
      ServoChannelConfig(
          servoNumber: 7,
          function: 0,
          description: '未使用/外置陀螺',
          physicalConnection: '可选'),
      ServoChannelConfig(
          servoNumber: 8,
          function: 0,
          description: '未使用',
          physicalConnection: '-'),
    ];
  }

  // ==================== 双旋翼配置方法（简化映射） ====================
  static Map<String, double> _getDualRotorBaseParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    return {
      'FRAME_CLASS': 11.0, // 双旋翼
      'H_DUAL_MODE': mode.modeValue.toDouble(),
    };
  }

  static Map<String, double> _getDualRotorPidParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    // 映射到传统参数获取后再调整
    final baseSize = _mapDualSizeToSize(size);
    var base = _getTraditionalPidParams(baseSize);

    // 共轴偏航响应快，降低偏航增益
    if (mode == HeliDualMode.coaxial) {
      base = {...base};
      base['ATC_RAT_YAW_P'] = (base['ATC_RAT_YAW_P']! * 0.5).toDouble();
      base['ATC_RAT_YAW_I'] = (base['ATC_RAT_YAW_I']! * 0.5).toDouble();
    }
    return base;
  }

  static Map<String, double> _getDualRotorFilterParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    final baseSize = _mapDualSizeToSize(size);
    return _getTraditionalFilterParams(baseSize);
  }

  static Map<String, double> _getDualRotorAccelParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    switch (size) {
      case HeliDualSizeCategory.small:
        return {
          'ATC_ACCEL_R_MAX': 90000.0,
          'ATC_ACCEL_P_MAX': 90000.0,
          'ATC_ACCEL_Y_MAX': 35000.0
        };
      case HeliDualSizeCategory.medium:
        return {
          'ATC_ACCEL_R_MAX': 70000.0,
          'ATC_ACCEL_P_MAX': 70000.0,
          'ATC_ACCEL_Y_MAX': 25000.0
        };
      case HeliDualSizeCategory.large:
        return {
          'ATC_ACCEL_R_MAX': 45000.0,
          'ATC_ACCEL_P_MAX': 45000.0,
          'ATC_ACCEL_Y_MAX': 18000.0
        };
    }
  }

  static Map<String, double> _getDualRotorSwashParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    final baseSize = _mapDualSizeToSize(size);
    var base = _getTraditionalSwashParams(baseSize);
    base = {...base};

    // 添加第二套斜盘参数
    int sw2Dir = (mode == HeliDualMode.coaxial) ? 1 : 0;
    base['H_COL2_MIN'] = base['H_COL_MIN']!;
    base['H_COL2_MAX'] = base['H_COL_MAX']!;
    base['H_SW2_TYPE'] = base['H_SW_TYPE']!;
    base['H_SW2_COL_DIR'] = sw2Dir.toDouble();
    base['H_SW2_LIN_SVO'] = base['H_SW_LIN_SVO']!;

    return base;
  }

  static Map<String, double> _getDualRotorRscParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    final baseSize = _mapDualSizeToSize(size);
    var base = _getTraditionalRscParams(baseSize);
    base = {...base};
    base['FRAME_CLASS'] = 11.0;
    base['H_DUAL_MODE'] = mode.modeValue.toDouble();
    base.remove('H_HELI_TYPE');

    // 双旋翼惯量小，启动更快
    if (base.containsKey('H_RSC_RAMP_TIME')) {
      base['H_RSC_RAMP_TIME'] = base['H_RSC_RAMP_TIME']! * 0.85;
    }
    if (base.containsKey('H_RSC_RUNUP_TIME')) {
      base['H_RSC_RUNUP_TIME'] = base['H_RSC_RUNUP_TIME']! * 0.85;
    }
    return base;
  }

  static Map<String, double> _getDualRotorThrottleCurve(
      HeliDualMode mode, HeliDualSizeCategory size) {
    final baseSize = _mapDualSizeToSize(size);
    return _getTraditionalThrottleCurve(baseSize);
  }

  static Map<String, double> _getDualRotorGovernorParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    final baseSize = _mapDualSizeToSize(size);
    var base = _getTraditionalGovernorParams(baseSize);
    base = {...base};
    // 双旋翼更保守的扭矩设置
    if (base.containsKey('H_RSC_GOV_TORQUE')) {
      base['H_RSC_GOV_TORQUE'] = base['H_RSC_GOV_TORQUE']! * 0.85;
    }
    return base;
  }

  static Map<String, double> _getDualRotorSpecificParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    var base = {
      'H_DCP_SCALER': 0.95,
      'H_DCP_TRIM': 0.0,
      'H_YAW_REV_EXPO': 0.3,
    };

    // 根据子类型调整
    switch (mode) {
      case HeliDualMode.coaxial:
        base['H_DCP_YAW'] = 0.0;
        base['H_YAW_SCALER'] = 3.0;
      case HeliDualMode.tandem:
        base['H_DCP_YAW'] = 1.5;
        base['H_YAW_SCALER'] = 2.0;
      case HeliDualMode.transverse:
        base['H_DCP_YAW'] = 1.5;
        base['H_YAW_SCALER'] = 2.0;
    }

    return base.cast<String, double>();
  }

  static Map<String, double> _getDualRotorHoverParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    return {'H_HOVER_LEARN': 1.0, 'H_COL_HOVER': 0.5};
  }

  static Map<String, double> _getDualRotorOtherParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    return {
      'H_OPTIONS': 0.0,
      'H_FLYBAR_MODE': 0.0,
      'H_SV_MAN': 0.0,
      'H_SV_TEST': 0.0
    };
  }

  static Map<String, double> _getDualRotorVibrationParams(
      HeliDualMode mode, HeliDualSizeCategory size) {
    // 双旋翼需考虑双频
    switch (size) {
      case HeliDualSizeCategory.small:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 140.0,
          'INS_HNTCH_BW': 70.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 55.0,
        };
      case HeliDualSizeCategory.medium:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 85.0,
          'INS_HNTCH_BW': 42.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 38.0,
        };
      case HeliDualSizeCategory.large:
        return {
          'INS_HNTCH_ENABLE': 1.0,
          'INS_HNTCH_FREQ': 55.0,
          'INS_HNTCH_BW': 28.0,
          'INS_HNTCH_ATT': 40.0,
          'INS_GYRO_FILTER': 28.0,
        };
    }
  }

  static List<ServoChannelConfig> _getDualRotorServoChannels(
      HeliDualMode mode, HeliDualSizeCategory size) {
    return const [
      ServoChannelConfig(
          servoNumber: 1,
          function: 33,
          description: '上/前/左旋翼电机',
          physicalConnection: '主电机电调'),
      ServoChannelConfig(
          servoNumber: 2,
          function: 34,
          description: '下/后/右旋翼电机',
          physicalConnection: '副电机电调'),
      ServoChannelConfig(
          servoNumber: 3,
          function: 12,
          description: '主斜盘舵机1',
          physicalConnection: '主斜盘舵机1'),
      ServoChannelConfig(
          servoNumber: 4,
          function: 13,
          description: '主斜盘舵机2',
          physicalConnection: '主斜盘舵机2'),
      ServoChannelConfig(
          servoNumber: 5,
          function: 14,
          description: '主斜盘舵机3',
          physicalConnection: '主斜盘舵机3'),
      ServoChannelConfig(
          servoNumber: 6,
          function: 15,
          description: '副斜盘舵机1',
          physicalConnection: '副斜盘舵机1'),
      ServoChannelConfig(
          servoNumber: 7,
          function: 16,
          description: '副斜盘舵机2',
          physicalConnection: '副斜盘舵机2'),
      ServoChannelConfig(
          servoNumber: 8,
          function: 17,
          description: '副斜盘舵机3',
          physicalConnection: '副斜盘舵机3'),
    ];
  }

  // ==================== 辅助方法 ====================
  static HeliSizeCategory _mapDualSizeToSize(HeliDualSizeCategory dualSize) {
    switch (dualSize) {
      case HeliDualSizeCategory.small:
        return HeliSizeCategory.small;
      case HeliDualSizeCategory.medium:
        return HeliSizeCategory.medium;
      case HeliDualSizeCategory.large:
        return HeliSizeCategory.large;
    }
  }
}

/// 直升机预设参数工具类
class HeliParameterPreset {
  /// 获取所有传统单旋翼配置
  static List<HeliConfigKey> get availableTraditionalConfigs => [
        for (final size in HeliSizeCategory.values)
          HeliConfigKey.traditional(size),
      ];

  /// 获取所有双旋翼配置
  static List<HeliConfigKey> get availableDualRotorConfigs => [
        for (final mode in HeliDualMode.values)
          for (final size in HeliDualSizeCategory.values)
            HeliConfigKey.dualRotor(mode, size),
      ];

  /// 获取所有可用配置（共6种）
  static List<HeliConfigKey> get allAvailableConfigs => [
        ...availableTraditionalConfigs,
        ...availableDualRotorConfigs,
      ];

  /// 获取指定配置的完整参数
  static HeliParameterConfig? getConfig(HeliConfigKey key) {
    return HeliParameterConfig.getConfig(key);
  }

  /// 获取参数说明
  static String getParameterDescription(String paramName) {
    final descriptions = {
      // PID参数
      'ATC_RAT_RLL_P': '横滚P增益 - 控制横滚响应速度',
      'ATC_RAT_RLL_I': '横滚I增益 - 消除横滚稳态误差',
      'ATC_RAT_RLL_D': '横滚D增益 - 抑制横滚振荡',
      'ATC_RAT_RLL_FF': '横滚前馈增益 - 提升响应',
      'ATC_RAT_RLL_IMAX': '横滚I积分上限',
      'ATC_RAT_RLL_ILMI': '横滚I积分下限',
      'ATC_RAT_PIT_P': '俯仰P增益 - 控制俯仰响应速度',
      'ATC_RAT_PIT_I': '俯仰I增益 - 消除俯仰稳态误差',
      'ATC_RAT_PIT_D': '俯仰D增益 - 抑制俯仰振荡',
      'ATC_RAT_PIT_FF': '俯仰前馈增益',
      'ATC_RAT_PIT_IMAX': '俯仰I积分上限',
      'ATC_RAT_PIT_ILMI': '俯仰I积分下限',
      'ATC_RAT_YAW_P': '偏航P增益 - 控制偏航响应速度',
      'ATC_RAT_YAW_I': '偏航I增益 - 消除偏航稳态误差',
      'ATC_RAT_YAW_D': '偏航D增益 - 抑制偏航振荡',
      'ATC_RAT_YAW_FF': '偏航前馈增益',
      'ATC_RAT_YAW_IMAX': '偏航I积分上限',
      'ATC_RAT_YAW_ILMI': '偏航I积分下限',
      'ATC_ANG_RLL_P': '横滚角度P增益',
      'ATC_ANG_PIT_P': '俯仰角度P增益',
      'ATC_ANG_YAW_P': '偏航角度P增益',

      // 滤波器
      'ATC_RAT_RLL_FLTT': '横滚输入滤波器(Hz)',
      'ATC_RAT_RLL_FLTE': '横滚误差滤波器(Hz)',
      'ATC_RAT_RLL_FLTD': '横滚微分滤波器(Hz)',
      'ATC_RAT_PIT_FLTT': '俯仰输入滤波器(Hz)',
      'ATC_RAT_PIT_FLTE': '俯仰误差滤波器(Hz)',
      'ATC_RAT_PIT_FLTD': '俯仰微分滤波器(Hz)',
      'ATC_RAT_YAW_FLTT': '偏航输入滤波器(Hz)',
      'ATC_RAT_YAW_FLTE': '偏航误差滤波器(Hz)',
      'ATC_RAT_YAW_FLTD': '偏航微分滤波器(Hz)',

      // 加速度
      'ATC_ACCEL_R_MAX': '横滚最大角加速度',
      'ATC_ACCEL_P_MAX': '俯仰最大角加速度',
      'ATC_ACCEL_Y_MAX': '偏航最大角加速度',

      // 总距/斜盘
      'H_COL_MIN': '最小总距PWM(µs)',
      'H_COL_MAX': '最大总距PWM(µs)',
      'H_COL_MID': '中位总距PWM(µs)',
      'H_COL_ANG_MIN': '最小桨距角(°)',
      'H_COL_ANG_MAX': '最大桨距角(°)',
      'H_COL_ZERO_THRST': '零推力桨距角(°)',
      'H_COL_LAND_MIN': '着陆最小桨距角(°)',
      'H_CYC_MAX': '最大循环角(无量纲)',
      'H_SW_TYPE': '斜盘类型 0=H3 1=H1 2=H3_140 3=H3_120 4=H4_90 5=H4_45',
      'H_SW_COL_DIR': '总距方向 0=正常 1=反向',
      'H_SW_LIN_SVO': '线性化舵机 0=禁用 1=启用',
      'H_COL2_MIN': '第二斜盘最小总距PWM',
      'H_COL2_MAX': '第二斜盘最大总距PWM',
      'H_SW2_TYPE': '第二斜盘类型',
      'H_SW2_COL_DIR': '第二斜盘方向',
      'H_SW2_LIN_SVO': '第二斜盘线性化',

      // RSC参数
      'FRAME_CLASS': '机型分类 4=单旋翼 11=双旋翼',
      'H_HELI_TYPE': '直升机类型 0=传统 1=共轴',
      'H_DUAL_MODE': '双旋翼模式 0=纵列式 1=横列式 2=共轴',
      'H_RSC_MODE': 'RSC模式 1=RC透传 2=外部调速器 3=油门曲线 4=自动油门',
      'H_RSC_SETPOINT': '外部调速器油门设定(%)',
      'H_RSC_IDLE': '怠速油门(%) 电动0% 油动5-15%',
      'H_RSC_CRITICAL': '临界转速比例(%)',
      'H_RSC_RAMP_TIME': '油门斜坡时间(s)',
      'H_RSC_RUNUP_TIME': '旋翼启动时间(s)',
      'H_RSC_SLEWRATE': '油门变化率限制(%/s)',
      'H_RSC_CLDWN_TIME': '冷却时间(s)',

      // 油门曲线
      'H_RSC_THRCRV_0': '0%总距时油门(%)',
      'H_RSC_THRCRV_25': '25%总距时油门(%)',
      'H_RSC_THRCRV_50': '50%总距时油门(%)',
      'H_RSC_THRCRV_75': '75%总距时油门(%)',
      'H_RSC_THRCRV_100': '100%总距时油门(%)',

      // Governor
      'H_RSC_GOV_RPM': 'Governor目标转速(RPM)',
      'H_RSC_GOV_RANGE': 'Governor工作范围(RPM)',
      'H_RSC_GOV_TORQUE': '扭矩限制器(%)',
      'H_RSC_GOV_COMP': '高度补偿(%)',
      'H_RSC_GOV_DROOP': '下垂补偿(%)',
      'H_RSC_GOV_FF': '前馈增益(%)',

      // 尾桨
      'H_TAIL_TYPE': '尾桨类型 0=仅舵机 1=舵机+外置陀螺 2=DDVP 3=DDFP-CW 4=DDFP-CCW',
      'H_TAIL_SPEED': 'DDVP尾桨油门(%)',
      'H_GYR_GAIN': '外置陀螺增益(µs)',
      'H_GYR_GAIN_ACRO': '外置陀螺ACRO增益(µs)',
      'H_COL2YAW': '总距-偏航补偿',

      // DDFP
      'H_DDFP_THST_EXPO': 'DDFP推力曲线指数',
      'H_DDFP_SPIN_MIN': 'DDFP最小转速点',
      'H_DDFP_SPIN_MAX': 'DDFP最大转速点',
      'H_DDFP_BAT_IDX': 'DDFP电池索引',
      'H_DDFP_BAT_V_MAX': 'DDFP最大补偿电压(V)',
      'H_DDFP_BAT_V_MIN': 'DDFP最小补偿电压(V)',

      // 双旋翼
      'H_DCP_SCALER': '差动总距缩放',
      'H_DCP_YAW': '差动总距偏航混合',
      'H_DCP_TRIM': 'DCP微调',
      'H_YAW_SCALER': '偏航到横滚/俯仰缩放',
      'H_YAW_REV_EXPO': '偏航反向指数',

      // 悬停
      'H_HOVER_LEARN': '悬停学习 0=禁用 1=学习 2=学习并保存',
      'H_COL_HOVER': '悬停总距值',

      // 其他
      'H_OPTIONS': '直升机选项位掩码',
      'H_FLYBAR_MODE': '有副翼模式 0=无副翼 1=有副翼',
      'H_SV_MAN': '舵机手动测试',
      'H_SV_TEST': '开机舵机测试循环',

      // 振动抑制
      'INS_HNTCH_ENABLE': '谐波陷波滤波器',
      'INS_HNTCH_FREQ': '陷波中心频率(Hz)',
      'INS_HNTCH_BW': '陷波带宽(Hz)',
      'INS_HNTCH_ATT': '陷波衰减(dB)',
      'INS_GYRO_FILTER': '陀螺仪滤波器(Hz)',
    };
    final desc = descriptions[paramName];
    return desc == null ? paramName : cfgText(desc);
  }

  /// 获取参数单位
  static String? getParameterUnit(String paramName) {
    if (paramName.contains('_PWM') ||
        (paramName.contains('_MIN') &&
            (paramName.contains('H_COL') || paramName.contains('H_COL2'))) ||
        (paramName.contains('_MAX') &&
            (paramName.contains('H_COL') || paramName.contains('H_COL2'))) ||
        (paramName.contains('_MID') && paramName.contains('H_COL')) ||
        paramName == 'H_GYR_GAIN' ||
        paramName == 'H_GYR_GAIN_ACRO') {
      return 'µs';
    }
    if (paramName.contains('_ANG') ||
        paramName == 'H_COL_ZERO_THRST' ||
        paramName == 'H_COL_LAND_MIN') {
      return '°';
    }
    if (paramName.contains('_RPM') || paramName == 'H_RSC_GOV_RPM') {
      return 'RPM';
    }
    if (paramName == 'H_RSC_SETPOINT' ||
        paramName == 'H_RSC_IDLE' ||
        paramName == 'H_RSC_CRITICAL' ||
        paramName.contains('_THRCRV_') ||
        paramName.contains('_TORQUE') ||
        paramName.contains('_COMP') ||
        paramName.contains('_DROOP') ||
        paramName.contains('_FF') ||
        paramName == 'H_TAIL_SPEED') {
      return '%';
    }
    if (paramName.contains('_TIME') &&
        !paramName.contains('FLTT') &&
        !paramName.contains('FLTE')) {
      return 's';
    }
    if (paramName.contains('_SLEWRATE')) {
      return '%/s';
    }
    if (paramName.contains('_FREQ') ||
        paramName.contains('_FLTT') ||
        paramName.contains('_FLTE') ||
        paramName.contains('_FLTD')) {
      return 'Hz';
    }
    if (paramName.contains('_ATT') && paramName.contains('INS')) {
      return 'dB';
    }
    if (paramName == 'H_CYC_MAX') {
      return null; // 无量纲
    }
    if (paramName == 'H_DDFP_BAT_V_MAX' || paramName == 'H_DDFP_BAT_V_MIN') {
      return 'V';
    }
    return null;
  }
}
