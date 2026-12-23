import 'dart:typed_data';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mixer_models.dart';
import 'package:agc_flutter/providers/inav/mixer_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_logic_condition_table.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:agc_flutter/services/inav/mixer_service.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';
import 'package:agc_flutter/services/msp/msp_codes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// D-34 回收：混控页 LC 弹窗的「状态」列 + 350ms 轮询。
///
/// 官方依据：
/// - `tabs/mixer.js:1062`：`interval.add('logic_conditions_pull', ..., 350)`
/// - `tabs/mixer.js:1084-1090`：`loadLogicConditionsStatus` → `FC.LOGIC_CONDITIONS.update()`
/// - 固件 `fc_msp.c:664`：`MSP2_INAV_LOGIC_CONDITIONS_STATUS` 每条一个 int32
class _RequestRecord {
  final int code;
  const _RequestRecord(this.code);
}

class _FakeMspClient extends MspClient {
  final Map<int, List<Uint8List>> scriptedResponses;
  final List<_RequestRecord> sent = [];

  _FakeMspClient(this.scriptedResponses) : super();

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
    sent.add(_RequestRecord(code));
    final list = scriptedResponses[code];
    final respPayload =
        (list != null && list.isNotEmpty) ? list.removeAt(0) : Uint8List(0);
    return MspResponse(
      frame: MspFrame(
          version: version,
          direction: MspDirection.fromFc,
          code: code,
          payload: respPayload,
          flagV2: flagV2),
      roundTrip: Duration.zero,
    );
  }
}

InavLogicCondition _cond({bool enabled = true, int operation = 1}) =>
    InavLogicCondition(
      enabled: enabled,
      activatorId: 0,
      operation: operation,
      operandAType: 0,
      operandAValue: 0,
      operandBType: 0,
      operandBValue: 0,
      flags: 0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InavMixerService.readLogicConditionsStatus', () {
    test('按 int32 小端逐条解码，并走 0x2026 / V2 帧', () async {
      final bd = ByteData(12)
        ..setInt32(0, 1, Endian.little)
        ..setInt32(4, 0, Endian.little)
        ..setInt32(8, -42, Endian.little);
      final fake = _FakeMspClient({
        MspCodes.msp2InavLogicConditionsStatus: [bd.buffer.asUint8List()],
      });
      final values = await InavMixerService(fake).readLogicConditionsStatus();

      expect(values, [1, 0, -42]);
      expect(fake.sent.single.code,
          MspCodes.msp2InavLogicConditionsStatus);
    });

    test('count 截断 + 尾部残字节丢弃', () async {
      // 2.5 条：10 字节 → 只应解出 2 条
      final bd = ByteData(10)
        ..setInt32(0, 7, Endian.little)
        ..setInt32(4, 8, Endian.little);
      final fake = _FakeMspClient({
        MspCodes.msp2InavLogicConditionsStatus: [bd.buffer.asUint8List()],
      });
      final svc = InavMixerService(fake);
      expect(await svc.readLogicConditionsStatus(), [7, 8]);

      final fake2 = _FakeMspClient({
        MspCodes.msp2InavLogicConditionsStatus: [
          (ByteData(8)
                ..setInt32(0, 1, Endian.little)
                ..setInt32(4, 2, Endian.little))
              .buffer
              .asUint8List()
        ],
      });
      expect(
          await InavMixerService(fake2)
              .readLogicConditionsStatus(count: 1),
          [1]);
    });
  });

  group('InavMixerProvider 状态数据', () {
    test('未读到状态时 lcValueAt 返回 null（状态列留空）', () {
      final p = InavMixerProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      expect(p.lcValueAt(0), isNull);
      expect(p.lcValueAt(63), isNull);
    });

    test('注入后按索引取值，越界与负索引为 null', () {
      final p = InavMixerProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        motorRules: const [],
        servoRules: const [],
        logicConditionValues: const [1, 0, 100],
      );
      expect(p.lcValueAt(0), 1);
      expect(p.lcValueAt(1), 0);
      expect(p.lcValueAt(2), 100);
      expect(p.lcValueAt(3), isNull);
      expect(p.lcValueAt(-1), isNull);
    });

    test('stopPolling 可重复调用，dispose 后不再持有定时器', () {
      final p = InavMixerProvider(mspProvider: MspProvider());
      p.stopPolling();
      p.stopPolling();
      expect(() => p.dispose(), returnsNormally);
    });
  });

  testWidgets('弹窗的 valueAt 接线：真=品牌蓝实心圆，假=透明空心圆',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final p = InavMixerProvider(mspProvider: MspProvider());
    addTearDown(p.dispose);
    p.debugSeed(
      motorRules: const [],
      servoRules: const [],
      logicConditions: [_cond(), _cond(operation: 1)],
      logicConditionValues: const [1, 0],
    );

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: InavLogicConditionTable(
            conditions: p.logicConditions,
            valueAt: p.lcValueAt,
            onUpdate: (_, __) {},
          ),
        ),
      ),
    ));

    expect(find.text('状态'), findsOneWidget);

    final circles = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).shape == BoxShape.circle)
        .toList();
    expect(circles.length, 2, reason: '两行各一颗状态圆点');
    final filled = circles
        .map((c) => (c.decoration as BoxDecoration).color)
        .toList();
    expect(filled[0], InavWebColors.brandBlue);
    expect(filled[1], Colors.transparent);
  });
}
