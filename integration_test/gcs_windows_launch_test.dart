import 'package:agc_flutter/main.dart' show agcSharedApplicationEntry;
import 'package:agc_flutter/utils/release_log_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Windows 真实 UI：启动 GCS 主程序并等待首屏渲染。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('GCS 主程序启动并显示 Material 界面', (tester) async {
    await runWithReleaseLogPolicy(agcSharedApplicationEntry);
    await tester.pumpAndSettle(const Duration(seconds: 90));

    expect(find.byType(MaterialApp), findsWidgets);
    expect(find.byType(Scaffold), findsWidgets);
  });
}
