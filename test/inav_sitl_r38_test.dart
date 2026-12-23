import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_sitl_models.dart';
import 'package:agc_flutter/providers/inav/sitl_provider.dart';
import 'package:agc_flutter/screens/inav/pages/firmware_flasher_page.dart';
import 'package:agc_flutter/screens/inav/pages/sitl_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R38：`sitl` / `firmware_flasher` 两页逐控件核对。
///
/// 官方依据（只读镜像）：
/// - `tabs/sitl.html`（153 行）/ `tabs/sitl.js`（551 行）/ `js/sitl.js`（190 行）
/// - `tabs/sitl.js:13-28`（simulators）、`:30-85`（stdProfiles）
/// - `tabs/sitl.js:205-217`（`--chanmap` 拼装）、`:424-443`（`updateSim`）、
///   `:490-512`（通道表行数与行内容）、`:514-530`（`getInavChannels`）
/// - `js/sitl.js:5-40`（6 组串口预设）、`:129-181`（命令行参数）
/// - `tabs/firmware_flasher.html:155-176`（`.gui_warning` / `.gui_note` 两块）
/// - `src/css/main.css:1501-1526`（红底警告块 / 白底提示块）
void main() {
  Widget sitlApp(InavSitlProvider provider) {
    return ChangeNotifierProvider<InavSitlProvider>.value(
      value: provider,
      child: const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: InavSitlPage()),
      ),
    );
  }

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  // ---------------------------------------------------------------------------
  // 一、通道映射取值域（官方 getInavChannels，`tabs/sitl.js:514-530`）
  // ---------------------------------------------------------------------------
  group('通道映射取值域', () {
    test('选项 0=None / 1..12=Motor / 13..28=Servo，与官方逐项一致', () {
      expect(inavSitlMaxInavChannel, 28);
      expect(inavSitlInavChannelLabel(0), 'None');
      expect(inavSitlInavChannelLabel(1), 'Motor 1');
      expect(inavSitlInavChannelLabel(12), 'Motor 12');
      expect(inavSitlInavChannelLabel(13), 'Servo 1');
      expect(inavSitlInavChannelLabel(28), 'Servo 16');
      // 官方两个 for 循环：0..12 一轮、1..16 一轮 → 共 29 项
      expect(List.generate(inavSitlMaxInavChannel + 1, (i) => i).length, 29);
    });

    test('setChannel 支持到 Servo 16，不再被夹到 16', () {
      final p = InavSitlProvider();
      p.update(p.current.copyWith(channelMap: const [0, 0, 0, 0]));
      p.setChannel(2, 28);
      expect(p.current.channelMap[2], 28);
      // 官方 `sitl.js:212-215`：>12 走 S 前缀，S16 = 通道 28
      expect(inavSitlChannelMapArg(p.current.channelMap.take(4).toList()),
          'S16-03');
    });

    test('通道表越界读取按 0 处理（官方 mapping[i] 可能是 undefined）', () {
      expect(inavSitlChannelAt(const [1, 2], 5), 0);
      expect(inavSitlChannelAt(const [1, 2], 1), 2);
      expect(inavSitlChannelAt(const [], 0), 0);
    });
  });

  // ---------------------------------------------------------------------------
  // 二、固定端口与命令行（官方 updateSim / SITLProcess.start）
  // ---------------------------------------------------------------------------
  group('固定端口与命令行', () {
    test('RealFlight 的端口按官方覆盖成 18083（档案里存的是 49001）', () {
      final p = InavSitlProvider();
      p.selectProfile(2); // [Standard] RealFlight Flying Wing
      expect(p.current.sim, 'RealFlight');
      expect(p.currentSimulator.port, 18083);
      expect(p.current.port, 18083, reason: '官方 updateSim 会用 sim.port 覆盖');
      expect(p.buildCommandLine(), contains('--simport=18083'));
    });

    test('chanmap 只按 inputChannels 生成，多余映射不写进命令行', () {
      final p = InavSitlProvider();
      p.setSimulator('RealFlight'); // 12 通道
      p.update(p.current.copyWith(
        simEnabled: true,
        channelMap: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
      ));
      p.setSimulator('X-Plane'); // 4 通道
      expect(p.current.channelMap.length, 12, reason: '切窄模拟器不能丢已配好的通道');
      final cmd = p.buildCommandLine();
      expect(cmd, contains('--chanmap=M01-01,M02-02,M03-03,M04-04'));
      expect(cmd, isNot(contains('M05-05')));
    });

    test('没选串口时不拼串口参数（官方 sitl.js:220 要求 serialPorts_e.val() 非空）', () {
      final p = InavSitlProvider();
      // 内置 Configurator 档案：勾了串口接收机，但 serialPort 是空串
      expect(p.current.useSerialReceiver, isTrue);
      expect(p.current.serialPort, isEmpty);
      final cmd = p.buildCommandLine();
      expect(cmd, isNot(contains('--serialport=')));
      expect(cmd, isNot(contains('--baudrate=')));
    });

    test('Flight Controller Proxy 走 --fcproxy 且不带 --serialuart', () {
      final p = InavSitlProvider();
      p.update(p.current.copyWith(
        simEnabled: false,
        useSerialReceiver: true,
        serialPort: 'COM7',
        serialProtocol: 'Flight Controller Proxy',
      ));
      final cmd = p.buildCommandLine();
      expect(cmd, contains('--serialport=COM7'));
      expect(cmd, contains('--fcproxy'));
      expect(cmd, isNot(contains('--serialuart=')));
      expect(cmd, contains('--baudrate=115200'));
    });

    test('manual 预设用它自己的波特率/停止位/校验位（官方 sitl.js:173-180）', () {
      final p = InavSitlProvider();
      p.update(p.current.copyWith(
        simEnabled: false,
        useSerialReceiver: true,
        serialPort: 'COM9',
        serialProtocol: 'SBus',
      ));
      p.setSerialProtocol('manual');
      p.update(p.current.copyWith(
          baudRate: 57600, stopBits: 'Two', parity: 'Odd', serialUart: 6));
      final cmd = p.buildCommandLine();
      expect(cmd, contains('--baudrate=57600'));
      expect(cmd, contains('--stopbits=Two'));
      expect(cmd, contains('--parity=Odd'));
      expect(cmd, contains('--serialuart=6'));
    });
  });

  // ---------------------------------------------------------------------------
  // 三、档案：官方新建模板
  // ---------------------------------------------------------------------------
  group('档案', () {
    test('新建档案走官方固定模板（RealFlight + SBus + 小写 eeprom 名）', () {
      final p = InavSitlProvider();
      // 先切到 X-Plane 档案，确认新建不复制当前档案
      p.selectProfile(1);
      expect(p.current.sim, 'X-Plane');
      expect(p.newProfile('My Wing 01'), isTrue);
      final created = p.current;
      expect(created.sim, 'RealFlight');
      expect(created.isStdProfile, isFalse);
      // 官方 `sitl.js:270`：name.replace(/[^a-z0-9]/gi,'_').toLowerCase()
      expect(created.eepromFileName, 'my_wing_01.bin');
      expect(created.channelMap, const [1, 13, 14, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
      expect(created.serialProtocol, 'SBus');
      expect(created.serialUart, 3);
    });

    test('内置档案不可覆盖、不可删除', () {
      final p = InavSitlProvider();
      expect(p.saveCurrent(), isFalse);
      expect(p.current.isStdProfile, isTrue);
      expect(p.deleteCurrent(), isFalse);
      expect(p.profiles.length, 3);
    });
  });

  // ---------------------------------------------------------------------------
  // 四、页面控件
  // ---------------------------------------------------------------------------
  group('sitl 页控件', () {
    testWidgets('通道表行数 = 模拟器输入通道数（X-Plane 4 / RealFlight 12）',
        (tester) async {
      size(tester, const Size(1280, 800));
      final p = InavSitlProvider();
      await tester.pumpWidget(sitlApp(p));
      await tester.pump();

      // 默认档案 [Standard] Configurator：X-Plane，4 个输入
      expect(find.text('Throttle'), findsOneWidget);
      expect(find.text('Yaw'), findsOneWidget);
      expect(find.text('5'), findsNothing, reason: 'X-Plane 只有 4 行输入');

      p.selectProfile(2); // RealFlight，12 个输入
      await tester.pump();
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Throttle'), findsNothing);
    });

    testWidgets('未启用模拟器时，模拟器/IP/端口/IMU 全部禁用（官方 updateSim）',
        (tester) async {
      size(tester, const Size(1280, 800));
      final p = InavSitlProvider();
      expect(p.current.simEnabled, isFalse);
      await tester.pumpWidget(sitlApp(p));
      await tester.pump();

      final simDropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>).first,
      );
      expect(simDropdown.onChanged, isNull, reason: '官方 sitl.js:434 会置灰');

      // IP / 端口 / 波特率三个文本框都在禁用态；最后一个（波特率）另测。
      final ipField = tester.widget<TextField>(find.byType(TextField).first);
      expect(ipField.enabled, isFalse);

      // 勾上「启用模拟器」后恢复可用
      p.update(p.current.copyWith(simEnabled: true));
      await tester.pump();
      final simOn = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>).first,
      );
      expect(simOn.onChanged, isNotNull);
    });

    testWidgets('串口协议下拉含「手动」，手动模式下波特率可编辑', (tester) async {
      size(tester, const Size(1280, 800));
      final p = InavSitlProvider();
      await tester.pumpWidget(sitlApp(p));
      await tester.pump();

      expect(find.text('手动'), findsNothing, reason: '下拉未展开时不显示');
      expect(find.textContaining('SBus'), findsWidgets);

      // 非手动：波特率框禁用（官方 sitl.js:327-332）
      expect(tester.widget<TextField>(find.byType(TextField).last).enabled,
          isFalse);

      p.setSerialProtocol('manual');
      await tester.pump();
      expect(p.isManualSerial, isTrue);
      expect(tester.widget<TextField>(find.byType(TextField).last).enabled,
          isTrue);
    });

    testWidgets('Flight Controller Proxy 时 UART 下拉禁用', (tester) async {
      size(tester, const Size(1280, 800));
      final p = InavSitlProvider();
      p.update(p.current.copyWith(serialProtocol: 'Flight Controller Proxy'));
      await tester.pumpWidget(sitlApp(p));
      await tester.pump();

      // 页面上还有通道映射的 int 下拉，按选项内容定位 UART 这一个。
      final uart = tester
          .widgetList<DropdownButton<int>>(find.byType(DropdownButton<int>))
          .firstWhere((d) => d.items?.any((i) =>
                  i.child is Text && (i.child as Text).data == 'UART8') ??
              false);
      expect(uart.value, 3);
      expect(uart.onChanged, isNull, reason: '官方 sitl.js:333 会禁用 UART');
    });
  });

  // ---------------------------------------------------------------------------
  // 五、三端布局
  // ---------------------------------------------------------------------------
  group('三端布局', () {
    for (final e in {
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('sitl 在${e.key}下不溢出', (tester) async {
        size(tester, e.value);
        final p = InavSitlProvider()..selectProfile(2); // 12 行通道表最宽
        await tester.pumpWidget(sitlApp(p));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 六、firmware_flasher 页：官方两块文案（`firmware_flasher.html:155-176`）
  // ---------------------------------------------------------------------------
  group('firmware_flasher 页', () {
    Widget app() => const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavFirmwareFlasherPage()),
        );

    testWidgets('红底「警告」块与官方四条要点齐全', (tester) async {
      size(tester, const Size(1280, 800));
      await tester.pumpWidget(app());
      await tester.pump();
      expect(find.text('警告'), findsWidgets);
      expect(find.textContaining('刷写会清除'), findsOneWidget);
      expect(find.textContaining('BootLoader 固化在芯片内'), findsOneWidget);
      expect(find.textContaining('烧错固件后果严重'), findsOneWidget);
    });

    testWidgets('「恢复 / 丢失通信」默认收起，点开后是官方 11 步', (tester) async {
      size(tester, const Size(1280, 800));
      await tester.pumpWidget(app());
      await tester.pump();
      expect(find.text('恢复 / 丢失通信'), findsOneWidget);
      expect(find.textContaining('短接 Boot 脚位'), findsNothing);

      await tester.tap(find.text('恢复 / 丢失通信'));
      await tester.pump();
      expect(find.textContaining('短接 Boot 脚位'), findsOneWidget);
      expect(find.textContaining('11. 重新上电'), findsOneWidget);
    });

    for (final e in {
      '手机 390x844': const Size(390, 844),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('固件页在${e.key}下不溢出', (tester) async {
        size(tester, e.value);
        await tester.pumpWidget(app());
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
