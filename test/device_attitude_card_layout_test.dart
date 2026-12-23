import 'dart:io';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/widgets/three_d/attitude_3d_view.dart';
import 'package:agc_flutter/widgets/device_attitude_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 设备详情页 3D 姿态主卡片的三端布局回归。
///
/// 断点一律按卡片自身 LayoutBuilder.maxWidth（内容宽度）判定，不能用
/// MediaQuery 全屏宽：页面会被嵌入设备中心窄栏，桌面宽窗口也可能只分到
/// 560px。未连接 / MSP 链路不挂载 WebView，避免占用原生视图进程。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCard(
    WidgetTester tester, {
    required Size screen,
    required double contentWidth,
    bool connected = false,
    bool connecting = false,
    bool isMsp = false,
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: contentWidth,
            child: DeviceAttitudeCard(
              connected: connected,
              connecting: connecting,
              isMsp: isMsp,
              sampleInterval: contentWidth < 600
                  ? kAttitudeSampleIntervalPhone
                  : kAttitudeSampleIntervalDesktop,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  /// 分栏 Row 的特征：Expanded(flex:3) + gap + Expanded(flex:2)。
  /// 数值区两列统计卡片也是「3 子节点 + 2 个 Expanded」，必须按 flex 区分。
  bool hasSplitRow(WidgetTester tester) => find
      .byWidgetPredicate((w) {
        if (w is! Row || w.children.length != 3) return false;
        final first = w.children.first;
        final last = w.children.last;
        return first is Expanded &&
            first.flex == 3 &&
            last is Expanded &&
            last.flex == 2;
      })
      .evaluate()
      .isNotEmpty;

  bool hasViewerHeight(WidgetTester tester, double height) => find
      .byWidgetPredicate((w) => w is SizedBox && w.height == height)
      .evaluate()
      .isNotEmpty;

  testWidgets('手机竖屏：上下结构、3D 区 200px、未连接不挂载 WebView',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(360, 800),
      contentWidth: 360,
    );

    expect(hasSplitRow(tester), isFalse, reason: '窄内容宽度不应左右分栏');
    expect(hasViewerHeight(tester, 200), isTrue);
    expect(find.byType(Attitude3DView), findsNothing);
    expect(find.textContaining('连接设备后显示实时姿态'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pad 竖屏：内容宽 800 走 3:2 分栏，3D 区 260px', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(800, 1280),
      contentWidth: 800,
    );

    expect(hasSplitRow(tester), isTrue);
    expect(hasViewerHeight(tester, 260), isTrue);
    expect(find.byType(Attitude3DView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面宽窗：内容宽 1200 加高到 290px', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 1200,
    );

    expect(hasSplitRow(tester), isTrue);
    expect(hasViewerHeight(tester, 290), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面宽窗口但详情窄栏 560px：按内容宽度回退上下结构',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 560,
    );

    expect(hasSplitRow(tester), isFalse,
        reason: '不能按 MediaQuery 全屏宽 1400 误判为分栏');
    expect(hasViewerHeight(tester, 200), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机横屏短屏：分栏但 3D 区降一档到 220px', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(800, 480),
      contentWidth: 800,
    );

    expect(hasSplitRow(tester), isTrue);
    expect(hasViewerHeight(tester, 220), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('INAV/MSP 链路：显示引导占位、不挂载 WebView、数值区照常',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(800, 1280),
      contentWidth: 800,
      connected: true,
      isMsp: true,
    );

    expect(find.byType(Attitude3DView), findsNothing);
    expect(find.textContaining('INAV/MSP 链路暂无实时姿态流'), findsOneWidget);
    expect(find.text('无姿态流'), findsOneWidget);
    // 没有姿态流就不能伪造数值：三轴 + 4 项状态一律占位。
    expect(find.text('--'), findsNWidgets(7));
    expect(find.text('0.0°'), findsNothing);
    expect(find.text('DISARMED'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('连接中：提示正在连接，不重复给出连接按钮', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(360, 800),
      contentWidth: 360,
      connecting: true,
    );

    expect(find.textContaining('正在连接设备'), findsOneWidget);
    expect(find.text('连接中'), findsOneWidget);
    expect(find.byType(Attitude3DView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('姿态方向与页面顺序回归', () {
    test('3D 渲染层仅俯仰取反，横滚/航向保持原符号，数值区仍用真实角度', () {
      // 真机逐轴目视校准：俯仰反、横滚不反；两轴不可统一取反。
      expect(kAttitudeSignRoll, 1.0);
      expect(kAttitudeSignPitch, -1.0);
      expect(kAttitudeSignYaw, 1.0);
      final src =
          File('lib/widgets/device_attitude_card.dart').readAsStringSync();
      expect(src.contains('value: s.pitchDeg,'), isTrue);
      expect(src.contains('value: s.rollDeg,'), isTrue);
      expect(src.contains('value: s.pitchDeg * kAttitudeSignPitch'), isFalse);
      expect(src.contains('value: s.rollDeg * kAttitudeSignRoll'), isFalse);
    });

    test('参数加载完成后顶部进度条及间距均不占位', () {
      final src =
          File('lib/screens/device_detail_screen.dart').readAsStringSync();
      final call = src.indexOf('_CompactParamSyncBar(');
      expect(call, greaterThan(-1));
      final around = src.substring(call - 60, call + 220);
      expect(around.contains('bottomGap: pad'), isTrue);
      expect(around.contains('SizedBox(height: pad)'), isFalse,
          reason: '间距必须由参数条自身负责，加载完成时不留空白');
      final ready = src.indexOf('} else if (!paramsLoading && hasParams) {');
      final shrink =
          src.indexOf('if (bar == null) return const SizedBox.shrink();');
      expect(ready, greaterThan(-1));
      expect(shrink, greaterThan(ready), reason: '加载完成分支必须零占位');

      final barClass = src.indexOf('class _MavlinkParamSyncBar');
      final barReady = src.indexOf(
          'final ready = !loading && paramCount > 0;', barClass);
      final shell =
          src.indexOf('decoration: AgcSurface.sectionCard', barClass);
      expect(barReady, greaterThan(barClass));
      expect(shell, greaterThan(barReady),
          reason: '卡片外壳必须在 ready 判断之后构建，否则留空白边框');
    });

    test('设备详情页：遥测 / 飞控设置入口排在实时姿态卡之前', () {
      final src =
          File('lib/screens/device_detail_screen.dart').readAsStringSync();
      final tiles = src.indexOf('_CompactMissionTile(');
      final card = src.indexOf('DeviceAttitudeCard(');
      expect(tiles, greaterThan(-1));
      expect(card, greaterThan(-1));
      expect(tiles, lessThan(card), reason: '两个入口卡必须在姿态卡上方');
    });
  });

  group('3D 机型模型映射与窗口重载保护', () {
    test('固定翼 / 多旋翼至少两类，未知机型不猜、回落 fallback', () {
      const m = DeviceAttitudeCard.modelNameForMavType;
      expect(m(1), 'twin_plane');
      for (final t in const [19, 20, 21, 22, 23, 24]) {
        expect(m(t), 'twin_plane', reason: 'VTOL 固定翼平台 mavType=$t');
      }
      for (final t in const [2, 3, 4, 14, 29, 35, 43]) {
        expect(m(t), 'quad_x', reason: '多旋翼 mavType=$t');
      }
      expect(m(13), 'hex_x');
      expect(m(15), 'tricopter');
      expect(m(0), 'fallback');
      expect(m(10), 'fallback');
      expect(m(999), 'fallback');
    });

    test('3D URL 携带机型参数，WebView 重载后仍加载同一模型', () {
      final base = Uri.parse('http://127.0.0.1:8123/');
      final url = Attitude3DView.setup3dUrl(base, 'twin_plane');
      expect(url.path, '/assets/inav/setup_3d/index.html');
      expect(url.queryParameters['model'], 'twin_plane');
      expect(Attitude3DView.setup3dUrl(base, '').queryParameters['model'],
          'fallback');
      final encoded = Attitude3DView.setup3dUrl(base, 'quad x');
      expect(Uri.parse(encoded.toString()).queryParameters['model'], 'quad x');
    });

    test('index.html 具备重载保护：query 初始模型 + 请求代次', () {
      final html = File('assets/inav/setup_3d/index.html').readAsStringSync();
      expect(html.contains('URLSearchParams(window.location.search)'), isTrue);
      expect(html.contains('let modelRequestSeq = 0'), isTrue);
      expect(html.contains('seq !== modelRequestSeq'), isTrue);
      expect(html.contains('modelLoadInFlight'), isTrue);
      // 无 query 时仍默认 fallback，INAV 配置器页行为不变。
      expect(html.contains('var initialModel = "fallback"'), isTrue);
    });

    testWidgets('连续拖拽窗口宽度：分栏 ↔ 上下结构反复切换无溢出',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Widget card(double width) => MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: width,
                  child: const DeviceAttitudeCard(
                    connected: false,
                    connecting: false,
                    isMsp: false,
                  ),
                ),
              ),
            ),
          );

      for (final w in const [1000.0, 560.0, 360.0, 800.0, 1000.0]) {
        await tester.pumpWidget(card(w));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '内容宽 $w');
      }
      expect(hasSplitRow(tester), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
