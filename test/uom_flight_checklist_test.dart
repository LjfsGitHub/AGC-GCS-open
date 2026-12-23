import 'package:agc_flutter/features/uom/uom_flight_checklist.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('flight checklist markdown contains key sections', () {
    final md = UomFlightChecklist.toMarkdown();
    expect(md.contains('A. Pre-flight Preparation'), isTrue);
    expect(md.contains('B. Flight Stage'), isTrue);
    expect(md.contains('C. Offline-to-Online Replay'), isTrue);
    expect(md.contains('D. Test Wrap-up'), isTrue);
  });
}
