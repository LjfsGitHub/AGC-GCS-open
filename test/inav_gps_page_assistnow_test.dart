import 'dart:io';

import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/providers/inav/gps_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/gps_page.dart';
import 'package:agc_flutter/services/inav/ublox_assistnow_service.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// GPS 页 AssistNow / 自动识别 / ADSB 节流的对齐回归。
///
/// 官方依据（只读镜像 v9.1.2）：
/// - `js/ublox/UBLOX.js:17-33, 192-227`：AssistNow Online/Offline 下载 URL；
/// - `tabs/gps.js:683-697`：按钮判空与下发；
/// - `tabs/gps.html:44, 58-62` + `tabs/gps.js:280-313, 337-357`：自动识别与横幅；
/// - `tabs/gps.js:625`：ADSB 200ms 轮询。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AssistNow 官方链接', () {
    test('Online/Offline URL 与 UBLOX.js 逐字一致', () {
      const token = 'MY-TOKEN';
      expect(
        InavAssistNowUrls.online(token),
        'https://online-live1.services.u-blox.com/GetOnlineData.ashx'
        '?token=MY-TOKEN'
        ';gnss=gps,gal,bds,glo,qzss'
        ';datatype=eph,alm,aux,pos'
        ';format=mga',
      );
      expect(
        InavAssistNowUrls.offline(token),
        'https://offline-live1.services.u-blox.com/GetOfflineData.ashx'
        '?token=MY-TOKEN'
        ';gnss=gps,gal,bds,glo'
        ';format=mga'
        ';period=5'
        ';resolution=1'
        ';alm=gps,gal,bds,glo',
      );
    });
  });

  group('ADSB 节流与自动识别', () {
    test('ADSB 节流为 200ms（对齐 gps.js:625）', () {
      expect(InavGpsProvider.adsbPollInterval,
          const Duration(milliseconds: 200));
    });

    test('hwVersion 经 provider 映射为预设 id 与名称', () {
      final p = InavGpsProvider(mspProvider: MspProvider());
      p.debugSeedStats(const InavGpsStatistics(
        messageDt: 200,
        errors: 0,
        timeouts: 0,
        packetCount: 10,
        hdop: 100,
        eph: 1,
        epv: 2,
        hwVersion: 0x48,
      ));
      expect(p.gpsHwVersion, 0x48);
      expect(p.detectedGpsPresetId, 'm8');
      expect(p.detectedGpsPresetName, 'u-blox M8');
      p.debugSeedStats(null);
      expect(p.detectedGpsPresetId, isNull);
    });
  });

  Future<void> pumpAssistBar(WidgetTester tester, Size size, String token,
      void Function(bool, String) onPressed) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      home: Scaffold(
        body: InavAssistNowBar(
          token: token,
          onPressed: onPressed,
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('两按钮三端宽度不溢出，点击回传 token', (tester) async {
    for (final size in [
      const Size(390, 844),
      const Size(834, 1112),
      const Size(1280, 900),
    ]) {
      final calls = <bool>[];
      await pumpAssistBar(tester, size, 'TOKEN', (online, token) {
        calls.add(online);
        expect(token, 'TOKEN');
      });
      expect(find.text('加载 AssistNow Online'), findsOneWidget);
      expect(find.text('加载 AssistNow Offline'), findsOneWidget);
      await tester.tap(find.text('加载 AssistNow Online'));
      await tester.pump();
      expect(calls, [true]);
      expect(tester.takeException(), isNull, reason: '$size 出现溢出/异常');
    }
  });

  testWidgets('token 为空时点击给出明确错误提示', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showInavAssistNowDialog(
              context,
              online: false,
              token: '',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Assistnow Token not set!'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('有 token 时不伪造成功，展示官方链接与限制说明', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showInavAssistNowDialog(
              context,
              online: true,
              token: 'MY-TOKEN',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    // 2026-11-20：文案改成「有 token 就真下发」，旧的「未实现/不会伪造成功」
    // 与 `_onAssistNow` 里的 InavUbloxAssistNowService 实际行为矛盾。
    expect(find.textContaining('没有自动下载并注入'), findsOneWidget);
    expect(find.textContaining('GetOnlineData.ashx'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('自动识别横幅三端不溢出，点击触发一键应用', (tester) async {
    for (final size in [
      const Size(390, 844),
      const Size(834, 1112),
      const Size(1280, 900),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var applied = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        home: Scaffold(
          body: InavGpsAutoDetectBanner(
            presetName: 'u-blox M8',
            onApply: () => applied++,
          ),
        ),
      ));
      expect(find.textContaining('u-blox M8'), findsOneWidget);
      expect(find.text('[使用最优设置]'), findsOneWidget);
      await tester.tap(find.text('[使用最优设置]'));
      await tester.pump();
      expect(applied, 1);
      expect(tester.takeException(), isNull, reason: '$size 出现溢出/异常');
    }
  });
  group('UBX-MGA 透传（UBLOX.js:62-141 / gps.js:641-668）', () {
    test('按 UBX 帧边界拆分，不把噪声字节算进去', () {
      // 帧1: B5 62 13 20 04 00 + 4 payload + 2 crc = 14 字节
      final f1 = Uint8List.fromList([
        0xB5, 0x62, 0x13, 0x20, 0x04, 0x00,
        1, 2, 3, 4, 0xAA, 0xBB,
      ]);
      final f2 = Uint8List.fromList([
        0xB5, 0x62, 0x0D, 0x30, 0x02, 0x00, 9, 8, 0xCC, 0xDD,
      ]);
      final bytes = Uint8List.fromList([0x00, 0x11, ...f1, 0x77, ...f2]);
      final frames = InavUbloxAssistNowService.splitUbxFrames(bytes);
      expect(frames.length, 2);
      expect(frames[0].length, 12);
      expect(frames[1], f2);
    });

    test('MGA-ANO 只下发日期匹配的帧，其余帧全下发', () {
      final now = DateTime.utc(2026, 11, 20);
      // UBX-MGA-ANO：payload[4]=year-2000、[5]=month、[6]=day+1
      final matching = Uint8List(13)
        ..[0] = 0xB5
        ..[1] = 0x62
        ..[2] = 0x13
        ..[3] = 0x20
        ..[10] = 26
        ..[11] = 11
        ..[12] = 21;
      final stale = Uint8List.fromList(matching)..[12] = 20;
      final other = Uint8List.fromList([0xB5, 0x62, 0x0D, 0x30, 0, 0]);
      expect(InavUbloxAssistNowService.isRelevant(matching, now), isTrue);
      expect(InavUbloxAssistNowService.isRelevant(stale, now), isFalse);
      expect(InavUbloxAssistNowService.isRelevant(other, now), isTrue);
    });

    test('URL 与官方 UBLOX.js 的 gnss / datatype / format 参数一致', () {
      final url = InavUbloxAssistNowService.urlFor(true, 'TOKEN').toString();
      expect(url, contains('gnss=gps,gal,bds,glo,qzss'));
      expect(url, contains('datatype=eph,alm,aux,pos'));
      expect(url, contains('format=mga'));
    });
  });

  test('GPS 页底图改用统一的地图源（不再直连 OSM）', () {
    final src = File('lib/screens/inav/pages/gps_page.dart').readAsStringSync();
    expect(src, isNot(contains("urlTemplate: 'https://tile.openstreetmap.org")));
    expect(src, contains('buildStandardMapTileLayers'));
  });

}
