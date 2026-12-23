import 'package:agc_flutter/constants/param_import_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('参数分类：阻断级（个体校准与器件身份）', () {
    test('罗盘校准与器件 ID 全部拦截', () {
      const blocked = [
        'COMPASS_OFS_X',
        'COMPASS_OFS2_Y',
        'COMPASS_DIA_X',
        'COMPASS_ODI_Z',
        'COMPASS_MOT_X',
        'COMPASS_MOT2_Z',
        'COMPASS_MOTCT',
        'COMPASS_DEV_ID',
        'COMPASS_DEV_ID2',
        'COMPASS_DEV_ID3',
        'COMPASS_PRIO1_ID',
        'COMPASS_TYPEMASK',
        'COMPASS_DISBLMSK',
        'COMPASS_ORIENT',
        'COMPASS_ORIENT2',
        'COMPASS_CAL_FIT',
        'COMPASS_LEARN',
        'COMPASS_OPTIONS',
        'COMPASS_USE',
        'COMPASS_USE2',
        'COMPASS_ENABLE',
      ];
      for (final name in blocked) {
        final d = ParamImportPolicy.classify(name);
        expect(d.cls, ParamImportClass.blocked, reason: '$name 应被拦截');
        expect(d.category, '罗盘设置与校准');
      }
    });

    test('IMU 校准拦截，但不误伤滤波调参', () {
      const blocked = [
        'INS_ACCOFFS_X',
        'INS_ACC2OFFS_Z',
        'INS_ACCSCAL_Y',
        'INS_ACC3SCAL_X',
        'INS_GYROFFS_Z',
        'INS_GYR2OFFS_X',
        'INS_ACCELCAL_POSX',
        'INS_TCAL1_ENABLE',
      ];
      for (final name in blocked) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 应被拦截');
      }
      // 这些是调参项，必须放行
      const safe = [
        'INS_ACCEL_FILTER',
        'INS_GYRO_FILTER',
        'INS_HNTC2_ENABLE',
        'INS_LOG_BAT_MASK',
      ];
      for (final name in safe) {
        expect(ParamImportPolicy.classify(name).cls, isNot(ParamImportClass.blocked),
            reason: '$name 不应被拦截');
      }
      // IMU 安装位置与机体结构绑定，属于拦截项
      expect(ParamImportPolicy.classify('INS_POS1_X').cls,
          ParamImportClass.blocked);
    });

    test('遥控器行程与舵机机械行程拦截', () {
      for (final name in const [
        'RC1_MIN',
        'RC1_MAX',
        'RC1_TRIM',
        'RC2_REVERSED',
        'RC5_DZ',
        'RC8_EXPO',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 应被拦截');
      }
      for (final name in const [
        'SERVO1_MIN',
        'SERVO3_MAX',
        'SERVO5_TRIM',
        'SERVO9_REVERSED',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 应被拦截');
      }
    });

    test('电池分压比与电流计标定拦截（安全红线）', () {
      for (final name in const [
        'BATT_VOLT_MULT',
        'BATT_AMP_PERVLT',
        'BATT_AMP_OFFSET',
        'BATT_VOLT_OFFSET',
        'BATT2_VOLT_MULT',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 应被拦截');
      }
      // 阈值同样与电池节数/容量绑定，跨机导入会让低压保护失效
      for (final name in const [
        'BATT_LOW_VOLT',
        'BATT_CRT_VOLT',
        'BATT_ARM_VOLT',
        'BATT_CAPACITY',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 与电池配置绑定，应被拦截');
      }
    });

    test('电调协议、传感器安装位置拦截', () {
      for (final name in const [
        'SERVO_BLH_MASK',
        'SERVO_BLH_OTYPE',
        'SERVO_BLH_POLES',
        'SERVO_DSHOT_ESC',
        'GPS_POS1_X',
        'GPS_POS2_Z',
        'INS_POS1_Y',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 与硬件个体绑定，应被拦截');
      }
    });

    test('空速计 / 气压计 / 测距仪标定、飞行统计、系统身份拦截', () {
      for (final name in const [
        'ARSPD_OFFSET',
        'ARSPD_RATIO',
        'ARSPD_TUBE_ORDER',
        'BARO_ALT_OFFSET',
        'RNGFND1_SCALING',
        'STAT_RUNTIME',
        'STAT_FLTTIME',
        'FORMAT_VERSION',
        'SYSID_THISMAV',
        'SYSID_MYGCS',
      ]) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.blocked,
            reason: '$name 应被拦截');
      }
    });

    test('USB 控制台口不允许被覆盖（避免导入后连不上）', () {
      expect(ParamImportPolicy.classify('SERIAL0_PROTOCOL').cls,
          ParamImportClass.blocked);
      expect(ParamImportPolicy.classify('SERIAL0_BAUD').cls,
          ParamImportClass.blocked);
      // 其他串口是条件级
      expect(ParamImportPolicy.classify('SERIAL1_PROTOCOL').cls,
          ParamImportClass.conditional);
    });
  });

  group('参数分类：条件级（机型与硬件接线）', () {
    test('机型、GPS 类型、CAN、串口功能、通道映射都是条件级', () {
      const conditional = [
        'FRAME_CLASS',
        'FRAME_TYPE',
        'Q_ENABLE',
        'Q_FRAME_CLASS',
        'GPS_TYPE',
        'GPS_TYPE2',
        'GPS_GNSS_MODE',
        'GPS_AUTO_CONFIG',
        'CAN_P1_DRIVER',
        'CAN_D1_PROTOCOL',
        'SERIAL1_PROTOCOL',
        'SERIAL2_BAUD',
        'RC_MAP_ROLL',
        'RCMAP_THROTTLE',
        'SERVO1_FUNCTION',
        'BATT_MONITOR',
        'ARSPD_TYPE',
        'INS_ENABLE_MASK',
        'EK3_ENABLE',
        'MOT_PWM_TYPE',
      ];
      for (final name in conditional) {
        expect(ParamImportPolicy.classify(name).cls,
            ParamImportClass.conditional,
            reason: '$name 应为条件级');
      }
    });

    test('PID / 导航 / 失控保护 / 飞行模式属于安全级', () {
      const safe = [
        'ATC_RAT_RLL_P',
        'PSC_POSXY_P',
        'Q_M_THST_HOVER',
        'WPNAV_SPEED',
        'LOIT_SPEED',
        'RTL_ALT',
        'FS_THR_ENABLE',
        'BATT_FS_LOW_ACT',
        'FLTMODE1',
        'LOG_BITMASK',
        'ARMING_CHECK',
        'SR1_POSITION',
        'OSD1_ENABLE',
      ];
      for (final name in safe) {
        expect(ParamImportPolicy.classify(name).cls, ParamImportClass.safe,
            reason: '$name 应放行');
      }
    });
  });

  group('机型比对', () {
    test('FRAME_CLASS/FRAME_TYPE 一致才算同机型', () {
      expect(
        ParamImportPolicy.isSameFrame(
          <String, double>{'FRAME_CLASS': 1, 'FRAME_TYPE': 0},
          <String, double>{'FRAME_CLASS': 1, 'FRAME_TYPE': 0},
        ),
        isTrue,
      );
      expect(
        ParamImportPolicy.isSameFrame(
          <String, double>{'FRAME_CLASS': 1, 'FRAME_TYPE': 0},
          <String, double>{'FRAME_CLASS': 1, 'FRAME_TYPE': 3},
        ),
        isFalse,
      );
      // 缺参数视为不一致（保守）
      expect(
          ParamImportPolicy.isSameFrame(
              <String, double>{'FRAME_CLASS': 1},
              <String, double>{'FRAME_CLASS': 1}),
          isFalse);
    });

    test('Plane 没有 FRAME_CLASS，用舵机功能组合判定（405mini 实测）', () {
      // 405mini 实机：ArduPlane 4.7.1，无 FRAME_CLASS/FRAME_TYPE
      final planeA = <String, double>{
        'Q_ENABLE': 0,
        'SERVO1_FUNCTION': 4,
        'SERVO2_FUNCTION': 19,
        'SERVO3_FUNCTION': 21,
        'SERVO4_FUNCTION': 22,
      };
      final planeSame = Map<String, double>.from(planeA);
      final planeOther = Map<String, double>.from(planeA)
        ..['SERVO2_FUNCTION'] = 77;

      expect(ParamImportPolicy.frameFingerprint(planeA), 'P4-19-21-22');
      expect(ParamImportPolicy.isSameFrame(planeA, planeSame), isTrue);
      expect(ParamImportPolicy.isSameFrame(planeA, planeOther), isFalse);
    });

    test('VTOL 用 Q_FRAME_CLASS，且与固定翼互不相等', () {
      final vtol = <String, double>{
        'Q_ENABLE': 1,
        'Q_FRAME_CLASS': 2,
        'Q_FRAME_TYPE': 1,
      };
      final plane = <String, double>{'Q_ENABLE': 0, 'SERVO1_FUNCTION': 4};
      expect(ParamImportPolicy.frameFingerprint(vtol), 'V2_1');
      expect(ParamImportPolicy.isSameFrame(vtol, Map.of(vtol)), isTrue);
      expect(ParamImportPolicy.isSameFrame(vtol, plane), isFalse);
    });
  });

  group('过滤流程', () {
    Map<String, double> bigCurrent({int frameType = 0}) {
      final m = <String, double>{
        'FRAME_CLASS': 1,
        'FRAME_TYPE': frameType.toDouble(),
      };
      // 填充到阈值以上，启用「本机是否存在」检查
      for (var i = 0; i < 600; i++) {
        m['FILLER_$i'] = 0;
      }
      m['ATC_RAT_RLL_P'] = 0.1;
      return m;
    }

    /// 构造「本机参数表」：以 bigCurrent 为底，并入配置里除机型外的参数，
    /// 这样「本机是否存在」检查只对真正不存在的参数生效。
    Map<String, double> currentWith(
      Map<String, double> incoming, {
      int frameClass = 1,
      int frameType = 0,
    }) {
      final m = bigCurrent(frameType: frameType);
      m.addAll(incoming);
      m['FRAME_CLASS'] = frameClass.toDouble();
      m['FRAME_TYPE'] = frameType.toDouble();
      return m;
    }

    test('机型一致时，功能项导入、校准项拦截', () {
      final incoming = <String, double>{
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 0,
        'ATC_RAT_RLL_P': 0.085,
        'COMPASS_USE': 0,
        'BATT_VOLT_MULT': 21,
        'RC1_MIN': 988,
      };
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: currentWith(incoming),
      );
      expect(r.frameMismatch, isFalse);
      expect(r.accepted.containsKey('ATC_RAT_RLL_P'), isTrue);
      expect(r.accepted.containsKey('COMPASS_USE'), isFalse);
      expect(r.accepted.containsKey('BATT_VOLT_MULT'), isFalse);
      expect(r.accepted.containsKey('RC1_MIN'), isFalse);
      expect(r.acceptedCount, 3); // FRAME_CLASS + FRAME_TYPE + ATC_RAT_RLL_P
      expect(r.skippedCount, 3);
      expect(r.highRiskCount, 2); // 机型参数也导入，但要提示核对
      expect(r.totalCount, 6);
      expect(r.accepted.containsKey('FRAME_TYPE'), isTrue);
    });

    test('机型不一致时仍导入接线配置，但标记 frameMismatch 供提示', () {
      final incoming = <String, double>{
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 3,
        'GPS_TYPE': 9,
        'SERIAL1_PROTOCOL': 42,
        'ATC_RAT_RLL_P': 0.085,
      };
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: currentWith(incoming, frameType: 0),
      );
      expect(r.frameMismatch, isTrue);
      expect(r.acceptedCount, 5);
      expect(r.skippedCount, 0);
      expect(r.highRiskCount, 4);
    });

    test('舵机功能分配 / 串口功能分配 / GPS 类型会导入，并记入 highRisk', () {
      final incoming = <String, double>{
        'SERVO1_FUNCTION': 4,
        'SERVO2_FUNCTION': 19,
        'SERIAL1_PROTOCOL': 23,
        'GPS1_TYPE': 1,
      };
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: currentWith(incoming),
      );
      expect(r.acceptedCount, 4, reason: '接线配置是导入的核心价值，不能被过滤');
      expect(r.highRiskByCategory['舵机功能分配'], 2);
      expect(r.highRiskByCategory['串口功能分配'], 1);
      expect(r.highRiskByCategory['GPS 硬件配置'], 1);
    });

    test('档位③：完整克隆，校准项也写入，但仍剔除本机不存在的参数', () {
      final incoming = <String, double>{
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 0,
        'COMPASS_OFS_X': 12.5,
        'BATT_VOLT_MULT': 21,
        'SOME_NEW_PARAM_FROM_OTHER_FW': 1,
      };
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: currentWith(incoming)
          ..remove('SOME_NEW_PARAM_FROM_OTHER_FW'),
        mode: ParamImportMode.fullClone,
      );
      expect(r.accepted.containsKey('COMPASS_OFS_X'), isTrue);
      expect(r.accepted.containsKey('BATT_VOLT_MULT'), isTrue);
      expect(r.accepted.containsKey('SOME_NEW_PARAM_FROM_OTHER_FW'), isFalse);
      expect(r.skipped.single.category, '本机无此参数');
    });

    test('本机参数未拉全（<阈值）时不剔除「未知参数」', () {
      final incoming = <String, double>{'COMPASS_OFS_X': 1, 'ATC_RAT_RLL_P': 0.1, 'GPS_TYPE': 1};
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: <String, double>{'FRAME_CLASS': 1, 'FRAME_TYPE': 0},
      );
      // 少参数表下不判 unknown，GPS_TYPE 因机型不一致被拦，其余按分类处理
      expect(r.skipped.any((s) => s.category == '本机无此参数'), isFalse);
    });

    test('垂起：Q_ENABLE 0→1 时，Q_ 子参数即使本机当前不存在也要放行', () {
      // 复现现场：本机固定翼(Q_ENABLE=0)，参数表已拉全，Q_ 子参数尚未注册
      final incoming = <String, double>{
        'Q_ENABLE': 1,
        'Q_FRAME_CLASS': 2,
        'Q_FRAME_TYPE': 1,
        'Q_M_SPIN_ARM': 0.10,
        'Q_THR_MIN_PWM': 1000,
        'ATC_RAT_RLL_P': 0.085,
      };
      final current = bigCurrent()
        ..['Q_ENABLE'] = 0
        ..['ATC_RAT_RLL_P'] = 0.1; // 刻意不放 Q_ 子参数
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: current,
      );
      // 根参数 + 全部 Q_ 子参数必须写入，否则重启后垂起功能打不开
      for (final k in [
        'Q_ENABLE',
        'Q_FRAME_CLASS',
        'Q_FRAME_TYPE',
        'Q_M_SPIN_ARM',
        'Q_THR_MIN_PWM'
      ]) {
        expect(r.accepted.containsKey(k), isTrue, reason: '$k 不能被剔除');
      }
      expect(r.skipped.any((s) => s.category == '本机无此参数'), isFalse);
    });

    test('垂起：Q_ENABLE 保持 0 时，Q_ 子参数仍按未知参数剔除', () {
      // 根参数未改变（本机=0，配置=0），子参数缺失是真实不支持，不应豁免
      final incoming = <String, double>{
        'Q_ENABLE': 0,
        'Q_M_SPIN_ARM': 0.10,
      };
      final current = bigCurrent()..['Q_ENABLE'] = 0;
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: current,
      );
      expect(r.accepted.containsKey('Q_M_SPIN_ARM'), isFalse);
      expect(
          r.skipped.any(
              (s) => s.name == 'Q_M_SPIN_ARM' && s.category == '本机无此参数'),
          isTrue);
    });

    test('非根参数的未知参数仍照常剔除（豁免不泛化）', () {
      final incoming = <String, double>{
        'Q_ENABLE': 1,
        'SOME_OTHER_FW_PARAM': 1,
      };
      final current = bigCurrent()..['Q_ENABLE'] = 0;
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: current,
      );
      expect(r.accepted.containsKey('Q_ENABLE'), isTrue);
      expect(r.accepted.containsKey('SOME_OTHER_FW_PARAM'), isFalse);
    });

    test('跳过统计按分组聚合', () {
      final incoming = <String, double>{
        'COMPASS_OFS_X': 1,
        'COMPASS_OFS_Y': 2,
        'RC1_MIN': 988,
        'RC1_MAX': 2011,
        'RC1_TRIM': 1502,
        'BATT_VOLT_MULT': 21,
      };
      final r = ParamImportPolicy.filter(
        incoming: incoming,
        currentParams: bigCurrent(),
      );
      final byCat = r.skippedByCategory;
      expect(byCat['罗盘设置与校准'], 2);
      expect(byCat['遥控器行程校准'], 3);
      expect(byCat['电池校准'], 1);
    });

    test('硬件根参数识别与剔除', () {
      final params = <String, double>{
        'GPS_TYPE': 1,
        'CAN_P1_DRIVER': 1,
        'ATC_RAT_RLL_P': 0.1,
      };
      expect(ParamImportPolicy.containsHardwareRootParam(params), isTrue);
      final stripped = ParamImportPolicy.stripHardwareRootParams(params);
      expect(stripped.containsKey('GPS_TYPE'), isFalse);
      expect(stripped.containsKey('CAN_P1_DRIVER'), isFalse);
      expect(stripped.containsKey('ATC_RAT_RLL_P'), isTrue);
    });
  });

  group('真实样本回归（NAS AP配置好参数收集）', () {
    test('Y3 那份 COMPASS_USE=0 必须被拦截——这是罗盘异常的直接原因', () {
      // 摘自 Y3垂起(不转圈).param
      final incoming = <String, double>{
        'COMPASS_USE': 0,
        'COMPASS_USE2': 0,
        'COMPASS_USE3': 0,
        'COMPASS_DEV_ID': 855305,
        'COMPASS_PRIO1_ID': 855305,
      };
      for (final entry in incoming.entries) {
        expect(ParamImportPolicy.classify(entry.key).cls,
            ParamImportClass.blocked,
            reason: '${entry.key}=${entry.value} 必须拦截');
      }
    });

    test('三份文件里 BATT_VOLT_MULT 差异（11.12 / 21 / 21）必须拦截', () {
      expect(ParamImportPolicy.classify('BATT_VOLT_MULT').cls,
          ParamImportClass.blocked);
      expect(ParamImportPolicy.classify('BATT_AMP_PERVLT').cls,
          ParamImportClass.blocked);
    });

    test('GPS_TYPE2 / SERIAL1_PROTOCOL 差异属于条件级，机型不同时被拦', () {
      expect(ParamImportPolicy.classify('GPS_TYPE2').cls,
          ParamImportClass.conditional);
      expect(ParamImportPolicy.classify('SERIAL1_PROTOCOL').cls,
          ParamImportClass.conditional);
      expect(ParamImportPolicy.classify('SERIAL2_PROTOCOL').cls,
          ParamImportClass.conditional);
    });
  });
}
