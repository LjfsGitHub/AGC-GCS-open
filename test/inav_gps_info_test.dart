import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_gps_info_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// GPS 页「GPS 状态 / GPS 统计」两张表的逐控件对账回归（矩阵第 6 行）。
///
/// 官方依据（只读镜像）：
/// - `tabs/gps.html:107-136`：`table.cf_table` 行序 Fix / Alt / Lat / Lon / Speed /
///   Sats / DistToHome（标签 td 宽 85px）；
/// - `tabs/gps.html:143-174`：统计行序 HDOP / EPH / EPV / rate / messages / errors / timeouts；
/// - `tabs/gps.js:476-499`：`update_gps_ui()` 的数值格式；
/// - `src/css/main.css:1848-1864`：`.fix3d` `#56ac1d` / `.fix2d` `#bcbf10`；
/// - `inav/src/main/fc/fc_msp.c:1056` + `osd.c:2109`：`MSP_COMP_GPS` 的
///   `distanceToHome` 单位是**米**（固件换厘米要 `* 100`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrap(Widget child, {Size size = const Size(390, 844)}) {
    return MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: size.height,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        ),
      ),
    );
  }

  InavRawGps gps({
    int fixType = 2,
    int numSat = 9,
    int latE7 = 390074000,
    int lonE7 = 1163974000,
    int altCm = 4567,
    int speedCmS = 1234,
  }) =>
      InavRawGps(
        fixType: fixType,
        numSat: numSat,
        latE7: latE7,
        lonE7: lonE7,
        altCm: altCm,
        speedCmS: speedCmS,
      );

  group('GPS 状态表格式（gps.js:481-486）', () {
    testWidgets('纬度经度 4 位小数 + deg、速度 cm/s、高度 m', (tester) async {
      await tester.pumpWidget(wrap(InavGpsInfoBlock(gps: gps())));
      await tester.pump();

      expect(find.text('39.0074 deg'), findsOneWidget);
      expect(find.text('116.3974 deg'), findsOneWidget);
      // 协议原值直出：速度 1234 cm/s（不折成 12.34 m/s）
      expect(find.text('1234 cm/s'), findsOneWidget);
      // 高度沿用米（官方把 cm 当 m 印，见 D-26）
      expect(find.text('45.7 m'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('离家距离按协议原值（米）显示，不除以 100', (tester) async {
      await tester.pumpWidget(wrap(InavGpsInfoBlock(
        gps: gps(),
        compGps: const InavCompGps(
            distanceToHomeM: 1500, directionToHomeCdeg: 9000, update: 1),
      )));
      await tester.pump();

      // 1500 m 必须原样显示：曾经按「厘米」解释会显示成 15.0 m（100 倍误差）
      expect(find.text('1500 m'), findsOneWidget);
      expect(find.text('15.0 m'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('COMP_GPS 距离字段语义是米（fc_msp.c:1056 / osd.c:2109）', () {
      const c = InavCompGps(
          distanceToHomeM: 320, directionToHomeCdeg: 18000, update: 0);
      expect(c.distanceToHomeM, 320);
      expect(c.directionToHomeCdeg, 18000);
    });

    testWidgets('行序与官方 DOM 一致：定位类型 → 高度 → 纬度 → 经度 → 速度 → 卫星数',
        (tester) async {
      await tester.pumpWidget(wrap(InavGpsInfoBlock(
        gps: gps(),
        compGps: const InavCompGps(
            distanceToHomeM: 88, directionToHomeCdeg: 0, update: 1),
      )));
      await tester.pump();

      final labels = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();
      int at(String s) => labels.indexOf(s);
      expect(at('定位类型'), lessThan(at('海拔')));
      expect(at('海拔'), lessThan(at('纬度')));
      expect(at('纬度'), lessThan(at('经度')));
      expect(at('经度'), lessThan(at('速度')));
      expect(at('速度'), lessThan(at('卫星数')));
      expect(at('卫星数'), lessThan(at('距返航点')));
    });

    testWidgets('无定位时经纬度/高度/速度显示 -', (tester) async {
      await tester.pumpWidget(wrap(InavGpsInfoBlock(gps: gps(fixType: 0))));
      await tester.pump();
      expect(find.text('-'), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });
  });

  group('定位类型徽标（main.css:1848-1864）', () {
    Color badgeColor(WidgetTester tester, String text) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    testWidgets('3D 用 #56ac1d，2D 用 #bcbf10，None 是纯文本', (tester) async {
      await tester.pumpWidget(wrap(const InavGpsFixBadge(fixType: 2)));
      await tester.pump();
      expect(find.text('3D'), findsOneWidget);
      expect(badgeColor(tester, '3D'), const Color(0xFF56AC1D));

      await tester.pumpWidget(wrap(const InavGpsFixBadge(fixType: 1)));
      await tester.pump();
      expect(find.text('2D'), findsOneWidget);
      expect(badgeColor(tester, '2D'), const Color(0xFFBCBF10));

      await tester.pumpWidget(wrap(const InavGpsFixBadge(fixType: 0)));
      await tester.pump();
      expect(find.text('无定位'), findsOneWidget);
      expect(find.byType(Container), findsNothing);
    });
  });

  group('GPS 统计表（gps.html:143-174 / gps.js:493-499）', () {
    const stats = InavGpsStatistics(
      messageDt: 100,
      errors: 3,
      timeouts: 1,
      packetCount: 4321,
      hdop: 120,
      eph: 250,
      epv: 400,
    );

    testWidgets('标签走官方文案，hdop/eph/epv 除以 100 后两位小数', (tester) async {
      await tester.pumpWidget(wrap(const InavGpsStatsBlock(stats: stats)));
      await tester.pump();

      expect(find.text('更新时间'), findsOneWidget);
      expect(find.text('所有信息'), findsOneWidget);
      expect(find.text('错误'), findsOneWidget);
      expect(find.text('超时'), findsOneWidget);

      expect(find.text('1.20'), findsOneWidget);
      expect(find.text('2.50 m'), findsOneWidget);
      expect(find.text('4.00 m'), findsOneWidget);
      expect(find.text('10.0 Hz'), findsOneWidget);
      expect(find.text('4321'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('三端布局', () {
    for (final size in const [
      Size(390, 844),
      Size(834, 1112),
      Size(1280, 800)
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()} 两张表都不溢出',
          (tester) async {
        await tester.pumpWidget(wrap(
          Column(children: [
            InavGpsInfoBlock(
              gps: gps(),
              compGps: const InavCompGps(
                  distanceToHomeM: 123456, directionToHomeCdeg: 0, update: 1),
            ),
            const SizedBox(height: 8),
            const InavGpsStatsBlock(
              stats: InavGpsStatistics(
                messageDt: 100,
                errors: 0,
                timeouts: 0,
                packetCount: 0,
                hdop: 99,
                eph: 99,
                epv: 99,
              ),
            ),
          ]),
          size: size,
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
