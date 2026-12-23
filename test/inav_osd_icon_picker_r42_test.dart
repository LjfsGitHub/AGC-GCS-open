import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_osd_custom_element.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_custom_elements.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_icon_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// R42：回收 `docs/inav_deferred.md` 的 D-15 —— OSD 自定义元素的图标选择器。
///
/// 官方依据（只读镜像）：
/// - `tabs/osd.js:3778-3818` `openIconPicker`：`for (c = 1; c <= 255; c++)`
///   逐格 `FONT.draw(c)`，`c === currentVal` 加选中类，点格写值并关闭，
///   点遮罩关闭。
/// - `tabs/osd.js:3924-3931`：按钮文案 `#<val>` / `Pick icon`。
/// - `src/css/tabs/osd.css:829-895`：遮罩 `rgba(0,0,0,0.5)`、popup 白底
///   `radius 6` / `padding 12` / `max-width 520` / `max-height 80vh`、
///   网格 `repeat(16, 1fr)` `gap 2`、格子 `28×28` `radius 3` `#fafafa`
///   `#ddd` 边框、hover `#37a8db`/`#e8f4fd`、选中 `#37a8db`/`#d0ecfa` + 1px 环、
///   字模 `max 20×20` + `image-rendering: pixelated`。
/// - `src/css/tabs/osd.css:897-910`：`.ce-ico-picker-btn`（silver 边框、
///   `#fafafa` 底、`min-height 24px`）。
void main() {
  Widget pickerHost({
    int current = 0,
    ValueChanged<int?>? onResult,
    Size? surface,
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey('open-picker'),
              onPressed: () async {
                final r =
                    await showInavOsdIconPicker(context, current: current);
                onResult?.call(r);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  Widget sectionHost({int iconValue = 0}) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: InavOsdCustomElementsSection(
            info: const InavOsdCustomElementsInfo(
              count: 1,
              textSize: 8,
              parts: 1,
            ),
            elements: [
              InavOsdCustomElement(
                parts: [InavOsdCePart(type: 2, value: iconValue)],
              ),
            ],
            isVisible: (_) => true,
            onToggleVisible: (_, __) {},
            onChanged: (_, __) {},
          ),
        ),
      ),
    );
  }

  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();
  }

  group('图标弹窗 官方规格', () {
    testWidgets('标题是官方的 Select OSD Icon', (tester) async {
      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      expect(find.text('选择 OSD 图标'), findsOneWidget);
    });

    testWidgets('网格是 16 列（官方 repeat(16, 1fr)）', (tester) async {
      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 16);
      expect(delegate.crossAxisSpacing, 2);
      expect(delegate.mainAxisSpacing, 2);
    });

    testWidgets('格子数是 255，且从 1 起、不含 0', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final children = grid.childrenDelegate as SliverChildBuilderDelegate;
      expect(children.childCount, 255);
      expect(find.byKey(const ValueKey('inav-osd-icon-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('inav-osd-icon-0')), findsNothing);
      // 最后一格必须是 255（官方 `c <= 255`），滚到底确认。
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('inav-osd-icon-255')),
        120,
        scrollable: find.descendant(
          of: find.byType(GridView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byKey(const ValueKey('inav-osd-icon-255')), findsOneWidget);
    });

    testWidgets('桌面下格子边长是官方 28', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      final size =
          tester.getSize(find.byKey(const ValueKey('inav-osd-icon-1')));
      expect(size.width, 28);
      expect(size.height, 28);
    });

    testWidgets('遮罩是官方 rgba(0,0,0,0.5)', (tester) async {
      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      final barriers = tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .where((b) => b.color != null)
          .toList();
      expect(barriers, isNotEmpty);
      expect(barriers.last.color, const Color(0x80000000));
    });
  });

  group('图标弹窗 行为', () {
    testWidgets('点格子返回该编号', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      int? result;
      await tester.pumpWidget(pickerHost(onResult: (v) => result = v));
      await openPicker(tester);
      await tester.tap(find.byKey(const ValueKey('inav-osd-icon-42')));
      await tester.pumpAndSettle();
      expect(result, 42);
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('点遮罩关闭且不返回数值', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var called = false;
      int? result;
      await tester.pumpWidget(
          pickerHost(onResult: (v) {
        called = true;
        result = v;
      }));
      await openPicker(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(called, isTrue);
      expect(result, isNull);
    });

    testWidgets('当前值格子是高亮态 #d0ecfa + 品牌蓝边框', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(pickerHost(current: 7));
      await openPicker(tester);
      final box = tester.widget<Container>(find.descendant(
        of: find.byKey(const ValueKey('inav-osd-icon-7')),
        matching: find.byType(Container),
      ));
      final deco = box.decoration as BoxDecoration;
      expect(deco.color, const Color(0xFFD0ECFA));
      expect((deco.border as Border).top.color, const Color(0xFF37A8DB));
      expect(deco.boxShadow, isNotNull);
    });

    testWidgets('未选中格子是 #fafafa + #ddd 边框', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(pickerHost(current: 7));
      await openPicker(tester);
      final box = tester.widget<Container>(find.descendant(
        of: find.byKey(const ValueKey('inav-osd-icon-8')),
        matching: find.byType(Container),
      ));
      final deco = box.decoration as BoxDecoration;
      expect(deco.color, const Color(0xFFFAFAFA));
      expect((deco.border as Border).top.color, const Color(0xFFDDDDDD));
      expect(deco.boxShadow, isNull);
    });

    testWidgets('hover 变色为 #e8f4fd', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(pickerHost());
      await openPicker(tester);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture
          .moveTo(tester.getCenter(find.byKey(const ValueKey('inav-osd-icon-9'))));
      await tester.pumpAndSettle();

      final box = tester.widget<Container>(find.descendant(
        of: find.byKey(const ValueKey('inav-osd-icon-9')),
        matching: find.byType(Container),
      ));
      expect((box.decoration as BoxDecoration).color, const Color(0xFFE8F4FD));
    });

    testWidgets('每格带 #编号 提示（官方 title）', (tester) async {
      await tester.pumpWidget(pickerHost());
      await openPicker(tester);
      final tip = tester.widget<Tooltip>(find.descendant(
        of: find.byKey(const ValueKey('inav-osd-icon-3')),
        matching: find.byType(Tooltip),
      ));
      expect(tip.message, '#3');
    });
  });

  group('图标选择按钮', () {
    testWidgets('未选时文案是 Pick icon（官方 osd.js:3930）', (tester) async {
      await tester.pumpWidget(sectionHost(iconValue: 0));
      await tester.pumpAndSettle();
      expect(find.text('选择图标'), findsOneWidget);
    });

    testWidgets('已选时显示 #编号', (tester) async {
      await tester.pumpWidget(sectionHost(iconValue: 12));
      await tester.pumpAndSettle();
      expect(find.text('#12'), findsOneWidget);
      expect(find.text('选择图标'), findsNothing);
    });

    testWidgets('点按钮打开 255 格弹窗', (tester) async {
      await tester.pumpWidget(sectionHost(iconValue: 12));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#12'));
      await tester.pumpAndSettle();
      expect(find.text('选择 OSD 图标'), findsOneWidget);
      final grid = tester.widget<GridView>(find.byType(GridView));
      expect(
          (grid.childrenDelegate as SliverChildBuilderDelegate).childCount, 255);
    });

    testWidgets('busy 时不响应点击', (tester) async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: InavOsdCustomElementsSection(
              info: const InavOsdCustomElementsInfo(
                count: 1,
                textSize: 8,
                parts: 1,
              ),
              elements: [
                InavOsdCustomElement(
                  parts: [InavOsdCePart(type: 2, value: 5)],
                ),
              ],
              isVisible: (_) => true,
              onToggleVisible: (_, __) {},
              onChanged: (_, __) {},
              busy: true,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#5'));
      await tester.pumpAndSettle();
      expect(find.text('选择 OSD 图标'), findsNothing);
    });
  });

  group('图标弹窗 三端适配', () {
    for (final entry in {
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('${entry.key} 下打开弹窗不溢出', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(pickerHost(current: 100));
        await openPicker(tester);
        expect(tester.takeException(), isNull);

        // 窄屏时格子必须收缩，否则 16 列会横向溢出。
        final size =
            tester.getSize(find.byKey(const ValueKey('inav-osd-icon-1')));
        if (entry.value.width < 600) {
          expect(size.width, lessThan(28));
        } else {
          expect(size.width, 28);
        }
      });
    }
  });
}
