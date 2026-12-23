import 'dart:typed_data';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mixer_presets.dart';
import 'package:agc_flutter/models/inav/inav_outputs_models.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/providers/inav/mixer_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mixer_page.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';
import 'package:agc_flutter/services/msp/msp_codes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 电机混控向导对齐回归。
///
/// 官方依据：
/// - `tabs/mixer.js:624-636` WIZARD_MOTOR_POSITIONS（9 机型 + 坐标）
/// - `tabs/mixer.js:929-930` 按 `currentMixerPreset.image` 决定向导显隐
/// - `tabs/mixer.js:660-661` stopMotors、`:718-730` 10ms 脉冲 ×3、`:823-838` 应用映射
/// - `tabs/mixer.js:941-948` 切平台清 EZ_TUNE（`mspHelper.saveEzTune()`）
/// - `tabs/mixer.js:831-843` 应用后 `saveAndReboot()`
class _Sent {
  final int code;
  final Uint8List payload;

  const _Sent(this.code, this.payload);
}

class _FakeMspClient extends MspClient {
  final Map<int, List<Uint8List>> scripted;
  final List<_Sent> sent = <_Sent>[];

  _FakeMspClient([this.scripted = const {}]);

  @override
  Future<MspResponse> request({
    bool allowWhenNonMspProtocol = false,
    required int code,
    Uint8List? payload,
    MspProtocolVersion version = MspProtocolVersion.v2,
    int flagV2 = 0,
    Duration timeout = const Duration(milliseconds: 800),
    int retries = 3,
    bool highPriority = false,
    bool usbMinTimeout = true,
    bool dedupe = true,
  }) async {
    sent.add(_Sent(code, payload ?? Uint8List(0)));
    final list = scripted[code];
    final respPayload =
        (list != null && list.isNotEmpty) ? list.removeAt(0) : Uint8List(0);
    return MspResponse(
      frame: MspFrame(
        version: version,
        direction: MspDirection.fromFc,
        code: code,
        payload: respPayload,
        flagV2: flagV2,
      ),
      roundTrip: Duration.zero,
    );
  }
}

Uint8List _ezTunePayload({required bool enabled, int filterHz = 80}) {
  final b = Uint8List(11);
  final bd = ByteData.sublistView(b);
  bd.setUint8(0, enabled ? 1 : 0);
  bd.setUint16(1, filterHz, Endian.little);
  for (var i = 3; i <= 10; i++) {
    bd.setUint8(i, 100);
  }
  return b;
}

Uint8List _miscPayload({int minCommand = 1000, int maxThrottle = 2000}) {
  final b = Uint8List(10);
  final bd = ByteData.sublistView(b);
  bd.setInt16(0, 1500, Endian.little); // midrc
  bd.setUint16(2, 1000, Endian.little); // minthrottle
  bd.setUint16(4, maxThrottle, Endian.little);
  bd.setUint16(6, minCommand, Endian.little);
  bd.setUint16(8, 800, Endian.little); // failsafe
  return b;
}

InavMixerConfigV2 _mixerOf(int presetId, int motors) => InavMixerConfigV2(
      yawMotorDirection: 0,
      yawJumpPreventionLimit: 0,
      motorStopOnLow: 0,
      platformType: InavMixerPlatforms.multirotor,
      hasFlaps: 0,
      appliedMixerPreset: presetId,
      numberOfMotors: motors,
      numberOfServos: 0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WIZARD_MOTOR_POSITIONS 机型集合', () {
    test('官方 9 种机型都在，共轴/固定翼/custom 不在', () {
      const supported = [
        'quad_x',
        'quad_p',
        'vtail_quad',
        'atail_quad',
        'hex_x',
        'hex_p',
        'octo_flat_x',
        'octo_flat_p',
        'tri'
      ];
      for (final image in supported) {
        expect(InavMixerWizard.isSupported(image), isTrue, reason: image);
      }
      expect(InavMixerWizard.positionsByImage.length, 9);
      for (final image in ['y6', 'y4', 'octo_x8', 'airplane', 'custom', 'flying_wing']) {
        expect(InavMixerWizard.isSupported(image), isFalse, reason: image);
      }
    });

    test('位置个数 = 电机数（3 / 4 / 6 / 8）', () {
      expect(InavMixerWizard.positionsFor('tri').length, 3);
      for (final image in ['quad_x', 'quad_p', 'vtail_quad', 'atail_quad']) {
        expect(InavMixerWizard.positionsFor(image).length, 4, reason: image);
      }
      for (final image in ['hex_x', 'hex_p']) {
        expect(InavMixerWizard.positionsFor(image).length, 6, reason: image);
      }
      for (final image in ['octo_flat_x', 'octo_flat_p']) {
        expect(InavMixerWizard.positionsFor(image).length, 8, reason: image);
      }
    });
  });

  group('applyWizardMapping 按机型电机数', () {
    InavMixerProvider seed(int presetId, int motors) {
      final p = InavMixerProvider(mspProvider: MspProvider());
      p.debugSeed(
        motorRules: const [],
        servoRules: const [],
        mixer: _mixerOf(presetId, motors),
      );
      addTearDown(p.dispose);
      return p;
    }

    test('Tri 3 电机：映射按 motorMixer[position] 落表', () {
      final p = seed(1, 3); // tri
      final preset = InavMixerPresets.byId(1)!;
      p.applyWizardMapping([2, 0, 1]);
      expect(p.motorRules, [
        preset.motorMixer[2],
        preset.motorMixer[0],
        preset.motorMixer[1],
      ]);
    });

    test('Octo Flat X 8 电机：8 行 + 逆序映射', () {
      final p = seed(13, 8);
      final preset = InavMixerPresets.byId(13)!;
      final mapping = [7, 6, 5, 4, 3, 2, 1, 0];
      p.applyWizardMapping(mapping);
      expect(p.motorRules.length, 8);
      expect(p.motorRules, [for (final pos in mapping) preset.motorMixer[pos]]);
      expect(p.isDirty, isTrue);
    });

    test('重复位置 / 越界 / 长度不符一律拒绝，索引不变', () {
      final p = seed(3, 4);
      p.applyWizardMapping([0, 1, 1, 3]); // 重复
      expect(p.isDirty, isFalse);
      p.applyWizardMapping([0, 1, 2, 4]); // 越界
      expect(p.isDirty, isFalse);
      p.applyWizardMapping([0, 1, 2]); // 长度不符
      expect(p.isDirty, isFalse);
      p.applyWizardMapping([0, 1, 2, 3]);
      expect(p.isDirty, isTrue);
    });

    test('不支持的机型（Octo X8）不生成向导规则', () {
      final p = seed(11, 8);
      p.applyWizardMapping(List<int>.generate(8, (i) => i));
      expect(p.isDirty, isFalse);
    });
  });

  group('MSP_SET_MOTOR 定位脉冲', () {
    test('开始脉冲：只有当前电机 spin，其余 mincommand；取消时全部 mincommand', () async {
      final client = _FakeMspClient({
        MspCodes.mspv2InavMisc: [_miscPayload()],
      });
      final p = InavMixerProvider(mspProvider: MspProvider(client: client));
      p.debugSeed(
        motorRules: const [],
        servoRules: const [],
        mixer: _mixerOf(3, 4),
      );
      addTearDown(p.cancelWizardPulse);
      addTearDown(p.dispose);

      await p.startWizardPulse(1);
      final motors = client.sent
          .where((e) => e.code == MspCodes.mspSetMotor)
          .toList();
      expect(motors, isNotEmpty);

      final spin = motors.last.payload;
      expect(spin.length, 16);
      final bd = ByteData.sublistView(spin);
      // spin = mincommand + 15% * (maxthrottle - mincommand) = 1150
      expect(bd.getUint16(1 * 2, Endian.little), 1150);
      for (var i = 0; i < 8; i++) {
        if (i == 1) continue;
        expect(bd.getUint16(i * 2, Endian.little), 1000);
      }

      p.cancelWizardPulse();
      final stopped = client.sent
          .where((e) => e.code == MspCodes.mspSetMotor)
          .last
          .payload;
      final sbd = ByteData.sublistView(stopped);
      for (var i = 0; i < 8; i++) {
        expect(sbd.getUint16(i * 2, Endian.little), 1000, reason: 'motor $i');
      }
      expect(p.isWizardPulsing, isFalse);
    });

    test('不支持的机型不会发 MSP_SET_MOTOR', () async {
      final client = _FakeMspClient();
      final p = InavMixerProvider(mspProvider: MspProvider(client: client));
      p.debugSeed(
        motorRules: const [],
        servoRules: const [],
        mixer: _mixerOf(11, 8), // octo_x8 无向导
      );
      addTearDown(p.dispose);
      await p.startWizardPulse(0);
      expect(client.sent.where((e) => e.code == MspCodes.mspSetMotor), isEmpty);
    });
  });

  group('切平台清 EZ_TUNE', () {
    test('非 MULTIROTOR/TRICOPTER 才清', () {
      expect(
        InavMixerProvider.shouldClearEzTune(InavMixerPlatforms.multirotor),
        isFalse,
      );
      expect(
        InavMixerProvider.shouldClearEzTune(InavMixerPlatforms.tricopter),
        isFalse,
      );
      for (final platform in [
        InavMixerPlatforms.airplane,
        InavMixerPlatforms.helicopter,
        InavMixerPlatforms.rover,
        InavMixerPlatforms.boat,
      ]) {
        expect(InavMixerProvider.shouldClearEzTune(platform), isTrue);
      }
    });

    test('disableEzTune 只把 enabled 置 0，保留其余 10 个字段', () async {
      final client = _FakeMspClient({
        MspCodes.msp2InavEzTune: [
          _ezTunePayload(enabled: true, filterHz: 80),
        ],
      });
      final p = InavMixerProvider(mspProvider: MspProvider(client: client));
      addTearDown(p.dispose);
      await p.disableEzTune();

      final writes = client.sent
          .where((e) => e.code == MspCodes.msp2InavEzTuneSet)
          .toList();
      expect(writes, hasLength(1));
      expect(writes.single.payload.length, 11);
      expect(writes.single.payload[0], 0);
      expect(writes.single.payload[1], 80); // filterHz 低位保留
      expect(writes.single.payload[3], 100); // axisRatio 保留
      expect(writes.single.payload[10], 100); // snappiness 保留
    });
  });

  group('向导弹窗（三端不溢出）', () {
    for (final entry in <String, Size>{
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('${entry.key}：默认 Quad X 显示 4 个位置按钮 + 安全提示',
          (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = _FakeMspClient({
          MspCodes.mspv2InavMisc: [_miscPayload()],
        });
        final msp = MspProvider(client: client);
        await tester.pumpWidget(
          ChangeNotifierProvider<MspProvider>.value(
            value: msp,
            child: const MaterialApp(
              locale: Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: InavMixerPage()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 默认 preset = Quad X（支持向导）
        expect(find.byKey(const ValueKey('wizard-pos-btn-0')), findsNothing);
        await tester.tap(find.text('电机混控向导').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // 安全提示必须先于「开始」出现，且按钮写明会转动电机。
        expect(find.textContaining('先取下桨叶'), findsOneWidget);
        expect(find.textContaining('会转动电机'), findsOneWidget);
        for (var i = 0; i < 4; i++) {
          expect(find.byKey(ValueKey('wizard-pos-btn-$i')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('wizard-pos-btn-4')), findsNothing);

        // 主动触发后才脉冲；随后停止并复核。
        await tester.tap(find.text('开始定位（会转动电机）'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('正在定位第 1 个电机'), findsOneWidget);
        await tester.tap(find.text('停止并复位电机'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('关闭'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      });
    }
  });
}
