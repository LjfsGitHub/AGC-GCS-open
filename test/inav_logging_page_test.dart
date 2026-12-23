import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/gcs_logging_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/logging_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 日志页（对齐官方 `tabs/logging.html` / `tabs/logging.js`）的回归测试。
///
/// 官方要点：
/// - 8 个数据集，`<input type="checkbox">` **没有 checked**（初始全不勾）；
/// - `select.speed` 11 档、默认 100ms、记录期间 disabled；
/// - 表头/数据行按 `print_head` / `crunch_data` 的列序生成；
/// - 点开始时要依次过「已连接 / 勾了数据集 / 选了文件」三道检查，
///   失败走 `loggingErrorNotConnected` / `OneProperty` / `LogFile` 三句原文。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('数据集与速率（logging.html:9-67）', () {
    test('8 个数据集按官方顺序排列', () {
      expect(GcsLoggingProvider.propertyNames, [
        'MSP_RAW_IMU',
        'MSP_ATTITUDE',
        'MSP_ALTITUDE',
        'MSP_RAW_GPS',
        'MSP_ANALOG',
        'MSP_RC',
        'MSP_MOTOR',
        'MSP_DEBUG',
      ]);
    });

    test('每个数据集都有列数说明，且与官方 dd 原文一致', () {
      for (final n in GcsLoggingProvider.propertyNames) {
        expect(GcsLoggingProvider.propertyColumnHints[n], isNotNull,
            reason: '$n 缺少说明');
      }
      expect(GcsLoggingProvider.propertyColumnHints['MSP_RAW_IMU'],
          '9 columns (accel[x, y, z], gyro[x, y, z], mag[x, y, z])');
      expect(GcsLoggingProvider.propertyColumnHints['MSP_ALTITUDE'],
          'one column');
    });

    test('速率 11 档 10~5000ms，默认 100ms', () {
      expect(GcsLoggingProvider.speedOptionsMs,
          [10, 20, 30, 40, 50, 100, 250, 500, 1000, 2000, 5000]);
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      expect(p.speedMs, 100);
    });

    test('默认一个数据集都不勾（官方 checkbox 无 checked）', () {
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      expect(p.selected, isEmpty);
      p.toggleSelected('MSP_RC');
      expect(p.selected, {'MSP_RC'});
      p.toggleSelected('MSP_RC');
      expect(p.selected, isEmpty);
    });
  });

  group('表头列序（logging.js:103-165 print_head）', () {
    GcsLoggingProvider build(List<String> picked) {
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      for (final n in picked) {
        p.toggleSelected(n);
      }
      return p;
    }

    test('单数据集：RAW_IMU 是 9 列，顺序 gyro→accel→mag', () {
      final p = build(['MSP_RAW_IMU']);
      addTearDown(p.dispose);
      expect(p.buildHeader(), [
        'timestamp',
        'gyroscopeX',
        'gyroscopeY',
        'gyroscopeZ',
        'accelerometerX',
        'accelerometerY',
        'accelerometerZ',
        'magnetometerX',
        'magnetometerY',
        'magnetometerZ',
      ]);
    });

    test('GPS 7 列与官方列名一致', () {
      final p = build(['MSP_RAW_GPS']);
      addTearDown(p.dispose);
      expect(p.buildHeader(), [
        'timestamp',
        'gpsFix',
        'gpsNumSat',
        'gpsLat',
        'gpsLon',
        'gpsAlt',
        'gpsSpeed',
        'gpsGroundCourse',
      ]);
    });

    test('多数据集按官方声明顺序拼接，不按勾选顺序', () {
      final p = build(['MSP_DEBUG', 'MSP_ALTITUDE']);
      addTearDown(p.dispose);
      final head = p.buildHeader();
      expect(head[1], 'altitude');
      expect(head[2], 'Debug0');
    });

    test('RC/MOTOR/DEBUG 未探测时按 8 列兜底', () {
      final p = build(['MSP_RC', 'MSP_MOTOR', 'MSP_DEBUG']);
      addTearDown(p.dispose);
      final head = p.buildHeader();
      // 1 timestamp + 8 RC + 8 Motor + 8 Debug
      expect(head.length, 25);
      expect(head[1], 'RC0');
      expect(head[9], 'Motor0');
      expect(head[17], 'Debug0');
    });
  });

  group('开始记录的三道检查（logging.js:77-90）', () {
    test('未连接 → notConnected', () {
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.startRecording();
      expect(p.lastError, InavLoggingError.notConnected);
      expect(p.isRecording, isFalse);
    });

    test('连接判定在数据集之前（与官方 if 顺序一致）', () {
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      // 既没勾数据集也没连接，官方先报「请先连接」。
      p.startRecording();
      expect(p.lastError, InavLoggingError.notConnected);
    });

    test('改文件路径会清掉上一次的错误提示', () {
      final p = GcsLoggingProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.startRecording();
      expect(p.lastError, isNotNull);
      p.setLogFilePath('/tmp/x.txt');
      expect(p.lastError, isNull);
      expect(p.hasLogFile, isTrue);
    });
  });

  group('页面（logging.html）', () {
    Future<GcsLoggingProvider> pumpPage(
        WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final logging = GcsLoggingProvider(mspProvider: msp);
      addTearDown(logging.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavCapabilitiesProvider>.value(
                value: InavCapabilitiesProvider(mspProvider: msp)),
            ChangeNotifierProvider<GcsLoggingProvider>.value(value: logging),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavLoggingPage()),
          ),
        ),
      );
      await tester.pump();
      return logging;
    }

    testWidgets('三端都能渲染 8 个数据集与底部工具栏', (tester) async {
      for (final size in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1280, 800),
      ]) {
        await pumpPage(tester, size);
        for (final n in GcsLoggingProvider.propertyNames) {
          expect(find.text(n), findsOneWidget, reason: '$size 缺少 $n');
        }
        expect(find.byType(Checkbox), findsNWidgets(8));
        expect(find.text('开始记录'), findsOneWidget);
        expect(find.text('选择记录文件'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('初始 8 个复选框全部未勾选', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      final boxes = tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .map((c) => c.value)
          .toList();
      expect(boxes.length, 8);
      expect(boxes.every((v) => v == false), isTrue);
    });

    testWidgets('采样/大小初始为 0 与 0 Bytes', (tester) async {
      await pumpPage(tester, const Size(1280, 800));
      expect(find.text('采样已保存'), findsOneWidget);
      expect(find.text('记录大小：'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0 Bytes'), findsOneWidget);
      // select.speed 的 `<option value="100" selected>`。
      expect(find.text('100 ms'), findsOneWidget);
      // dd 列的列数说明（官方原文）。
      expect(
          find.text(
              '9 columns (accel[x, y, z], gyro[x, y, z], mag[x, y, z])'),
          findsOneWidget);
    });

    testWidgets('未连接点开始：提示「请先连接」且不进入记录态', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.text('开始记录'));
      await tester.pump();
      expect(p.isRecording, isFalse);
      expect(p.lastError, InavLoggingError.notConnected);
      // `loggingErrorNotConnected` 里「连接」两字是 <strong>，会被拆成独立 span。
      expect(find.textContaining('请先', findRichText: true), findsWidgets);
    });

    testWidgets('勾上数据集后按钮文案仍为「开始记录」（未记录时不翻转）', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(p.selected, {'MSP_RAW_IMU'});
      expect(find.text('开始记录'), findsOneWidget);
      expect(find.text('停止记录'), findsNothing);
    });
  });
}
