import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/providers/inav/inav_topbar_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_topbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 顶栏宽度自适应回归。
///
/// 事故背景（2026-12-05 实测）：`narrow = w < 600` 让 600~1000 宽掉进单行分支，
/// 传感器区被 `Expanded` 压成 0 宽 —— **8 个传感器格子一个都看不见**，
/// 600 宽还 RenderFlex 溢出 214px 画黄黑警示条。而 600 正好是平板断点，
/// 平板竖屏 / Windows 窗口拖窄全部命中。
///
/// 桌面布局里顶栏宽度 = 窗口宽 − 侧栏宽（196）。官方 9.1 在 1024 窗口
/// （顶栏 ~828）就能单行装下全部，所以阈值按官方对齐取
/// `_singleRowMinWidth = 810`（窗口 ≥1006 走单行），不足才走三段式堆叠
/// （2026-12-06 起为竞品移动端同款：状态卡 + 标识条 + 三个全宽档位下拉）。
class _Stub extends InavTopBarProvider {
  _Stub({this.voltage = 14.34, this.cells = 4, this.arming = 0})
      : super(mspProvider: MspProvider());

  final double voltage;
  final int cells;
  final int arming;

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
  InavStatus? get status => InavStatus(
        cycleTimeUs: 500,
        i2cError: 0,
        activeSensors: 0x0B,
        cpuLoad: 6,
        profile: 0,
        batteryProfile: 0,
        mixerProfile: 0,
        armingFlags: arming,
      );

  @override
  int? get freeStorageBytes => null;

  /// 官方三态：1 正常 / 0 未装 / 2 故障。
  @override
  int sensorState(int i) => const [1, 1, 1, 1, 2, 0, 0, 0, 0][i];

  @override
  bool isSensorActive(int mask) => (0x0B & mask) != 0;

  @override
  bool get isLinkActive => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester, Size size,
      {InavTopBarProvider? provider}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>(
              create: (_) => provider ?? _Stub()),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: InavTopBar(onClose: _noop)),
        ),
      ),
    );
    await tester.pump();
  }

  /// 传感器格子数量（每格都有唯一的 label key 时数标签，
  /// 单行模式数图标）。
  int sensorTileCount(WidgetTester tester) {
    final labeled = find.byWidgetPredicate((w) =>
        w is Text &&
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('inav-sensor-label-'));
    if (labeled.evaluate().isNotEmpty) return labeled.evaluate().length;
    // 单行模式：数传感器格子的图标
    return find.byIcon(Icons.sensors_outlined).evaluate().length +
        find.byIcon(Icons.speed_outlined).evaluate().length +
        find.byIcon(Icons.explore_outlined).evaluate().length +
        find.byIcon(Icons.thermostat_outlined).evaluate().length +
        find.byIcon(Icons.gps_fixed_outlined).evaluate().length +
        find.byIcon(Icons.center_focus_strong_outlined).evaluate().length +
        find.byIcon(Icons.radar_outlined).evaluate().length +
        find.byIcon(Icons.air_outlined).evaluate().length;
  }

  group('不再溢出：所有宽度都必须无 RenderFlex 异常', () {
    for (final w in <double>[600, 700, 768, 834, 900, 1000, 1023, 1024, 1100]) {
      testWidgets('${w.toInt()} 宽', (tester) async {
        await pump(tester, Size(w, 900));
        expect(tester.takeException(), isNull,
            reason: '$w 宽顶栏不允许溢出（曾溢出 214px）');
      });
    }
  });

  group('矮屏（高度 <560）单行分支也不许溢出', () {
    // 矮屏走 compact 分支，绕过了堆叠判断。实测 600/700 宽曾溢出 208px，
    // 390×260 这种极窄矮屏连 logo 都要收起来。
    for (final s in const <Size>[
      Size(390, 260),
      Size(600, 500),
      Size(700, 500),
      Size(844, 390),
      Size(900, 500),
      Size(1000, 500),
      Size(1024, 500),
      Size(1280, 500),
      Size(1440, 500),
    ]) {
      testWidgets('${s.width.toInt()}×${s.height.toInt()}', (tester) async {
        await pump(tester, s);
        expect(tester.takeException(), isNull,
            reason: '${s.width.toInt()}×${s.height.toInt()} 矮屏顶栏不允许溢出');
        // 矮屏必须压成 44 单行，不能占掉内容高度
        expect(tester.getSize(find.byType(InavTopBar)).height, 44);
      });
    }
  });

  group('传感器格子必须全部可见（不允许被压成 0 宽）', () {
    for (final w in <double>[600, 700, 768, 834, 900, 1000, 1024]) {
      testWidgets('${w.toInt()} 宽：8 格齐全', (tester) async {
        await pump(tester, Size(w, 900));
        expect(tester.takeException(), isNull);
        expect(sensorTileCount(tester), 8,
            reason: '$w 宽曾出现「0 格可见」，传感器全消失');
      });
    }
  });

  testWidgets('堆叠布局才允许出现信息条（机型/CPU/存储）', (tester) async {
    // 800 宽：< 810 → 堆叠
    await pump(tester, const Size(800, 900));
    expect(find.byKey(const Key('inav-info-model')), findsOneWidget);

    // 900 宽：≥ 810 → 单行，不出现信息条（官方同宽度也是单行）
    await pump(tester, const Size(900, 900));
    expect(find.byKey(const Key('inav-info-model')), findsNothing);

    // 1400 宽 → 单行
    await pump(tester, const Size(1400, 900));
    expect(find.byKey(const Key('inav-info-model')), findsNothing);
  });

  testWidgets('三段式与单行都用三个下拉（窄屏为全宽等分）', (tester) async {
    // 2026-12-06：窄屏改竞品移动端同款三段式，档位行是三个**全宽等分**
    // 下拉（配置文件 / 电池配置 / 混控配置），紧凑按钮只留矮屏。
    await pump(tester, const Size(700, 900));
    expect(find.byKey(const Key('inav-profile-compact')), findsNothing);
    expect(find.byType(PopupMenuButton<int>), findsNWidgets(3));

    // 900 宽已够单行（官方 9.1 在顶栏 828 就是三个下拉）
    await pump(tester, const Size(900, 900));
    expect(find.byKey(const Key('inav-profile-compact')), findsNothing);
    expect(find.byType(PopupMenuButton<int>), findsNWidgets(3));

    await pump(tester, const Size(1400, 900));
    expect(find.byKey(const Key('inav-profile-compact')), findsNothing);
    expect(find.byType(PopupMenuButton<int>), findsNWidgets(3));
  });

  testWidgets('顶栏高度按布局分支变化', (tester) async {
    // 手机竖屏 390：三段式 3 + 42 + 2 + 22 + 2 + 24 + 3 + 1 = 99
    await pump(tester, const Size(390, 844));
    expect(tester.getSize(find.byType(InavTopBar)).height, 99);

    // 700：三段式 3 + 44 + 2 + 24 + 2 + 26 + 3 + 1 = 105
    await pump(tester, const Size(700, 1112));
    expect(tester.getSize(find.byType(InavTopBar)).height, 105);

    // 834：≥810 → 单行 48
    await pump(tester, const Size(834, 1112));
    expect(tester.getSize(find.byType(InavTopBar)).height, 48);

    // 桌面 1400：单行 56
    await pump(tester, const Size(1400, 900));
    expect(tester.getSize(find.byType(InavTopBar)).height, 56);
  });

  testWidgets('1024 窗口（顶栏 828）与官方一致：单行、8 格齐全、无溢出',
      (tester) async {
    // 用户的对比截图就是 1024 窗口：官方在这里是**一行**装下全部，
    // 我方必须同样走单行，且 8 个传感器一个不少。
    for (final w in <double>[810, 828, 900]) {
      await pump(tester, Size(w, 900));
      expect(tester.takeException(), isNull,
          reason: '$w 宽单行不允许溢出');
      expect(sensorTileCount(tester), 8, reason: '$w 宽单行 8 格齐全');
      expect(find.byType(PopupMenuButton<int>), findsNWidgets(3),
          reason: '$w 宽单行应与官方一样是三个下拉');
      expect(find.byKey(const Key('inav-info-model')), findsNothing,
          reason: '$w 宽单行没有信息条');
    }
  });

  group('电压块：无读数不能伪装成低压告警', () {
    testWidgets('未连接（0.0V）显示 -- 且不画红框', (tester) async {
      await pump(tester, const Size(390, 844),
          provider: _Stub(voltage: 0, cells: 0));
      expect(find.text('--'), findsOneWidget);
      final box = tester.widget<Container>(
          find.byKey(const Key('inav-battery-block')));
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, isNot(InavTopBarColors.cellBgError),
          reason: '0V 是「没数据」，不是「低压」');
      expect(deco.border?.top.color, isNot(InavTopBarColors.cellBorderError));
    });

    testWidgets('残压 0.24V（飞控接 USB 未接电池）也不能报低压', (tester) async {
      // 真机常见值：飞控由 USB 供电，电池未接，MSP_ANALOG 报 0.24V。
      // 0.24/4=0.06V < 3.5V，旧逻辑会整块转红。
      await pump(tester, const Size(390, 844),
          provider: _Stub(voltage: 0.24, cells: 4));
      expect(find.text('--'), findsOneWidget,
          reason: '残压应显示 -- 而不是 0.2V');
      final box = tester.widget<Container>(
          find.byKey(const Key('inav-battery-block')));
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, isNot(InavTopBarColors.cellBgError),
          reason: '残压不是低压告警');
    });

    testWidgets('真有读数且低于 3.5V/片 才转红', (tester) async {
      await pump(tester, const Size(390, 844),
          provider: _Stub(voltage: 13.28, cells: 4));
      final box = tester.widget<Container>(
          find.byKey(const Key('inav-battery-block')));
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, InavTopBarColors.cellBgError);
    });

    testWidgets('正常电压不转红', (tester) async {
      await pump(tester, const Size(390, 844));
      final box = tester.widget<Container>(
          find.byKey(const Key('inav-battery-block')));
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, InavTopBarColors.cellBg);
    });
  });

  testWidgets('传感器方块（单行）与裸图标（三段式）尺寸都受上限约束', (tester) async {
    // 官方 9.1 实测：单行布局传感器是独立小方块（~28px），不随窗口拉伸。
    // 三段式（2026-12-06 竞品移动端同款）是**裸图标**（无方框），
    // 图标 16/17px —— 两者都不许随窗口变宽无限放大。
    double cellW(WidgetTester t, IconData icon) {
      final f = find.byIcon(icon);
      final box = find.ancestor(of: f.first, matching: find.byType(Container));
      return t.getSize(box.first).width;
    }

    // 单行（834/1000）：方块 30/34，不许超过 46。
    for (final w in <double>[834, 1000]) {
      await pump(tester, Size(w, 1000));
      expect(tester.takeException(), isNull);
      final cw = cellW(tester, Icons.sensors_outlined);
      expect(cw, lessThanOrEqualTo(46),
          reason: '$w 宽顶栏：方块宽 $cw 超过 46，图标会浮在大方块中间');
      expect(cw, greaterThanOrEqualTo(26),
          reason: '$w 宽顶栏：方块宽 $cw 小于 26，图标没地方放');
    }

    // 三段式（700/390）：裸图标 ≤ 20，均分全宽不靠大方块撑场面。
    for (final w in <double>[700, 390]) {
      await pump(tester, Size(w, 844));
      expect(tester.takeException(), isNull);
      final icon = tester
          .widget<Icon>(find.byIcon(Icons.sensors_outlined).first);
      expect(icon.size, lessThanOrEqualTo(20),
          reason: '$w 宽三段式：传感器裸图标 ${icon.size} 超过 20');
    }
  });

  testWidgets('三段式标签排在裸图标下方，不压图标底边', (tester) async {
    // 三段式传感器是 Column[裸图标, 标签]：标签顶必须严格在图标底之下。
    await pump(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    final iconF = find.byIcon(Icons.sensors_outlined).first;
    final iconBottom = tester.getBottomLeft(iconF).dy;
    final labelF = find.byKey(const Key('inav-sensor-label-陀螺'));
    expect(labelF, findsOneWidget);
    final labelTop = tester.getTopLeft(labelF).dy;
    expect(labelTop, greaterThanOrEqualTo(iconBottom),
        reason: '标签顶 $labelTop 高于图标底 $iconBottom，标签叠在图标上');
  });

  testWidgets('手机 390 宽 8 格都放得下（方块均分全宽）', (tester) async {
    await pump(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    final labels = find.byWidgetPredicate((w) =>
        w is Text &&
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('inav-sensor-label-'));
    expect(labels.evaluate().length, 8);
  });
}

void _noop() {}
