import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/models/frame_parameter_config.dart';

/// 机架预设定时器分组守门测试。
///
/// ArduPilot 同一 timer 组内不能混用电机（DShot/电调 PWM）与 50Hz 舵机，
/// 否则输出频率无法同时满足，飞控会拒绝配置或舵机/电机行为异常。
/// 405-Mini 的真实分组是 12 | 34 | 56 | 789（S7/S8/S9 共用 TIMER3）。
void main() {
  group('定时器分组表', () {
    test('AET-405-Mini 为 12 | 34 | 56 | 789', () {
      expect(FlightControllerModel.aet405Mini.timerGroups, const [
        [1, 2],
        [3, 4],
        [5, 6],
        [7, 8, 9],
      ]);
    });

    test('分组覆盖飞控全部 PWM 输出，且不重复', () {
      for (final model in FlightControllerModel.values) {
        final flat = model.timerGroups.expand((g) => g).toList();
        expect(flat.toSet().length, flat.length,
            reason: '${model.name} 分组存在重复通道: $flat');
        expect(flat.length, model.servoOutputCount,
            reason: '${model.name} 分组通道数与 servoOutputCount 不一致: $flat');
      }
    });
  });

  group('各机架预设不混用电机与舵机', () {
    for (final model in FlightControllerModel.values) {
      if (!FlightControllerModel.supportsFrameProfile(model)) continue;
      for (final frameType in FrameType.values) {
        test('${model.displayName} / ${frameType.name}', () {
          final config = FrameParameterPreset.getConfig(
            fcModel: model,
            frameType: frameType,
          );
          expect(config, isNotNull);
          expect(
            config!.checkTimerConflicts(fcModel: model),
            isEmpty,
            reason: '${model.displayName}/${frameType.name} 定时器组冲突',
          );
        });
      }
    }
  });

  test('AET-405-Mini 预设只写 S1-S9，且 9 路都有明确功能', () {
    const mini = FlightControllerModel.aet405Mini;
    final leak = RegExp(r'^SERVO(10|11|12)_');
    for (final frameType in FrameType.values) {
      final config = FrameParameterPreset.getConfig(
        fcModel: mini,
        frameType: frameType,
      )!;
      final params = config.getAllParameters(WingspanCategory.medium);
      expect(params.keys.where(leak.hasMatch), isEmpty,
          reason: '${frameType.name} 写入了板上不存在的输出');
      for (var i = 1; i <= 9; i++) {
        expect(params['SERVO${i}_FUNCTION'], isNotNull,
            reason: '${frameType.name} 缺少 SERVO${i}_FUNCTION');
      }
    }
  });
}
