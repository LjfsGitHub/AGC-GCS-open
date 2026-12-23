// 真机自动化测试：根参数 → 重启 → 等待真正就绪（新心跳）→ 写第二批 → 二次重启 → 校验
//
// 覆盖 3.0.69 修复：下载网络配置 / 快速设置两轮导入在飞控重启后，旧实现只看
// `isConnected` 会提前放行（USB CDC / 串口句柄在重启期间仍未断开），第二批参数
// 写到重启中的飞控上全部丢失。本测试使用真实 COM 口（默认 COM7 ArduPilot Plane），
// 复现 Q_ENABLE 0→1 的垂起根参数场景，并最终恢复飞控原状。
//
// 运行：
//   flutter test integration_test/fc_reboot_second_batch_test.dart -d windows
import 'dart:async';

import 'package:agc_flutter/providers/telemetry_provider.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:agc_flutter/services/connection_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final port = const String.fromEnvironment('AGC_PROBE_PORT',
      defaultValue: 'COM7');
  final baud = int.tryParse(
          const String.fromEnvironment('AGC_PROBE_BAUD',
              defaultValue: '115200')) ??
      115200;

  testWidgets('FC 二次重启后自动写第二批参数（$port@$baud）', (tester) async {
    final cs = ConnectionService();
    final tp = TelemetryProvider();

    // 1) 连接 USB 串口（connectUsb 内部 await endOfFrame，必须边 pump 边等）
    bool? connected;
    Object? connectError;
    cs.connectUsb(port, baud).then((v) => connected = v).catchError((Object e) {
      connectError = e;
      return false;
    });
    for (var i = 0; i < 60 && connected == null && connectError == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    // ignore: avoid_print
    print('PROBE connectUsb($port,$baud) => $connected err=$connectError');
    expect(connected, isTrue, reason: 'USB 串口打不开: $connectError');

    // 2) 等 HEARTBEAT / 固件类型
    for (var i = 0; i < 50 && tp.telemetryData.autopilotType == 0; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    // ignore: avoid_print
    print('PROBE protocol=${cs.detectedProtocol} '
        'autopilotType=${tp.telemetryData.autopilotType} '
        'firmware=${tp.telemetryData.firmwareName} '
        'mavType=${tp.telemetryData.mavType}');
    expect(tp.telemetryData.autopilotType, isNot(0), reason: '未识别到飞控协议');

    // 3) 拉全参数
    await _loadAllParams(tester, tp);
    final initialParamCount = tp.parameters.length;
    final qEnableBefore = tp.parameters['Q_ENABLE']?.toDouble();
    final rtlBefore = tp.parameters['RTL_ALTITUDE']?.toDouble();
    final qType = tp.getParameterType('Q_ENABLE') ?? 9;
    final rtlType = tp.getParameterType('RTL_ALTITUDE') ?? 9;
    // ignore: avoid_print
    print('PROBE initial params=$initialParamCount '
        'Q_ENABLE=$qEnableBefore(type=$qType) '
        'RTL_ALTITUDE=$rtlBefore(type=$rtlType)');
    expect(initialParamCount, greaterThan(500), reason: '参数表未拉全');
    expect(qEnableBefore, 0.0,
        reason: '本测试要求飞控当前 Q_ENABLE=0（固定翼/未开垂起）');
    expect(rtlBefore, isNotNull, reason: '缺少 RTL_ALTITUDE');

    final rtlTarget = rtlBefore! == 120.0 ? 130.0 : 120.0;
    var mutated = false;

    try {
      // 4) 第一阶段：仅写根参数 Q_ENABLE=1 + 保存 + 重启（对齐对话框第一轮）
      final fc1 = tp.resolveMavlinkAutopilotCommandTarget();
      expect(fc1.$1, greaterThan(0), reason: '未解析到飞控目标 SYSID');
      final okQ = await _pumpUntil(tester,
          MavlinkCommandBuilder.setParam(cs, fc1.$1, fc1.$2, 'Q_ENABLE', 1.0, qType),
          timeout: const Duration(seconds: 10));
      expect(okQ, isTrue, reason: '写 Q_ENABLE=1 失败');
      mutated = true;
      await _saveEeprom(tester, cs, fc1.$1, fc1.$2);
      await tester.pump(const Duration(milliseconds: 2500));

      final reboot1Ok = await _pumpUntil(tester,
          MavlinkCommandBuilder.sendRebootCommand(cs, fc1.$1, fc1.$2),
          timeout: const Duration(seconds: 10));
      expect(reboot1Ok, isTrue, reason: '重启命令发送失败');
      // 旧逻辑对照：重启命令返回后 500ms 时的 isConnected（旧实现只看它就会当作已重连）
      await tester.pump(const Duration(milliseconds: 500));
      final connectedAt500ms = cs.isConnected;

      final sw1 = Stopwatch()..start();
      var heartbeatAtMs = -1;
      var disconnectedAtMs = -1;
      bool? ready1;
      Object? ready1Err;
      var done1 = false;
      tp.waitForFcRebootAndReady(
        reconnectTimeout: const Duration(seconds: 45),
        heartbeatTimeout: const Duration(seconds: 15),
        postHeartbeatDelay: const Duration(seconds: 5),
        keepAutoParamSuppressed: true,
        keepLockStateSuppressed: true,
        onFirstHeartbeat: () {
          heartbeatAtMs = sw1.elapsedMilliseconds;
          // ignore: avoid_print
          print('PROBE phase1 freshHeartbeat@${heartbeatAtMs}ms');
        },
      ).then((v) {
        ready1 = v;
        done1 = true;
      }).catchError((Object e) {
        ready1Err = e;
        done1 = true;
      });
      var sawDisconnect = false;
      while (!done1 && sw1.elapsed < const Duration(seconds: 70)) {
        await tester.pump(const Duration(milliseconds: 250));
        if (!cs.isConnected) {
          if (!sawDisconnect) {
            sawDisconnect = true;
            disconnectedAtMs = sw1.elapsedMilliseconds;
            // ignore: avoid_print
            print('PROBE phase1 disconnected@$disconnectedAtMs ms');
          }
        }
      }
      sw1.stop();
      // ignore: avoid_print
      print('PROBE phase1 done=${done1} ready=$ready1 err=$ready1Err '
          'elapsed=${sw1.elapsedMilliseconds}ms '
          'connectedAt500ms=$connectedAt500ms '
          'disconnectedAt=${disconnectedAtMs}ms '
          'freshHeartbeatAt=${heartbeatAtMs}ms');
      expect(ready1Err, isNull);
      expect(ready1, isTrue, reason: '第一轮重启后未等待到飞控就绪（新心跳）');
      // 旧逻辑在 500ms 时若仍 connected 就会提前写第二批；修复后必须等新心跳且耗时明显更长
      expect(sw1.elapsedMilliseconds, greaterThanOrEqualTo(3000),
          reason: '就绪等待时间过短，疑似提前放行');
      expect(heartbeatAtMs, greaterThanOrEqualTo(0),
          reason: '未观察到重启后的新 HEARTBEAT');

      // 5) 第二阶段：写“剩余参数”（RTL_ALTITUDE=目标值）→ 保存 → 二次重启
      final fc2 = tp.resolveMavlinkAutopilotCommandTarget();
      expect(fc2.$1, greaterThan(0), reason: '重连后未解析到飞控目标 SYSID');
      final okRtl = await _pumpUntil(
          tester,
          MavlinkCommandBuilder.setParam(
              cs, fc2.$1, fc2.$2, 'RTL_ALTITUDE', rtlTarget, rtlType),
          timeout: const Duration(seconds: 10));
      expect(okRtl, isTrue, reason: '第二轮写 RTL_ALTITUDE=$rtlTarget 失败');
      tp.setSuppressAutoParamRequest(false);
      await _saveEeprom(tester, cs, fc2.$1, fc2.$2);
      await tester.pump(const Duration(milliseconds: 2500));
      final reboot2Ok = await _pumpUntil(tester,
          MavlinkCommandBuilder.sendRebootCommand(cs, fc2.$1, fc2.$2),
          timeout: const Duration(seconds: 10));
      expect(reboot2Ok, isTrue, reason: '二次重启命令发送失败');

      final sw2 = Stopwatch()..start();
      var heartbeat2AtMs = -1;
      final ready2 = await _pumpUntil(
        tester,
        tp.waitForFcRebootAndReady(
          reconnectTimeout: const Duration(seconds: 45),
          heartbeatTimeout: const Duration(seconds: 15),
          postHeartbeatDelay: const Duration(seconds: 1),
          keepAutoParamSuppressed: false,
          keepLockStateSuppressed: true,
          onFirstHeartbeat: () {
            heartbeat2AtMs = sw2.elapsedMilliseconds;
          },
        ),
        timeout: const Duration(seconds: 70),
      );
      sw2.stop();
      // ignore: avoid_print
      print('PROBE phase2 ready=$ready2 elapsed=${sw2.elapsedMilliseconds}ms '
          'freshHeartbeatAt=${heartbeat2AtMs}ms');
      expect(ready2, isTrue, reason: '二次重启后未等待到飞控就绪');
      tp.setSuppressLockStateUpdate(false);

      // 6) 重连后重新拉全量参数并校验第二批已生效
      await _loadAllParams(tester, tp);
      final qEnableAfter = tp.parameters['Q_ENABLE']?.toDouble();
      final rtlAfter = tp.parameters['RTL_ALTITUDE']?.toDouble();
      final hasQRtlAlt = tp.parameters.containsKey('Q_RTL_ALT');
      // ignore: avoid_print
      print('PROBE verify Q_ENABLE=$qEnableAfter '
          'RTL_ALTITUDE=$rtlAfter (expect $rtlTarget) '
          'params=${tp.parameters.length} hasQ_RTL_ALT=$hasQRtlAlt');
      expect(qEnableAfter, 1.0, reason: '根参数 Q_ENABLE 未生效');
      expect(rtlAfter, rtlTarget, reason: '第二轮写入的 RTL_ALTITUDE 未 persisted');
      expect(hasQRtlAlt, isTrue, reason: 'Q_ENABLE=1 后飞控未注册 Q_* 参数');
      // ignore: avoid_print
      print('PROBE RESULT PASS');
    } finally {
      if (mutated) {
        await _restoreFc(tester, cs, tp, qType, rtlType, rtlBefore!);
      }
    }

    cs.disconnect();
    // ignore: avoid_print
    print('PROBE done');
  }, timeout: const Timeout(Duration(minutes: 6)));
}

Future<T> _pumpUntil<T>(
  WidgetTester tester,
  Future<T> future, {
  Duration timeout = const Duration(seconds: 60),
  Duration step = const Duration(milliseconds: 250),
}) async {
  final completer = Completer<T>();
  future.then((v) {
    if (!completer.isCompleted) completer.complete(v);
  }).catchError((Object e, StackTrace st) {
    if (!completer.isCompleted) completer.completeError(e, st);
  });
  final sw = Stopwatch()..start();
  while (!completer.isCompleted && sw.elapsed < timeout) {
    await tester.pump(step);
  }
  if (!completer.isCompleted) {
    throw TimeoutException('pumpUntil timeout(${timeout.inSeconds}s)');
  }
  return completer.future;
}

Future<void> _loadAllParams(WidgetTester tester, TelemetryProvider tp,
    {Duration timeout = const Duration(seconds: 75)}) async {
  tp.requestParameterList(force: true, manualRefresh: true);
  final sw = Stopwatch()..start();
  while (sw.elapsed < timeout) {
    await tester.pump(const Duration(seconds: 1));
    if (!tp.isLoadingParameters && tp.parameters.length >= 800) return;
  }
  throw TimeoutException(
      '参数加载超时 params=${tp.parameters.length} loading=${tp.isLoadingParameters}');
}

Future<void> _saveEeprom(
    WidgetTester tester, ConnectionService cs, int sys, int comp) async {
  await _pumpUntil(
    tester,
    MavlinkCommandBuilder.saveParametersToEeprom(cs, sys, comp),
    timeout: const Duration(seconds: 10),
  ).catchError((_) => false);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _restoreFc(
  WidgetTester tester,
  ConnectionService cs,
  TelemetryProvider tp,
  int qType,
  int rtlType,
  double rtlBefore,
) async {
  // ignore: avoid_print
  print('PROBE restore: Q_ENABLE->0, RTL_ALTITUDE->$rtlBefore');
  try {
    if (!cs.isConnected) {
      await _pumpUntil(tester, cs.reconnectFromSavedSettings(
        initialDelay: Duration.zero,
        maxAttempts: 20,
        retryDelay: const Duration(seconds: 1),
      ), timeout: const Duration(seconds: 35));
    }
    final fc = tp.resolveMavlinkAutopilotCommandTarget();
    final sys = fc.$1 > 0 ? fc.$1 : 1;
    final comp = fc.$2 > 0 ? fc.$2 : 1;
    await _pumpUntil(
        tester,
        MavlinkCommandBuilder.setParam(
            cs, sys, comp, 'Q_ENABLE', 0.0, qType),
        timeout: const Duration(seconds: 10));
    await _pumpUntil(
        tester,
        MavlinkCommandBuilder.setParam(
            cs, sys, comp, 'RTL_ALTITUDE', rtlBefore, rtlType),
        timeout: const Duration(seconds: 10));
    await _saveEeprom(tester, cs, sys, comp);
    await tester.pump(const Duration(milliseconds: 2500));
    final rebootOk = await _pumpUntil(tester,
        MavlinkCommandBuilder.sendRebootCommand(cs, sys, comp),
        timeout: const Duration(seconds: 10));
    if (!rebootOk) {
      // ignore: avoid_print
      print('PROBE restore reboot command failed');
      return;
    }
    final ready = await _pumpUntil(
      tester,
      tp.waitForFcRebootAndReady(
        reconnectTimeout: const Duration(seconds: 45),
        heartbeatTimeout: const Duration(seconds: 15),
        postHeartbeatDelay: const Duration(seconds: 2),
        keepAutoParamSuppressed: false,
        keepLockStateSuppressed: false,
      ),
      timeout: const Duration(seconds: 70),
    );
    if (ready) {
      await _loadAllParams(tester, tp);
    }
    // ignore: avoid_print
    print('PROBE restore ready=$ready Q_ENABLE=${tp.parameters['Q_ENABLE']} '
        'RTL_ALTITUDE=${tp.parameters['RTL_ALTITUDE']} '
        'params=${tp.parameters.length}');
  } catch (e) {
    // ignore: avoid_print
    print('PROBE restore failed: $e');
  }
}
