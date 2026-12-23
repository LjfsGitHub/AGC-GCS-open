import 'dart:typed_data';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/providers/inav/magnetometer_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/magnetometer_page.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';
import 'package:agc_flutter/services/msp/msp_codes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _MagSent {
  final int code;
  final Uint8List payload;
  const _MagSent(this.code, this.payload);
}

class _MagFakeMspClient extends MspClient {
  final List<_MagSent> sent = <_MagSent>[];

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
    sent.add(_MagSent(code, payload ?? Uint8List(0)));
    return MspResponse(
      frame: MspFrame(
        version: version,
        direction: MspDirection.fromFc,
        code: code,
        payload: Uint8List(0),
        flagV2: flagV2,
      ),
      roundTrip: Duration.zero,
    );
  }
}

/// 重连会等 2s + 多次重试，单测里替换成空实现，只验证 MSP 帧。
class _NoReconnectMspProvider extends MspProvider {
  _NoReconnectMspProvider({required MspClient client}) : super(client: client);

  @override
  Future<void> reconnectAfterReboot() async {}
}

/// 「罗盘」页（官方内部 id `magnetometer`，中文标题沿用官方的「罗盘」）
/// 逐控件对齐回归。
///
/// 官方依据：
/// - `tabs/magnetometer.html:1-215` 两栏结构（左 `#interactive_block` 画布、
///   右 `600px` 两个 `gui_box grey`）；
/// - `src/css/tabs/magnetometer.css:118-216`（`.axis-table` / `.info` / `.cli-box`）；
/// - `tabs/magnetometer.js:224-311`（预设角度、CLI 串、预设/角度注释二选一）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InavMagnetometerProvider', () {
    InavMagnetometerProvider build() =>
        InavMagnetometerProvider(mspProvider: MspProvider());

    test('预设模式 CLI 串只有 align_mag', () {
      final p = build();
      p.debugSeed(magUsePreset: true, alignMagPreset: 3);
      expect(p.cliMagString, 'align_mag=3');
    });

    test('自定义模式：三个角度全 0 时 yaw 写 1（官方强制走角度模式）', () {
      final p = build();
      p.debugSeed(
          magUsePreset: false, magRoll: 0, magPitch: 0, magYaw: 0);
      expect(p.cliMagString,
          'align_mag_roll=0 align_mag_pitch=0 align_mag_yaw=1');
    });

    test('自定义模式：roll 非 0 且 yaw 为 0 时 yaw 不应再加 1', () {
      // 这是修复前的 bug：旧实现按「yaw == 0」加 1，会多写 0.1°。
      final p = build();
      p.debugSeed(magUsePreset: false, magRoll: 90, magPitch: 0, magYaw: 0);
      expect(p.cliMagString,
          'align_mag_roll=900 align_mag_pitch=0 align_mag_yaw=0');
    });

    test('飞控全 0 时，预设角度直接取 getAxisDegreeWithPreset 的值', () {
      final p = build();
      // CW90 = preset 2 → (pitch, roll, yaw) = (0, 0, 90)
      p.debugSeed(alignMagPreset: 2);
      expect(p.magPitchDeg, 0);
      expect(p.magRollDeg, 0);
      expect(p.magYawDeg, 90);

      // CW180_FLIP = preset 7 → (180, 0, 180)
      p.debugSeed(alignMagPreset: 7);
      expect(p.magPitchDeg, 180);
      expect(p.magRollDeg, 0);
      expect(p.magYawDeg, 180);
    });

    test('飞控有 board 对齐时，预设角度要合成（官方 getAxisDegreeWithPresetAndBoardOrientation）', () {
      final p = build();
      p.debugSeed(alignMagPreset: 2);
      final plain = (p.magPitchDeg, p.magRollDeg, p.magYawDeg);
      // 飞控绕 yaw 转 90° 后，预设显示值必须变化
      p.debugSeed(alignMagPreset: 2, boardYaw: 90);
      final composed = (p.magPitchDeg, p.magRollDeg, p.magYawDeg);
      expect(composed, isNot(equals(plain)));
    });

    test('改 board 角度会带动预设模式的滑杆显示值', () {
      final p = build();
      p.debugSeed(alignMagPreset: 2);
      final before = p.magYawDeg;
      p.updateBoardYaw(45);
      expect(p.magYawDeg, isNot(before));
      // 自定义模式下改 board 不应改动 mag 角度
      p.debugSeed(magUsePreset: false, magRoll: 10, magPitch: 20, magYaw: 30);
      p.updateBoardYaw(90);
      expect((p.magRollDeg, p.magPitchDeg, p.magYawDeg), (10, 20, 30));
    });

    test('elementToShow 限幅 0..29', () {
      final p = build();
      p.setElementToShow(29);
      expect(p.elementToShow, 29);
      p.setElementToShow(99);
      expect(p.elementToShow, 29);
      p.setElementToShow(-5);
      expect(p.elementToShow, 0);
    });
  });

  group('保存并重启链路（官方 tabs/magnetometer.js:112-168）', () {
    test('saveBoardAndCommit 写完 EEPROM 后必须发 MSP_SET_REBOOT + 重连', () async {
      final client = _MagFakeMspClient();
      final p = InavMagnetometerProvider(
        mspProvider: _NoReconnectMspProvider(client: client),
      );
      addTearDown(p.dispose);
      // debugSeed 提供 alignment，让保存流程真的走下去（不会被 early return）。
      p.debugSeed(boardRoll: 10, boardPitch: 20, boardYaw: 30);

      await p.saveBoardAndCommit();

      final codes = client.sent.map((e) => e.code).toList();
      expect(codes, contains(MspCodes.mspSetBoardAlignment));
      expect(codes, contains(MspCodes.mspEepromWrite));
      expect(codes, contains(MspCodes.mspSetReboot));
      // EEPROM 写必须先于 reboot（官方 saveChain 末尾 + setExitPoint(reboot)）
      expect(codes.indexOf(MspCodes.mspEepromWrite),
          lessThan(codes.indexOf(MspCodes.mspSetReboot)));
    });
  });

  group('罗盘页布局', () {
    Future<InavMagnetometerProvider> pump(
      WidgetTester tester,
      Size size, {
      bool magUsePreset = true,
      int alignMagPreset = 2,
      int boardYaw = 0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final provider = InavMagnetometerProvider(mspProvider: msp);
      // 已注入 alignment，页面 initState 就不会去走真实 MSP 链路
      provider.debugSeed(
        attitude:
            const InavAttitude(rollDeg: 1.5, pitchDeg: -2.0, yawDeg: 123),
        alignMagPreset: alignMagPreset,
        magUsePreset: magUsePreset,
        magRoll: 10,
        magPitch: 20,
        magYaw: 30,
        boardYaw: boardYaw,
      );
      addTearDown(provider.stopPolling);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavMagnetometerProvider>.value(
                value: provider),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavMagnetometerPage()),
          ),
        ),
      );
      await tester.pump();
      provider.stopPolling();
      await tester.pump();
      return provider;
    }

    testWidgets('顶部说明用官方全文，不是旧的机翻句', (tester) async {
      await pump(tester, const Size(1280, 900));
      expect(find.textContaining('在四轴上得到相同的位置'), findsOneWidget);
      expect(find.textContaining('内倾上得同相间'), findsNothing);
      expect(find.textContaining('注意：'), findsOneWidget);
    });

    testWidgets('两个 gui_box 的蓝色 info-box 文案', (tester) async {
      await pump(tester, const Size(1280, 900));
      expect(find.textContaining('1. 选择飞控对齐'), findsOneWidget);
      expect(find.textContaining('2. 选择一个预设'), findsOneWidget);
      expect(
          find.textContaining(
              'align_board_roll, align_board_pitch, align_board_yaw'),
          findsWidgets);
      expect(
          find.textContaining(
              'align_mag_roll, align_mag_pitch, align_mag_yaw'),
          findsWidgets);
    });

    testWidgets('两套轴表共 6 个滑杆 + 6 个数字框 + 6 个轴名列', (tester) async {
      await pump(tester, const Size(1280, 900));
      expect(find.byType(Slider), findsNWidgets(6));
      expect(find.byType(TextField), findsNWidgets(6));
      // Roll / Pitch / Yaw 至少在 board 表与 mag 表各出现一次
      // （3D 视图的提示层里也可能有同名文本，所以用 atLeast）
      expect(find.text('Roll'), findsAtLeastNWidgets(2));
      expect(find.text('Pitch'), findsAtLeastNWidgets(2));
      expect(find.text('Yaw'), findsAtLeastNWidgets(2));
    });

    testWidgets('轴表表头：轴 / 参数名 / 数值 [角度]', (tester) async {
      await pump(tester, const Size(1280, 900));
      expect(find.text('轴'), findsNWidgets(2));
      expect(find.text('数值 [角度]'), findsNWidgets(2));
    });

    testWidgets('两条 CLI 预览行', (tester) async {
      await pump(tester, const Size(1280, 900));
      expect(find.textContaining('align_board_roll='), findsOneWidget);
      expect(find.textContaining('align_mag='), findsOneWidget);
    });

    testWidgets('预设模式：注释显示「预设」，自定义模式显示「角度」', (tester) async {
      await pump(tester, const Size(1280, 900), magUsePreset: true);
      expect(find.textContaining('方向由以下方式设置：预设'), findsOneWidget);
      expect(find.textContaining('方向由以下方式设置：角度'), findsNothing);

      await pump(tester, const Size(1280, 900), magUsePreset: false);
      expect(find.textContaining('方向由以下方式设置：角度'), findsOneWidget);
      expect(find.textContaining('方向由以下方式设置：预设'), findsNothing);
    });

    testWidgets('型号下拉含官方 30 项，首项为 XYZ（磁力计轴）', (tester) async {
      await pump(tester, const Size(1280, 900));
      // 展开第二个下拉（element_to_show）
      final dropdowns = find.byType(DropdownButton<int>);
      expect(dropdowns, findsNWidgets(2));
      await tester.tap(dropdowns.at(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('XYZ（磁力计轴）'), findsWidgets);
      expect(find.text('AK8963C'), findsWidgets);
      expect(find.text('BN-880'), findsWidgets);
      // 30 项后续需要滚动才可见，直接对常量断言更稳
      expect(inavMagElementOptions.length, 30);
      expect(inavMagElementOptions.first, 'XYZ');
      expect(inavMagElementOptions.last, 'WS-M181');
      // 关闭菜单
      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('预设下拉含官方 9 项（Default + 8 个 CW）', (tester) async {
      await pump(tester, const Size(1280, 900), alignMagPreset: 0);
      final dropdowns = find.byType(DropdownButton<int>);
      await tester.tap(dropdowns.at(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Default'), findsWidgets);
      expect(find.text('CW 0°'), findsWidgets);
      expect(inavMagPresetOptions.length, 9);
      expect(inavMagPresetOptions.first, 'Default');
      expect(inavMagPresetOptions.last, 'CW 270° flip');
      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });

    const sizes = <String, Size>{
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    };

    for (final entry in sizes.entries) {
      testWidgets('罗盘页在${entry.key}下不溢出', (tester) async {
        await pump(tester, entry.value);
        expect(tester.takeException(), isNull);
        expect(find.byType(InavMagnetometerPage), findsOneWidget);
        // 官方 .attitude_note2 的方位说明在 390 宽下不能被 Stack 静默裁切。
        final note = find.text('（北: 0, 东: 90, 南: 180, 西: 270）');
        expect(note, findsOneWidget);
        expect(tester.getRect(note).right, lessThanOrEqualTo(entry.value.width),
            reason: '${entry.key} 下方位说明被裁出屏幕');
      });
    }
  });
}
