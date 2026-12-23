import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/tutorial_recent_store.dart';

void main() {
  group('TutorialRecentStore', () {
    test('record 把同一本书提到最前且不产生重复', () {
      final current = <TutorialRecentEntry>[
        const TutorialRecentEntry('aet-h743-basic-inav', 200),
        const TutorialRecentEntry('aet-f405', 100),
      ];
      final updated = TutorialRecentStore.record(
        current,
        'aet-f405',
        300,
      );
      expect(updated.map((e) => e.key).toList(),
          <String>['aet-f405', 'aet-h743-basic-inav']);
      expect(updated.first.at, 300);
    });

    test('record 最多保留 maxItems 条', () {
      var current = <TutorialRecentEntry>[];
      for (var i = 0; i < 15; i++) {
        current = TutorialRecentStore.record(current, 'book-$i', i + 1);
      }
      expect(current.length, TutorialRecentStore.maxItems);
      expect(current.first.key, 'book-14');
      expect(current.last.key, 'book-5');
    });

    test('decode 容错并按时间倒序', () {
      expect(TutorialRecentStore.decode(null), isEmpty);
      expect(TutorialRecentStore.decode('not-json'), isEmpty);
      final entries = TutorialRecentStore.decode(
        '[{"key":"a","at":10},{"key":"b","at":30},{"bad":1},{"key":"c","at":20}]',
      );
      expect(entries.map((e) => e.key).toList(), <String>['b', 'c', 'a']);
    });
  });
}
