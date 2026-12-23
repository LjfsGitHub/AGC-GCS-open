import 'package:agc_flutter/constants/param_import_policy.dart';
import 'package:agc_flutter/widgets/param_import_filter_preview_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('矮窗口下确认导入弹窗整体滚动、不溢出', (tester) async {
    // 窄高窗口：复现「机型不一致提示 + 8 类接线改写 + 4 类跳过」超出一屏的场景
    tester.view.physicalSize = const Size(1280, 620);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final highCats = [
      'EKF 传感器源',
      '舵机功能分配',
      '串口功能分配',
      '硬件开关',
      'GPS 硬件配置',
      '遥控通道映射',
      'CAN 总线配置',
      '机型参数',
    ];
    final skipCats = [
      '电池阈值',
      '飞行统计',
      '空速计校准',
      'USB 控制台端口',
    ];
    final result = ParamImportFilterResult(
      accepted: {for (var i = 0; i < 1154; i++) 'PARAM_$i': i.toDouble()},
      skipped: [
        for (var i = 0; i < 260; i++)
          SkippedParam(
            name: 'SKIP_$i',
            value: i.toDouble(),
            category: skipCats[i % skipCats.length],
            reason: '测试',
          ),
      ],
      highRisk: [
        for (var i = 0; i < 60; i++)
          HighRiskParam(
            name: 'RISK_$i',
            value: i.toDouble(),
            category: highCats[i % highCats.length],
          ),
      ],
      frameMismatch: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ParamImportFilterPreviewDialog(
                    result: result,
                    sourceTotal: 1414,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: '弹窗不应出现 RenderFlex 溢出');
    expect(find.textContaining(RegExp('确认导入参数|Confirm parameter import')),
        findsOneWidget);
    expect(find.byType(FilledButton), findsWidgets);

    // 底部说明文案必须能通过滚动看到（内容整体可滚动）
    final scrollable = find.byType(SingleChildScrollView);
    expect(scrollable, findsOneWidget);
    await tester.drag(scrollable, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp('电池分压比|battery scaling')),
        findsOneWidget);
  });
}
