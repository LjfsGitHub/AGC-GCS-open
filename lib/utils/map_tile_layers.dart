import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../config/app_config.dart';
import '../config/app_performance_hints.dart';
import '../providers/cached_tile_provider.dart';
import '../screens/map_settings_screen.dart';

final Map<String, String> _tiandituTileHeaders = {
  'Referer': 'https://www.tianditu.gov.cn/',
  // 天地图对非浏览器 UA 偶发 418（反爬），带上常见浏览器 UA 更稳。
  'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
};

/// 与主地图一致的底图瓦片（天地图 / 高德 / 谷歌）。
List<TileLayer> buildStandardMapTileLayers({
  required MapSourceType mapSource,
  required int mapLayerType,
  bool isCacheEnabled = false,
  String? layerKeyPrefix,
  TileBuilder? tileBuilder,
  Map<String, TileProvider>? tileProviderCache,
  int? panBuffer,
  int? keepBuffer,
}) {
  final effectivePanBuffer = panBuffer ?? AppPerformanceHints.tilePanBuffer;
  final effectiveKeepBuffer = keepBuffer ?? AppPerformanceHints.tileKeepBuffer;
  final source = _mapSourceString(mapSource);
  final layerType = mapLayerType == 0 ? 'img' : 'vec';
  final cachePrefix = layerKeyPrefix ?? 'std';
  final tiandituHeaders =
      mapSource == MapSourceType.tianditu ? _tiandituTileHeaders : null;

  TileProvider tileProvider(String layerKey) {
    final cacheKey = '${source}_${layerKey}_$isCacheEnabled';
    if (tileProviderCache != null) {
      return tileProviderCache.putIfAbsent(cacheKey, () {
        return CachedTileProvider(
          source: source,
          layerType: layerKey,
          requestHeaders: tiandituHeaders,
        );
      });
    }
    return CachedTileProvider(
      source: source,
      layerType: layerKey,
      requestHeaders: tiandituHeaders,
    );
  }

  TileLayer makeLayer({
    required String keySuffix,
    required String urlTemplate,
    required List<String> subdomains,
    required TileProvider provider,
  }) {
    return TileLayer(
      key: ValueKey('${cachePrefix}_$keySuffix'),
      urlTemplate: urlTemplate,
      subdomains: subdomains,
      userAgentPackageName: 'com.agc.groundcontrol',
      maxNativeZoom: AppConfig.mapTileNativeMaxZoom,
      maxZoom: AppConfig.mapInteractionMaxZoom,
      minZoom: 3,
      panBuffer: effectivePanBuffer,
      keepBuffer: effectiveKeepBuffer,
      evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
      tileProvider: provider,
      tileBuilder: tileBuilder,
    );
  }

  switch (mapSource) {
    case MapSourceType.tianditu:
      final layers = <TileLayer>[
        makeLayer(
          keySuffix: 'base_${mapLayerType}_$isCacheEnabled',
          urlTemplate: _tiandituBaseUrl(mapLayerType),
          subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
          provider: tileProvider(layerType),
        ),
      ];
      if (AppPerformanceHints.tiandituLabelLayerEnabled) {
        layers.add(
          makeLayer(
            keySuffix: 'label_${mapLayerType}_$isCacheEnabled',
            urlTemplate: _tiandituLabelUrl(mapLayerType),
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
            provider: tileProvider('${layerType}_label'),
          ),
        );
      }
      return layers;
    case MapSourceType.google:
      return [
        makeLayer(
          keySuffix: 'google_${mapLayerType}_$isCacheEnabled',
          urlTemplate: _googleUrl(mapLayerType),
          subdomains: const ['0', '1', '2', '3'],
          provider: tileProvider(layerType),
        ),
      ];
    case MapSourceType.gaode:
      return [
        makeLayer(
          keySuffix: 'gaode_${mapLayerType}_$isCacheEnabled',
          urlTemplate: _gaodeUrl(mapLayerType),
          subdomains: const ['01', '02', '03', '04'],
          provider: tileProvider(layerType),
        ),
      ];
  }
}

int loadMapLayerTypeFromStorage(int? savedLayerType) {
  if (savedLayerType == null) {
    return AppConfig.defaultMapLayerType;
  }
  if (savedLayerType == 0 || savedLayerType == 1) {
    return savedLayerType;
  }
  // 兼容旧版/其它界面可能写入的 2（矢量）
  return savedLayerType == 2 ? 1 : AppConfig.defaultMapLayerType;
}

MapSourceType loadMapSourceFromStorage(int? savedIndex) {
  if (savedIndex != null &&
      savedIndex >= 0 &&
      savedIndex < MapSourceType.values.length) {
    return MapSourceType.values[savedIndex];
  }
  return MapSourceType.tianditu;
}

String _mapSourceString(MapSourceType t) {
  switch (t) {
    case MapSourceType.tianditu:
      return 'tianditu';
    case MapSourceType.google:
      return 'google';
    case MapSourceType.gaode:
      return 'gaode';
  }
}

String _googleUrl(int layerType) {
  final lyrs = layerType == 0 ? 's' : 'm';
  return 'https://mt{s}.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
}

String _gaodeUrl(int layerType) {
  if (layerType == 0) {
    return 'https://webst{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}';
  }
  return 'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}';
}

String _tiandituBaseUrl(int layerType) {
  const key = AppConfig.tiandituKey;
  final t = layerType == 0 ? 'img' : 'vec';
  return 'https://t{s}.tianditu.gov.cn/${t}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$t&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
}

String _tiandituLabelUrl(int layerType) {
  const key = AppConfig.tiandituKey;
  final labelType = layerType == 0 ? 'cia' : 'cva';
  return 'https://t{s}.tianditu.gov.cn/${labelType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$labelType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
}
