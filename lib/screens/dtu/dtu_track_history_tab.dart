import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../providers/dtu_tracking_provider.dart';
import '../../screens/map_settings_screen.dart';
import '../../services/dtu_cloud_api_service.dart';
import '../../services/dtu_gps_track_overlay.dart';
import '../../services/storage_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/coordinate_converter.dart';
import '../../utils/dtu_cloud_error_localization.dart';
import '../../utils/map_tile_layers.dart';
import '../../utils/app_text.dart';

/// 历史轨迹 Tab（地图 + 时间查询）。
class DtuTrackHistoryTab extends StatefulWidget {
  final bool compact;

  const DtuTrackHistoryTab({super.key, this.compact = false});

  @override
  State<DtuTrackHistoryTab> createState() => _DtuTrackHistoryTabState();
}

class _DtuTrackHistoryTabState extends State<DtuTrackHistoryTab> {
  /// 瓦片 provider 跨 rebuild 复用（同 INAV 的 GPS/任务页）：不传 cache 时
  /// `buildStandardMapTileLayers` 每次都会新建 `CachedTileProvider`（各带 Dio
  /// 与瓦片缓存），轨迹拖动/刷新几次就会累积。
  final Map<String, TileProvider> _tileProviders = {};
  final DtuCloudApiService _api = DtuCloudApiService();
  final StorageService _storage = StorageService();
  DateTime _from = DateTime.now().subtract(const Duration(hours: 24));
  DateTime _to = DateTime.now();
  List<DtuTrackPoint> _points = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api.init();
  }

  Future<void> _query(DtuTrackingProvider p) async {
    final imei = p.selectedImei;
    if (imei == null || imei.length != 15) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pts = await _api.getTrack(
        imei,
        from: _from,
        to: _to,
        orderAsc: true,
      );
      if (!mounted) return;
      setState(() {
        _points = pts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = localizeDtuCloudError(AppLocalizations.of(context)!, e);
      });
    }
  }

  void _showOnMainMap(DtuTrackingProvider p) {
    final imei = p.selectedImei;
    if (imei == null || _points.isEmpty) return;
    DtuGpsTrackOverlayController.instance.setTrack(imei, _points);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppText.tr('已在主地图显示历史轨迹', 'History track shown on the main map'))),
    );
  }

  List<LatLng> _mapPoints(MapSourceType mapSource) {
    return _points
        .map(
          (p) => CoordinateConverter.wgs84ForMapDisplay(
            p.lat,
            p.lon,
            mapSource,
          ),
        )
        .toList();
  }

  String _trackSourceSummary() {
    var fc = 0;
    var dtu = 0;
    for (final p in _points) {
      if (p.source.contains('fc')) {
        fc++;
      } else {
        dtu++;
      }
    }
    if (fc > 0 && dtu > 0) {
      return '${_points.length}${AppText.ui('点 · 飞控')}${fc}${AppText.ui(' · 定位')}${dtu}';
    }
    if (fc > 0) return '${_points.length}${AppText.ui('点 · 飞控GPS')}';
    return '${_points.length}${AppText.ui('点 · 模块定位')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DtuTrackingProvider>();
    final c = widget.compact;
    final mapSource =
        loadMapSourceFromStorage(_storage.getMapSourceIndex());
    final mapLayerType = _storage.getMapLayerType();
    final mapCacheEnabled = _storage.isMapCacheEnabled();
    final mapPts = _mapPoints(mapSource);
    LatLng? center;
    if (mapPts.isNotEmpty) {
      center = mapPts[mapPts.length ~/ 2];
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(c ? 6 : 12, c ? 2 : 8, c ? 6 : 12, 2),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: c ? 4 : 12,
                      vertical: c ? 4 : 8,
                    ),
                    minimumSize: Size(0, c ? 28 : 36),
                  ),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _from,
                      firstDate:
                          DateTime.now().subtract(const Duration(days: 90)),
                      lastDate: _to,
                    );
                    if (d != null && mounted) setState(() => _from = d);
                  },
                  child: Text(
                    '${AppText.ui('从 ')}${_from.month}${'/'}${_from.day}',
                    style: TextStyle(fontSize: c ? 9 : 11),
                  ),
                ),
              ),
              SizedBox(width: c ? 4 : 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: c ? 4 : 12,
                      vertical: c ? 4 : 8,
                    ),
                    minimumSize: Size(0, c ? 28 : 36),
                  ),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _to,
                      firstDate: _from,
                      lastDate: DateTime.now(),
                    );
                    if (d != null && mounted) setState(() => _to = d);
                  },
                  child: Text(
                    '${AppText.ui('至 ')}${_to.month}${'/'}${_to.day}',
                    style: TextStyle(fontSize: c ? 9 : 11),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: c ? 28 : 40,
                  minHeight: c ? 28 : 40,
                ),
                onPressed: _loading ? null : () => _query(p),
                icon: _loading
                    ? SizedBox(
                        width: c ? 16 : 20,
                        height: c ? 16 : 20,
                        child: const CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.search, size: c ? 18 : 24),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              _error!,
              style: TextStyle(color: AgcStatus.danger, fontSize: c ? 10 : 12),
            ),
          ),
        Expanded(
          child: mapPts.length >= 2
              ? FlutterMap(
                  key: ValueKey('$mapSource-$mapLayerType'),
                  options: MapOptions(
                    initialCenter: center ?? const LatLng(31.4, 120.7),
                    initialZoom: 14,
                  ),
                  children: [
                    ...buildStandardMapTileLayers(
                      mapSource: mapSource,
                      mapLayerType: mapLayerType,
                      isCacheEnabled: mapCacheEnabled,
                      tileProviderCache: _tileProviders,
                    ),
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: mapPts,
                          strokeWidth: c ? 3 : 4,
                          color: AgcStatus.warning,
                        ),
                      ],
                    ),
                  ],
                )
              : Center(
                  child: Text(
                    _points.isEmpty ? '查询历史轨迹' : AppText.ui('轨迹点不足'),
                    style: TextStyle(
                      fontSize: c ? 10 : 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
        ),
        if (_points.isNotEmpty)
          Padding(
            padding: EdgeInsets.all(c ? 6 : 12),
            child: Row(
              children: [
                Text(
                  _trackSourceSummary(),
                  style: TextStyle(fontSize: c ? 10 : 13),
                ),
                const Spacer(),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: c ? 8 : 12,
                      vertical: c ? 2 : 8,
                    ),
                    minimumSize: Size(0, c ? 28 : 36),
                  ),
                  onPressed: () => _showOnMainMap(p),
                  child: Text(
                    AppText.ui('主地图显示'),
                    style: TextStyle(fontSize: c ? 10 : 13),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
