import 'package:flutter/material.dart';
import '../services/srtm_elevation_service.dart';
import '../services/dem_download_service.dart';
import '../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';

/// SRTM 瓦片管理（MAVLink 地形协议用）。
class SrtmTerrainManagementPanel extends StatefulWidget {
  const SrtmTerrainManagementPanel({super.key});

  @override
  State<SrtmTerrainManagementPanel> createState() =>
      _SrtmTerrainManagementPanelState();
}

class _SrtmTerrainManagementPanelState
    extends State<SrtmTerrainManagementPanel> {
  final SrtmElevationService _srtm = SrtmElevationService();
  List<SrtmCachedTileInfo> _tiles = [];
  bool _isLoading = true;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadStatus;
  int _cacheSizeBytes = 0;

  static const DemBounds _chinaBounds = DemBounds(
    minLat: 18.0,
    maxLat: 54.0,
    minLon: 73.0,
    maxLon: 135.0,
  );

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _isLoading = true);
    try {
      await _srtm.init();
      final tiles = await _srtm.listCachedTiles();
      final size = await _srtm.getCacheSizeBytes();
      if (mounted) {
        setState(() {
          _tiles = tiles;
          _cacheSizeBytes = size;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _prefetchChina() async {
    if (_isDownloading) return;
    final loc = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('预取中国 SRTM 地形', 'Prefetch China SRTM terrain')),
        content: Text(AppText.tr('将下载中国区域 SRTM 瓦片到本地缓存，用于无网络时地形感知。需要联网。', 'Downloads China SRTM tiles to the local cache for offline terrain awareness. Requires network.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('确认', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
      _downloadStatus = AppText.ui('下载中...');
    });

    try {
      await _srtm.prefetchRegion(
        minLat: _chinaBounds.minLat,
        maxLat: _chinaBounds.maxLat,
        minLon: _chinaBounds.minLon,
        maxLon: _chinaBounds.maxLon,
        onProgress: (p, status) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = p;
            _downloadStatus = status;
          });
        },
      );
      await _refresh();
      if (mounted) {
        CustomAlert.showSuccess(context, AppText.ui('SRTM 地形下载完成'));
      }
    } catch (e) {
      if (mounted) {
        CustomAlert.showError(context, '${loc.downloadFailed}: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadProgress = 0;
          _downloadStatus = null;
        });
      }
    }
  }

  Future<void> _clearCache() async {
    final loc = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('清除缓存', 'Clear cache')),
        content: Text(AppText.tr('确认清除所有已缓存的 SRTM 地形瓦片？', 'Clear all cached SRTM terrain tiles?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('清除全部', 'Clear all')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _srtm.clearCache();
    await _refresh();
    if (mounted) CustomAlert.showSuccess(context, loc.cacheCleared);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final sizeMb = (_cacheSizeBytes / 1024 / 1024).toStringAsFixed(2);

    return Column(
      children: [
        if (_isDownloading)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AgcStatus.info.withValues(alpha: 0.15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _downloadStatus ?? AppText.ui('下载中...'),
                  style: TextStyle(color: scheme.onSurface, fontSize: 13),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _downloadProgress),
                Text(
                  '${(_downloadProgress * 100).toStringAsFixed(1)}%',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${AppText.ui('已缓存瓦片: ')}${_tiles.length}${AppText.ui('，约 ')}${sizeMb}${' MB'}',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: _isDownloading ? null : _prefetchChina,
                icon: const Icon(Icons.download, size: 18),
                label: Text(AppText.tr('预取中国区域', 'Prefetch China region')),
              ),
              TextButton(
                onPressed: _tiles.isEmpty ? null : _clearCache,
                child: Text(loc.clearCache),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _tiles.isEmpty
                  ? Center(
                      child: Text(
                        AppText.ui('暂无缓存瓦片'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _tiles.length,
                      itemBuilder: (context, index) {
                        final t = _tiles[index];
                        final mb =
                            (t.sizeBytes / 1024 / 1024).toStringAsFixed(2);
                        return ListTile(
                          leading: const Icon(Icons.terrain),
                          title: Text(t.fileName),
                          subtitle: Text(
                            'SW: ${t.swLat}°, ${t.swLon}° · $mb MB',
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
