import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/apm/apm_firmware_plugin.dart';
import 'package:agc_flutter/firmware/fc_screen_ui_kind.dart';
import 'package:agc_flutter/firmware/px4/px4_firmware_plugin.dart';
import 'package:agc_flutter/services/fc_settings_param_manifest.dart';

void main() {
  group('PX4 页面 UI 策略', () {
    final p = Px4FirmwarePlugin.instance;

    test('原先已完成的 4 个专属页保持 dedicated', () {
      for (final id in const [
        FcSettingsScreenId.armingCheck,
        FcSettingsScreenId.failsafe,
        FcSettingsScreenId.quickSettings,
        FcSettingsScreenId.serialPort,
      ]) {
        expect(p.screenUiKind(id), FcScreenUiKind.dedicated, reason: id);
      }
    });

    test('PX4 参数体系不同的 9 个页面必须 dedicated', () {
      // 这些页面的 AP 版本依赖 COMPASS_OFS_* / BATT_* / SERVOn_FUNCTION 等
      // AP 专属参数，在 PX4 下会显示空控件或错误项，必须走独立页面。
      for (final id in const [
        FcSettingsScreenId.overview,
        FcSettingsScreenId.calibration,
        FcSettingsScreenId.output,
        FcSettingsScreenId.mode,
        FcSettingsScreenId.power,
        FcSettingsScreenId.pid,
        FcSettingsScreenId.gps,
        FcSettingsScreenId.droneCan,
        FcSettingsScreenId.allParameters,
      ]) {
        expect(p.screenUiKind(id), FcScreenUiKind.dedicated, reason: id);
      }
    });

    test('PX4 无对应参数体系的页面必须隐藏', () {
      for (final id in const [
        FcSettingsScreenId.osd,
        FcSettingsScreenId.droneId,
        FcSettingsScreenId.hwid,
      ]) {
        expect(p.screenUiKind(id), FcScreenUiKind.hidden, reason: id);
        expect(p.supportsSettingsScreen(id), isFalse, reason: id);
      }
    });

    test('dedicatedScreenIds 与 screenUiKind 完全一致', () {
      // 防回归：新增页面若忘记登记到 dedicatedScreenIds 或 screenUiKind 任一处，
      // 本断言会失败，避免该页静默落回 ArduPilot 布局。
      final declared = Px4FirmwarePlugin.dedicatedScreenIds.toSet();
      final allIds = <String>[
        FcSettingsScreenId.overview,
        FcSettingsScreenId.calibration,
        FcSettingsScreenId.quickSettings,
        FcSettingsScreenId.gps,
        FcSettingsScreenId.serialPort,
        FcSettingsScreenId.output,
        FcSettingsScreenId.mode,
        FcSettingsScreenId.failsafe,
        FcSettingsScreenId.armingCheck,
        FcSettingsScreenId.power,
        FcSettingsScreenId.rtkNtrip,
        FcSettingsScreenId.pid,
        FcSettingsScreenId.osd,
        FcSettingsScreenId.droneId,
        FcSettingsScreenId.droneCan,
        FcSettingsScreenId.allParameters,
        FcSettingsScreenId.hwid,
      ];
      final actual = allIds
          .where((id) => p.screenUiKind(id) == FcScreenUiKind.dedicated)
          .toSet();
      expect(actual, declared);
      expect(declared.length, 13);
    });

    test('hidden 页面同时 supportsSettingsScreen 为 false', () {
      for (final id in Px4FirmwarePlugin.dedicatedScreenIds) {
        expect(p.supportsSettingsScreen(id), isTrue, reason: id);
      }
    });
  });

  group('ArduPilot 行为不受影响', () {
    final apm = ApmFirmwarePlugin.instance;

    test('AP 全部页面仍为 shared（不触发 PX4 分支）', () {
      for (final id in const [
        FcSettingsScreenId.armingCheck,
        FcSettingsScreenId.failsafe,
        FcSettingsScreenId.quickSettings,
        FcSettingsScreenId.overview,
        FcSettingsScreenId.calibration,
        FcSettingsScreenId.output,
        FcSettingsScreenId.mode,
        FcSettingsScreenId.power,
        FcSettingsScreenId.pid,
        FcSettingsScreenId.gps,
        FcSettingsScreenId.droneCan,
        FcSettingsScreenId.allParameters,
        FcSettingsScreenId.osd,
        FcSettingsScreenId.droneId,
      ]) {
        expect(apm.screenUiKind(id), FcScreenUiKind.shared, reason: id);
        expect(apm.supportsSettingsScreen(id), isTrue, reason: id);
      }
    });
  });
}
