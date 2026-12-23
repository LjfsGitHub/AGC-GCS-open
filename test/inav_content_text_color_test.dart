import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/configuration_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/configuration_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_theme.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// INAV 内容区文字可见性回归。
///
/// 根因：`DefaultTextStyle` 由上层 `Material`（全局主题）建立，内层 `Theme`
/// 不会重建它。app 处于深色模式时，INAV 浅色内容区里没显式写 `color` 的
/// `Text` 继承白字 → 白底白字不可见（配置页「功能」勾选项即此）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget darkHost(Widget child) => MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      );

  testWidgets('对照：深色父主题下只套 Theme，裸 Text 会拿到白字', (tester) async {
    await tester.pumpWidget(darkHost(
      Theme(
        data: InavWebTheme.build(),
        child: const Text('GEOZONE'),
      ),
    ));

    final style = DefaultTextStyle.of(
      tester.element(find.text('GEOZONE')),
    ).style;
    expect(style.color, isNot(InavWebColors.textPrimary),
        reason: '若这里已是深色，说明 Flutter 行为变了，本回归可简化');
    expect(style.color?.computeLuminance() ?? 0, greaterThan(0.5),
        reason: '深色父主题的正文应为浅色（白字）');
  });

  testWidgets('InavContentTheme 把裸 Text 固定成深色正文', (tester) async {
    await tester.pumpWidget(darkHost(
      const InavContentTheme(child: Text('GEOZONE')),
    ));

    final style = DefaultTextStyle.of(
      tester.element(find.text('GEOZONE')),
    ).style;
    expect(style.color, InavWebColors.textPrimary);
  });

  testWidgets('深色模式下配置页「功能」勾选项文字是深色且可见', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<MspProvider>.value(value: msp),
        ChangeNotifierProvider<InavCapabilitiesProvider>(
          create: (_) => InavCapabilitiesProvider(mspProvider: msp),
        ),
        ChangeNotifierProvider<InavConfigurationProvider>(
          create: (_) => InavConfigurationProvider(mspProvider: msp),
        ),
      ],
      // 真实结构：内容区被 InavContentTheme 包住（见 inav_configurator_screen）。
      child: darkHost(const InavContentTheme(child: InavConfigurationPage())),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    // GEOZONE 是第一项，文案来自 l10n。
    final finder = find.text('地理围栏');
    expect(finder, findsOneWidget);

    final style = DefaultTextStyle.of(tester.element(finder)).style;
    expect(style.color, InavWebColors.textPrimary,
        reason: '功能勾选项文字必须是深色，否则浅色卡片上不可见');
  });
}
