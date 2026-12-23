import 'dart:io';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/providers/inav/inav_topbar_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_topbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 顶栏行内对齐回归。
///
/// 起因：截图里传感器方块是 32×32 的正方形，而电压块 / 三个档位下拉 / 退出
/// 按钮固定 28 高 —— 同一行里格子高低不一，上下各多出 2px，边缘参差。
///
/// 官方没有这个问题：它的右侧本来就是「一排等高格子」——
/// `#sensor-status` 67px（`src/css/main.css:265-290`）、
/// `#profiles_wrapper_global` 64px（`:1890-1901`）、
/// `#quad-status_wrapper`（`:1991-2004` 电池块），三者几乎等高。
///
/// 我方压成单行后，格子高度必须由同一个值驱动（`_cellHeight`），
/// 这里把这个约束固化下来。
/// 用指定传感器健康状态替换顶栏 provider，验证官方的三态渲染。
class _StubTopBar extends InavTopBarProvider {
  final Map<int, int> states;

  _StubTopBar(this.states) : super(mspProvider: MspProvider());

  @override
  int sensorState(int healthIndex) => states[healthIndex] ?? 0;

  @override
  bool isSensorActive(int mask) => false;
}

/// 官方 index.html:165-168 的三态安全图标。
class _StatusStubTopBar extends InavTopBarProvider {
  final bool linkActive;

  _StatusStubTopBar({this.linkActive = false})
      : super(mspProvider: MspProvider());

  @override
  bool get isArmed => true;
  @override
  bool get isFailsafeActive => true;
  @override
  bool get isLinkActive => linkActive;
}


class _LowBatteryStubTopBar extends _StatusStubTopBar {
  _LowBatteryStubTopBar() : super(linkActive: true);

  @override
  bool get isBatteryLow => true;
  @override
  int get batteryPercent => 35;

  /// 必须有真实电压读数，否则顶栏走「无读数 → 不画电量条」分支
  /// （2026-12-05 起 0V 不再伪装成低压告警）。
  @override
  InavAnalog? get analog => const InavAnalog(
        batteryFullWhenPluggedIn: false,
        useCapacityThresholds: true,
        batteryState: 1,
        cellCount: 4,
        voltageV: 14.7,
        currentA: 0,
        powerW: 0,
        mAhDrawn: 0,
        mWhDrawn: 0,
        remainingCapacity: 0,
        batteryPercent: 35,
        rssi: 0,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpTopBar(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>(
            create: (ctx) => InavTopBarProvider(
                mspProvider: ctx.read<MspProvider>()),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: InavTopBar(onClose: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// 取「最近的一层 Container」尺寸 —— 我方的格子都是 Container 画的。
  Size cellSizeOf(WidgetTester tester, Finder icon) {
    final box = find.ancestor(of: icon, matching: find.byType(Container));
    expect(box, findsWidgets, reason: '找不到图标外的格子容器');
    return tester.getSize(box.first);
  }

  double centerYOf(WidgetTester tester, Finder icon) {
    final box = find.ancestor(of: icon, matching: find.byType(Container));
    return tester.getCenter(box.first).dy;
  }

  testWidgets('桌面 1280×800：四类格子等高且同一水平中心', (tester) async {
    await pumpTopBar(tester, const Size(1280, 800));
    expect(tester.takeException(), isNull);

    final sensor = cellSizeOf(tester, find.byIcon(Icons.sensors_outlined).first);
    final battery =
        cellSizeOf(tester, find.byIcon(Icons.battery_std_outlined).first);
    final dropdown = tester.getSize(find.byType(PopupMenuButton<int>).first);
    final exit =
        cellSizeOf(tester, find.byIcon(Icons.power_settings_new).first);

    // 官方三块几乎等高（67 / 64 / 电池块），我方必须严格等高。
    // 2026-12-05：格子高度 32→34，因为单行布局现在也要显示传感器文字标签
    //（图标 17 + 间距 1 + 文字 8.5 = 26.5，32 只剩 5px 余量会贴底）。
    expect(sensor.height, 34);
    expect(battery.height, sensor.height, reason: '电压块与传感器方块必须等高');
    expect(dropdown.height, sensor.height, reason: '档位下拉必须与传感器方块等高');
    expect(exit.height, sensor.height, reason: '退出按钮必须与传感器方块等高');

    final cy = [
      centerYOf(tester, find.byIcon(Icons.sensors_outlined).first),
      centerYOf(tester, find.byIcon(Icons.battery_std_outlined).first),
      tester.getCenter(find.byType(PopupMenuButton<int>).first).dy,
      centerYOf(tester, find.byIcon(Icons.power_settings_new).first),
    ];
    for (final y in cy) {
      expect((y - cy.first).abs() < 0.5, isTrue,
          reason: '同一行内垂直中心必须一致，实际 $cy');
    }
  });

  testWidgets('平板 800×1112：走三段式堆叠布局（状态卡+标识条+档位行）',
      (tester) async {
    await pumpTopBar(tester, const Size(800, 1112));
    expect(tester.takeException(), isNull);

    // 2026-12-06：窄屏改竞品移动端同款三段式 —— 状态卡（电池+三态灯 |
    // 8 传感器裸图标 | CPU/存储）+ 标识条 + 三个全宽档位下拉。
    expect(find.byKey(const Key('inav-info-model')), findsOneWidget,
        reason: '800 宽应为三段式（标识条有机型名）');
    final battery = tester.getSize(find.byKey(const Key('inav-battery-block')));
    expect(battery.height, lessThanOrEqualTo(22),
        reason: '三段式电池块是状态卡内的小格（总压+串数两行 ~20px）');
    // 8 个传感器标签齐全（裸图标下挂标签）
    expect(
      find.byWidgetPredicate((w) =>
          w is Text &&
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('inav-sensor-label-')),
      findsNWidgets(8),
    );
    // 档位行：三个全宽下拉（配置文件 / 电池配置 / 混控配置）。
    expect(find.byType(PopupMenuButton<int>), findsNWidgets(3));
    expect(find.byKey(const Key('inav-profile-compact')), findsNothing);
  });

  testWidgets('手机 390×844：三段式布局（状态卡+标识条+档位行），不溢出',
      (tester) async {
    await pumpTopBar(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);

    // 电压块是状态卡内的小格（总压 + 串数·单片 两行 ~20px）。
    final battery = tester.getSize(find.byKey(const Key('inav-battery-block')));
    expect(battery.height, lessThanOrEqualTo(22));

    // 传感器与电压块同在状态卡内（竞品移动端同款：同一圆角卡三栏），
    // 不再是「电压在主行、传感器在下一行」。
    final sensorY = centerYOf(tester, find.byIcon(Icons.sensors_outlined).first);
    final batteryY =
        tester.getCenter(find.byKey(const Key('inav-battery-block'))).dy;
    expect((sensorY - batteryY).abs(), lessThan(14),
        reason: '传感器应与电压块同在状态卡内（实际差 ${sensorY - batteryY}）');
    // 三段式下 390 也有机型名 / CPU / 存储（标识条 + 状态卡右栏）。
    expect(find.byKey(const Key('inav-info-model')), findsOneWidget);
    expect(find.byKey(const Key('inav-cpu-chip')), findsOneWidget);
    expect(find.byKey(const Key('inav-storage-chip')), findsOneWidget);

    // 档位行：三个全宽等分下拉（用户 2026-12-06 指定竞品移动端布局）。
    expect(find.byType(PopupMenuButton<int>), findsNWidgets(3));
    expect(find.byKey(const Key('inav-profile-compact')), findsNothing);
  });

  testWidgets('手机横屏（矮屏）仍压成单行 44，避免吃掉内容高度', (tester) async {
    await pumpTopBar(tester, const Size(844, 390));
    expect(tester.takeException(), isNull);
    final bar = tester.getSize(find.byType(InavTopBar));
    expect(bar.height, 44);
    // 矮屏不拆行。
    expect(find.byKey(const Key('inav-info-model')), findsNothing);
    // 2026-12-05：矮屏也用紧凑档位按钮 —— 三个并列下拉在矮屏宽度下
    // 挤到无法点击，且 600/700 宽实测会溢出 208px。
    expect(find.byKey(const Key('inav-profile-compact')), findsOneWidget);
  });

  testWidgets('手机窄屏：点第一个档位下拉弹出带标签的档位菜单', (tester) async {
    await pumpTopBar(tester, const Size(390, 844));
    await tester.tap(find.byType(PopupMenuButton<int>).first);
    await tester.pumpAndSettle();
    // 配置档共 3 档：菜单项「配置文件 1/2/3」（按钮上已显示「配置文件 1」，
    // 所以只断言菜单独有的 2/3）。
    expect(find.text('配置文件 2'), findsOneWidget);
    expect(find.text('配置文件 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('顶栏传感器位与官方 have_sensor() 一致（js/serial_backend.js:622-641）', () {
    expect(InavTopBarProvider.sensorGyro, 1 << 0);
    expect(InavTopBarProvider.sensorAcc, 1 << 0, reason: '官方 acc 与 gyro 共用 bit0');
    expect(InavTopBarProvider.sensorBaro, 1 << 1);
    expect(InavTopBarProvider.sensorMag, 1 << 2);
    expect(InavTopBarProvider.sensorGps, 1 << 3);
    expect(InavTopBarProvider.sensorSonar, 1 << 4);
    expect(InavTopBarProvider.sensorOpflow, 1 << 5);
    expect(InavTopBarProvider.sensorSpeed, 1 << 6);
  });

  testWidgets('官方 logo：桌面渲染螺旋桨+INAV 字样，手机只留螺旋桨', (tester) async {
    await pumpTopBar(tester, const Size(1280, 800));
    final svg = find.byType(SvgPicture);
    expect(svg, findsNWidgets(2), reason: '官方 #logo 由蓝色桨 + 白色 INAV 字形组成');

    await pumpTopBar(tester, const Size(390, 844));
    expect(find.byType(SvgPicture), findsOneWidget,
        reason: '窄屏沿用原来的 showText 规则，只留标记');
  });

  test('官方 logo 资源保留原色且不依赖 flutter_svg 不支持的 <style>', () {
    const mark = 'assets/inav/inav_logo_mark.svg';
    const word = 'assets/inav/inav_logo_word.svg';
    final markText = File(mark).readAsStringSync();
    final wordText = File(word).readAsStringSync();
    // 官方 images/light-wide-2.svg:6-7 的两个填色。
    expect(markText, contains('#37A8DB'));
    expect(markText, contains('#FFFFFF'));
    expect(wordText, contains('#FFFFFF'));
    for (final text in [markText, wordText]) {
      expect(text, isNot(contains('<style')),
          reason: 'flutter_svg 不处理 <style>/类选择器，必须内联 fill');
      expect(text, isNot(contains('class=')),
          reason: 'fill 必须内联，否则深底上渲染成黑色不可见');
    }
  });

  testWidgets('传感器故障（state=2）显示红色格子，正常仍为蓝色', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>(
            create: (_) => _StubTopBar({
              InavTopBarProvider.healthGyro: 1,
              InavTopBarProvider.healthMag: 2, // 官方：故障 → 红
            }),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: InavTopBar()),
        ),
      ),
    );

    // 磁力计格：边框/图标必须是官方 error 红（#d40000）。
    final magCell = find.ancestor(
        of: find.byIcon(Icons.explore_outlined),
        matching: find.byType(Container));
    expect(magCell, findsWidgets);
    final magBox = tester.widget<Container>(magCell.first).decoration
        as BoxDecoration;
    expect(magBox.border?.top.color, InavTopBarColors.sensorError);

    // 陀螺仪格：正常蓝，不能被故障态带偏。
    final gyroCell = find.ancestor(
        of: find.byIcon(Icons.sensors_outlined),
        matching: find.byType(Container));
    final gyroBox = tester.widget<Container>(gyroCell.first).decoration
        as BoxDecoration;
    expect(gyroBox.border?.top.color, InavTopBarColors.cellBorderActive);
  });

  testWidgets('官方三态安全图标：ARM 黄 / FAILSAFE 红 / LINK 灰', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>(
            create: (_) => _StatusStubTopBar(),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: InavTopBar()),
        ),
      ),
    );
    Color iconColor(String key) => tester.widget<Icon>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Icon),
          ),
        ).color!;
    expect(iconColor('inav-arm-icon'), InavTopBarColors.armedActive);
    expect(iconColor('inav-failsafe-icon'), InavTopBarColors.failsafeActive);
    expect(iconColor('inav-link-icon'), InavTopBarColors.sensorOff);
  });


  testWidgets('LINK 激活为官方蓝 #39A9DC，低压电量条为 #D42133', (tester) async {
    // 电量条只在宽单行（≥1280）出现：更窄的单行段宽度要让给 8 个传感器
    // 方块，电量条省略（2026-12-05 深夜按官方 9.1 实测宽度重排）。
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>(create: (_) => MspProvider()),
          ChangeNotifierProvider<InavTopBarProvider>(
            create: (_) => _LowBatteryStubTopBar(),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: InavTopBar()),
        ),
      ),
    );
    final link = tester.widget<Icon>(find.descendant(
        of: find.byKey(const Key('inav-link-icon')),
        matching: find.byType(Icon)));
    expect(link.color, InavTopBarColors.linkActive);

    final bar = tester.widget<Container>(find.byKey(const Key('inav-battery-bar')));
    expect((bar.decoration! as BoxDecoration).color, InavTopBarColors.batteryLow);
    expect(bar.constraints?.maxWidth, 30 * 0.35);
  });

  testWidgets('顶栏高度随断点变化：99 / 105（三段式）/ 48 / 56（单行）',
      (tester) async {
    const cases = <(double, double, double)>[
      // 手机 390：3 + 42（状态卡）+ 2 + 22（标识条）+ 2 + 24（档位行）+ 3 + 1。
      (390, 844, 99),
      // 平板 700（<810 仍三段式）：3 + 44 + 2 + 24 + 2 + 26 + 3 + 1 = 105。
      (700, 1112, 105),
      // 834：≥810 走单行 48（官方 9.1 同宽度也是单行）。
      (834, 1112, 48),
      // 桌面 1400：单行 56。
      (1400, 900, 56),
    ];
    for (final c in cases) {
      await pumpTopBar(tester, Size(c.$1, c.$2));
      final bar = tester.getSize(find.byType(InavTopBar));
      expect(bar.height, c.$3, reason: '${c.$1}×${c.$2} 下顶栏高度不对');
    }
  });

  testWidgets('折叠后压成 27 单行，再点恢复', (tester) async {
    await pumpTopBar(tester, const Size(390, 844));
    expect(tester.getSize(find.byType(InavTopBar)).height, 99);

    await tester.tap(find.byKey(const Key('inav-topbar-collapse')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(InavTopBar)).height, 27);
    expect(find.byIcon(Icons.sensors_outlined), findsNothing);

    await tester.tap(find.byKey(const Key('inav-topbar-collapse')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(InavTopBar)).height, 99);
  });
}
