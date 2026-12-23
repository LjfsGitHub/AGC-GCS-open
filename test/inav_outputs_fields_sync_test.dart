import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/outputs_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/outputs_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 输出页三个数字框（`throttle_idle` / `throttle_scale` / `motor_poles`）的回填。
///
/// 用户报「官方有值、我方三个框全空」。根因是 `TextFormField(initialValue:)`：
/// 值来自 `load()` 异步读取，首帧是 null（空串），值回来之后父级 rebuild 传新的
/// initialValue，而 FormField 只在 State 首次创建时用它 —— 于是永远空白。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('异步读回的值会回填到三个数字框', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<MspProvider>.value(
        value: msp,
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavOutputsPage()),
        ),
      ),
    );
    await tester.pump();

    // 首帧：还没读到值 → 三个框是空的（与用户截图一致）
    expect(find.text('8.00'), findsNothing);

    // 模拟 load() 读回固件默认值：throttle_idle=8、throttle_scale=1、motor_poles=14
    final ctx = tester.element(find.byType(InavWebPage).first);
    final p = Provider.of<InavOutputsProvider>(ctx, listen: false);
    p.setThrottleIdle(8);
    p.setThrottleScale(1);
    p.setMotorPoles(14);
    await tester.pump();

    expect(find.text('8.00'), findsOneWidget, reason: '怠速油门没有回填');
    expect(find.text('1.00'), findsOneWidget, reason: '油门比例没有回填');
    expect(find.text('14'), findsWidgets, reason: '电机极数没有回填');
  });

  testWidgets('用户输入过程中不被外部刷新打断', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<MspProvider>.value(
        value: msp,
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavOutputsPage()),
        ),
      ),
    );
    await tester.pump();
    final ctx = tester.element(find.byType(InavWebPage).first);
    final p = Provider.of<InavOutputsProvider>(ctx, listen: false);
    p.setThrottleIdle(8);
    await tester.pump();

    final field = find.byType(TextFormField).first;
    await tester.tap(field);
    await tester.enterText(field, '12');
    await tester.pump();

    // 轮询刷新（外部值变化）不应把用户正在输的内容冲掉
    p.setThrottleIdle(9);
    await tester.pump();
    final editable = tester.widget<EditableText>(find.descendant(
      of: field,
      matching: find.byType(EditableText),
    ));
    expect(editable.controller.text, '12');
  });
}
