import 'package:flutter/material.dart';
import '../services/dem_download_service.dart';
import '../services/dem_cache_service.dart';
import '../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import 'srtm_terrain_management_panel.dart';
import '../utils/app_text.dart';

/// DEM地形数据管理界面
class DemTerrainManagementScreen extends StatefulWidget {
  const DemTerrainManagementScreen({super.key});

  @override
  State<DemTerrainManagementScreen> createState() =>
      _DemTerrainManagementScreenState();
}

class _DemTerrainManagementScreenState extends State<DemTerrainManagementScreen>
    with SingleTickerProviderStateMixin {
  final DemDownloadService _downloadService = DemDownloadService();
  final DemCacheService _cacheService = DemCacheService();
  late final TabController _tabController;
  final Set<int> _visitedTabs = {0};

  List<CachedDemRegion> _cachedRegions = [];
  bool _isLoading = true;
  int _cacheSize = 0;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadStatus;

  /// 全国范围 DEM 边界（用于“下载全部”）
  static const DemBounds _fullChinaBounds = DemBounds(
    minLat: 18.0,
    maxLat: 54.0,
    minLon: 73.0,
    maxLon: 135.0,
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    _initialize();
  }

  void _onTabChanged() {
    final index = _tabController.index;
    if (_visitedTabs.contains(index)) return;
    setState(() => _visitedTabs.add(index));
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await _cacheService.init();
    await _loadCachedRegions();
    await _updateCacheSize();
  }

  Future<void> _loadCachedRegions() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final regions = await _cacheService.listCachedRegions();
      if (!mounted) return;
      setState(() {
        _cachedRegions = regions;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ [DEM管理] 加载缓存区域失败: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _updateCacheSize() async {
    final size = await _cacheService.getCacheSize();
    if (!mounted) return;
    setState(() {
      _cacheSize = size;
    });
  }

  /// 一键下载全部（全国范围 DEM）
  Future<void> _downloadAll() async {
    if (_isDownloading) return;

    final isCached = await _cacheService.isRegionCached(_fullChinaBounds);
    if (!mounted) return;
    if (isCached) {
      CustomAlert.showInfo(
        context,
        AppLocalizations.of(context)!.areaAlreadyDownloaded,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    int sizeBytes = 0;
    try {
      final response =
          await _downloadService.requestRegion(bounds: _fullChinaBounds);
      sizeBytes = response.size;
    } catch (_) {
      sizeBytes = await _downloadService.estimateRegionSize(_fullChinaBounds);
    }
    if (!mounted) return;
    final sizeMB = sizeBytes <= 0
        ? '—'
        : (sizeBytes >= 1024 * 1024 * 1024)
            ? (sizeBytes / 1024 / 1024 / 1024).toStringAsFixed(1)
            : (sizeBytes / 1024 / 1024).toStringAsFixed(0);
    final sizeStr =
        sizeBytes >= 1024 * 1024 * 1024 ? '$sizeMB GB' : '$sizeMB MB';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(localizations.downloadDemData),
          content: Text(localizations.confirmDownloadAllDemData(sizeStr)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(localizations.downloading),
            ),
          ],
        );
      },
    );
    if (!mounted) return;

    if (confirmed == true) {
      await _downloadRegion(_fullChinaBounds);
    }
  }

  Future<void> _downloadRegion(DemBounds bounds) async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadStatus = AppLocalizations.of(context)!.requestingServer;
    });

    try {
      // 下载区域DEM数据
      final filePath = await _downloadService.downloadDemRegion(
        bounds: bounds,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = progress;
            _downloadStatus = AppLocalizations.of(context)!
                .downloadingProgress((progress * 100).toStringAsFixed(1));
          });
        },
      );

      // 保存到缓存
      await _cacheService.saveDemFile(filePath, bounds);

      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _downloadProgress = 0.0;
        _downloadStatus = null;
      });

      // 刷新列表
      await _loadCachedRegions();
      await _updateCacheSize();
      if (!mounted) return;

      CustomAlert.showSuccess(
        context,
        AppLocalizations.of(context)!.demDataDownloadComplete,
        duration: const Duration(seconds: 2),
      );
    } catch (e) {
      debugPrint('❌ [DEM管理] 下载失败: $e');
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _downloadProgress = 0.0;
        _downloadStatus = null;
      });

      CustomAlert.showError(
        context,
        '${AppLocalizations.of(context)!.downloadFailed}: $e',
        duration: const Duration(seconds: 3),
      );
    }
  }

  Future<void> _deleteRegion(CachedDemRegion region) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.deleteDemData),
        content: Text(AppLocalizations.of(context)!.confirmDeleteDemDataFull(
          region.bounds.minLat.toStringAsFixed(4),
          region.bounds.maxLat.toStringAsFixed(4),
          region.bounds.minLon.toStringAsFixed(4),
          region.bounds.maxLon.toStringAsFixed(4),
          (region.size / 1024 / 1024).toStringAsFixed(2),
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.delete),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (confirmed == true) {
      final success = await _cacheService.deleteCachedRegion(region.filePath);
      if (!mounted) return;
      if (success) {
        await _loadCachedRegions();
        await _updateCacheSize();
        if (!mounted) return;
        CustomAlert.showSuccess(
          context,
          AppLocalizations.of(context)!.deleted,
          duration: const Duration(seconds: 1),
        );
      } else {
        CustomAlert.showError(
          context,
          AppLocalizations.of(context)!.deleteFailed,
          duration: const Duration(seconds: 2),
        );
      }
    }
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.clearCache),
        content:
            Text(AppLocalizations.of(context)!.confirmClearUnusedDemCacheFull),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.clearAllCache),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (confirmed == true) {
      await _cacheService.clearCache(onlyUnused: true);
      await _loadCachedRegions();
      await _updateCacheSize();
      if (!mounted) return;
      CustomAlert.showSuccess(
        context,
        AppLocalizations.of(context)!.cacheCleared,
        duration: const Duration(seconds: 2),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(AppText.tr('地形数据管理', 'Terrain data management')),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'DEM'),
            Tab(text: 'SRTM'),
          ],
        ),
        actions: [
          if (_isDownloading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) {
          return IndexedStack(
            index: _tabController.index,
            children: [
              _buildDemTabBody(scheme),
              _visitedTabs.contains(1)
                  ? const SrtmTerrainManagementPanel()
                  : const SizedBox.shrink(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDemTabBody(ColorScheme scheme) {
    return Column(
      children: [
        // 下载进度条（固定高度，便于看到）
        if (_isDownloading)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AgcStatus.info.withValues(alpha: 0.15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_downloadStatus != null)
                      Expanded(
                        child: Text(
                          _downloadStatus!,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    Text(
                      '${(_downloadProgress * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: AgcStatus.info,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 8,
                  child: LinearProgressIndicator(
                    value: _downloadProgress,
                    backgroundColor: scheme.outlineVariant,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(AgcStatus.info),
                  ),
                ),
              ],
            ),
          ),
        // 控制按钮
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ElevatedButton.icon(
                onPressed: _isDownloading ? null : _downloadAll,
                icon: const Icon(Icons.download),
                label: Text(AppLocalizations.of(context)!.downloadAllDemData),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _isDownloading ? null : _loadCachedRegions,
                icon: const Icon(Icons.refresh),
                label: Text(AppLocalizations.of(context)!.refresh),
              ),
            ],
          ),
        ),
        // 缓存信息
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLocalizations.of(context)!.cacheUsageFull(
                    (_cacheSize / 1024 / 1024).toStringAsFixed(2)),
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              TextButton(
                onPressed: _isDownloading ? null : _clearCache,
                child: Text(AppLocalizations.of(context)!.clearCache),
              ),
            ],
          ),
        ),
        const Divider(),
        // 已下载区域列表
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _cachedRegions.isEmpty
                  ? Center(
                      child: Text(
                        AppLocalizations.of(context)!.noDownloadedDemData,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _cachedRegions.length,
                      itemBuilder: (context, index) {
                        final region = _cachedRegions[index];
                        return _buildRegionItem(region);
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildRegionItem(CachedDemRegion region) {
    final scheme = Theme.of(context).colorScheme;
    final sizeMB = (region.size / 1024 / 1024).toStringAsFixed(2);
    final downloadTime = region.downloadTime;
    final lastUsed = region.lastUsedTime ?? region.downloadTime;
    final daysSinceUsed = DateTime.now().difference(lastUsed).inDays;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: scheme.surface,
      child: ListTile(
        title: Text(
          '${AppLocalizations.of(context)!.regionBounds} ${region.bounds.minLat.toStringAsFixed(2)}, ${region.bounds.maxLat.toStringAsFixed(2)}',
          style: TextStyle(color: scheme.onSurface),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              AppLocalizations.of(context)!.longitudeRangeFull(
                region.bounds.minLon.toStringAsFixed(2),
                region.bounds.maxLon.toStringAsFixed(2),
              ),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
            Text(
              AppLocalizations.of(context)!.sizeMB(sizeMB),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
            Text(
              AppLocalizations.of(context)!.downloadTimeFull(
                '${downloadTime.year}-${downloadTime.month.toString().padLeft(2, '0')}-${downloadTime.day.toString().padLeft(2, '0')}',
              ),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
            if (daysSinceUsed > 0)
              Text(
                AppLocalizations.of(context)!.daysAgoUsed(daysSinceUsed),
                style: TextStyle(
                  color: daysSinceUsed > 90
                      ? AgcStatus.warning
                      : scheme.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                ),
              ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete, color: AgcStatus.danger),
          onPressed: () => _deleteRegion(region),
        ),
      ),
    );
  }
}
