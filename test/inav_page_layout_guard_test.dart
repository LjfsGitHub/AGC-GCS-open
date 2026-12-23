import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 布局守门测试：防止「整页空白」复发。
///
/// 第 5 轮踩过的坑是 `SingleChildScrollView(horizontal)` 直接包了内部带
/// `Expanded` 的表格 —— 横向 viewport 给子树的宽度是**无穷大**，`Expanded`
/// 立刻抛 `RenderFlex children have non-zero flex but incoming width
/// constraints are unbounded`，整棵子树停在 NEEDS-LAYOUT，页面只剩标题栏。
///
/// 这里的用例把「正确写法」固化下来：横向滚动必须配一个确定的宽度
/// （`SizedBox(width: 1020)`），并且各共享控件在窄屏下不能溢出。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpAt(
    WidgetTester tester,
    Size size,
    Widget child, {
    bool horizontalScroll = false,
    double contentWidth = 1020,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget body = child;
    if (horizontalScroll) {
      body = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: contentWidth, child: body),
      );
    }

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(child: body),
      ),
    ));
    await tester.pump();
  }

  InavWebTable buildTable({int rows = 20, int columns = 6}) {
    return InavWebTable(
      columns: [for (var c = 0; c < columns; c++) '列 $c'],
      rows: [
        for (var r = 0; r < rows; r++)
          [
            for (var c = 0; c < columns; c++)
              Text('r$r c$c', style: const TextStyle(fontSize: 12)),
          ],
      ],
    );
  }

  const sizes = <String, Size>{
    '桌面 1280x800': Size(1280, 800),
    '窄窗 800x600': Size(800, 600),
    '手机 390x844': Size(390, 844),
  };

  for (final entry in sizes.entries) {
    testWidgets('表格在${entry.key}下不溢出', (tester) async {
      await pumpAt(tester, entry.value, buildTable());
      expect(tester.takeException(), isNull);
    });

    testWidgets('表格放进横向滚动（带确定宽度）在${entry.key}下不抛布局断言',
        (tester) async {
      await pumpAt(
        tester,
        entry.value,
        buildTable(),
        horizontalScroll: true,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('字段行 + 区块 + 保存栏在${entry.key}下不溢出', (tester) async {
      await pumpAt(
        tester,
        entry.value,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InavWebSection(
              title: '一个足够长的区块标题用来测试省略号是否正确生效',
              trailing: const Icon(Icons.info_outline, size: 14),
              child: Column(
                children: [
                  for (var i = 0; i < 6; i++)
                    InavWebFieldRow(
                      label: '很长的字段标签 $i（官方用 190px 标签列）',
                      field: const TextField(
                        decoration: InputDecoration(hintText: '0'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            InavWebSaveBar(
              enabled: true,
              busy: false,
              onSave: () {},
              label: '保存',
              leading: [
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Text('前导说明文案'),
                ),
              ],
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('20 行表格高度不被夹取（第 5 轮被压到 560 裁掉一半行）',
      (tester) async {
    await pumpAt(tester, const Size(1280, 800), buildTable(rows: 20));
    final tableHeight = tester.getSize(find.byType(InavWebTable)).height;
    // 每行约 24px + 表头，20 行必须明显高于 480
    expect(tableHeight, greaterThan(480));
    expect(find.text('r19 c0'), findsOneWidget);
  });

  testWidgets('横向滚动里放 Expanded 会抛断言（记录成因，防止有人再这么写）',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: const [Expanded(child: Text('boom'))]),
        ),
      ),
    ));
    expect(tester.takeException(), isNotNull);
  });
}
