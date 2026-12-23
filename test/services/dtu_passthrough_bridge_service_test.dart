import 'package:agc_flutter/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StorageService DTU bridge defaults', () {
    test('default COM port names', () {
      expect(StorageService.defaultDtuBridgeInternalPort, 'COM10');
      expect(StorageService.defaultDtuBridgeExternalPort, 'COM11');
    });
  });
}
