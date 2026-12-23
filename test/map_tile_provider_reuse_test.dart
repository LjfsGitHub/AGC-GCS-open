import 'package:agc_flutter/screens/map_settings_screen.dart' show MapSourceType;
import 'package:agc_flutter/utils/map_tile_layers.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

/// 瓦片 provider 复用回归。
///
/// 背景：`buildStandardMapTileLayers()` 在不传 `tileProviderCache` 时，**每次调用**
/// 都会新建 `CachedTileProvider`（各自持有 Dio + 磁盘/内存瓦片缓存）。
/// 2026-11-20 的「GPS 页内存暴涨到 1GB、界面卡死」就是这个：GPS provider 每
/// 200ms 通知一次，页面每秒重建 5 次 → 每秒新建 10 个 provider。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('传 tileProviderCache：多次构建复用同一批 provider', () {
    final cache = <String, TileProvider>{};
    List<TileLayer> build() => buildStandardMapTileLayers(
          mapSource: MapSourceType.tianditu,
          mapLayerType: 1,
          layerKeyPrefix: 'test',
          tileProviderCache: cache,
        );

    final first = build();
    final second = build();
    expect(first.length, second.length);
    expect(first, isNotEmpty);
    for (var i = 0; i < first.length; i++) {
      expect(
        identical(first[i].tileProvider, second[i].tileProvider),
        isTrue,
        reason: '第 $i 层重建了 provider（会泄漏 Dio 与瓦片缓存）',
      );
    }
    // 两种图层（底图 + 注记）各一个 provider，且不重复
    expect(cache.length, first.length);
  });

  test('不传 cache：每次都是新实例（页面必须自己持有 cache）', () {
    List<TileLayer> build() => buildStandardMapTileLayers(
          mapSource: MapSourceType.tianditu,
          mapLayerType: 1,
          layerKeyPrefix: 'test',
        );

    final a = build().first;
    final b = build().first;
    expect(identical(a.tileProvider, b.tileProvider), isFalse);
  });

  test('换地图源时 provider 也跟着换', () {
    final cache = <String, TileProvider>{};
    final vec = buildStandardMapTileLayers(
      mapSource: MapSourceType.tianditu,
      mapLayerType: 1,
      layerKeyPrefix: 'test',
      tileProviderCache: cache,
    );
    final img = buildStandardMapTileLayers(
      mapSource: MapSourceType.tianditu,
      mapLayerType: 0,
      layerKeyPrefix: 'test',
      tileProviderCache: cache,
    );
    // 底图 URL 变了（vec/img），provider 的 layerType 也不同，不能混用。
    expect(vec.first.urlTemplate, isNot(img.first.urlTemplate));
    expect(identical(vec.first.tileProvider, img.first.tileProvider), isFalse);
  });
}
