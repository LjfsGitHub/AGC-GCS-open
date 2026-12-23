import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_js_examples.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/javascript_programming_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R39：`javascript_programming` 页逐控件对齐官方
/// （`tabs/javascript_programming.html` 259 行 + `tabs/javascript_programming.js`
/// 965 行）。
///
/// 覆盖四类：
/// 1. 结构与文案：4 个 `gui_box` 的标题、4 个按钮文案、示例下拉
/// 2. 官方配色：`.note` 三种变体、`n/64 LCs` 徽标三档
/// 3. 行为：默认代码、清空确认、示例载入后复位、结构检查与行号
/// 4. 三端布局：390×844 / 834×1112 / 1280×800
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpPage(WidgetTester tester, Size size) async {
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

  /// 页面上所有带纯色 `BoxDecoration` 的容器颜色，用来断言官方配色。
  List<Color?> containerColors(WidgetTester tester) => tester
      .widgetList<Container>(find.byType(Container))
      .map((c) {
        final d = c.decoration;
        if (d is BoxDecoration) return d.color;
        return null;
      })
      .toList();

  group('结构与文案（官方 4 个 gui_box）', () {
    testWidgets('四个区块标题按官方文案', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('JavaScript编程'), findsOneWidget);
      expect(find.text('JavaScript编辑器'), findsOneWidget);
      expect(find.text('INAV逻辑条件输出'), findsOneWidget);
      expect(find.text('API参考和示例'), findsOneWidget);
    });

    testWidgets('四个按钮文案按官方（等宽一行）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('转译为INAV'), findsOneWidget);
      expect(find.text('从FC加载'), findsOneWidget);
      expect(find.text('保存到FC'), findsOneWidget);
      expect(find.text('清空编辑器'), findsOneWidget);
    });

    testWidgets('说明区含官方描述 + Beta 警告 + 未移植提示', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(
          find.textContaining('编写JavaScript代码来控制您的飞行器'), findsOneWidget);
      expect(find.textContaining('编写JavaScript，获取INAV逻辑条件！'),
          findsWidgets);
      expect(find.textContaining('目前处于测试阶段'), findsOneWidget);
      // 官方没有这一段，是我方诚实标注（D-42）
      expect(find.textContaining('本应用未移植官方转译器'), findsOneWidget);
    });

    testWidgets('编辑器初始内容是官方 getDefaultCode()', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('inav-js-editor')));
      expect(field.controller!.text, inavJsDefaultCode);
      expect(field.controller!.text.startsWith('// INAV JavaScript Programming'),
          isTrue);
    });
  });

  group('官方配色', () {
    testWidgets('LC 徽标默认灰底', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('0/64 LCs'), findsOneWidget);
      expect(containerColors(tester), contains(const Color(0xFFE8E8E8)));
    });

    testWidgets('LC 51 个走橙色警告档（官方 >50）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      final code =
          List.generate(51, (i) => 'if (a > $i) { x = $i; }').join('\n');
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')), code);
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.text('51/64 LCs'), findsOneWidget);
      expect(containerColors(tester), contains(const Color(0xFFFF9800)));
    });

    testWidgets('LC 65 个走红色错误档（官方 >64）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      final code =
          List.generate(65, (i) => 'if (a > $i) { x = $i; }').join('\n');
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')), code);
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.text('65/64 LCs'), findsOneWidget);
      expect(containerColors(tester), contains(const Color(0xFFF44336)));
      expect(find.textContaining('超过固件上限 64'), findsOneWidget);
    });

    testWidgets('错误用 #F8D7DA 底、警告用 #FFF3CD 底（官方 .note 变体）',
        (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      // 花括号不配对 → error；document. → warning
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')),
          'document.write(1);\nif (a > 1) {');
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      final colors = containerColors(tester);
      expect(colors, contains(const Color(0xFFF8D7DA)), reason: '错误块');
      expect(colors, contains(const Color(0xFFFFF3CD)), reason: '警告块');
      expect(find.text('错误：'), findsOneWidget);
      expect(find.text('警告：'), findsOneWidget);
    });
  });

  group('结构与行为', () {
    testWidgets('花括号不配对报到具体行号', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')),
          'x = 1;\nif (a > 1) {\n  y = 2;');
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.text('花括号不配对（第 2 行）'), findsOneWidget);
    });

    testWidgets('圆括号不配对也被判错（R39 新增）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(
          find.byKey(const ValueKey('inav-js-editor')), 'if (a > 1 {\n}');
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.textContaining('圆括号不配对'), findsOneWidget);
    });

    testWidgets('非法 API 警告带行号', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')),
          'x = 1;\ny = 2;\nfetch("a");');
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(
          find.textContaining('`fetch(` 不属于 INAV JS API，官方转译器也会拒绝（第 3 行）'),
          findsOneWidget);
    });

    testWidgets('空代码判错', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(find.byKey(const ValueKey('inav-js-editor')), '');
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.text('代码为空，没有可检查的内容'), findsOneWidget);
    });

    testWidgets('示例下拉按 category 分组，共 8 组 22 项', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      // 菜单是懒构建的（超出视口的组不会建出来），直接读 items 更可靠。
      final dd = tester.widget<DropdownButton<String>>(
          find.byKey(const ValueKey('inav-js-example-select')));
      final items = dd.items!;
      final groupTitles = <String>[];
      final ids = <String>[];
      for (final it in items) {
        final text = (it.child as Text).data!;
        if (it.enabled == false) {
          groupTitles.add(text);
        } else {
          ids.add(it.value!);
        }
      }
      // 官方 8 个 optgroup（js/transpiler/examples/index.js）
      // 组序 = 分类首次出现的顺序（官方 `categories` 字典的插入序）
      expect(groupTitles, const [
        '** Basic **',
        '** VTX **',
        '** Safety **',
        '** Navigation **',
        '** Advanced **',
        '** RC Control **',
        '** PID **',
        '** Flight Modes **',
      ]);
      expect(ids.length, 22);
      expect(ids.toSet().length, 22, reason: '示例 id 不能重复');
      expect(items.length, 30, reason: '22 项 + 8 个分组标题');
    });

    testWidgets('选中示例后写入编辑器并把下拉复位', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.byKey(const ValueKey('inav-js-example-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VTX Power by Distance').last);
      await tester.pumpAndSettle();

      final field =
          tester.widget<TextField>(find.byKey(const ValueKey('inav-js-editor')));
      final ex = inavJsExamples.firstWhere((e) => e.id == 'vtx-distance');
      expect(field.controller!.text, ex.code);
      // 官方载入后 `$(this).val('')` 复位，用 hint 体现
      expect(find.text('-- 选择示例 --'), findsOneWidget);
    });

    testWidgets('清空需要确认，确认后回到默认代码', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(
          find.byKey(const ValueKey('inav-js-editor')), 'if (a > 1) {}');
      await tester.tap(find.text('清空编辑器'));
      await tester.pumpAndSettle();
      expect(find.text('清空编辑器？此操作无法撤销。'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('inav-js-confirm-ok')));
      await tester.pumpAndSettle();
      final field =
          tester.widget<TextField>(find.byKey(const ValueKey('inav-js-editor')));
      expect(field.controller!.text, inavJsDefaultCode);
    });

    testWidgets('清空可以取消', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      await tester.enterText(
          find.byKey(const ValueKey('inav-js-editor')), 'if (a > 1) {}');
      await tester.tap(find.text('清空编辑器'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('inav-js-confirm-cancel')));
      await tester.pumpAndSettle();
      final field =
          tester.widget<TextField>(find.byKey(const ValueKey('inav-js-editor')));
      expect(field.controller!.text, 'if (a > 1) {}');
    });

    testWidgets('API 参考默认收起，展开后 5 组齐全', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('快速参考'), findsNothing);
      final toggle = find.byIcon(Icons.chevron_right);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('快速参考'));
      expect(find.text('快速参考'), findsOneWidget);
      for (final t in const [
        '飞行参数（只读）',
        'RC通道',
        '覆盖（写入）',
        '全局变量',
        '完整示例',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('保存按钮始终置灰（转译器未移植）', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      final save = tester.widget<OutlinedButton>(find.ancestor(
        of: find.text('保存到FC'),
        matching: find.byType(OutlinedButton),
      ));
      expect(save.onPressed, isNull);
      expect(find.byTooltip('转译器未移植，无法生成逻辑条件'), findsOneWidget);
    });
  });

  group('三端布局', () {
    const sizes = <String, Size>{
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    };
    for (final e in sizes.entries) {
      testWidgets('JS 页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('手机宽度下示例下拉不撑破标题条', (tester) async {
      await pumpPage(tester, const Size(390, 844));
      final box =
          tester.getSize(find.byKey(const ValueKey('inav-js-example-select')));
      expect(box.width, lessThanOrEqualTo(150));
    });
  });
}
