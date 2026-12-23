import 'package:agc_flutter/l10n/app_localizations_zh.dart';
import 'package:agc_flutter/utils/virtual_serial_bridge_localization.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inferVirtualSerialBridgeErrorCode maps Win32 error 2 to PORT_NOT_FOUND', () {
    expect(
      inferVirtualSerialBridgeErrorCode('CreateFile failed: 2'),
      'PORT_NOT_FOUND',
    );
    expect(
      inferVirtualSerialBridgeErrorCode('Port COM10 not found'),
      'PORT_NOT_FOUND',
    );
  });

  test('inferVirtualSerialBridgeErrorCode maps Win32 error 5 to ACCESS_DENIED', () {
    expect(
      inferVirtualSerialBridgeErrorCode('CreateFile failed: 5'),
      'ACCESS_DENIED',
    );
  });

  test('localizeVirtualSerialBridgeError uses l10n strings', () {
    final l10n = AppLocalizationsZh();
    expect(
      localizeVirtualSerialBridgeError(l10n, 'PORT_NOT_FOUND', 'COM99'),
      contains('COM99'),
    );
    expect(
      localizeVirtualSerialBridgeError(l10n, 'COM0COM_MISSING', 'COM10'),
      l10n.dtu4gSerialBridgeStartFailed,
    );
  });
}
