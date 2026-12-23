import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_failsafe_config.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/providers/inav/inav_topbar_provider.dart';
import 'package:agc_flutter/providers/inav/advanced_tuning_provider.dart';
import 'package:agc_flutter/providers/inav/adjustments_provider.dart';
import 'package:agc_flutter/providers/inav/blackbox_provider.dart';
import 'package:agc_flutter/providers/inav/calibration_provider.dart';
import 'package:agc_flutter/providers/inav/configuration_provider.dart';
import 'package:agc_flutter/providers/inav/failsafe_provider.dart';
import 'package:agc_flutter/providers/inav/gcs_logging_provider.dart';
import 'package:agc_flutter/providers/inav/gps_provider.dart';
import 'package:agc_flutter/providers/inav/led_strip_provider.dart';
import 'package:agc_flutter/providers/inav/magnetometer_provider.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav/modes_provider.dart';
import 'package:agc_flutter/providers/inav/osd_provider.dart';
import 'package:agc_flutter/providers/inav/pid_tuning_provider.dart';
import 'package:agc_flutter/providers/inav/ports_provider.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/inav/receiver_provider.dart';
import 'package:agc_flutter/providers/inav/search_provider.dart';
import 'package:agc_flutter/providers/inav/sensors_provider.dart';
import 'package:agc_flutter/providers/inav/setup_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/inav_settings_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/adjustments_page.dart';
import 'package:agc_flutter/screens/inav/pages/advanced_tuning_page.dart';
import 'package:agc_flutter/screens/inav/pages/blackbox_page.dart';
import 'package:agc_flutter/screens/inav/pages/calibration_page.dart';
import 'package:agc_flutter/screens/inav/pages/cli_page.dart';
import 'package:agc_flutter/screens/inav/pages/configuration_page.dart';
import 'package:agc_flutter/screens/inav/pages/failsafe_page.dart';
import 'package:agc_flutter/screens/inav/pages/gps_page.dart';
import 'package:agc_flutter/screens/inav/pages/javascript_programming_page.dart';
import 'package:agc_flutter/screens/inav/pages/led_page.dart';
import 'package:agc_flutter/screens/inav/pages/logging_page.dart';
import 'package:agc_flutter/screens/inav/pages/magnetometer_page.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:agc_flutter/screens/inav/pages/mixer_page.dart';
import 'package:agc_flutter/screens/inav/pages/modes_page.dart';
import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:agc_flutter/screens/inav/pages/outputs_page.dart';
import 'package:agc_flutter/screens/inav/pages/pid_page.dart';
import 'package:agc_flutter/screens/inav/pages/ports_page.dart';
import 'package:agc_flutter/screens/inav/pages/programming_page.dart';
import 'package:agc_flutter/screens/inav/pages/receiver_page.dart';
import 'package:agc_flutter/screens/inav/pages/search_page.dart';
import 'package:agc_flutter/screens/inav/pages/sensors_page.dart';
import 'package:agc_flutter/screens/inav/pages/setup_page.dart';
import 'package:agc_flutter/screens/inav_configurator_screen.dart';
import 'package:agc_flutter/services/inav/inav_local_options.dart';
import 'package:agc_flutter/services/inav/inav_page_activity.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 系统性 UI 溢出排查（sweep）：
/// 把当前菜单里全部 24 个 tab 页面，在 11 档宽度上逐个 pump，
/// 断言没有 Flutter 布局异常（RenderFlex overflow / unbounded constraints 等）。
///
/// 宽度列表刻意覆盖三档标准尺寸之外的「真实窗口内容宽」：
/// 1084（桌面扣侧栏）、768≈770（平板扣 64px 导航轨）、390（手机）。
/// 每档固定高度 800，隔离宽高两个变量，只验证横向溢出。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // 320/360 = 小屏手机；489/602 = 用户截图里两种真实窄窗；其余为断点边界。
  const widths = <int>[
    320, 360, 390, 420, 460, 489, 500, 560, 600, 602, 768, 834, 980, 1084, 1280,
  ];
  const height = 800.0;

  /// 24 个 tab 的页面构造，key 与 InavConfiguratorScreen.tabIds 一一对应。
  /// 页面所需 provider 统一由 [buildProviders] 注入（见下方），这里只返回页面本身。
  final Map<String, Widget Function()> pages = <String, Widget Function()>{
    'setup': () => const InavSetupPage(),
    'calibration': () => const InavCalibrationPage(),
    'mixer': () => const InavMixerPage(),
    'outputs': () => const InavOutputsPage(),
    'ports': () => const InavPortsPage(),
    'configuration': () => const InavConfigurationPage(),
    'failsafe': () => const InavFailsafePage(),
    'pid_tuning': () => const InavPidPage(),
    'advanced_tuning': () => const InavAdvancedTuningPage(),
    'programming': () => const InavProgrammingPage(),
    'javascript_programming': () => const InavJsProgrammingPage(),
    'receiver': () => const InavReceiverPage(),
    'auxiliary': () => const InavModesPage(),
    'adjustments': () => const InavAdjustmentsPage(),
    'gps': () => const InavGpsPage(),
    'magnetometer': () => const InavMagnetometerPage(),
    'mission_control': () => const InavMissionPage(),
    'osd': () => const InavOsdPage(),
    'led_strip': () => const InavLedPage(),
    'sensors': () => const InavSensorsPage(),
    'logging': () => const InavLoggingPage(),
    'onboard_logging': () => const InavBlackboxPage(),
    'search': () => const InavSearchPage(),
    'cli': () => const InavCliPage(manageTopBarPolling: false),
  };

  /// 统一注入所有 INAV provider；ChangeNotifierProvider(create:) 是惰性的，
  /// 页面只读自己需要的那个，多余的不会触发 load/poll。
  List<SingleChildWidget> buildProviders(MspProvider msp, InavPageActivity activity) {
    return <SingleChildWidget>[
      ChangeNotifierProvider<MspProvider>.value(value: msp),
      ChangeNotifierProvider(create: (_) => InavCapabilitiesProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavTopBarProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavSettingsProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavLocalOptions()..load()),
      ChangeNotifierProvider(create: (_) => InavSetupProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavCalibrationProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavPortsProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavReceiverProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavModesProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavAdjustmentsProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavFailsafeProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavPidTuningProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavAdvancedTuningProvider(mspProvider: msp)),
      ChangeNotifierProvider(
        create: (_) => InavConfigurationProvider(mspProvider: msp, activity: activity),
      ),
      ChangeNotifierProvider(create: (_) => InavOsdProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavLedStripProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavBlackboxProvider(mspProvider: msp)),
      ChangeNotifierProvider(create: (_) => InavMissionProvider(mspProvider: msp)),
      ChangeNotifierProvider(
        create: (_) => InavGpsProvider(mspProvider: msp, activity: activity),
      ),
      ChangeNotifierProvider(
        create: (_) => InavMagnetometerProvider(mspProvider: msp),
      ),
      ChangeNotifierProvider(create: (_) => InavSensorsProvider(mspProvider: msp)),
      ChangeNotifierProvider(
        create: (_) => GcsLoggingProvider(mspProvider: msp, activity: activity),
      ),
      ChangeNotifierProvider(
        create: (_) => InavProgrammingProvider(mspProvider: msp, activity: activity),
      ),
      ChangeNotifierProvider(create: (_) => InavSearchProvider()),
    ];
  }

  Future<void> pumpPage(WidgetTester tester, int width, Widget page) async {
    tester.view.physicalSize = Size(width.toDouble(), height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    final activity = InavPageActivity();
    addTearDown(activity.dispose);
    addTearDown(msp.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(msp, activity),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: page),
        ),
      ),
    );
    // 两帧 + 推进 300ms：覆盖 initState 的 postFrameCallback（load/偏好同步），
    // 并跑掉 CLI 页「进页 250ms 后发 '#'」的一次性定时器，避免遗留 timer 误报。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  test('页面清单与菜单 24 个 tab 一一对应', () {
    expect(pages.keys.toSet(), InavConfiguratorScreen.tabIds.toSet(),
        reason: 'sweep 必须覆盖菜单里全部 tab');
    expect(InavConfiguratorScreen.tabIds.length, 24);
  });

  for (final entry in pages.entries) {
    for (final width in widths) {
      testWidgets('${entry.key} @ ${width}px 无布局溢出', (tester) async {
        await pumpPage(tester, width, entry.value());
        expect(tester.takeException(), isNull,
            reason: '${entry.key} 在内容宽 ${width}px 下有布局异常（溢出/无界约束等）');
      });
    }
  }

  // ---------------------------------------------------------------------------
  // 定点回归：空态 sweep 覆盖不到「有数据才渲染」的结构性风险，这里用 debugSeed
  // 注入真实数据后复现，确保修复不被回退。
  // ---------------------------------------------------------------------------
  group('定点：有数据才渲染的结构性风险', () {
    Future<void> pumpBare(WidgetTester tester, int width, Widget child,
        {Locale locale = const Locale('zh')}) async {
      tester.view.physicalSize = Size(width.toDouble(), height);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('PID rates 轴卡：阈值下方 448~453px 不溢出', (tester) async {
      final msp = MspProvider();
      final pid = InavPidTuningProvider(mspProvider: msp)
        ..debugSeedPid(
          const InavPidData(banks: <InavPidRow>[]),
          rate: const InavRateProfile(
            stabilizedRollRateDps: 360,
            stabilizedPitchRateDps: 360,
            stabilizedYawRateDps: 180,
            stabilizedRollPitchExpoPercent: 70,
            stabilizedYawExpoPercent: 70,
            manualRollRate: 100,
            manualPitchRate: 100,
            manualYawRate: 100,
            manualRollPitchExpoPercent: 0,
            manualYawExpoPercent: 0,
            tpaRatePercent: 60,
            tpaBreakpoint: 1350,
            throttleMidPercent: 50,
            throttleExpoPercent: 0,
          ),
        );
      // 轴卡的实际内容宽 = 视口宽 - 页面/卡片 padding，故扫一个连续区间。
      for (final w in [448, 456, 464, 466, 468, 470, 472, 480, 500]) {
        tester.view.physicalSize = Size(w.toDouble(), height);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<MspProvider>.value(value: msp),
              ChangeNotifierProvider(create: (_) => InavCapabilitiesProvider(mspProvider: msp)),
              ChangeNotifierProvider<InavPidTuningProvider>.value(value: pid),
            ],
            child: const MaterialApp(
              locale: Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: InavPidPage()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        // 切到含图表的 Rates & Expo 子页。
        await tester.tap(find.text('Rates & Expo').first);
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 'PID rates 轴卡在视口 ${w}px 下溢出（阈值应≥内容最小宽）');
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    });

    testWidgets('InavWebSection 宽 trailing 在窄屏不溢出', (tester) async {
      await pumpBare(
        tester,
        390,
        InavWebSection(
          title: '标题会被省略',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 5; i++)
                const SizedBox(
                    width: 80, height: 20, child: Text('按钮')),
            ],
          ),
          child: const Text('内容'),
        ),
      );
      expect(tester.takeException(), isNull,
          reason: '标题条 trailing 只限高了，宽按钮组把标题行挤出屏幕');
    });

    testWidgets('Failsafe 单选行在 326px 英文长文案下不溢出', (tester) async {
      final msp = MspProvider();
      final fs = InavFailsafeProvider(mspProvider: msp)
        ..update(const InavFailsafeConfig(
          failsafeDelay: 4,
          failsafeOffDelay: 5,
          failsafeThrottle: 1000,
          failsafeKillSwitch: 0,
          failsafeThrottleLowDelay: 10,
          failsafeProcedure: 3,
          failsafeRecoveryDelay: 5,
          failsafeFwRollAngle: 0,
          failsafeFwPitchAngle: 0,
          failsafeFwYawRate: 0,
          failsafeStickMotionThreshold: 100,
          failsafeMinDistance: 0,
          failsafeMinDistanceProcedure: 0,
        ));
      for (final w in [326, 390, 460]) {
        tester.view.physicalSize = Size(w.toDouble(), height);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<MspProvider>.value(value: msp),
              ChangeNotifierProvider(create: (_) => InavCapabilitiesProvider(mspProvider: msp)),
              ChangeNotifierProvider<InavFailsafeProvider>.value(value: fs),
            ],
            child: const MaterialApp(
              locale: Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: InavFailsafePage()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull,
            reason: 'Failsafe 单选行在 ${w}px 下溢出');
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    });

    testWidgets('CLI 工具栏 9 个按钮在英文 768/770/834 下不溢出', (tester) async {
      for (final w in [768, 770, 834, 980]) {
        await pumpBare(
          tester,
          w,
          InavWebToolbar(
            leading: [
              for (final t in ['Blackbox (MSC)', 'Save Settings', 'Exit'])
                InavWebToolbarButton(label: t, onPressed: () {}),
            ],
            actions: [
              for (final t in [
                'Diff All',
                'Clear Screen',
                'Copy to Clipboard',
                'Load from File',
                'Save to File',
                'CLI Command Docs',
              ])
                InavWebToolbarButton(label: t, onPressed: () {}),
            ],
          ),
          locale: const Locale('en'),
        );
        expect(tester.takeException(), isNull,
            reason: 'CLI 工具栏 9 按钮在 ${w}px 下溢出（>=760 走了不可滚动 Row）');
      }
    });
  });
}
