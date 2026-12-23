import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/utils/statustext_localizer.dart';

void main() {
  group('StatusTextLocalizer rate-related localization', () {
    test('localizes requested message rate too fast with message id', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw =
          'Requested rate for message ID 30 too fast. Increase SCHED_LOOP_RATE';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('消息 ID 30 请求速率过高'));
      expect(localized, contains('SCHED_LOOP_RATE'));
    });

    test('localizes requested rate too fast without explicit id', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Requested rate too fast. Increase SCHED_LOOP_RATE';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('请求速率过高'));
      expect(localized, contains('SCHED_LOOP_RATE'));
    });

    test('localizes requested stream rate too high with msg id variant', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Requested stream rate for msg 104 too high';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('消息 ID 104 请求速率过高'));
    });

    test('localizes no ap_message for mavlink id', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'No ap_message for mavlink id 30';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('mavlink 消息 ID 30'));
      expect(localized, contains('ap_message'));
    });

    test('localizes no ap_message with msg id punctuation variant', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'No ap_message for mavlink msg id: 64';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('mavlink 消息 ID 64'));
      expect(localized, contains('ap_message'));
    });

    test('localizes no ap_message with parenthesized id (ArduPilot 实际格式)', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      // ArduPilot 源码：GCS_SEND_TEXT("No ap_message for mavlink id (%u)")
      const raw = 'No ap_message for mavlink id (111)';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('mavlink 消息 ID 111'));
      expect(localized, isNot(contains('消息 ID id')), reason: '不能把字面 id 当编号');
      expect(localized, isNot(contains('(111)')), reason: '括号不能残留在译文末尾');
    });

    test('localizes requested rate too fast with parenthesized id', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      // ArduPilot 部分版本写 `message ID (%u)`
      const raw = 'Requested rate for message ID (30) too fast. Increase SCHED_LOOP_RATE';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('30'));
      expect(localized, isNot(contains('ID ID')), reason: '不能把字面 ID 当编号');
      expect(localized, isNot(contains('(30)')), reason: '括号不能残留');
    });

    test('localizes unknown ap_message for mavlink id', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Unknown ap_message for mavlink id 57';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('mavlink 消息 ID 57'));
      expect(localized, contains('未知'));
    });

    test('localizes unknown ap_message with message id equals variant', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Unknown ap_message for mavlink message id=191';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('mavlink 消息 ID 191'));
      expect(localized, contains('未知'));
    });

    test('localizes standalone increase sched loop rate hint', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Increase SCHED_LOOP_RATE';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('请提高 SCHED_LOOP_RATE'));
    });
  });

  group('StatusTextLocalizer airspeed calibration localization', () {
    test('localizes not initialized cannot cal (correct spelling)', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Airspeed 1 not initialized, cannot cal';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('空速计 1 未初始化，无法校准'));
    });

    test('localizes not initalized cannot cal (ArduPilot typo spelling)', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Airspeed 1 not initalized, cannot cal';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('空速计 1 未初始化，无法校准'));
    });

    test('localizes failed to initialize MAVFTP', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'failed to initialize MAVFTP';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('MAVFTP 初始化失败'));
    });

    test('localizes QuadPlane initialised with frame', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'QuadPlane initialised, Frame: QUAD/X';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('QuadPlane 已初始化，Frame: QUAD/X'));
    });

    test('localizes FTP disabled', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'FTP disabled';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('FTP 已禁用'));
    });

    test('localizes compass calibration failed to start', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Compass calibration failed to start';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('罗盘校准启动失败'));
    });

    test('localizes Q_ENABLE 0', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Q_ENABLE 0';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('Q_ENABLE 为 0（垂起未启用）'));
    });
  });

  group('StatusTextLocalizer mission-related localization', () {
    test('localizes Flight plan received', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Flight plan received';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('飞行计划已接收'));
    });

    test('localizes Reached waypoint with index and distance', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Reached waypoint #3 dist 12m';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('已到达航点 #3，距离 12m'));
    });

    test('localizes Mission complete changing mode to RTL', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Mission complete, changing mode to RTL';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('任务完成，切换为 RTL 模式'));
    });

    test('localizes Delaying seconds', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Delaying 5 sec';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('延时 5 秒'));
    });

    test('localizes HIGH_LATENCY2 failure flags message', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'HL: GPS DIFF_PRESS 3D_MAG TERRAIN RC ESTIMATOR';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('高延迟链路故障'));
      expect(localized, contains('GPS'));
      expect(localized, contains('差压'));
      expect(localized, contains('三轴磁力计'));
      expect(localized, contains('遥控接收机'));
      expect(localized, contains('状态估计器'));
    });

    test('localizes Mission item with LoitTurns token', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Mission: 2 LoitTurns';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, contains('任务：2'));
      expect(localized, isNot(contains('LoitTurns')));
    });

    test('localizes Takeoff level-off starting at altitude', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Takeoff level-off starting at 17m';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('起飞平飞开始，高度 17m'));
    });

    test('localizes Throttle armed', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Throttle armed';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('油门已解锁'));
    });

    test('localizes Climbing to TKOFF alt then loitering', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Climbing to TKOFF alt then loitering';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('正在爬升至起飞高度，随后盘旋'));
    });

    test('localizes Above TKOFF alt loitering', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Above TKOFF alt - loitering';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('已超过起飞高度，正在盘旋'));
    });

    test('localizes High Latency enabled', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'High Latency enabled';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('高延迟链路已启用'));
    });

    test('localizes High Latency disabled', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'High Latency disabled';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('高延迟链路已关闭'));
    });
  });

  group('StatusTextLocalizer fence messages', () {
    test('localizes polygon fence breached in zh', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Polygon fence breached';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('多边形围栏越界'));
    });

    test('localizes compound fence breached in zh', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Max Alt, Circle and Polygon fences breached';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('最大高度、圆形、多边形围栏越界'));
    });

    test('localizes fence breach cleared in zh', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Fence breach cleared';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('电子围栏越界已解除'));
    });

    test('keeps polygon fence breached in en', () {
      final loc = lookupAppLocalizations(const Locale('en'));
      const raw = 'Polygon fence breached';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('Polygon fence breached'));
    });

    test('localizes fence margin near in zh', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Circle fence in 1.5m';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('圆形围栏距边距 1.5m'));
    });

    test('localizes mode change denied in fence recovery in zh', () {
      final loc = lookupAppLocalizations(const Locale('zh'));
      const raw = 'Mode change to MANUAL denied, in fence recovery';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('切换至 MANUAL 被拒绝：电子围栏恢复中'));
    });

    test('keeps mode change denied in fence recovery in en', () {
      final loc = lookupAppLocalizations(const Locale('en'));
      const raw = 'Mode change to MANUAL denied, in fence recovery';

      final localized = StatusTextLocalizer.localize(raw, loc: loc);

      expect(localized, equals('Mode change to MANUAL denied, in fence recovery'));
    });
  });
}
