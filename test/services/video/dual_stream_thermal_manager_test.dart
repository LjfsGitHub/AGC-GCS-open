import 'package:agc_flutter/services/video/dual_stream_thermal_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DualStreamThermalManager session state', () {
    final manager = DualStreamThermalManager();

    setUp(() {
      manager.state.value = const DualStreamThermalState();
    });

    test('applySession updates primary/thermal urls and pip flag', () {
      manager.applySession(
        primaryUrl: 'rtsp://primary',
        thermalUrl: 'rtsp://thermal',
        pipEnabled: true,
      );

      expect(manager.state.value.primaryUrl, 'rtsp://primary');
      expect(manager.state.value.thermalUrl, 'rtsp://thermal');
      expect(manager.state.value.isPipEnabled, isTrue);
    });

    test('thermal active and error flags can be updated independently', () {
      manager.markThermalActive(true);
      manager.setError('thermal timeout');

      expect(manager.state.value.isThermalActive, isTrue);
      expect(manager.state.value.lastError, 'thermal timeout');

      manager.clearError();
      manager.markThermalActive(false);

      expect(manager.state.value.lastError, isNull);
      expect(manager.state.value.isThermalActive, isFalse);
    });

    test('visibility/pip mode toggles keep session urls', () {
      manager.applySession(
        primaryUrl: 'rtsp://main',
        thermalUrl: 'rtsp://heat',
        pipEnabled: true,
      );

      manager.toggleThermalVisibility();
      manager.togglePipMode();

      expect(manager.state.value.isThermalVisible, isTrue);
      expect(manager.state.value.isPipMode, isTrue);
      expect(manager.state.value.primaryUrl, 'rtsp://main');
      expect(manager.state.value.thermalUrl, 'rtsp://heat');
    });
  });
}
