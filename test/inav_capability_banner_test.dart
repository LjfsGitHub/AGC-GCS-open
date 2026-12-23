import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_capability_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 能力不足只做页内提示，不再封页。
///
/// 官方 `js/configurator_main.js:135-152` 只按连接状态放行 tab；
/// `js/msp.js:226-235` 的 unsupported 标志不参与 tab 可用性。
/// 我方旧实现把 probe 失败写进 `CapabilityVisibility.hidden` 并在侧栏置灰 +
/// 页面早退，用户进不去 led_strip / mission_control 也看不到原因。
class _StubCaps extends InavCapabilitiesProvider {
  final Map<String, CapabilityState> states;

  _StubCaps(this.states) : super(mspProvider: MspProvider());

  @override
  CapabilityState stateOf(String id) =>
      states[id] ?? const CapabilityState(CapabilityVisibility.supported, '');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpBanner(WidgetTester tester, CapabilityState state) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<InavCapabilitiesProvider>(
        create: (_) => _StubCaps({'led_strip': state}),
        child: const MaterialApp(
          home: Scaffold(
            body: InavCapabilityBanner(pageId: 'led_strip'),
          ),
        ),
      ),
    );
  }

  testWidgets('只读能力：页内出现横幅与原因，不再整页封禁', (tester) async {
    await pumpBanner(
        tester, const CapabilityState(CapabilityVisibility.readOnly, '固件不支持 LED strip 命令'));
    expect(find.text('固件不支持 LED strip 命令'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  testWidgets('历史 hidden 状态也只显示横幅，不拦截渲染', (tester) async {
    await pumpBanner(
        tester, const CapabilityState(CapabilityVisibility.hidden, '旧状态'));
    expect(find.text('旧状态'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('支持或空原因时不占用页面高度', (tester) async {
    for (final state in const [
      CapabilityState(CapabilityVisibility.supported, '无关原因'),
      CapabilityState(CapabilityVisibility.readOnly, ''),
    ]) {
      await pumpBanner(tester, state);
      expect(find.byType(InavCapabilityBanner), findsOneWidget);
      expect(tester.getSize(find.byType(InavCapabilityBanner)).height, 0);
    }
  });
}
