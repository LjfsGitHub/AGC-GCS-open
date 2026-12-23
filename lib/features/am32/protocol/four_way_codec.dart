import 'dart:typed_data';

enum FourWayCommand {
  interfaceTestAlive(0x30),
  protocolGetVersion(0x31),
  interfaceGetName(0x32),
  interfaceGetVersion(0x33),
  interfaceExit(0x34),
  deviceReset(0x35),
  deviceInitFlash(0x37),
  deviceEraseAll(0x38),
  devicePageErase(0x39),
  deviceRead(0x3A),
  deviceWrite(0x3B),
  deviceC2ckLow(0x3C),
  deviceReadEEprom(0x3D),
  deviceWriteEEprom(0x3E),
  interfaceSetMode(0x3F);

  final int code;
  const FourWayCommand(this.code);
}

enum FourWayAck {
  ok(0x00),
  unknownError(0x01),
  invalidCmd(0x02),
  invalidCrc(0x03),
  verifyError(0x04),
  deviceInvalidCommand(0x05),
  deviceCommandFailed(0x06),
  deviceUnknownError(0x07),
  invalidChannel(0x08),
  invalidParam(0x09),
  deviceGeneralError(0x0F);

  final int code;
  const FourWayAck(this.code);
}

class FourWayResponse {
  final int command;
  final int address;
  final int ack;
  final int checksum;
  final Uint8List params;

  FourWayResponse({
    required this.command,
    required this.address,
    required this.ack,
    required this.checksum,
    required this.params,
  });

  bool get isOk => ack == FourWayAck.ok.code;
}

abstract final class FourWayCodec {
  static int crc16XmodemUpdate(int crc, int byte) {
    const poly = 0x1021;
    crc ^= byte << 8;
    for (var i = 0; i < 8; i++) {
      if ((crc & 0x8000) != 0) {
        crc = ((crc << 1) ^ poly) & 0xFFFF;
      } else {
        crc = (crc << 1) & 0xFFFF;
      }
    }
    return crc & 0xFFFF;
  }

  static Uint8List makePackage(
    FourWayCommand cmd,
    List<int> params,
    int address,
  ) {
    final p = params.isEmpty ? [0] : List<int>.from(params);
    if (p.length > 256) {
      throw ArgumentError('Too many parameters');
    }
    final out = Uint8List(7 + p.length);
    out[0] = 0x2F;
    out[1] = cmd.code;
    out[2] = (address >> 8) & 0xFF;
    out[3] = address & 0xFF;
    out[4] = p.length == 256 ? 0 : p.length;
    for (var i = 0; i < p.length; i++) {
      out[5 + i] = p[i];
    }
    var checksum = 0;
    for (var i = 0; i < 5 + p.length; i++) {
      checksum = crc16XmodemUpdate(checksum, out[i]);
    }
    out[5 + p.length] = (checksum >> 8) & 0xFF;
    out[6 + p.length] = checksum & 0xFF;
    return out;
  }

  static FourWayResponse parseMessage(Uint8List view) {
    const fourWayIf = 0x2E;
    if (view.isEmpty || view[0] != fourWayIf) {
      throw FormatException('invalid four-way start ${view.isEmpty ? -1 : view[0]}');
    }
    if (view.length < 9) {
      throw FormatException('NotEnoughDataError');
    }
    var paramCount = view[4];
    if (paramCount == 0) paramCount = 256;
    if (view.length < 8 + paramCount) {
      throw FormatException('NotEnoughDataError');
    }
    final params = Uint8List.fromList(view.sublist(5, 5 + paramCount));
    final ack = view[5 + paramCount];
    final checksum = (view[6 + paramCount] << 8) | view[7 + paramCount];
    var calculated = 0;
    for (var i = 0; i < 6 + paramCount; i++) {
      calculated = crc16XmodemUpdate(calculated, view[i]);
    }
    if (checksum != calculated) {
      throw FormatException(
          'checksum mismatch recv=$checksum calc=$calculated');
    }
    return FourWayResponse(
      command: view[1],
      address: (view[2] << 8) | view[3],
      ack: ack,
      checksum: checksum,
      params: params,
    );
  }

  /// Find a complete 0x2E response in [buffer].
  static FourWayResponse? findResponse(Uint8List buffer) {
    for (var i = 0; i < buffer.length; i++) {
      if (buffer[i] != 0x2E) continue;
      try {
        return parseMessage(Uint8List.fromList(buffer.sublist(i)));
      } catch (_) {
        continue;
      }
    }
    return null;
  }
}
