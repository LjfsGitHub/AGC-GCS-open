import 'dart:typed_data';

import '../model/eeprom_layout.dart';

/// Decode / encode AM32 settings blob (0xB8 bytes).
class Am32SettingsCodec {
  static Map<String, Object?> bufferToSettings(
    Uint8List buffer,
    int layoutRevision,
  ) {
    final out = <String, Object?>{};
    for (final entry in Am32EepromLayout.fields.entries) {
      final key = entry.key;
      final def = entry.value;
      if (!Am32EepromLayout.fieldVisible(key, layoutRevision)) continue;
      if (def.offset + def.size > buffer.length) continue;
      if (key == 'STARTUP_MELODY') {
        final slice = buffer.sublist(def.offset, def.offset + def.size);
        final zero = slice.indexOf(0);
        final end = zero >= 0 ? zero : def.size;
        out[key] = String.fromCharCodes(slice.sublist(0, end));
      } else if (def.size == 1) {
        out[key] = buffer[def.offset];
      } else {
        out[key] = Uint8List.fromList(
          buffer.sublist(def.offset, def.offset + def.size),
        );
      }
    }
    return out;
  }

  static Uint8List objectToSettingsArray(
    Map<String, Object?> settings,
    int layoutRevision,
  ) {
    final buffer = Uint8List(Am32EepromLayout.layoutSize);
    for (final entry in Am32EepromLayout.fields.entries) {
      final key = entry.key;
      final def = entry.value;
      if (!Am32EepromLayout.fieldVisible(key, layoutRevision)) continue;
      final value = settings[key];
      if (value == null) continue;
      if (key == 'STARTUP_MELODY') {
        final str = value.toString();
        final bytes = str.codeUnits;
        final len = bytes.length.clamp(0, def.size);
        buffer.setRange(def.offset, def.offset + len, bytes);
      } else if (def.size == 1 && value is num) {
        buffer[def.offset] = value.toInt() & 0xFF;
      } else if (value is Uint8List && value.length >= def.size) {
        buffer.setRange(def.offset, def.offset + def.size, value);
      } else if (value is List<int>) {
        buffer.setRange(
          def.offset,
          def.offset + def.size,
          value.take(def.size),
        );
      }
    }
    return buffer;
  }

  static bool settingsEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
