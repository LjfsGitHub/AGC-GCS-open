import 'dart:typed_data';
import '../utils/mavlink_field_catalog.dart';

class DecodedField {
  final String name;
  final String type;
  final String displayValue;

  const DecodedField({
    required this.name,
    required this.type,
    required this.displayValue,
  });
}

class MavlinkPayloadDecoder {
  static List<DecodedField> decode(int messageId, Uint8List payload) {
    final meta = lookupMavlinkMessageMeta(messageId);
    if (meta == null) {
      return [
        DecodedField(
          name: 'payload_hex',
          type: 'bytes',
          displayValue: _hex(payload),
        ),
      ];
    }
    final bd = ByteData.sublistView(payload);
    final out = <DecodedField>[];
    for (final f in meta.fields) {
      if (f.offset >= payload.length) continue;
      try {
        out.add(DecodedField(
          name: f.name,
          type: f.type.name,
          displayValue: _read(bd, f, payload.length),
        ));
      } catch (_) {
        out.add(DecodedField(name: f.name, type: f.type.name, displayValue: '?'));
      }
    }
    return out;
  }

  static String _read(ByteData bd, MavlinkFieldMeta f, int payloadLen) {
    switch (f.type) {
      case MavlinkFieldType.uint8:
        return bd.getUint8(f.offset).toString();
      case MavlinkFieldType.int8:
        return bd.getInt8(f.offset).toString();
      case MavlinkFieldType.uint16:
        return bd.getUint16(f.offset, Endian.little).toString();
      case MavlinkFieldType.int16:
        return bd.getInt16(f.offset, Endian.little).toString();
      case MavlinkFieldType.uint32:
        return bd.getUint32(f.offset, Endian.little).toString();
      case MavlinkFieldType.int32:
        return bd.getInt32(f.offset, Endian.little).toString();
      case MavlinkFieldType.uint64:
        return bd.getUint64(f.offset, Endian.little).toString();
      case MavlinkFieldType.int64:
        return bd.getInt64(f.offset, Endian.little).toString();
      case MavlinkFieldType.float:
        return bd.getFloat32(f.offset, Endian.little).toStringAsFixed(6);
      case MavlinkFieldType.double:
        if (f.offset + 8 > payloadLen) return '?';
        return bd.getFloat64(f.offset, Endian.little).toStringAsFixed(6);
    }
  }

  static String _hex(Uint8List payload) {
    final sb = StringBuffer();
    for (var i = 0; i < payload.length; i++) {
      if (i > 0) sb.write(' ');
      sb.write(payload[i].toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
