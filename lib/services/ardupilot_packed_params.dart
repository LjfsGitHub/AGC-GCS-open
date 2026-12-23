import 'dart:convert';
import 'dart:typed_data';

class ArduPilotPackedParam {
  final String name;
  final double value;
  final int mavParamType;
  final double? defaultValue;

  const ArduPilotPackedParam({
    required this.name,
    required this.value,
    required this.mavParamType,
    this.defaultValue,
  });
}

class ArduPilotPackedParamFile {
  static const int _magic = 0x671b;
  static const int _magicWithDefaults = 0x671c;

  static List<ArduPilotPackedParam> decode(Uint8List bytes) {
    if (bytes.length < 6) {
      throw const FormatException('Packed parameter file is truncated');
    }
    final data = ByteData.sublistView(bytes);
    final magic = data.getUint16(0, Endian.little);
    if (magic != _magic && magic != _magicWithDefaults) {
      throw FormatException(
          'Unsupported packed parameter magic 0x${magic.toRadixString(16)}');
    }
    final expectedCount = data.getUint16(2, Endian.little);
    final totalCount = data.getUint16(4, Endian.little);
    final withDefaults = magic == _magicWithDefaults;
    final result = <ArduPilotPackedParam>[];
    var offset = 6;
    var previousName = '';

    while (offset < bytes.length) {
      while (offset < bytes.length && bytes[offset] == 0) {
        offset++;
      }
      if (offset >= bytes.length) break;
      if (offset + 2 > bytes.length) {
        throw const FormatException('Packed parameter header is truncated');
      }

      final typeAndFlags = bytes[offset++];
      final nameLengths = bytes[offset++];
      final packedType = typeAndFlags & 0x0f;
      final flags = (typeAndFlags >> 4) & 0x0f;
      final commonLength = nameLengths & 0x0f;
      final suffixLength = ((nameLengths >> 4) & 0x0f) + 1;
      final typeLength = _typeLength(packedType);
      if (commonLength > previousName.length ||
          offset + suffixLength + typeLength > bytes.length) {
        throw const FormatException('Invalid packed parameter name/value');
      }

      final suffix = ascii.decode(
        bytes.sublist(offset, offset + suffixLength),
        allowInvalid: false,
      );
      offset += suffixLength;
      final name = previousName.substring(0, commonLength) + suffix;
      final value = _decodeValue(data, offset, packedType);
      offset += typeLength;

      double? defaultValue;
      if (withDefaults) {
        if ((flags & 1) == 0) {
          defaultValue = value;
        } else {
          if (offset + typeLength > bytes.length) {
            throw const FormatException(
                'Packed parameter default value is truncated');
          }
          defaultValue = _decodeValue(data, offset, packedType);
          offset += typeLength;
        }
      }

      result.add(ArduPilotPackedParam(
        name: name,
        value: value,
        mavParamType: _mavParamType(packedType),
        defaultValue: defaultValue,
      ));
      previousName = name;
    }

    if (result.length != expectedCount || result.length > totalCount) {
      throw FormatException(
          'Packed parameter count mismatch: ${result.length}/$expectedCount '
          '(total=$totalCount)');
    }
    return result;
  }

  static int _typeLength(int type) {
    switch (type) {
      case 1:
        return 1;
      case 2:
        return 2;
      case 3:
      case 4:
        return 4;
      default:
        throw FormatException('Unsupported packed parameter type $type');
    }
  }

  static int _mavParamType(int type) {
    switch (type) {
      case 1:
        return 2; // MAV_PARAM_TYPE_INT8
      case 2:
        return 4; // MAV_PARAM_TYPE_INT16
      case 3:
        return 6; // MAV_PARAM_TYPE_INT32
      case 4:
        return 9; // MAV_PARAM_TYPE_REAL32
      default:
        throw FormatException('Unsupported packed parameter type $type');
    }
  }

  static double _decodeValue(ByteData data, int offset, int type) {
    switch (type) {
      case 1:
        return data.getInt8(offset).toDouble();
      case 2:
        return data.getInt16(offset, Endian.little).toDouble();
      case 3:
        return data.getInt32(offset, Endian.little).toDouble();
      case 4:
        return data.getFloat32(offset, Endian.little).toDouble();
      default:
        throw FormatException('Unsupported packed parameter type $type');
    }
  }
}
