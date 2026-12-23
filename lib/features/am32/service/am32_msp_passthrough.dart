import 'dart:typed_data';

import '../am32_l10n.dart';
import '../protocol/am32_msp_commands.dart';
import '../protocol/msp_esc_codec.dart';
import 'am32_serial_link.dart';

class Am32MspPassthroughClient {
  Am32MspPassthroughClient(
    this._link, {
    this.log,
    this.logError,
    this.strings,
  });

  final Am32SerialLink _link;
  final void Function(String)? log;
  final void Function(Object)? logError;
  Am32Strings? strings;

  Future<int?> enterPassthrough({Duration? timeout}) async {
    final packet = Am32MspEscCodec.encodeV1(
      Am32MspCommands.mspSetPassthrough,
      Uint8List(0),
    );
    try {
      final buf = await _link.transact(
        packet,
        timeout: timeout ?? const Duration(seconds: 3),
        hasCompleteResponse: (b) => Am32MspEscCodec.findFrame(b) != null,
      );
      final frame = Am32MspEscCodec.findFrame(buf);
      if (frame == null) return null;
      if (frame.payload.isEmpty) return 0;
      final count = frame.payload[0];
      log?.call(
        strings?.logMspPassthroughCount(count) ??
            'MSP passthrough: ESC count=$count',
      );
      return count;
    } catch (e) {
      logError?.call(e);
      return null;
    }
  }

  Future<int?> probeMotorCount() async {
    final packet = Am32MspEscCodec.encodeV1(
      Am32MspCommands.mspMotorConfig,
      Uint8List(0),
    );
    try {
      final buf = await _link.transact(
        packet,
        timeout: const Duration(seconds: 2),
        hasCompleteResponse: (b) => Am32MspEscCodec.findFrame(b) != null,
      );
      final frame = Am32MspEscCodec.findFrame(buf);
      if (frame == null || frame.payload.length < 7) return null;
      return frame.payload[6];
    } catch (_) {
      return null;
    }
  }
}
