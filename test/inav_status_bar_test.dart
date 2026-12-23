import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/inav_topbar_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_status_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 官方 `#status-bar` 一共 10 项（`index.html:419-448`），旧实现只有
/// 3 项且把 I2C 错误写成「数据错误」。这里逐项守住，窄屏也不许删项。
class _StubTopBar extends InavTopBarProvider {
  _StubTopBar() : super(mspProvider: MspProvider());

  @override
  int get packetErrorCount => 3;
  @override
  double get mspLoad => 1.5;
  @override
  int get mspRoundtripMs => 42;
  @override
  int get mspHardwareRoundtripMs => 23;
  @override
  int get mspProtocolVersion => 2;
  @override
  String get armingFlagsText => 'ARMED';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpBar(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<InavTopBarProvider>(
        create: (_) => _StubTopBar(),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavStatusBar()),
        ),
      ),
    );
  }

  const labels = <String>[
    '数据错误',
    'I2C 错误',
    '循环时间',
    'CPU 负载',
    'MSP version',
    'MSP load',
    'MSP round trip',
    'HW round trip',
    '解锁标志',
    'Version',
  ];

  for (final size in const <Size>[
    Size(390, 844),
    Size(834, 1112),
    Size(1280, 800),
  ]) {
    testWidgets('${size.width} 宽：官方底部状态栏 10 项齐全', (tester) async {
      await pumpBar(tester, size);
      expect(tester.takeException(), isNull);
      for (final label in labels) {
        expect(find.text(label), findsOneWidget, reason: '缺少 $label');
      }
      expect(find.text('3'), findsOneWidget, reason: '数据错误应取 packetError');
      expect(find.text('ARMED'), findsOneWidget);
    });
  }
}
