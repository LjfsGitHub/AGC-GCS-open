import 'dart:async';

import 'package:agc_flutter/services/video/wfb_link_stats_service.dart';
import 'package:agc_flutter/widgets/wfb_link_stats_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Stream<WfbLinkStats> stream) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 320,
          child: WfbLinkStatsCard(statsStream: stream),
        ),
      ),
    ),
  );
}

WfbLinkStats _stats({int decOk = 98, int fec = 2, int lost = 0, int decErr = 0}) {
  return WfbLinkStats(
    packetsAll: decOk + fec + lost + decErr,
    decErr: decErr,
    decOk: decOk,
    fecRecovered: fec,
    lost: lost,
    bad: 0,
    overrideCount: 0,
    outgoing: 0,
    intervalMs: 500,
    running: true,
    sampledAt: DateTime.now(),
  );
}

void main() {
  testWidgets('有样本时显示良好与三项指标', (tester) async {
    final controller = StreamController<WfbLinkStats>.broadcast();
    await tester.pumpWidget(_host(controller.stream));

    controller.add(_stats());
    await tester.pump();
    await tester.pump();

    expect(find.text('链路体检'), findsOneWidget);
    expect(find.text('良好'), findsOneWidget);
    expect(find.text('丢包率'), findsOneWidget);
    expect(find.text('FEC 修复'), findsOneWidget);
    expect(find.text('收包速率'), findsOneWidget);
    // 丢包 0 -> 0.0%
    expect(find.text('0.0%'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });

  testWidgets('没有样本时降级为无数据提示', (tester) async {
    final controller = StreamController<WfbLinkStats>.broadcast();
    await tester.pumpWidget(_host(controller.stream));
    await tester.pump();

    expect(find.text('无数据'), findsOneWidget);
    expect(
      find.textContaining('暂无统计'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });

  testWidgets('通道报错时提示平台不支持', (tester) async {
    final controller = StreamController<WfbLinkStats>.broadcast();
    await tester.pumpWidget(_host(controller.stream));

    controller.addError(Exception('MissingPluginException'));
    await tester.pump();
    await tester.pump();

    expect(find.text('无数据'), findsOneWidget);
    expect(find.textContaining('仅 Android'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });

  testWidgets('丢包偏高时给出可操作提示', (tester) async {
    final controller = StreamController<WfbLinkStats>.broadcast();
    await tester.pumpWidget(_host(controller.stream));

    controller.add(_stats(decOk: 80, fec: 0, lost: 20));
    await tester.pump();
    await tester.pump();

    expect(find.text('较差'), findsOneWidget);
    expect(find.textContaining('信道/频宽'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });
}
