import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/javascript_programming_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_metrics.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R53：`InavWebSection.trailing` 的标题条高度口径复查。
///
/// 官方 `.gui_box_titlebar` 固定 27px（`src/css/main.css` 的
/// `.gui_box_titlebar { height: 27px; }`），条内只放两类东西：
/// - 22px 高的 `.btn`（`padding: 2px 6px` + `font-size: 12px`）；
/// - 22px 的图标链接（如 `mission_control.html:115-118` 的 `ic_cancel` / `ic_save`）。
///
/// 复查结论：全仓 7 处 `trailing` 里 6 处已经是 22×22（`sitl` 日志清空、
/// `javascript_programming` 的 API 折叠、`mission` 的高程图/图层/默认设置），
/// 唯一超标的是 JS 页的示例下拉（`DropdownButton` 默认 48 高、`isDense` 下仍约 24）。
/// 本轮把它按 22 定尺，并给 [InavWebSection] 加统一上限兜底。
void main() {
  Future<void> pumpJsPage(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ChangeNotifierProvider(
          create: (_) => InavProgrammingProvider(mspProvider: MspProvider()),
          child: const InavJsProgrammingPage(),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Widget host(Widget trailing) {
    return MaterialApp(
      home: Scaffold(
        body: InavWebSection(
          title: 'title',
          trailing: trailing,
          child: const SizedBox(height: 10),
        ),
      ),
    );
  }

  group('标题条统一上限', () {
    test('官方标题条高 27（main.css .gui_box_titlebar）', () {
      expect(InavWebMetrics.titleBarHeight, 27);
    });

    testWidgets('超过 22 的 trailing 被压进标题条', (tester) async {
      await tester.pumpWidget(
          host(const SizedBox(key: ValueKey('t'), width: 40, height: 40)));
      final size = tester.getSize(find.byKey(const ValueKey('t')));
      expect(size.height, lessThanOrEqualTo(23));
      expect(tester.takeException(), isNull);
    });

    testWidgets('22 高的图标按钮保持原尺寸', (tester) async {
      await tester.pumpWidget(
          host(const SizedBox(key: ValueKey('t'), width: 22, height: 22)));
      final size = tester.getSize(find.byKey(const ValueKey('t')));
      expect(size.height, 22);
      expect(size.width, 22);
    });

    testWidgets('没有 trailing 时标题条照常渲染', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: InavWebSection(
            title: 'only title',
            child: const SizedBox(height: 10),
          ),
        ),
      ));
      expect(find.text('only title'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('JS 页示例下拉', () {
    testWidgets('高度压到标题条口径（<= 23）', (tester) async {
      await pumpJsPage(tester, const Size(1280, 800));
      final size = tester.getSize(
          find.byKey(const ValueKey('inav-js-example-select')));
      expect(size.height, lessThanOrEqualTo(23));
    });

    testWidgets('下拉与标题条底边不重叠（不画到边框外）', (tester) async {
      await pumpJsPage(tester, const Size(1280, 800));
      final dd = tester.getRect(
          find.byKey(const ValueKey('inav-js-example-select')));
      // 下拉所在的那一块（不是页面上第一个 Section）
      final section = tester.getRect(find
          .ancestor(
            of: find.byKey(const ValueKey('inav-js-example-select')),
            matching: find.byType(InavWebSection),
          )
          .first);
      expect(dd.top, greaterThanOrEqualTo(section.top));
      expect(dd.bottom,
          lessThanOrEqualTo(section.top + InavWebMetrics.titleBarHeight));
    });

    testWidgets('用 isDense 而不是改 itemHeight（后者有 >=48 的断言）',
        (tester) async {
      await pumpJsPage(tester, const Size(1280, 800));
      final widget = tester.widget<DropdownButton<String>>(
          find.byKey(const ValueKey('inav-js-example-select')));
      expect(widget.isDense, isTrue);
    });

    for (final entry in {
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('${entry.key} 下标题条不溢出', (tester) async {
        await pumpJsPage(tester, entry.value);
        expect(tester.takeException(), isNull);
        final size = tester.getSize(
            find.byKey(const ValueKey('inav-js-example-select')));
        expect(size.height, lessThanOrEqualTo(23));
      });
    }
  });
}
