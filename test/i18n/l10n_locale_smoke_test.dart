import 'dart:ui';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('l10n locale smoke', () {
    Future<AppLocalizations> load(Locale locale) =>
        AppLocalizations.delegate.load(locale);

    test('loads zh_CN strings', () async {
      final l10n = await load(const Locale('zh', 'CN'));
      expect(l10n.communicationNotConnected, isNotEmpty);
      expect(l10n.missionEmptyCannotSave, isNotEmpty);
      expect(l10n.rcCalibrationNotConnectedStart, isNotEmpty);
      expect(
        l10n.motorTestPercentBelowSpinArmWarning(12, 15),
        contains('15'),
      );
    });

    test('loads en strings', () async {
      final l10n = await load(const Locale('en'));
      expect(l10n.communicationNotConnected, isNotEmpty);
      expect(l10n.missionEmptyCannotSave, isNotEmpty);
      expect(l10n.rcCalibrationNotConnectedStart, isNotEmpty);
      expect(
        l10n.waypointInputError('boom'),
        contains('boom'),
      );
    });

    test('loads zh_TW strings', () async {
      final l10n = await load(const Locale('zh', 'TW'));
      expect(l10n.communicationNotConnected, isNotEmpty);
      expect(l10n.missionEmptyCannotSave, isNotEmpty);
      expect(l10n.rcCalibrationNotConnectedStart, isNotEmpty);
      expect(
        l10n.rcCalibrationSaveChannelFailed('1'),
        contains('1'),
      );
    });
  });
}
