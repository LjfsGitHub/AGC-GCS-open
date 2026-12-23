import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/sitl_provider.dart';
import 'package:agc_flutter/screens/inav/pages/sitl_page.dart';
import 'package:agc_flutter/services/inav/inav_page_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R43：回收 `docs/inav_deferred.md` D-40 —— `sitl` 串口列表改为定时轮询。
///
/// 官方依据（只读镜像 `inav-configurator`）：
/// - `js/sitl.js:54-75`：`pollSerialPorts()` 是**递归 `setTimeout(…, 250)`**，
///   每次枚举后与上一份 `portsList` 做 `arraysEqual`，**只有变化才回调重填**；
///   `stopPolling` 置位后不再续期。
/// - `tabs/sitl.js:141-148`：进 tab 时 `resetPortsList()` + `pollSerialPorts()`，
///   回调里 `serialPorts_e.find('*').remove()` 后整批 append `<option>`。
/// - `tabs/sitl.html:99-103`：串口是纯 `<select>`，官方**没有刷新按钮**。
///
/// 我方口径（D-40）：间隔 250ms → 2s（桌面插拔是低频动作），且页面在
/// `IndexedStack` 里常驻，**不可见时不枚举**（否则每 2s 起一个 isolate 扫串口）。
void main() {
  Widget app({
    required InavSitlProvider provider,
    InavPageActivity? activity,
    Future<List<String>> Function()? enumerate,
  }) {
    return ChangeNotifierProvider<InavSitlProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: InavSitlPage(activity: activity, enumeratePorts: enumerate),
        ),
      ),
    );
  }

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// 找出「当前值为 [value]」的串口下拉，返回它的选项值列表。
  /// 页面上还有协议预设下拉（同为 `DropdownButton<String>`），靠 value 区分。
  List<String>? portItems(WidgetTester tester, String value) {
    for (final w in tester.widgetList<DropdownButton<String>>(
        find.byType(DropdownButton<String>))) {
      if (w.value == value) {
        return w.items!.map((e) => e.value).whereType<String>().toList();
      }
    }
    return null;
  }

  test('轮询间隔按 D-40 放宽到 2s（官方 250ms）', () {
    expect(InavSitlPage.portPollInterval, const Duration(seconds: 2));
    expect(InavSitlPage.portPollInterval.inMilliseconds,
        greaterThan(250));
  });

  testWidgets('可见时每 2s 枚举一次，数组变化才重填下拉', (tester) async {
    size(tester, const Size(1280, 800));
    final provider = InavSitlProvider();
    // 钉一个已选端口，方便按 value 定位下拉。
    provider.update(provider.current.copyWith(serialPort: 'COM1'));

    var calls = 0;
    var ports = <String>['COM1'];
    final activity = InavPageActivity('sitl');
    addTearDown(activity.dispose);

    await tester.pumpWidget(app(
      provider: provider,
      activity: activity,
      enumerate: () async {
        calls++;
        return List.of(ports);
      },
    ));
    await tester.pump();

    // 进页枚举一次（`tabs/sitl.js:141-148` 的初始化那一拍）。
    expect(calls, 1);
    expect(portItems(tester, 'COM1'), ['COM1']);

    // 一个周期后仍只有 COM1，数组没变 → 再枚举一次但不能报错。
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(calls, 2);
    expect(portItems(tester, 'COM1'), ['COM1']);

    // 插上一个新串口：下一拍就应该出现在下拉里（官方数组变化即重填）。
    ports = ['COM1', 'COM9'];
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(calls, 3);
    expect(portItems(tester, 'COM1'), ['COM1', 'COM9']);

    // COM1 被拔掉：官方会把它从下拉里删掉（连同选中值）；我方把它钉在首位，
    // 这样「拔了又插」不必重选，也不会让 `--serialport=` 整组参数消失
    // （`js/sitl.js:163-181` 要求端口非空）。
    ports = ['COM9'];
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(portItems(tester, 'COM1'), ['COM1', 'COM9']);

    // 再插一个：下拉跟着长。
    ports = ['COM9', 'COM5'];
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(portItems(tester, 'COM1'), ['COM1', 'COM9', 'COM5']);

    // COM1 重新枚举到之后，其它被拔掉的端口要真的消失
    //（官方 `serialPorts_e.find('*').remove()` 后整批重填）。
    ports = ['COM1'];
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(portItems(tester, 'COM1'), ['COM1']);

    // 卸载后定时器必须停（否则 widget 测试会报 pending timer）。
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('不可见时不枚举，切回该页立刻补一拍', (tester) async {
    size(tester, const Size(1280, 800));
    final provider = InavSitlProvider();
    var calls = 0;
    final activity = InavPageActivity('setup');
    addTearDown(activity.dispose);

    await tester.pumpWidget(app(
      provider: provider,
      activity: activity,
      enumerate: () async {
        calls++;
        return <String>['COM1'];
      },
    ));
    await tester.pump();
    expect(calls, 1);

    // 人不在 SITL 页：三个周期过去，一次都不该枚举。
    await tester.pump(InavSitlPage.portPollInterval * 3);
    await tester.pump();
    expect(calls, 1);

    // 切回 SITL：listener 立刻补一拍，不等下一个 2s。
    activity.value = 'sitl';
    await tester.pump();
    await tester.pump();
    expect(calls, 2);

    // 之后按 2s 正常轮询。
    await tester.pump(InavSitlPage.portPollInterval);
    await tester.pump();
    expect(calls, 3);

    // 切走即停。
    activity.value = 'gps';
    await tester.pump(InavSitlPage.portPollInterval * 2);
    await tester.pump();
    expect(calls, 3);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('无可见性句柄时只枚举一次（不建定时器）', (tester) async {
    size(tester, const Size(390, 844));
    final provider = InavSitlProvider();
    var calls = 0;

    await tester.pumpWidget(app(
      provider: provider,
      enumerate: () async {
        calls++;
        return <String>['COM1'];
      },
    ));
    await tester.pump();
    // 三端最小宽度下也不能溢出（本页新增的只是轮询，不动布局，作回归守护）。
    expect(tester.takeException(), isNull);
    expect(calls, 1);

    await tester.pump(InavSitlPage.portPollInterval * 3);
    await tester.pump();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
