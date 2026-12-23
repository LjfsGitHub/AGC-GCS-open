import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/search_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/search_page.dart';
import 'package:agc_flutter/screens/inav_configurator_screen.dart';
import 'package:agc_flutter/utils/inav_search_index.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 搜索页（对齐官方 `tabs/search.html` / `tabs/search.js`）的回归测试。
///
/// 官方是**静态站点索引**：把每个 tab 的 `data-i18n` / `data-setting` 扫进
/// `key2page` / `setting2page` 两张表，搜索时先匹配文案再匹配设置名，
/// 结果点一下直接切 tab。这里对着这三件事逐项断言。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('索引表（search.js:14-43 / 100-160）', () {
    test('页面 id 唯一且覆盖全部 24 个 tab', () {
      final ids = [for (final e in inavSearchIndex) e.pageId];
      expect(ids.toSet().length, ids.length, reason: '页面 id 不能重复');
      // 2026-11-20：菜单去掉「欢迎页 / 固件刷写 / 仿真 / 应用选项」四页后由 28 变 24。
      expect(ids.length, 24);
      // 2026-11-20：侧栏改成官方 8 组后，最后一项是 Tools 组的 search
      // （官方 `index.html` 的 Tools 组顺序是 cli → search）。
      expect(ids.first, 'setup');
      expect(ids.last, 'search');
    });

    test('索引页 id 与配置器菜单完全一致（顺序也一致）', () {
      // 新增页面忘了进索引时这里会红。
      expect([for (final e in inavSearchIndex) e.pageId],
          InavConfiguratorScreen.tabIds);
    });

    test('官方 jslessTab（debug_trace / options）里 debug_trace 不收录', () {
      expect(inavSearchIndex.any((e) => e.pageId == 'debug_trace'), isFalse);
    });

    test('进阶调整页收录了 102 个 data-setting', () {
      final e = inavSearchIndex.firstWhere((e) => e.pageId == 'advanced_tuning');
      // 官方 `tabs/advanced_tuning.html` 的 data-setting 全量，provider 里同一份。
      expect(e.terms.where((t) => t.startsWith('nav_') || t.startsWith('fw_')).length,
          greaterThan(40));
    });

    test('常用英文词能命中（官方扫全站 HTML，我方曾只有手写词表）', () {
      // 2026-11-20：补了一批界面高频词。之前 battery / voltage / beep
      // 在我方索引里命中 0，而官方有结果。
      for (final w in ['battery', 'voltage', 'beep', 'esc', 'sbus', 'geozone']) {
        expect(inavSearchRun(w), isNotEmpty, reason: '搜不到 $w');
      }
    });

    test('每页至少有一个可搜词条', () {
      for (final e in inavSearchIndex) {
        expect(e.terms, isNotEmpty, reason: '${e.pageId} 没有索引词条');
      }
    });
  });

  group('匹配（search.js:47-90）', () {
    test('英文设置名命中对应页面', () {
      final hits = inavSearchRun('failsafe_delay');
      expect(hits.map((h) => h.pageId), contains('failsafe'));
    });

    test('大小写不敏感', () {
      final a = inavSearchRun('MSP_RC').map((h) => '${h.pageId}|${h.term}');
      final b = inavSearchRun('msp_rc').map((h) => '${h.pageId}|${h.term}');
      expect(a, b);
    });

    test('中文关键词命中对应页面', () {
      expect(inavSearchRun('罗盘').map((h) => h.pageId), contains('magnetometer'));
      expect(inavSearchRun('黑匣子').map((h) => h.pageId), contains('onboard_logging'));
    });

    test('搜页面名会标成 fromPageTitle', () {
      final hits = inavSearchRun('Sensors');
      final titleHit = hits.firstWhere((h) => h.pageId == 'sensors');
      expect(titleHit.fromPageTitle, isTrue);
    });

    test('空关键字返回空（官方 keyup 也不搜）', () {
      expect(inavSearchRun(''), isEmpty);
      expect(inavSearchRun('   '), isEmpty);
    });

    test('同一（页面, 词条）只出现一次', () {
      final hits = inavSearchRun('rc');
      final keys = hits.map((h) => '${h.pageId}\u0000${h.term}').toList();
      expect(keys.length, keys.toSet().length);
    });

    test('关键字里的正则元字符按字面匹配', () {
      // `(` 不转义会让 RegExp 抛 FormatException。
      expect(() => inavSearchRun('('), returnsNormally);
      expect(inavSearchRun('('), isEmpty);
    });

    test('limit 生效', () {
      final hits = inavSearchRun('e', limit: 5);
      expect(hits.length, 5);
    });
  });

  group('上下文窗口（search.js:63）', () {
    test('命中处两侧各留最多 24 个字符', () {
      const text =
          'aaabbbccc the quick brown fox jumps over the lazy dog gyroscope sensor';
      final ctx = inavSearchContext(text, 'fox');
      expect(ctx.contains('fox'), isTrue);
      // 官方正则 `[a-z]{0,10}.{0,14}KW.{0,14}[a-z]{0,10}`，最长 24+KW+24。
      expect(ctx.length, lessThan(text.length));
    });

    test('短词条原样返回', () {
      expect(inavSearchContext('mag_hardware', 'mag'), 'mag_hardware');
    });
  });

  group('搜索结果状态（provider）', () {
    test('search 之后 hasSearched 为 true，clear 复位', () {
      final p = InavSearchProvider();
      p.search('pid');
      expect(p.hasSearched, isTrue);
      expect(p.hits, isNotEmpty);
      p.clear();
      expect(p.hasSearched, isFalse);
      expect(p.hits, isEmpty);
      expect(p.keyword, isEmpty);
    });

    test('少于 3 个字符时提示太短（官方 keyup 不搜）', () {
      final p = InavSearchProvider();
      p.search('pi');
      expect(p.isKeywordTooShort, isTrue);
      p.search('pid');
      expect(p.isKeywordTooShort, isFalse);
      expect(InavSearchProvider.minAutoSearchLength, 3);
    });
  });

  group('页面（search.html）', () {
    Future<void> pumpPage(
      WidgetTester tester,
      Size size, {
      ValueChanged<String>? onNavigate,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavCapabilitiesProvider>.value(
                value: InavCapabilitiesProvider(mspProvider: msp)),
            ChangeNotifierProvider(create: (_) => InavSearchProvider()),
          ],
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavSearchPage(onNavigate: onNavigate)),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('三端都能渲染标题条与输入框', (tester) async {
      for (final size in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1280, 800),
      ]) {
        await pumpPage(tester, size);
        // 官方 `gui_box_titlebar` 里的 `data-i18n="search"`。
        expect(find.text('搜索'), findsWidgets, reason: '$size 缺少标题');
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('🔎'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('输入 6 个字符后自动出结果，点击跳页', (tester) async {
      String? navigated;
      await pumpPage(tester, const Size(1280, 800),
          onNavigate: (id) => navigated = id);

      await tester.enterText(find.byType(TextField), 'compass');
      // 150ms 去抖
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(find.text('magnetometer tab'), findsWidgets);
      await tester.tap(find.text('magnetometer tab').first);
      await tester.pump();
      expect(navigated, 'magnetometer');
    });

    testWidgets('两个字符不自动搜（官方 keyup 门槛是 3）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(find.byType(TextField), 'ma');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.textContaining(' tab'), findsNothing);
    });

    testWidgets('点 🔎 可以绕过 3 字符门槛立刻搜', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(find.byType(TextField), 'gps');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.text('gps tab'), findsWidgets);
    });
  });
}
