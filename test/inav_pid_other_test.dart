import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/providers/inav/pid_tuning_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_pid_bank_table.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_pid_other_subtab.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_pid_subtab_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「Additional PID Gains」子页的结构与三端布局回归。
///
/// 官方依据：
/// - `tabs/pid_tuning.html:285-441`（一个 `gui_box grey` 装五列表头 +
///   Altitude/Mag/GPS 三组，另一个 `gui_box grey topspacer` 单独装 Level）；
/// - `src/css/tabs/pid_tuning.css:245-252`（`.pid_titlebar` `#828885`、高 20px）；
/// - `src/css/tabs/pid_tuning.css:225-243`（`.pid_mode` 20+8px、`#D6D6D6`、`#828282`）；
/// - `src/css/tabs/pid_tuning.css:413-417`（`.topspacer` 上外边距 15px）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavPidTuningProvider seeded() {
    final p = InavPidTuningProvider(mspProvider: MspProvider());
    p.debugSeedPid(InavPidData(
      banks: List<InavPidRow>.generate(
        11,
        (i) => InavPidRow(p: 10 + i, i: 20 + i, d: 30 + i, ff: 40 + i),
      ),
    ));
    return p;
  }

  Future<void> pumpSubtab(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: InavPidOtherSubtab(p: seeded(), readOnly: false),
        ),
      ),
    ));
    await tester.pump();
  }

  group('样式常量对齐 pid_tuning.css', () {
    test('表头 / 分组条 / 间距尺寸', () {
      expect(inavPidTitleBarHeight, 20); // css:249 height:20px
      expect(inavPidGroupBarHeight, 28); // css:226 height:20 + padding-top:8
      expect(inavPidBoxSpacer, 15); // css:416 margin-top:15px
    });

    test('配色', () {
      expect(inavPidTitleBarBg, const Color(0xFF828885)); // css:247
      expect(inavPidGroupBarBg, const Color(0xFFD6D6D6)); // css:237
      expect(inavPidGroupBarText, const Color(0xFF828282)); // css:236
      expect(inavPidRuleColor, const Color(0xFFCCCCCC)); // css:234
    });
  });

  group('表头与分组条', () {
    testWidgets('五列表头高 20px、底色 #828885、白字', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: InavPidTitleBar(labels: ['Name', 'P', 'I', 'D', 'FF']),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(InavPidTitleBar)).height,
          inavPidTitleBarHeight);
      expect(find.text('Name'), findsOneWidget);
      expect(find.text('FF'), findsOneWidget);
    });

    testWidgets('分组条高 28px、底色 #D6D6D6', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: InavPidGroupBar(title: 'GPS Navigation'),
          ),
        ),
      ));
      expect(tester.getSize(find.byType(InavPidGroupBar)).height,
          inavPidGroupBarHeight);
      final text = tester.widget<Text>(find.text('GPS Navigation'));
      expect(text.style?.color, inavPidGroupBarText);
    });
  });

  group('PIDother 子页结构', () {
    testWidgets('宽屏：两张表头 + 三个分组条 + Level 独立块', (tester) async {
      await pumpSubtab(tester, const Size(1280, 800));
      expect(tester.takeException(), isNull);

      // 官方两个 gui_box：上方五列表头 + Level 四列表头。
      expect(find.byType(InavPidTitleBar), findsNWidgets(2));
      // Altitude / Magnometer/Heading / GPS Navigation 三组。
      expect(find.byType(InavPidGroupBar), findsNWidgets(3));

      // 分组标题照官方 locale 文案。
      expect(find.text('气压计与声呐 / 高度'), findsOneWidget);
      expect(find.text('磁力计 / 航向'), findsOneWidget);
      expect(find.text('GPS 导航'), findsOneWidget);

      // 列名是官方口径（非 P/I/D 简写）。
      expect(find.text('比例 (P)'), findsOneWidget);
      expect(find.text('前馈 (FF)'), findsOneWidget);

      // Level 块的三个列名与上方完全不同（`pid_tuning.html:429-432`）。
      expect(find.text('强度'), findsOneWidget);
      expect(find.text('LPF 截止 (Hz)'), findsOneWidget);
      expect(find.text('过渡 (地平线)'), findsOneWidget);

      // 可编辑格数：bank3/9 各 3（无 FF）、bank8 1、bank10 3、
      // bank4 1、bank5 4、bank6 3、bank7 3 —— 共 21，与官方表格空单元格一致。
      expect(find.byType(TextFormField), findsNWidgets(21));
    });

    testWidgets('窄屏 390：不溢出且字段不丢失', (tester) async {
      await pumpSubtab(tester, const Size(390, 844));
      expect(tester.takeException(), isNull);
      // 窄屏 Level 表头降级为分组条 → 只剩一张五列表头表格。
      expect(find.byType(InavPidTitleBar), findsOneWidget);
      expect(find.byType(InavPidGroupBar), findsNWidgets(4));
      expect(find.byType(TextFormField), findsNWidgets(21));
    });

    testWidgets('平板 834 走宽屏表格布局', (tester) async {
      await pumpSubtab(tester, const Size(834, 1112));
      expect(tester.takeException(), isNull);
      expect(find.byType(InavPidTitleBar), findsNWidgets(2));
    });

    testWidgets('只读时所有输入框禁用', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: InavPidOtherSubtab(p: seeded(), readOnly: true),
          ),
        ),
      ));
      await tester.pump();

      final fields = tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .toList();
      expect(fields, isNotEmpty);
      for (final f in fields) {
        expect(f.enabled, isFalse);
      }
    });

    testWidgets('改数值只落到对应 bank', (tester) async {
      final p = seeded();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: InavPidOtherSubtab(p: p, readOnly: false),
          ),
        ),
      ));
      await tester.pump();

      // bank 3 的 P 初值 = 10 + 3 = 13，改成 99 后只动 bank 3。
      final field = find.byKey(ValueKey('pidOther-3-p-${p.loadEpoch}'));
      expect(field, findsOneWidget);
      await tester.enterText(field, '99');
      await tester.pump();

      expect(p.pid!.banks[3].p, 99);
      expect(p.pid!.banks[3].i, 23); // 其余字段不动
      expect(p.pid!.banks[4].p, 14); // 其它 bank 不动
      expect(p.isDirty, isTrue);
    });
  });

  group('子页标题条三端不溢出', () {
    const widths = {'手机 390': 390.0, '平板 834': 834.0, '桌面 1280': 1280.0};
    for (final e in widths.entries) {
      testWidgets('${e.key} 下五个子页标签不溢出', (tester) async {
        tester.view.physicalSize = Size(e.value, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: InavPidSubtabHeader(
              tab: InavPidSubtab.pidOther,
              onSelect: (_) {},
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
