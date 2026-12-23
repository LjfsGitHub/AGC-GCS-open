import 'package:agc_flutter/firmware/apm/ap_arming_check_mask.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApArmingCheckMask', () {
    test('skip 0 maps to all enabled', () {
      expect(ApArmingCheckMask.enableViewFromSkipMask(0), 1);
    });

    test('skip -1 maps to all disabled', () {
      expect(ApArmingCheckMask.enableViewFromSkipMask(-1), 0);
    });

    test('only logging skipped (1024)', () {
      expect(
        ApArmingCheckMask.enableViewFromSkipMask(1024) &
            ApArmingCheckMask.logging,
        0,
      );
      expect(
        ApArmingCheckMask.enableViewFromSkipMask(1024) &
            ApArmingCheckMask.baro,
        ApArmingCheckMask.baro,
      );
    });

    test('round-trip preserves unknown skip bits', () {
      const unknown = 1 << 25;
      const skip = ApArmingCheckMask.logging | unknown;
      final view = ApArmingCheckMask.enableViewFromSkipMask(skip);
      final back = ApArmingCheckMask.skipMaskFromEnableView(
        view,
        currentSkipMask: skip,
      );
      expect(back & unknown, unknown);
      expect(back & ApArmingCheckMask.logging, ApArmingCheckMask.logging);
    });

    test('legacy all on -> skip 0', () {
      final e = ApArmingCheckMask.legacyArmingCheckToSkip(1);
      expect(e?.key, 'ARMING_SKIPCHK');
      expect(e?.value, 0);
    });

    test('legacy all off -> skip -1', () {
      final e = ApArmingCheckMask.legacyArmingCheckToSkip(0);
      expect(e?.value, -1);
    });

    test('enableViewFromParameters prefers ARMING_CHECK', () {
      final view = ApArmingCheckMask.enableViewFromParameters({
        'ARMING_CHECK': 1,
        'ARMING_SKIPCHK': 1024,
      });
      expect(view, 1);
    });

    test('enableViewFromParameters uses SKIPCHK when no CHECK', () {
      final view = ApArmingCheckMask.enableViewFromParameters({
        'ARMING_SKIPCHK': 0,
      });
      expect(view, 1);
    });
  });
}
