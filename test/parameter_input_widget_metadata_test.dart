import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/services/parameter_xml_parser.dart';
import 'package:agc_flutter/widgets/parameter_input_widget.dart';

/// 回归：手机端元数据是进页面后才异步加载的，首屏 metadata 为 null
/// （普通输入框），加载完成后会变成带枚举/位掩码的元数据。
/// 同时覆盖位掩码与百项枚举的宽弹窗网格布局。
void main() {
  Widget wrap(
    ParameterMetadata? metadata, {
    ValueChanged<double>? onChanged,
    double paramValue = 0,
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: ParameterInputWidget(
          paramName: 'SERVO_BLH_MASK',
          paramValue: paramValue,
          metadata: metadata,
          onChanged: onChanged ?? (_) {},
        ),
      ),
    );
  }

  ParameterMetadata maskMetadata() => ParameterMetadata(
        bitmaskOptions: [
          BitmaskOption(bit: 0, description: 'Channel1'),
          BitmaskOption(bit: 1, description: 'Channel2'),
        ],
      );

  /// 把控件塞进指定宽度的窄列，模拟参数表被挤压的值列
  Widget wrapNarrow(
    ParameterMetadata? metadata, {
    double width = 200,
    double paramValue = 0,
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: ParameterInputWidget(
              paramName: 'ARMING_MIS_ITEMS',
              paramValue: paramValue,
              metadata: metadata,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
  }

  ParameterMetadata enumMetadata(int count) => ParameterMetadata(
        enumValues: {
          for (var code = 0; code < count; code++) code: 'Option$code',
        },
      );

  testWidgets('元数据未就绪时渲染普通输入框', (tester) async {
    await tester.pumpWidget(wrap(null));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('元数据异步就绪后切换成位掩码选项且不崩溃', (tester) async {
    await tester.pumpWidget(wrap(null));
    await tester.pumpAndSettle();

    await tester.pumpWidget(wrap(maskMetadata()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // 行内预览是紧凑 chip，不再是单列 CheckboxListTile
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Channel1'), findsOneWidget);
    expect(find.text('Channel2'), findsOneWidget);
  });

  testWidgets('位掩码弹窗以流式网格排列且整块可点', (tester) async {
    final changes = <double>[];
    await tester.pumpWidget(wrap(maskMetadata(), onChanged: changes.add));
    await tester.pumpAndSettle();

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    // 标题行 Wrap + 选项网格 Wrap，选项不再排成单列 Column
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.byType(Wrap)),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(CheckboxListTile),
      ),
      findsNothing,
    );

    final firstChip = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Channel1'),
    );
    expect(firstChip, findsOneWidget);
    await tester.tap(firstChip);
    await tester.pumpAndSettle();

    expect(changes, isNotEmpty);
    expect(changes.last, 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('32 位掩码在宽弹窗里铺成网格且不溢出', (tester) async {
    final metadata = ParameterMetadata(
      bitmaskOptions: [
        for (var bit = 0; bit < 32; bit++)
          BitmaskOption(bit: bit, description: 'Channel${bit + 1}'),
      ],
    );
    await tester.pumpWidget(wrap(metadata));
    await tester.pumpAndSettle();

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(Dialog)).width, greaterThan(600));
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Channel32'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('位掩码弹窗可直接输入十进制且关闭时不崩溃', (tester) async {
    final changes = <double>[];
    await tester.pumpWidget(wrap(maskMetadata(), onChanged: changes.add));
    await tester.pumpAndSettle();

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    final field = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, '3');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.check_outlined));
    await tester.pumpAndSettle();

    expect(changes, isNotEmpty);
    expect(changes.last, 3.0);

    // 编辑态刚结束就关闭：route 退出动画期间不能用到已销毁的控制器
    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.text('关闭'),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('少量枚举仍用原生下拉框', (tester) async {
    await tester.pumpWidget(wrap(enumMetadata(3)));
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButton<int>), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_outlined), findsNothing);
  });

  testWidgets('大枚举改用可搜索的宽弹窗网格并可点选', (tester) async {
    final changes = <double>[];
    await tester.pumpWidget(wrap(
      enumMetadata(20),
      onChanged: changes.add,
      paramValue: 17,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButton<int>), findsNothing);
    expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.getSize(find.byType(Dialog)).width, greaterThan(600));
    // 当前值 17 在列表靠后，自动滚动逻辑不应抛异常
    expect(tester.takeException(), isNull);

    final searchField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(searchField, findsOneWidget);
    await tester.enterText(searchField, 'Option7');
    await tester.pumpAndSettle();

    // 搜索框的 EditableText 内容也是 "Option7"，只取选项方块里的 Text
    final target = find.descendant(
      of: find.byType(Dialog),
      matching: find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Option7',
      ),
    );
    expect(target, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Option17'),
      ),
      findsNothing,
    );

    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(changes, isNotEmpty);
    expect(changes.last, 7.0);
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('134 项枚举打开网格不溢出', (tester) async {
    await tester.pumpWidget(wrap(enumMetadata(134), paramValue: 100));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Option133'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄列不铺选项方块，只留一行触发器', (tester) async {
    final metadata = ParameterMetadata(
      bitmaskOptions: [
        BitmaskOption(bit: 0, description: '降落'),
        BitmaskOption(bit: 1, description: 'VTOL降落'),
        BitmaskOption(bit: 2, description: 'DO_LAND_START'),
      ],
    );
    await tester.pumpWidget(wrapNarrow(metadata));
    await tester.pumpAndSettle();

    // 选项名不出现在行内，全部收进弹窗
    expect(find.text('降落'), findsNothing);
    expect(find.text('VTOL降落'), findsNothing);
    expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);
    // 触发器只有一行高，不再是「每项一行」的长卡片
    final height = tester.getSize(find.byType(ParameterInputWidget)).height;
    expect(height, lessThan(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄列触发器可点开网格弹窗', (tester) async {
    await tester.pumpWidget(wrapNarrow(maskMetadata()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Channel1'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('窄于阈值才收起行内预览', () {
    expect(showBitmaskInlinePreview(200), isFalse);
    expect(showBitmaskInlinePreview(bitmaskInlinePreviewMinWidth - 1), isFalse);
    expect(showBitmaskInlinePreview(bitmaskInlinePreviewMinWidth), isTrue);
    expect(showBitmaskInlinePreview(800), isTrue);
  });

  test('网格列数随可用宽度自适应', () {
    expect(bitmaskGridColumns(100), 1);
    expect(bitmaskGridColumns(320), 2);
    expect(bitmaskGridColumns(650), 4);
    expect(bitmaskGridColumns(950), 6);
    expect(bitmaskChipWidth(650) * 4 + 8 * 3, closeTo(650, 0.001));
  });

  test('选项方块与参数名标签在明暗主题下都满足文字对比度', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = math.max(la, lb);
      final lo = math.min(la, lb);
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final isDark in [false, true]) {
      for (final checked in [false, true]) {
        final p = optionChipPalette(isDark: isDark, checked: checked);
        expect(
          contrast(p.background, p.label),
          greaterThanOrEqualTo(4.5),
          reason: 'isDark=$isDark checked=$checked 名称文字对比度',
        );
        expect(
          contrast(p.background, p.code),
          greaterThanOrEqualTo(4.5),
          reason: 'isDark=$isDark checked=$checked 序号对比度',
        );
      }
      expect(
        contrast(
          parameterNameChipBackground(isDark),
          parameterNameChipText(isDark),
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'isDark=$isDark 参数名标签对比度',
      );
    }

    // 浅色主题下不能退回成「中灰底 + 灰字」：底色必须明显偏亮
    final light = optionChipPalette(isDark: false, checked: false);
    expect(light.background.computeLuminance(), greaterThan(0.6));
    expect(parameterNameChipBackground(false).computeLuminance(),
        greaterThan(0.6));
    // 选中与未选中必须一眼可分
    final checked = optionChipPalette(isDark: false, checked: true);
    expect(checked.background, isNot(light.background));
    expect(checked.border, isNot(light.border));
  });

  testWidgets('弹窗内选项方块实际渲染为高对比浅色底', (tester) async {
    await tester.pumpWidget(wrap(maskMetadata()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    final label = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Channel1'),
    );
    expect(label, findsOneWidget);
    final chip = find.ancestor(
      of: label,
      matching: find.byType(AnimatedContainer),
    );
    expect(chip, findsOneWidget);

    final decoration =
        tester.widget<AnimatedContainer>(chip).decoration! as BoxDecoration;
    expect(decoration.color!.computeLuminance(), greaterThan(0.6));
    final textColor = tester.widget<Text>(label).style?.color;
    expect(textColor, isNotNull);
    expect(textColor!.computeLuminance(), lessThan(0.2));
    expect(tester.takeException(), isNull);
  });
}
