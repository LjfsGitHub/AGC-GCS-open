import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/utils/map_tile_interaction_policy.dart';
import 'package:agc_flutter/utils/map_tile_memory_cache.dart';
import 'package:agc_flutter/utils/map_tile_payload_limits.dart';

void main() {
  group('MapTilePayloadLimits', () {
    test('accepts a payload exactly at the byte limit', () async {
      final payload = await MapTilePayloadLimits.collectStream(
        Stream<List<int>>.fromIterable([
          List<int>.filled(2, 1),
          List<int>.filled(2, 2),
        ]),
        maxBytes: 4,
      );

      expect(payload, isNotNull);
      expect(payload, Uint8List.fromList([1, 1, 2, 2]));
    });

    test('rejects an oversized stream before retaining the full payload', () async {
      final payload = await MapTilePayloadLimits.collectStream(
        Stream<List<int>>.fromIterable([
          List<int>.filled(3, 1),
          List<int>.filled(3, 2),
        ]),
        maxBytes: 4,
      );

      expect(payload, isNull);
    });
  });

  test('MapTileMemoryCache enforces entry and byte budgets with LRU eviction', () {
    final cache = MapTileMemoryCache(maxEntries: 3, maxBytes: 5);

    cache.put('a', Uint8List.fromList([1, 2, 3]));
    cache.put('b', Uint8List.fromList([4, 5, 6]));
    expect(cache.get('a'), isNull);
    expect(cache.totalBytes, 3);

    cache.put('c', Uint8List.fromList([7, 8]));
    expect(cache.totalBytes, 5);

    cache.put('d', Uint8List.fromList([9]));
    expect(cache.get('b'), isNull);
    expect(cache.get('c'), [7, 8]);
    expect(cache.get('d'), [9]);
    expect(cache.totalBytes, 3);
  });

  test('MapTileInteractionPolicy notifies listeners when gesture ends', () {
    var ended = 0;
    void listener() => ended++;
    MapTileInteractionPolicy.addGestureEndedListener(listener);
    MapTileInteractionPolicy.setUserGestureActive(true);
    MapTileInteractionPolicy.setUserGestureActive(false);
    MapTileInteractionPolicy.removeGestureEndedListener(listener);
    expect(ended, 1);
    MapTileInteractionPolicy.setUserGestureActive(false);
  });

  test('MapTileMemoryCache ignores a single item larger than the byte budget', () {
    final cache = MapTileMemoryCache(maxEntries: 3, maxBytes: 2);

    cache.put('large', Uint8List.fromList([1, 2, 3]));

    expect(cache.length, 0);
    expect(cache.totalBytes, 0);
  });
}
