import 'package:agc_flutter/config/app_theme.dart';
import 'package:agc_flutter/widgets/agc/agc_form_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 回归：`AgcDropdownTile` 的 DropdownButton 曾按最长的选项撑开，
/// 遇到 `COM21 (AET-U7)` 这类长设备名时会把左侧标题挤成 0 宽
/// （"端口"只剩一个"端"加豆腐块），并产生 `RIGHT OVERFLOWED BY 19 PIXELS`。
void main() {
  testWidgets('长设备名在 320dp 窄屏不溢出，标题完整', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Scaffold(
          body: AgcDropdownTile<String>(
            title: '端口',
            value: 'com21',
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(
                value: 'com21',
                child: Text('COM21 (AET-U7) · 1514:2000'),
              ),
              DropdownMenuItem(
                value: 'com7',
                child: Text('COM7 (AET-H743)'),
              ),
            ],
            onChanged: (_) {},
            icon: Icons.usb,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('端口'), findsOneWidget);
  });
}
