import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mission_item_altitude_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MissionItemAltitudeDisplay', () {
    late AppLocalizations l10n;

    setUp(() async {
      l10n = await AppLocalizations.delegate.load(const Locale('zh'));
    });

    test('frame 3 shows relative label and MSL hint when home known', () {
      final item = MissionItem.waypoint(
        seq: 1,
        latitude: 30,
        longitude: 120,
        altitude: 80,
      );
      expect(MissionItemAltitudeDisplay.isRelativeFrame(item.frame), isTrue);
      final text = MissionItemAltitudeDisplay.listRowText(
        item,
        l10n,
        homeAltitudeMsl: 83,
      );
      expect(text, contains('相对高度'));
      expect(text, contains('80.0m'));
      expect(text, contains('163'));
      expect(text, contains('绝对高度'));
    });

    test('frame 6 is relative (GLOBAL_RELATIVE_ALT_INT)', () {
      final item = MissionItem(
        seq: 2,
        command: 16,
        frame: 6,
        x: 300000000,
        y: 1200000000,
        z: 50,
      );
      expect(MissionItemAltitudeDisplay.isRelativeFrame(6), isTrue);
      expect(MissionItemAltitudeDisplay.isAbsoluteFrame(6), isFalse);
      expect(
        MissionItemAltitudeDisplay.labelFor(l10n, frame: 6),
        l10n.relativeAltitude,
      );
    });

    test('frame 0 home uses absolute label without MSL hint', () {
      final item = MissionItem(
        seq: 0,
        command: 16,
        frame: 0,
        x: 300000000,
        y: 1200000000,
        z: 83,
      );
      final text = MissionItemAltitudeDisplay.listRowText(item, l10n);
      expect(text, contains('绝对高度'));
      expect(text, contains('83.0m'));
      expect(text, isNot(contains('≈')));
    });

    test('frame 10 uses terrain label', () {
      expect(
        MissionItemAltitudeDisplay.labelFor(l10n, frame: 10),
        l10n.terrainAltitudeM,
      );
    });
  });
}
