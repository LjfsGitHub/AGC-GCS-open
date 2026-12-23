import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/models/inav/inav_storage_models.dart';
import 'package:agc_flutter/providers/inav/inav_topbar_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_topbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 2026-12-05 顶栏信息补全回归（对齐竞品 INAV 移动端顶栏）：
///
/// 竞品顶栏给的是「仪表盘」——电压带串数与单片、传感器带文字、CPU/存储常驻；
/// 我方原来只有总压、只有图标 Tooltip、手机上底部状态栏整条不渲染。
/// 这里把补上的每一项都锁住，避免以后「为了省高度」又被删掉。
class _Stub extends InavTopBarProvider {
  _Stub({
    this.voltage = 14.34,
    this.cells = 4,
    this.cpu = 6,
    this.storage,
    this.arming = 0,
    this.statusNull = false,
  }) : super(mspProvider: MspProvider());

  final double voltage;
  final int cells;
  final int cpu;
  final int? storage;
  final int arming;
  final bool statusNull;

  @override
  InavAnalog? get analog => InavAnalog(
        batteryFullWhenPluggedIn: false,
        useCapacityThresholds: true,
        batteryState: 0,
        cellCount: cells,
        voltageV: voltage,
        currentA: 0,
        powerW: 0,
        mAhDrawn: 0,
        mWhDrawn: 0,
        remainingCapacity: 0,
        batteryPercent: 68,
        rssi: 0,
      );

  @override
  InavStatus? get status => statusNull
      ? null
      : InavStatus(
          cycleTimeUs: 500,
          i2cError: 0,
          activeSensors: 0x0F,
          cpuLoad: cpu,
          profile: 0,
          batteryProfile: 0,
          mixerProfile: 0,
          armingFlags: arming,
        );

  @override
  int? get freeStorageBytes => storage;

  @override
  InavDataflashSummary? get dataflash => null;

  @override
  InavSdcardSummary? get sdcard => null;

  @override
  int sensorState(int healthIndex) => healthIndex > 0 && healthIndex <= 5 ? 1 : 0;

  @override
  bool isSensorActive(int mask) => (0x0F & mask) != 0;

  @override
  bool get isLinkActive => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester, Size size, InavTopBarProvider p) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>.value(value: p),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: InavTopBar(onMenu: _noop, onClose: _noop),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('电压块：总压 + 串数 + 单片', () {
    testWidgets('窄屏显示 14.3V 与 4S·3.6V', (tester) async {
      await pump(tester, const Size(390, 844), _Stub());
      expect(tester.takeException(), isNull);
      expect(find.text('14.3V'), findsOneWidget);
      expect(find.text('4S·3.6V'), findsOneWidget);
    });

    testWidgets('宽屏显示 14.3 V 与 4S · 3.58V/cell', (tester) async {
      await pump(tester, const Size(1280, 800), _Stub());
      expect(find.text('14.3 V'), findsOneWidget);
      expect(find.text('4S · 3.58V/cell'), findsOneWidget);
    });

    testWidgets('串数为 0（飞控没配电池）时不编造单片电压', (tester) async {
      await pump(tester, const Size(1280, 800), _Stub(cells: 0));
      expect(find.text('14.3 V'), findsOneWidget);
      expect(find.textContaining('/cell'), findsNothing);
    });

    testWidgets('单片 < 3.5V 时电压块整体转红（不只是电量条）', (tester) async {
      // 3.32V/片：INAV 默认最小电芯告警线以下。
      await pump(tester, const Size(1280, 800),
          _Stub(voltage: 13.28, cells: 4));
      final box = tester.widget<Container>(
          find.byKey(const Key('inav-battery-block')));
      final deco = box.decoration! as BoxDecoration;
      expect(deco.border?.top.color, InavTopBarColors.cellBorderError);
      expect(deco.color, InavTopBarColors.cellBgError);
    });
  });

  group('CPU / 存储常驻（三段式状态卡右栏）', () {
    // 注意：单行阈值 810（官方 9.1 对齐），834 已走单行没有状态卡，
    // 这组用例统一用 800（三段式堆叠）验证。
    testWidgets('CPU 负载与存储可用显示在状态卡', (tester) async {
      // 2026-12-06：三段式状态卡右栏两片（竞品移动端同款）。
      await pump(tester, const Size(800, 1112), _Stub(storage: 3 * 1024 * 1024));
      expect(find.text('CPU 6%'), findsOneWidget);
      expect(find.text('存储 3.0MB'), findsOneWidget);
    });

    testWidgets('没有黑匣子/存储卡时显示「无闪存」，不是空白', (tester) async {
      await pump(tester, const Size(800, 1112), _Stub(storage: 0));
      expect(find.text('无闪存'), findsOneWidget);
    });

    testWidgets('存储没探测完显示短横，不假装「无闪存」', (tester) async {
      await pump(tester, const Size(800, 1112), _Stub());
      expect(find.text('存储 -'), findsOneWidget);
    });

    testWidgets('CPU ≥ 80% 转红', (tester) async {
      await pump(tester, const Size(800, 1112), _Stub(cpu: 92));
      // key 挂在芯片 Container 上（三段式状态卡小片），取内部 Text 的颜色。
      final chip = tester.widget<Text>(find.descendant(
          of: find.byKey(const Key('inav-cpu-chip')),
          matching: find.byType(Text)));
      expect(chip.style?.color, InavTopBarColors.batteryLow);
    });

    testWidgets('三段式下 390 也有机型 + CPU + 存储（标识条 + 状态卡右栏）',
        (tester) async {
      // 2026-12-06：窄屏改竞品移动端同款三段式 —— 机型名在标识条，
      // CPU/存储在状态卡右栏两片，390 宽同样常驻。
      await pump(tester, const Size(390, 844), _Stub(storage: 3 * 1024 * 1024));
      expect(find.byKey(const Key('inav-info-model')), findsOneWidget);
      expect(find.byKey(const Key('inav-cpu-chip')), findsOneWidget);
      expect(find.byKey(const Key('inav-storage-chip')), findsOneWidget);
    });

    testWidgets('800 三段式同样显示机型 + CPU + 存储', (tester) async {
      await pump(tester, const Size(800, 1112), _Stub(storage: 3 * 1024 * 1024));
      expect(find.byKey(const Key('inav-info-model')), findsOneWidget);
      expect(find.byKey(const Key('inav-cpu-chip')), findsOneWidget);
      expect(find.byKey(const Key('inav-storage-chip')), findsOneWidget);
    });
  });

  group('解锁前检查徽标', () {
    testWidgets('有阻止解锁项时出现 ⚠N，点它跳到 setup', (tester) async {
      var tapped = 0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // bit11 = NAVIGATION_UNSAFE，bit12 = COMPASS_NOT_CALIBRATED → 2 项。
      final p = _Stub(arming: (1 << 11) | (1 << 12));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
            ChangeNotifierProvider<InavTopBarProvider>.value(value: p),
          ],
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: InavTopBar(onMenu: _noop, onOpenPrearm: () => tapped++),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('inav-prearm-badge')), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('inav-prearm-badge')));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('全部通过时不显示徽标', (tester) async {
      await pump(tester, const Size(390, 844), _Stub(arming: 0));
      expect(find.byKey(const Key('inav-prearm-badge')), findsNothing);
    });

    testWidgets('未连接（status 为 null）时不显示徽标', (tester) async {
      await pump(tester, const Size(390, 844), _Stub(statusNull: true));
      expect(find.byKey(const Key('inav-prearm-badge')), findsNothing);
    });
  });

  group('传感器文字标签', () {
    testWidgets('窄屏 8 格都有文字标签（触屏没有 hover）', (tester) async {
      await pump(tester, const Size(390, 844), _Stub());
      for (final label in const ['陀螺', '加速', '磁', '气压', 'GPS']) {
        expect(find.byKey(Key('inav-sensor-label-$label')), findsOneWidget,
            reason: '缺少传感器标签 $label');
      }
    });

    testWidgets('宽屏单行布局也必须带标签（屏幕最宽时反而没字是 bug）', (tester) async {
      // 2026-12-05 用户反馈「最宽的时候磁力计这些底部没字」：
      // 单行分支没传 showLabel，导致宽屏反而比窄屏难认。
      await pump(tester, const Size(1400, 900), _Stub());
      expect(find.byKey(const Key('inav-info-model')), findsNothing,
          reason: '1400 宽应为单行布局');
      for (final label in const ['陀螺', '加速', '磁', '气压', 'GPS']) {
        expect(find.byKey(Key('inav-sensor-label-$label')), findsOneWidget,
            reason: '单行布局缺少传感器标签 $label');
      }
    });

    testWidgets('极窄格子自动回退纯图标，不把文字裁成半个字', (tester) async {
      // 矮屏单行 + 传感器挤在中间时，格子可能不足 16px。
      // 这里只断言「要么有完整标签，要么干脆没有」，不允许出现半截文本。
      await pump(tester, const Size(1000, 500), _Stub());
      expect(tester.takeException(), isNull);
      final labels = find.byWidgetPredicate((w) =>
          w is Text &&
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('inav-sensor-label-'));
      for (final e in labels.evaluate()) {
        final t = e.widget as Text;
        expect(t.maxLines, 1);
        expect(t.softWrap, isFalse, reason: '标签不允许换行，否则格子高度会溢出');
      }
    });
  });
}

void _noop() {}
