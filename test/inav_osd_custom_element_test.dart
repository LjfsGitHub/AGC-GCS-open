import 'dart:typed_data';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/models/inav/inav_osd_custom_element.dart';
import 'package:agc_flutter/models/inav/inav_osd_extra_settings.dart';
import 'package:agc_flutter/models/inav/inav_osd_settings.dart';
import 'package:agc_flutter/providers/inav/osd_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_preview.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// OSD 页第 31 轮补的 4 个缺口（官方 `tabs/osd.html` / `tabs/osd.js`）：
///
/// 1. `video_system` 切换：制式下拉来自 `preferences.video_system`，可选集合由
///    端口功能决定（`mspVideoSystem = [1,3,4,5,6,7,8]` / `analogVideoSystem =
///    [0,1,2]`，`osd.js:2826-2827`）；
/// 2. `osd_unit`：官方 `#unit_mode` 绑的是 `preferences.units`，
///    `data-setting-placeholder="osd_units"` 是死属性（`osd.html:96`）；
/// 3. 预览画布拖拽（`OSD.GUI.preview.onDragStart/onDrop`，`osd.js:2762-2809`）；
/// 4. 自定义元素编辑（`MSP2_INAV_CUSTOM_OSD_ELEMENTS` 0x2100 / 0x2101 / 0x2102）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('自定义元素：段类型映射（osd.js:3820-3835）', () {
    test('source + formatIndex ↔ flat type 全 29 项一致', () {
      // 0~4：None / Text / Icon(static) / Icon(GV) / Icon(LC)
      for (var i = 0; i <= 4; i++) {
        expect(inavCeTypeOf(InavCeSource.values[i]), i);
        expect(inavCeSourceOf(i), InavCeSource.values[i]);
        expect(inavCeFormatOf(i), 0);
      }
      // 5~16：GV 的 12 种格式；17~28：LC 的 12 种格式
      for (var f = 0; f < 12; f++) {
        expect(inavCeTypeOf(InavCeSource.gv, f), 5 + f);
        expect(inavCeTypeOf(InavCeSource.lc, f), 17 + f);
        expect(inavCeSourceOf(5 + f), InavCeSource.gv);
        expect(inavCeSourceOf(17 + f), InavCeSource.lc);
        expect(inavCeFormatOf(5 + f), f);
        expect(inavCeFormatOf(17 + f), f);
      }
      // 越界 type 回退 None（官方 `ceTypeToSourceFormat` 的兜底分支）
      expect(inavCeSourceOf(29), InavCeSource.none);
    });

    test('12 种格式标签与官方 CE_FORMATS 一致', () {
      expect(kInavCeFormatLabels, [
        '0', '00', '000', '0000', '00000', '0.0', //
        '0.00', '00.0', '00.00', '000.0', '000.00', '0000.0',
      ]);
    });

    test('文本槽只能有一个（customElementDisableNonValidOptionsRow）', () {
      expect(
          inavCeTextSlotEnabled(partIndex: 0, types: const [0, 0]), isTrue);
      expect(
          inavCeTextSlotEnabled(partIndex: 1, types: const [1, 0]), isFalse);
      expect(
          inavCeTextSlotEnabled(partIndex: 0, types: const [1, 0]), isTrue);
    });
  });

  group('自定义元素：文本规范化（osd.js:4368-4384）', () {
    test('转大写并剔除非法字符', () {
      expect(normaliseInavCeText('abc-123'), 'ABC123');
      expect(normaliseInavCeText('a b!c.d*e'), 'A B!C.D*E');
      expect(normaliseInavCeText('中x'), 'X');
      expect(normaliseInavCeText('  '), '  ');
    });
  });

  group('自定义元素：读写编码（osd.js:4408-4495 / MSPHelper.js:1654-1686）', () {
    final element = InavOsdCustomElement(
      parts: const [
        InavOsdCePart(type: 1),
        InavOsdCePart(type: 6, value: 3),
      ],
      visibility: const InavOsdCeVisibility(type: 1, value: 2),
      text: 'HE',
    );

    test('写回字节序：row + (type,u16 value)* + vis(type,u16) + 文本补 0', () {
      final bytes = encodeInavCeRow(row: 5, element: element, textSize: 4);
      expect(bytes, <int>[
        5, // row
        1, 0, 0, // part0: type=1(Text), value=0
        6, 3, 0, // part1: type=6(GV 00), value=3
        1, 2, 0, // visibility: type=1(GV), value=2
        0x48, 0x45, 0, 0, // 'H' 'E' + 补 0
      ]);
      expect(bytes.length, 1 + 3 * 2 + 3 + 4);
    });

    test('读回来的结构与写出去的一致', () {
      final bytes = encodeInavCeRow(row: 5, element: element, textSize: 4);
      final back = decodeInavCeElement(bytes.sublist(1),
          partCount: 2, textSize: 4);
      expect(back.parts.map((p) => p.type), [1, 6]);
      expect(back.parts.map((p) => p.value), [0, 3]);
      expect(back.visibility.type, 1);
      expect(back.visibility.value, 2);
      expect(back.text, 'HE');
    });

    test('文本遇 0 截断（固件回包补 0）', () {
      final payload = Uint8List.fromList(<int>[
        0, 0, 0, // part0 none
        0, 0, 0, // visibility always
        0x41, 0, 0x42, // 'A', 0, 'B' → 只取 'A'
      ]);
      final back =
          decodeInavCeElement(payload, partCount: 1, textSize: 3);
      expect(back.text, 'A');
    });
  });

  group('自定义元素：预览串（osd.js:4180-4275）', () {
    test('文本段直接用文本，GV 段是空格 + 演示数字', () {
      final ce = InavOsdCustomElement(
        parts: const [InavOsdCePart(type: 1), InavOsdCePart(type: 6)],
        text: 'HE',
      );
      expect(inavCePreviewText(ce), 'HE 57');
    });

    test('固定图标用该字形，GV/LC 图标用 HOME 符号', () {
      expect(
        inavCePreviewText(const InavOsdCustomElement(
          parts: [InavOsdCePart(type: 2, value: 0x63)],
        )),
        String.fromCharCode(0x63),
      );
      expect(
        inavCePreviewText(const InavOsdCustomElement(
          parts: [InavOsdCePart(type: 3, value: 1)],
        )),
        String.fromCharCode(0x10),
      );
    });

    test('没配置任何段时预览为空（官方会回退 CE_n 占位）', () {
      expect(
          inavCePreviewText(emptyInavCe(parts: 2)), isEmpty);
    });

    test('卡片摘要：文本加引号、GV/LC 带格式', () {
      final ce = InavOsdCustomElement(
        parts: const [
          InavOsdCePart(type: 1),
          InavOsdCePart(type: 5 + 6), // GV 0.00
          InavOsdCePart(type: 17 + 1), // LC 00
        ],
        text: 'HE',
      );
      expect(ce.summary(), '"HE" + GV 0.00 + LC 00');
      expect(ce.isConfigured, isTrue);
      expect(emptyInavCe(parts: 2).isConfigured, isFalse);
    });
  });

  group('视频制式 / 单位（osd.js:656-703 / 2826-2908）', () {
    test('数字图传只给 PAL+HD 七项，模拟图传只给 AUTO/PAL/NTSC', () {
      expect(InavOsdConstants.allowedVideoSystems(isMspDisplay: true),
          [1, 3, 4, 5, 6, 7, 8]);
      expect(InavOsdConstants.allowedVideoSystems(isMspDisplay: false),
          [0, 1, 2]);
      expect(InavOsdConstants.videoTypes[3], 'HDZERO');
      expect(InavOsdConstants.videoTypes[8], 'DJI_NATIVE');
    });

    test('端口能力未知时放开全部 9 项（不允许「读失败即写固件」）', () {
      final p = InavOsdProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      expect(p.capabilitiesKnown, isFalse);
      expect(p.allowedVideoSystems,
          [0, 1, 2, 3, 4, 5, 6, 7, 8]);
      // 真读到能力位后才收窄（下一组用例覆盖两条分支）
      p.debugSeed(
        preferences: InavOsdPreferences.defaults().copyWith(videoSystem: 3),
        alarms: InavOsdAlarms.defaults(),
        counts: const InavOsdLayoutCounts(layoutCount: 1, itemCount: 1),
        layouts: [
          [const InavOsdItemPosition(x: 0, y: 0, isVisible: false)],
        ],
        isMspDisplay: true,
      );
      expect(p.allowedVideoSystems, [1, 3, 4, 5, 6, 7, 8]);
    });

    test('数字图传却存着 AUTO/NTSC 时强制改 HDZERO，模拟图传反过来改 AUTO', () {
      final prefs = InavOsdPreferences.defaults().copyWith(videoSystem: 2);
      expect(
          prefs.normaliseForCapability(isMspDisplay: true).videoSystem,
          InavOsdConstants.videoTypes.indexOf('HDZERO'));
      expect(
          prefs.normaliseForCapability(isMspDisplay: false).videoSystem, 2,
          reason: 'NTSC 本来就在模拟集合里，不该被动');

      final hd = InavOsdPreferences.defaults().copyWith(videoSystem: 4);
      expect(hd.normaliseForCapability(isMspDisplay: false).videoSystem, 0);
      expect(hd.normaliseForCapability(isMspDisplay: true).videoSystem, 4);
    });

    test('显示尺寸按制式换算，AUTO 按 PAL 算', () {
      InavOsdPreferences p(int v) =>
          InavOsdPreferences.defaults().copyWith(videoSystem: v);
      expect([p(0).resolvedCols(), p(0).resolvedLines()], [30, 16]);
      expect([p(1).resolvedCols(), p(1).resolvedLines()], [30, 16]);
      expect([p(2).resolvedCols(), p(2).resolvedLines()], [30, 13]);
      expect([p(3).resolvedCols(), p(3).resolvedLines()], [50, 18]);
      expect([p(4).resolvedCols(), p(4).resolvedLines()], [60, 22]);
      expect([p(5).resolvedCols(), p(5).resolvedLines()], [53, 20]);
      expect(p(4).resolvedBufferChars(), 1320);
    });

    test('单位 5 档，只有 2/3/4 带官方提示', () {
      expect(InavOsdConstants.unitTypes.map((u) => u.value), [0, 1, 2, 3, 4]);
      expect(InavOsdConstants.unitTypes.map((u) => u.en), [
        'Imperial',
        'Metric',
        'Metric + MPH',
        'UK',
        'General Aviation',
      ]);
      expect(
          InavOsdConstants.unitTypes.where((u) => u.tipEn != null).length, 3);
    });
  });

  group('设置清单补漏（osd.html 67 个 data-setting）', () {
    test('osd_units / osd_video_system 不是 setting，不进清单', () {
      expect(InavOsdProvider.nonSettingNames, contains('osd_units'));
      expect(InavOsdProvider.nonSettingNames, contains('osd_video_system'));
    });

    test('pilot_name / name 并进偏好组，位置与官方 DOM 一致', () {
      final merged = mergeInavOsdSettings();
      final names = merged.map((d) => d.name).toList();
      final pilot = names.indexOf('pilot_name');
      final useLogo = names.indexOf('osd_use_pilot_logo');
      final craft = names.indexOf('name');
      expect(pilot, isNonNegative);
      expect(useLogo, pilot + 1, reason: '官方顺序：pilot_name → use_pilot_logo');
      expect(craft, useLogo + 1, reason: '官方顺序：use_pilot_logo → craft_name');
      expect(merged.every((d) => d.group == InavOsdSettingGroup.pref),
          isFalse, reason: '合并只追加 pref 组，原有分组不能被动');
    });

    test('生成清单本身不动（合并是拷贝）', () {
      expect(kInavOsdSettings.any((d) => d.name == 'pilot_name'), isFalse);
      expect(mergeInavOsdSettings().any((d) => d.name == 'pilot_name'), isTrue);
    });
  });

  group('预览盒拖拽（osd.js:2762-2809）', () {
    /// 造一个 30×16 的布局：0 号元素在 (1,1)，预览串 4 格宽（RSSI 是 `SYM+99`）。
    List<InavOsdItemPosition> items() => <InavOsdItemPosition>[
          const InavOsdItemPosition(x: 1, y: 1, isVisible: true),
          for (var i = 1; i < 12; i++)
            const InavOsdItemPosition(x: 0, y: 0, isVisible: false),
        ];

    Future<({List<(int, int, int)> drops, Size size})> pumpBox(
      WidgetTester tester, {
      bool positionable = true,
    }) async {
      final drops = <(int, int, int)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: InavOsdPreviewBox(
                  cols: 30,
                  lines: 16,
                  items: items(),
                  selectedItemId: 0,
                  keyOf: (id) => id == 0 ? 'RSSI_VALUE' : '',
                  isPositionable: (id) => positionable,
                  onDropItem: (id, col, row) => drops.add((id, col, row)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final paint = find
          .descendant(
              of: find.byType(InavOsdPreviewBox),
              matching: find.byType(CustomPaint))
          .first;
      return (drops: drops, size: tester.getSize(paint));
    }

    Offset centerOf(Size size, int col, int row, {int cols = 30, int lines = 16}) {
      final cellW = size.width / cols;
      final cellH = size.height / lines;
      return Offset(
        (col + 0.5) * cellW,
        (row + 0.5) * cellH,
      );
    }

    testWidgets('从字形格拖到目标格 → 落点即新坐标', (tester) async {
      final r = await pumpBox(tester);
      final paint = find
          .descendant(
              of: find.byType(InavOsdPreviewBox),
              matching: find.byType(CustomPaint))
          .first;
      final origin = tester.getTopLeft(paint);

      final gesture = await tester.startGesture(
          origin + centerOf(r.size, 2, 1));
      await tester.pump();
      await gesture.moveTo(origin + centerOf(r.size, 20, 6));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(r.drops, [(0, 20, 6)]);
    });

    testWidgets('落点会把元素挤出右边界时左移（onDrop 的 overflows_line）',
        (tester) async {
      // RSSI 预览串 3 格（SYM.RSSI + "99"）：落到第 28 列时 28+3 > 30 → 退回 27。
      final r = await pumpBox(tester);
      final paint = find
          .descendant(
              of: find.byType(InavOsdPreviewBox),
              matching: find.byType(CustomPaint))
          .first;
      final origin = tester.getTopLeft(paint);

      final gesture =
          await tester.startGesture(origin + centerOf(r.size, 2, 1));
      await tester.pump();
      await gesture.moveTo(origin + centerOf(r.size, 28, 3));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(r.drops, [(0, 27, 3)]);
    });

    testWidgets('不可拖动的元素（positionable == false）拖不动', (tester) async {
      final r = await pumpBox(tester, positionable: false);
      final paint = find
          .descendant(
              of: find.byType(InavOsdPreviewBox),
              matching: find.byType(CustomPaint))
          .first;
      final origin = tester.getTopLeft(paint);

      final gesture =
          await tester.startGesture(origin + centerOf(r.size, 2, 1));
      await tester.pump();
      await gesture.moveTo(origin + centerOf(r.size, 10, 4));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(r.drops, isEmpty);
    });
  });

  group('页面（osd.html）', () {
    InavOsdProvider seeded({bool isMspDisplay = false}) {
      final p = InavOsdProvider(mspProvider: MspProvider());
      final infos = <String, MspSettingInfo>{};
      final values = <String, dynamic>{};
      var i = 0;
      for (final d in <InavOsdSettingDef>[
        ...kInavOsdExtraSettings,
        kInavOsdSettings.firstWhere((d) => d.name == 'osd_use_pilot_logo'),
        kInavOsdSettings.firstWhere((d) => d.name == 'osd_units'),
      ]) {
        final isString = d.name == 'pilot_name' || d.name == 'name';
        infos[d.name] = MspSettingInfo(
          name: d.name,
          pgId: 1,
          type: isString ? MspSettingType.string : MspSettingType.uint8,
          mode: 0,
          min: 0,
          max: 255,
          index: i++,
        );
        values[d.name] = isString ? '' : 0;
      }
      p.debugSeed(
        counts: const InavOsdLayoutCounts(layoutCount: 1, itemCount: 168),
        layouts: [
          List<InavOsdItemPosition>.generate(
              168, (i) => const InavOsdItemPosition(x: 0, y: 0, isVisible: false)),
        ],
        preferences: InavOsdPreferences.defaults().copyWith(videoSystem: 1),
        alarms: InavOsdAlarms.defaults(),
        settingInfos: infos,
        settingValues: values,
        isMspDisplay: isMspDisplay,
      );
      return p;
    }

    Future<InavOsdProvider> pumpPage(WidgetTester tester, Size size,
        {bool isMspDisplay = false}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final p = seeded(isMspDisplay: isMspDisplay);
      addTearDown(p.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<InavOsdProvider>.value(
          value: p,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavOsdPage()),
          ),
        ),
      );
      await tester.pump();
      return p;
    }

    testWidgets('三端都渲染视频制式 / 单位 / 预览', (tester) async {
      for (final size in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1280, 800),
      ]) {
        await pumpPage(tester, size);
        expect(find.text('视频制式'), findsOneWidget, reason: '$size');
        expect(find.text('单位制式'), findsOneWidget, reason: '$size');
        expect(find.text('显示预览指南'), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });

    testWidgets('模拟图传制式下拉只给 AUTO/PAL/NTSC', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      // 下拉当前值 + 展开后的候选
      await tester.tap(find.text('PAL').first);
      await tester.pumpAndSettle();
      expect(find.text('AUTO'), findsWidgets);
      expect(find.text('NTSC'), findsWidgets);
      expect(find.text('HDZERO'), findsNothing);
    });

    testWidgets('数字图传制式下拉给 HD 七项，没有 AUTO/NTSC', (tester) async {
      await pumpPage(tester, const Size(1280, 800), isMspDisplay: true);
      await tester.tap(find.text('PAL').first);
      await tester.pumpAndSettle();
      expect(find.text('HDZERO'), findsWidgets);
      expect(find.text('DJI_NATIVE'), findsWidgets);
      expect(find.text('AUTO'), findsNothing);
      expect(find.text('NTSC'), findsNothing);
    });

    testWidgets('单位下拉把 preferences.units 写进 provider', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.text('英制').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('通用航空').last);
      await tester.pumpAndSettle();
      expect(p.preferences!.units, 4);
      expect(p.isDirty, isTrue);
    });

    testWidgets('pilot_name / name 作为字符串设置出现，osd_units 不重复', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('飞行员名称'), findsOneWidget);
      expect(find.text('飞行器名称'), findsOneWidget);
      // 官方 `osd_units` 是 preferences 下拉，不该再以设置行出现第二次
      expect(find.text('单位制式'), findsOneWidget);
    });

    testWidgets('自定义元素：两张卡片、开关同步布局可见性', (tester) async {
      final p = seeded();
      p.debugSeed(
        counts: const InavOsdLayoutCounts(layoutCount: 1, itemCount: 168),
        layouts: [
          List<InavOsdItemPosition>.generate(
              168, (i) => const InavOsdItemPosition(x: 0, y: 0, isVisible: false)),
        ],
        preferences: InavOsdPreferences.defaults(),
        alarms: InavOsdAlarms.defaults(),
        settingInfos: const {},
        settingValues: const {},
        customElementsInfo: const InavOsdCustomElementsInfo(
            count: 2, textSize: 8, parts: 2),
        customElements: [emptyInavCe(parts: 2), emptyInavCe(parts: 2)],
        logicConditionMask: 0x05,
      );
      addTearDown(p.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider<InavOsdProvider>.value(
          value: p,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavOsdPage()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('自定义 OSD 元素'), findsOneWidget);
      expect(find.textContaining('自定义元素 1'), findsOneWidget);
      expect(find.textContaining('自定义元素 2'), findsOneWidget);
      // 第 1 张默认展开：2 个段 + 显示条件
      expect(find.text('段 1'), findsOneWidget);
      expect(find.text('显示条件'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
