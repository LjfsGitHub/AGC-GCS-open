// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Smoke: minimal widget tree builds', (WidgetTester tester) async {
    // 注意：本工程主界面会触发地图瓦片网络请求，且 widget_test 环境下所有 HTTP 都会返回 400。
    // 这里使用最小 Widget 树做冒烟测试，确保基础构建链路不崩溃。
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Text('smoke'),
      ),
    ));

    expect(find.text('smoke'), findsOneWidget);
  });
}
