import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../rtk_models.dart';
import '../sources/rtk_correction_source.dart';
import '../../../utils/app_text.dart';

class ReceiverProfileService {
  Future<ReceiverProfileResult> applyProfile({
    required RtkReceiverType type,
    required RtkCorrectionSource source,
    required bool fixedBase,
    required int surveyDurationSec,
    required double surveyAccuracyM,
    int ackRetryCount = 2,
    int ackTimeoutMs = 1200,
  }) async {
    final commands = _buildCommands(
      type: type,
      fixedBase: fixedBase,
      surveyDurationSec: surveyDurationSec,
      surveyAccuracyM: surveyAccuracyM,
    );
    var ok = 0;
    final failed = <String>[];
    final failures = <ReceiverProfileFailure>[];
    for (final cmd in commands) {
      var success = false;
      ReceiverProfileFailureReason? lastReason;
      String? lastMessage;
      final profileRetries = ackRetryCount < 0 ? 0 : ackRetryCount;
      final mergedRetries = cmd.retries > profileRetries ? cmd.retries : profileRetries;
      final maxAttempts = (cmd.expectedUbxAck != null ? mergedRetries : 0) + 1;
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          Future<_UbxAckWaitResult>? ackFuture;
          if (cmd.expectedUbxAck != null) {
            ackFuture = _waitUbxAck(
              source.stream,
              cmd.expectedUbxAck!,
              timeout: Duration(milliseconds: ackTimeoutMs),
            );
          }
          await source.write(cmd.payload);
          if (ackFuture != null) {
            final ack = await ackFuture;
            if (!ack.success) {
              lastReason = ack.reason;
              lastMessage = ack.message;
              continue;
            }
          }
          success = true;
          break;
        } catch (e) {
          lastReason = ReceiverProfileFailureReason.writeError;
          lastMessage = e.toString();
        }
      }
      if (success) {
        ok++;
      } else {
        failed.add(cmd.label);
        failures.add(ReceiverProfileFailure(
          commandLabel: cmd.label,
          reason: lastReason ?? ReceiverProfileFailureReason.writeError,
          message: lastMessage,
        ));
      }
    }
    return ReceiverProfileResult(
      receiverType: type,
      commandCount: commands.length,
      successCount: ok,
      success: ok == commands.length,
      summary: failed.isEmpty
          ? '${AppText.ui('已发送并确认 ')}${ok}${'/'}${commands.length}${AppText.ui(' 条配置命令')}'
          : '${AppText.ui('已发送并确认 ')}${ok}${'/'}${commands.length}${AppText.ui('，失败: ')}${failed.take(3).join(", ")}',
      failedCommands: failed,
      failures: failures,
    );
  }

  List<_ProfileCommand> _buildCommands({
    required RtkReceiverType type,
    required bool fixedBase,
    required int surveyDurationSec,
    required double surveyAccuracyM,
  }) {
    switch (type) {
      case RtkReceiverType.ublox:
        return <_ProfileCommand>[
          _ProfileCommand.binary(_ubxCfgRate(),
              label: 'UBX CFG-RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x08)),
          _ProfileCommand.binary(_ubxCfgMsg(0x01, 0x3B, 1),
              label: 'UBX NAV-SVIN RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // NAV-SVIN
          _ProfileCommand.binary(_ubxCfgMsg(0xF5, 0x05, 1),
              label: 'UBX RTCM1005 RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // RTCM1005
          _ProfileCommand.binary(_ubxCfgMsg(0xF5, 0x4A, 1),
              label: 'UBX RTCM1074 RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // RTCM1074
          _ProfileCommand.binary(_ubxCfgMsg(0xF5, 0x54, 1),
              label: 'UBX RTCM1084 RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // RTCM1084
          _ProfileCommand.binary(_ubxCfgMsg(0xF5, 0x5E, 1),
              label: 'UBX RTCM1094 RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // RTCM1094
          _ProfileCommand.binary(_ubxCfgMsg(0xF5, 0x7C, 1),
              label: 'UBX RTCM1124 RATE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x01)), // RTCM1124
          _ProfileCommand.binary(
            fixedBase
                ? _ubxCfgTmode3Fixed()
                : _ubxCfgTmode3Survey(surveyDurationSec, surveyAccuracyM),
            label: 'UBX CFG-TMODE3',
            expectedUbxAck: const _UbxAckTarget(0x06, 0x71),
          ),
          _ProfileCommand.binary(_ubxCfgSave(),
              label: 'UBX CFG-CFG SAVE',
              expectedUbxAck: const _UbxAckTarget(0x06, 0x09)),
        ];
      case RtkReceiverType.septentrio:
        return <_ProfileCommand>[
          _ProfileCommand.text('setDataInOut, COM1, +RTCMv3',
              label: 'Septentrio setDataInOut'),
          _ProfileCommand.text(
              fixedBase ? 'setPVTMode,Static,All,User' : 'setPVTMode,Static,All,Auto',
              label: 'Septentrio setPVTMode'),
          _ProfileCommand.text('setSBFOutput,Stream1,RTCMv3,1',
              label: 'Septentrio setSBFOutput'),
        ];
      case RtkReceiverType.unicore:
        return <_ProfileCommand>[
          _ProfileCommand.text(
              'mode base time $surveyDurationSec 2 ${surveyAccuracyM.toStringAsFixed(1)}',
              label: 'Unicore mode base'),
          _ProfileCommand.text('gpgga com1 0.2', label: 'Unicore gpgga'),
          _ProfileCommand.text('rtcm1006 com1 1', label: 'Unicore rtcm1006'),
          _ProfileCommand.text('rtcm1074 com1 1', label: 'Unicore rtcm1074'),
          _ProfileCommand.text('rtcm1084 com1 1', label: 'Unicore rtcm1084'),
          _ProfileCommand.text('rtcm1094 com1 1', label: 'Unicore rtcm1094'),
          _ProfileCommand.text('rtcm1124 com1 1', label: 'Unicore rtcm1124'),
          _ProfileCommand.text('saveconfig', label: 'Unicore saveconfig'),
        ];
    }
  }

  Uint8List _ubxCfgMsg(int msgClass, int msgId, int rate) {
    return _ubxPacket(0x06, 0x01, Uint8List.fromList([msgClass, msgId, rate]));
  }

  Uint8List _ubxCfgRate() {
    final payload = Uint8List.fromList([0xC8, 0x00, 0x01, 0x00, 0x01, 0x00]); // 5Hz
    return _ubxPacket(0x06, 0x08, payload);
  }

  Uint8List _ubxCfgTmode3Survey(int durSec, double accM) {
    final acc = (accM * 10000).round();
    final payload = ByteData(40);
    payload.setUint8(0, 0x01); // version
    payload.setUint8(2, 0x01); // mode=survey-in
    payload.setUint32(24, durSec, Endian.little);
    payload.setUint32(28, acc, Endian.little);
    return _ubxPacket(0x06, 0x71, payload.buffer.asUint8List());
  }

  Uint8List _ubxCfgTmode3Fixed() {
    final payload = ByteData(40);
    payload.setUint8(0, 0x01);
    payload.setUint8(2, 0x02); // fixed mode
    return _ubxPacket(0x06, 0x71, payload.buffer.asUint8List());
  }

  Uint8List _ubxCfgSave() {
    final payload = Uint8List.fromList([
      0x00, 0x00, 0x00, 0x00, // clear
      0xFF, 0xFF, 0x00, 0x00, // save mask
      0x00, 0x00, 0x00, 0x00, // load
    ]);
    return _ubxPacket(0x06, 0x09, payload);
  }

  Uint8List _ubxPacket(int cls, int id, Uint8List payload) {
    final len = payload.length;
    final out = BytesBuilder(copy: false)
      ..add([0xB5, 0x62, cls & 0xFF, id & 0xFF, len & 0xFF, (len >> 8) & 0xFF])
      ..add(payload);
    final tmp = out.toBytes();
    int ckA = 0;
    int ckB = 0;
    for (var i = 2; i < tmp.length; i++) {
      ckA = (ckA + tmp[i]) & 0xFF;
      ckB = (ckB + ckA) & 0xFF;
    }
    final done = BytesBuilder(copy: false)..add(tmp)..add([ckA, ckB]);
    return done.toBytes();
  }

  Future<_UbxAckWaitResult> _waitUbxAck(
    Stream<Uint8List> stream,
    _UbxAckTarget target, {
    required Duration timeout,
  }) async {
    final completer = Completer<_UbxAckWaitResult>();
    final parser = _UbxAckParser();
    late final StreamSubscription<Uint8List> sub;
    sub = stream.listen((chunk) {
      final res = parser.feed(chunk, target);
      if (res != null && !completer.isCompleted) {
        completer.complete(res);
      }
    }, onError: (_) {
      if (!completer.isCompleted) {
        completer.complete(const _UbxAckWaitResult(
          success: false,
          reason: ReceiverProfileFailureReason.writeError,
          message: 'ack stream error',
        ));
      }
    });
    try {
      return await completer.future.timeout(
        timeout,
        onTimeout: () => const _UbxAckWaitResult(
          success: false,
          reason: ReceiverProfileFailureReason.ackTimeout,
          message: 'ack timeout',
        ),
      );
    } finally {
      await sub.cancel();
    }
  }
}

class _ProfileCommand {
  const _ProfileCommand(
    this.payload, {
    required this.label,
    this.expectedUbxAck,
    this.retries = 0,
  });
  final Uint8List payload;
  final String label;
  final _UbxAckTarget? expectedUbxAck;
  final int retries;

  factory _ProfileCommand.text(String cmd, {required String label, int retries = 0}) =>
      _ProfileCommand(Uint8List.fromList(utf8.encode('$cmd\r\n')),
          label: label, retries: retries);

  factory _ProfileCommand.binary(
    Uint8List payload, {
    required String label,
    int retries = 0,
    _UbxAckTarget? expectedUbxAck,
  }) =>
      _ProfileCommand(
        payload,
        label: label,
        retries: retries,
        expectedUbxAck: expectedUbxAck,
      );
}

class _UbxAckTarget {
  const _UbxAckTarget(this.msgClass, this.msgId);
  final int msgClass;
  final int msgId;
}

class _UbxAckParser {
  final List<int> _buf = <int>[];

  _UbxAckWaitResult? feed(Uint8List chunk, _UbxAckTarget target) {
    _buf.addAll(chunk);
    while (_buf.length >= 8) {
      final i = _indexOfSync(_buf);
      if (i < 0) {
        _buf.clear();
        return null;
      }
      if (i > 0) {
        _buf.removeRange(0, i);
      }
      if (_buf.length < 8) return null;
      final cls = _buf[2];
      final id = _buf[3];
      final len = _buf[4] | (_buf[5] << 8);
      final frameLen = 6 + len + 2;
      if (_buf.length < frameLen) return null;
      final frame = _buf.sublist(0, frameLen);
      _buf.removeRange(0, frameLen);
      if (!_verify(frame)) continue;
      if (cls == 0x05 && len == 2) {
        final ackCls = frame[6];
        final ackId = frame[7];
        if (ackCls == target.msgClass && ackId == target.msgId) {
          if (id == 0x01) {
            return const _UbxAckWaitResult(success: true);
          }
          if (id == 0x00) {
            return const _UbxAckWaitResult(
              success: false,
              reason: ReceiverProfileFailureReason.ackNack,
              message: 'ack nack',
            );
          }
        }
      }
    }
    return null;
  }

  int _indexOfSync(List<int> bytes) {
    for (var i = 0; i + 1 < bytes.length; i++) {
      if (bytes[i] == 0xB5 && bytes[i + 1] == 0x62) return i;
    }
    return -1;
  }

  bool _verify(List<int> frame) {
    var a = 0;
    var b = 0;
    for (var i = 2; i < frame.length - 2; i++) {
      a = (a + frame[i]) & 0xFF;
      b = (b + a) & 0xFF;
    }
    return a == frame[frame.length - 2] && b == frame[frame.length - 1];
  }
}

class _UbxAckWaitResult {
  const _UbxAckWaitResult({
    required this.success,
    this.reason,
    this.message,
  });

  final bool success;
  final ReceiverProfileFailureReason? reason;
  final String? message;
}
