import 'dart:isolate';
import 'dart:typed_data';

/// Lightweight isolate prototype for protocol parsing experiments.
///
/// This does not replace the production parsers. It is intended for byte-stream
/// replay tests and performance comparisons before moving MAVLink/MSP/CRSF
/// parsing off the UI isolate.
class ProtocolParseIsolateProbe {
  const ProtocolParseIsolateProbe._();

  static Future<ProtocolParseProbeResult> analyze(Uint8List bytes) async {
    final transferable = TransferableTypedData.fromList([bytes]);
    final raw = await Isolate.run(
      () => _analyzeProtocolBytes(transferable.materialize().asUint8List()),
    );
    return ProtocolParseProbeResult.fromMap(raw);
  }
}

class ProtocolParseProbeResult {
  const ProtocolParseProbeResult({
    required this.mavlinkFrames,
    required this.mavlinkMessageCounts,
    required this.mspFrames,
    required this.crsfFrames,
    required this.bytes,
    required this.elapsedMicroseconds,
  });

  final int mavlinkFrames;
  final Map<int, int> mavlinkMessageCounts;
  final int mspFrames;
  final int crsfFrames;
  final int bytes;
  final int elapsedMicroseconds;

  factory ProtocolParseProbeResult.fromMap(Map<String, Object?> map) {
    final rawMessageCounts =
        (map['mavlinkMessageCounts'] as Map<Object?, Object?>?) ?? const {};
    return ProtocolParseProbeResult(
      mavlinkFrames: (map['mavlinkFrames'] as int?) ?? 0,
      mavlinkMessageCounts: rawMessageCounts.map(
        (key, value) => MapEntry(key as int, value as int),
      ),
      mspFrames: (map['mspFrames'] as int?) ?? 0,
      crsfFrames: (map['crsfFrames'] as int?) ?? 0,
      bytes: (map['bytes'] as int?) ?? 0,
      elapsedMicroseconds: (map['elapsedMicroseconds'] as int?) ?? 0,
    );
  }
}

Map<String, Object?> _analyzeProtocolBytes(Uint8List bytes) {
  final stopwatch = Stopwatch()..start();
  final mavlink = _scanMavlink(bytes);
  final mspFrames = _scanMsp(bytes);
  final crsfFrames = _scanCrsf(bytes);
  stopwatch.stop();
  return {
    'mavlinkFrames': mavlink.totalFrames,
    'mavlinkMessageCounts': mavlink.messageCounts,
    'mspFrames': mspFrames,
    'crsfFrames': crsfFrames,
    'bytes': bytes.length,
    'elapsedMicroseconds': stopwatch.elapsedMicroseconds,
  };
}

_MavlinkScanResult _scanMavlink(Uint8List bytes) {
  final messageCounts = <int, int>{};
  var frames = 0;
  var i = 0;
  while (i < bytes.length) {
    final magic = bytes[i];
    if (magic == 0xFE) {
      if (i + 8 > bytes.length) {
        break;
      }
      final payloadLength = bytes[i + 1];
      final frameLength = 8 + payloadLength;
      if (i + frameLength > bytes.length) {
        break;
      }
      final messageId = bytes[i + 5];
      messageCounts[messageId] = (messageCounts[messageId] ?? 0) + 1;
      frames++;
      i += frameLength;
      continue;
    }
    if (magic == 0xFD) {
      if (i + 12 > bytes.length) {
        break;
      }
      final payloadLength = bytes[i + 1];
      final incompatFlags = bytes[i + 2];
      final signatureLength = (incompatFlags & 0x01) != 0 ? 13 : 0;
      final frameLength = 12 + payloadLength + signatureLength;
      if (i + frameLength > bytes.length) {
        break;
      }
      final messageId =
          bytes[i + 7] | (bytes[i + 8] << 8) | (bytes[i + 9] << 16);
      messageCounts[messageId] = (messageCounts[messageId] ?? 0) + 1;
      frames++;
      i += frameLength;
      continue;
    }
    i++;
  }
  return _MavlinkScanResult(frames, messageCounts);
}

int _scanMsp(Uint8List bytes) {
  var frames = 0;
  for (var i = 0; i + 3 < bytes.length; i++) {
    if (bytes[i] != 0x24) {
      continue;
    }
    final version = bytes[i + 1];
    final direction = bytes[i + 2];
    if ((version == 0x4D || version == 0x58) &&
        (direction == 0x3C || direction == 0x3E || direction == 0x21)) {
      frames++;
    }
  }
  return frames;
}

int _scanCrsf(Uint8List bytes) {
  var frames = 0;
  var i = 0;
  while (i + 2 < bytes.length) {
    final length = bytes[i + 1];
    if (length >= 2 && length <= 64 && i + length + 2 <= bytes.length) {
      final type = bytes[i + 2];
      if (_looksLikeCrsfType(type)) {
        frames++;
        i += length + 2;
        continue;
      }
    }
    i++;
  }
  return frames;
}

bool _looksLikeCrsfType(int type) {
  return type == 0x02 ||
      type == 0x07 ||
      type == 0x08 ||
      type == 0x14 ||
      type == 0x16 ||
      type == 0x17 ||
      type == 0x1C ||
      type == 0x1D ||
      type == 0x28 ||
      type == 0x29 ||
      type == 0x2B ||
      type == 0x2D ||
      type == 0x32;
}

class _MavlinkScanResult {
  const _MavlinkScanResult(this.totalFrames, this.messageCounts);

  final int totalFrames;
  final Map<int, int> messageCounts;
}
