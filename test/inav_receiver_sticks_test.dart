import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/receiver_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/receiver_msp_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 虚拟摇杆页（对齐官方 `tabs/receiver_msp.html`）的布局与门控测试。
///
/// 三端尺寸必须同时成立：手机 390×844、平板 834×1112、桌面 1280×800。
/// 官方行为：未点 Enable 前绝不发送（`if (!enableTX) return`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSticks(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavReceiverProvider>(
            create: (_) => InavReceiverProvider(mspProvider: msp),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavSticksPage(embedded: true)),
        ),
      ),
    );
    await tester.pump();
  }

  const sizes = <String, Size>{
    '手机 390x844': Size(390, 844),
    '平板 834x1112': Size(834, 1112),
    '桌面 1280x800': Size(1280, 800),
  };

  for (final entry in sizes.entries) {
    testWidgets('虚拟摇杆在${entry.key}下不溢出', (tester) async {
      await pumpSticks(tester, entry.value);
      expect(tester.takeException(), isNull);
      // 两个摇杆 + 8 根通道滑杆始终存在
      expect(find.byType(GestureDetector), findsWidgets);
      expect(find.text('CH5'), findsOneWidget);
      expect(find.text('CH12'), findsOneWidget);
    });
  }

  testWidgets('未启用时只显示警告与 Enable，不发送', (tester) async {
    await pumpSticks(tester, const Size(390, 844));
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));

    expect(find.text(l10n.inavSticksEnable), findsOneWidget);
    expect(find.text(l10n.inavSticksWarning1), findsOneWidget);
    expect(find.text(l10n.inavSticksActive), findsNothing);
    expect(find.text(l10n.inavSticksLinkLost), findsNothing);
  });

  testWidgets('点 Enable 后警告区收起（官方 slideUp 行为）', (tester) async {
    await pumpSticks(tester, const Size(390, 844));
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));

    await tester.tap(find.text(l10n.inavSticksEnable));
    await tester.pump();

    expect(find.text(l10n.inavSticksWarning1), findsNothing);
    expect(find.text(l10n.inavSticksEnable), findsNothing);

    // 无 MSP 会话时首帧发送即失败 → 进入「链路断开」而不是继续狂发
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text(l10n.inavSticksLinkLost), findsOneWidget);

    // 卸载以取消 50ms 定时器，避免 pending timer 报错
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
