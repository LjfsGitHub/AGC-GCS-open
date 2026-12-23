import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/services.dart';

import 'crsf_platform.dart';

/// CRSF 参数字段读写（Android [CrsfPlugin] `paramRead` / `paramWrite`）。
class CrsfParamService {
  CrsfParamService();

  static const MethodChannel _method = MethodChannel('com.agc.groundcontrol/crsf');

  bool get isSupported => crsfUsbPlatformSupported;

  Future<Map<String, dynamic>?> paramRead({
    required int fieldIndex,
    int chunk = 0,
  }) async {
    if (!isSupported) return null;
    try {
      final raw = await _method.invokeMethod<String>('paramRead', {
        'fieldIndex': fieldIndex,
        'chunk': chunk,
      });
      if (raw == null || raw.isEmpty) return null;
      try {
        return jsonDecode(raw) as Map<String, dynamic>;
      } catch (e, st) {
        developer.log(
          'paramRead JSON decode fail fieldIndex=$fieldIndex rawLen=${raw.length}',
          name: 'AgcCrsfParam',
          error: e,
          stackTrace: st,
        );
        return {'parseError': raw};
      }
    } on PlatformException catch (e, st) {
      developer.log(
        'paramRead PlatformException fieldIndex=$fieldIndex chunk=$chunk code=${e.code} message=${e.message} details=${e.details}',
        name: 'AgcCrsfParam',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<void> paramWrite({
    required int fieldIndex,
    required int value,
  }) async {
    if (!isSupported) return;
    await _method.invokeMethod<void>('paramWrite', {
      'fieldIndex': fieldIndex,
      'value': value,
    });
  }
}
