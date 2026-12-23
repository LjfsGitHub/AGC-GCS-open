import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_osd_font.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_font_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// OSD 字体管理器弹窗的布局回归（三端）。
///
/// 官方 `tabs/osd.html:455-479`：8 套字体按钮 + 载入字库文件 + 预览 +
/// 上传进度条。弹窗内容很宽（官方 712px），窄屏必须能换行/滚动，不能溢出。
///
/// 字库在 `setUpAll` 里用真实 asset 预解析后注入 —— `testWidgets` 的
/// fake-async 环境下 `rootBundle` 的真实 IO 不会完成，直接注入更稳。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InavOsdFont font;

  setUpAll(() async {
    final raw =
        await rootBundle.loadString('assets/inav/osd/analogue/default.mcm');
    font = InavOsdFont.parse(raw)!;
  });

  Widget host({bool productionPath = false}) => ChangeNotifierProvider<MspProvider>(
        create: (_) => MspProvider(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: productionPath
                ? const InavOsdFontDialog()
                : InavOsdFontDialog(initialFont: font),
          ),
        ),
      );

  testWidgets('生产路径（无 initialFont）也能自动加载默认字库', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(host(productionPath: true));
    // rootBundle 的真实 IO 在 fake-async 下不会推进，放到真实 zone 等它完成。
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('512 个字符'), findsOneWidget,
        reason: '生产路径必须自动载入 default.mcm，否则预览黑屏且上传按钮永远灰');
    final uploadButton = tester.widget<ElevatedButton>(find.ancestor(
      of: find.text('上传字库'),
      matching: find.byType(ElevatedButton),
    ));
    expect(uploadButton.enabled, isTrue,
        reason: '字库载入后上传按钮必须可用');
    final glyphs = find
        .byWidgetPredicate((w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == '_OsdFontGlyphPainter')
        .evaluate();
    expect(glyphs.length, greaterThan(8), reason: '预览网格必须画出字形');
  });

  testWidgets('provider 在 MaterialApp 之下时，showDialog 打开也不转圈（回归）',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 复刻 InavConfiguratorScreen：MspProvider 提供在页面内部（根 Navigator
    // 之下），showDialog 走根 Navigator。之前弹窗在 _service 里
    // context.read<MspProvider>() 会抛 ProviderNotFoundException，_loading
    // 永久为 true → 预览一直转圈、上传按钮永远灰。
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: ChangeNotifierProvider<MspProvider>(
          create: (_) => MspProvider(),
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    final msp = context.read<MspProvider>();
                    showDialog<void>(
                      context: context,
                      builder: (_) => InavOsdFontDialog(mspProvider: msp),
                    );
                  },
                  child: const Text('open-fonts'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open-fonts'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('512 个字符'), findsOneWidget,
        reason: '弹窗必须自动载入默认字库，不能停在 loading');
    expect(find.byType(CircularProgressIndicator), findsNothing,
        reason: '预览区不能一直转圈');
  });

  for (final size in <Size>[
    const Size(390, 844), // 手机
    const Size(834, 1112), // 平板
    const Size(1280, 800), // 桌面
  ]) {
    testWidgets('字体管理器在 ${size.width.toInt()}×${size.height.toInt()} 不溢出',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(host());
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 8 套内置字体按钮都在。
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('Vision'), findsOneWidget);
      // 上传按钮存在（字库已加载 → 可用）。
      expect(find.textContaining('上传字库'), findsOneWidget);
      // 预览网格铺出来了，且真的在画字形。
      expect(find.byType(GridView), findsOneWidget);
      final glyphs = find
          .byWidgetPredicate((w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_OsdFontGlyphPainter')
          .evaluate();
      expect(glyphs.length, greaterThan(8),
          reason: '字体预览应该有多个字形在绘制');
      // 字符总数提示（默认字库 512）。
      expect(find.text('512 个字符'), findsOneWidget);
    });
  }
}
