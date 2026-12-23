import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BatterySHelper', () {
    test('infers 6S from 23.4V customer sample', () {
      expect(BatterySHelper.inferS(23.4), 6);
      expect(BatterySHelper.cellVoltage(23.4, 6), closeTo(3.9, 0.01));
    });

    test('manual S wins over inference', () {
      expect(BatterySHelper.resolvedS(23.4, 12), 12);
      expect(BatterySHelper.cellVoltage(23.4, 12), closeTo(1.95, 0.01));
    });

    test('manual 10S 12S 14S 18S divide pack voltage', () {
      expect(BatterySHelper.options, containsAll([10, 12, 14, 18]));
      expect(BatterySHelper.resolvedS(37.0, 10), 10);
      expect(BatterySHelper.cellVoltage(37.0, 10), closeTo(3.7, 0.01));
      expect(BatterySHelper.resolvedS(44.4, 12), 12);
      expect(BatterySHelper.cellVoltage(44.4, 12), closeTo(3.7, 0.01));
      expect(BatterySHelper.resolvedS(51.8, 14), 14);
      expect(BatterySHelper.cellVoltage(51.8, 14), closeTo(3.7, 0.01));
      expect(BatterySHelper.resolvedS(66.6, 18), 18);
      expect(BatterySHelper.cellVoltage(66.6, 18), closeTo(3.7, 0.01));
    });

    test('auto infers 14S and 18S from nominal pack voltage', () {
      expect(BatterySHelper.inferS(51.8), 14);
      expect(BatterySHelper.inferS(66.6), 18);
    });

    test('auto cannot infer a single cell', () {
      expect(BatterySHelper.inferS(3.9), isNull);
      expect(BatterySHelper.cellVoltage(3.9, 0), isNull);
    });

    test('6S 22V manual SOC matches customer expectation (~20%)', () {
      expect(BatterySHelper.estimateSocPercent(22.0, 6), inInclusiveRange(20, 26));
      expect(
        BatterySHelper.displayRemainingPercent(
          totalVolts: 22.0,
          selectedS: 6,
          fcRemaining: 100,
        ),
        inInclusiveRange(20, 26),
      );
    });

    test('auto mode rejects FC 100% when voltage implies low SOC', () {
      expect(
        BatterySHelper.displayRemainingPercent(
          totalVolts: 22.0,
          selectedS: 0,
          fcRemaining: 100,
        ),
        inInclusiveRange(20, 26),
      );
    });
  });

  group('TelemetryHudTopBarConfig order', () {
    test('reorder moves voltage to the front of enabled items', () async {
      final cfg = TelemetryHudTopBarConfig();
      await cfg.setEnabled(TelemetryHudMetric.voltage, true);
      final from = cfg.allOrdered.indexOf(TelemetryHudMetric.voltage);
      expect(from, greaterThan(0));
      await cfg.reorder(from, 0);
      expect(cfg.allOrdered.first, TelemetryHudMetric.voltage);
      expect(cfg.enabledOrdered.first, TelemetryHudMetric.voltage);
    });

    test('reordering disabled metrics does not notify HUD listeners', () async {
      final cfg = TelemetryHudTopBarConfig();
      final from = cfg.allOrdered.indexOf(TelemetryHudMetric.pitch);
      expect(from, greaterThan(0));
      expect(cfg.isEnabled(TelemetryHudMetric.pitch), isFalse);
      final sig = cfg.hudSignature;
      var notified = 0;
      cfg.addListener(() => notified++);
      await cfg.moveBy(from, -1);
      expect(cfg.hudSignature, sig);
      expect(notified, 0);
    });

    test('new optional metrics stay off by default', () {
      const extras = [
        TelemetryHudMetric.throttle,
        TelemetryHudMetric.verticalSpeed,
        TelemetryHudMetric.homeDistance,
        TelemetryHudMetric.waypoint,
        TelemetryHudMetric.gpsHdop,
        TelemetryHudMetric.consumedMah,
        TelemetryHudMetric.pitch,
        TelemetryHudMetric.roll,
        TelemetryHudMetric.rangefinder,
        TelemetryHudMetric.xtrack,
        TelemetryHudMetric.cpuLoad,
      ];
      expect(TelemetryHudTopBarConfig.defaults, isNot(containsAll(extras)));
      final cfg = TelemetryHudTopBarConfig();
      for (final m in extras) {
        expect(cfg.isEnabled(m), isFalse);
        expect(cfg.allOrdered, contains(m));
      }
    });
  });
}
