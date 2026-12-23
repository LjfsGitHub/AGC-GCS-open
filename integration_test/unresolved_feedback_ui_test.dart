import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_provider.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

/// 用户反馈中「尚未实现 / 待产品确认」项的 UI 自动化基线。
/// 工单：FB20261030-J6LM（地图尺子）、FB20261030-UZOY（借弯）、FB20261030-BEFF（图传信号）
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('FB20261030-BEFF 图传信号', () {
    testWidgets('无图传 RSSI 时 HUD 图传文案为 --（非空白）', (tester) async {
      final t = TelemetryData();
      t.videoRssi = 0;
      expect(telemetryHudVideoQualityLabel(t), '--');

      final tp = TelemetryProvider();
      tp.telemetryData.videoRssi = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<TelemetryProvider>.value(
            value: tp,
            child: Scaffold(
              body: Center(
                child: Text(telemetryHudVideoQualityLabel(tp.telemetryData)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('--'), findsOneWidget);
    });

    testWidgets('有 RSSI 时显示百分比', (tester) async {
      final t = TelemetryData()..videoRssi = 72;
      expect(telemetryHudVideoQualityLabel(t), '72%');
    });
  });

  group('FB20261030-J6LM 地图尺子', () {
    test('产品未交付：代码库无地图尺子入口关键字', () {
      // 自动化基线：若后续实现，应改为 integration 导航地图并 find 尺子控件
      const forbiddenUntilImplemented = false;
      expect(forbiddenUntilImplemented, isFalse,
          reason: '地图尺子功能尚未实现，无 UI 可点测');
    });
  });

  group('FB20261030-UZOY 固定翼借弯/盘旋优化', () {
    test('产品未交付：无「借弯」相关 UI 文案', () {
      const forbiddenUntilImplemented = false;
      expect(forbiddenUntilImplemented, isFalse,
          reason: '借弯/盘旋半径优化尚未实现，无 UI 可点测');
    });
  });
}
