import 'dart:typed_data';

import 'package:agc_flutter/models/inav/inav_led_colors.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_led_mode_colors.dart';
import 'package:agc_flutter/services/inav/led_strip_service.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';
import 'package:agc_flutter/services/msp/msp_codes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 第 49 轮：LED 模式颜色「写回口径」与「调色板越界渲染」。
///
/// 官方 / 固件事实来源：
/// - 逐条写：`js/msp/MSPHelper.js:2932-2955`（3 字节 `mode + funIdx + color`，原值直发）
/// - 固件校验：`inav/src/main/io/ledstrip.c:1086-1103` `setModeColor()`
///   （`colorIndex >= LED_CONFIGURABLE_COLOR_COUNT(16)` → `return false`，
///   `fc_msp.c:3660-3670` 翻成 `MSP_RESULT_ERROR`）
/// - 渲染兜底：`tabs/led_strip.js:903-913` + `:1209-1218`（`HsvToColor` 返回 `''`
///   → 清空内联样式 → `src/css/tabs/led_strip.css:180-188` 的默认 `#ececec`）
class _Sent {
  final int code;
  final List<int> payload;
  const _Sent(this.code, this.payload);
}

class _FakeMspClient extends MspClient {
  final List<_Sent> sent = <_Sent>[];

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
    sent.add(_Sent(code, payload?.toList() ?? const <int>[]));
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

/// 复刻 `fc_msp.c:1331-1346`：7 模式 × 6 方向 + 9 条特殊色（mode = LED_SPECIAL = 7）。
List<InavLedModeColor> firmwareTable({int? overrideColor}) {
  final out = <InavLedModeColor>[];
  for (var mode = 0; mode < 7; mode++) {
    for (var dir = 0; dir < 6; dir++) {
      out.add(InavLedModeColor(mode: mode, direction: dir, color: dir));
    }
  }
  for (var i = 0; i < 9; i++) {
    out.add(InavLedModeColor(mode: 7, direction: i, color: i % 16));
  }
  if (overrideColor != null) {
    out[0] = InavLedModeColor(mode: 0, direction: 0, color: overrideColor);
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('writeModeColors 写回口径', () {
    test('合法条目逐条原值发送：51 条 → 51 帧 × 3 字节', () async {
      final client = _FakeMspClient();
      await InavLedStripService(client).writeModeColors(firmwareTable());

      expect(client.sent.length, 51);
      expect(client.sent.every((s) => s.code == MspCodes.mspSetLedStripModeColor),
          isTrue);
      expect(client.sent.every((s) => s.payload.length == 3), isTrue);
      // 首条 = mode 0 / dir 0 / color 0；末条 = 特殊色 mode 7 / dir 8 / color 8
      expect(client.sent.first.payload, <int>[0, 0, 0]);
      expect(client.sent.last.payload, <int>[7, 8, 8]);
    });

    test('越界下标跳过而不再 clamp 成 15 号色（固件会拒收）', () async {
      final client = _FakeMspClient();
      await InavLedStripService(client)
          .writeModeColors(firmwareTable(overrideColor: 99));

      // 51 - 1 条被跳过
      expect(client.sent.length, 50);
      // 绝不能出现「被改成 15」的帧：mode 0 / dir 0 那条一帧都不该发
      expect(
          client.sent.any((s) => s.payload[0] == 0 && s.payload[1] == 0), isFalse);
      // 其余条目原样保留
      expect(client.sent.any((s) => s.payload[2] > 15), isFalse);
    });

    test('负数下标同样跳过；全越界时不发任何帧', () async {
      final client = _FakeMspClient();
      await InavLedStripService(client)
          .writeModeColors(const <InavLedModeColor>[
        InavLedModeColor(mode: 0, direction: 0, color: -1),
        InavLedModeColor(mode: 0, direction: 1, color: 16),
      ]);
      expect(client.sent, isEmpty);
    });
  });

  group('越界 / 缺失模式颜色的渲染兜底', () {
    Future<void> pumpBlock(
      WidgetTester tester,
      List<InavLedModeColor> table,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InavLedModeColorsBlock(
                modeColors: table,
                palette: InavLedColorTables.defaultPalette,
                selected: null,
                zh: true,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    BoxDecoration decoOf(WidgetTester tester, String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return container.decoration! as BoxDecoration;
    }

    testWidgets('调色板下标越界 → 官方默认灰底 #ECECEC + 深色字', (tester) async {
      await pumpBlock(tester, firmwareTable(overrideColor: 99));

      final deco = decoOf(tester, '北');
      expect(deco.color, const Color(0xFFECECEC));
      // 官方基础边框 1px silver
      expect(deco.border!.top.color, const Color(0xFFC0C0C0));
      expect(deco.border!.top.width, 1);

      final text = tester.widget<Text>(find.text('北'));
      expect(text.style!.color, isNot(Colors.white));
    });

    testWidgets('固件没报这条 (mode,dir) → 同样落回灰底而不是自造深灰', (tester) async {
      final table = firmwareTable()
          .where((mc) => !(mc.mode == 0 && mc.direction == 0))
          .toList();
      await pumpBlock(tester, table);
      expect(decoOf(tester, '北').color, const Color(0xFFECECEC));
    });

    testWidgets('合法下标照调色板上色（0/0 → 2 号 = 红）', (tester) async {
      await pumpBlock(tester, firmwareTable());
      // dir 2 = 南，color = 2 = 红（固件 `ledstrip.c:96` `[COLOR_RED] = {0,0,255}`）
      expect(decoOf(tester, '南').color?.toARGB32(), const Color(0xFFFF0000).toARGB32());
    });
  });

  group('调色板色块', () {
    testWidgets('0 号（s=0,v=0）在官方是「无内联色」→ 灰底', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InavLedPaletteBlock(
                palette: InavLedColorTables.defaultPalette,
                selectedIndex: 0,
                zh: true,
                onSelect: (_) {},
                onChanged: (_, __) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final container = tester.widget<Container>(
        find.ancestor(of: find.text('0'), matching: find.byType(Container)).first,
      );
      final deco = container.decoration! as BoxDecoration;
      expect(deco.color, const Color(0xFFECECEC));
      // 选中态只换边框颜色（`led_strip.css:256-260`），宽度仍是 1
      expect(deco.border!.top.color, Colors.black);
      expect(deco.border!.top.width, 1);
    });
  });
}
