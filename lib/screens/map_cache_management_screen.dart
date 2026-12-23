import 'dart:convert';

import 'package:flutter/material.dart';
import '../services/map_tile_cache_service.dart';
import '../services/storage_service.dart';
import '../utils/custom_alert.dart';
import '../utils/offline_map_package_ui.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import 'offline_map_download_screen.dart';
import '../utils/app_text.dart';

/// 地图缓存管理界面（AGC 扁平实色，嵌入式 300px 面板）。
class MapCacheManagementScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const MapCacheManagementScreen({super.key, this.onBack});

  @override
  State<MapCacheManagementScreen> createState() =>
      _MapCacheManagementScreenState();
}

class _MapCacheManagementScreenState extends State<MapCacheManagementScreen> {
  final MapTileCacheService _cacheService = MapTileCacheService();
  final StorageService _storage = StorageService();

  int _cacheSize = 0;
  int _cacheFileCount = 0;
  bool _isLoading = true;
  bool _isClearing = false;
  bool _isImporting = false;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _loadCacheInfo();
  }

  Future<void> _loadCacheInfo() async {
    setState(() => _isLoading = true);
    try {
      await _cacheService.init();
      final size = await _cacheService.getCacheSize();
      final count = await _cacheService.getCacheFileCount();
      if (!mounted) return;
      setState(() {
        _cacheSize = size;
        _cacheFileCount = count;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      debugPrint(
          '${AppLocalizations.of(context)!.loadCacheInformationFailed}: $e');
      setState(() => _isLoading = false);
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  Future<void> _cleanExpiredCache() async {
    setState(() => _isClearing = true);
    try {
      await _cacheService.cleanExpiredCache();
      await _loadCacheInfo();
      if (mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.clearExpiredCache,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!mounted) return;
      debugPrint(
          '${AppLocalizations.of(context)!.clearExpiredCacheFailed}: $e');
      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.clearFailedError}: $e',
            duration: const Duration(seconds: 2));
      }
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  Future<void> _clearAllCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.clearAllCache),
        content: Text(AppLocalizations.of(context)!.confirmClearAllCache),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              AppLocalizations.of(context)!.confirm,
              style: const TextStyle(color: AgcStatus.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    if (!mounted) return;
    setState(() => _isClearing = true);
    try {
      await _cacheService.clearAllCache();
      await _loadCacheInfo();
      if (mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.allCacheCleared,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!mounted) return;
      debugPrint('${AppLocalizations.of(context)!.clearAllCacheFailed}: $e');
      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.clearFailedError}: $e',
            duration: const Duration(seconds: 2));
      }
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  Future<void> _importOfflineMapPackage() async {
    setState(() => _isImporting = true);
    try {
      await OfflineMapPackageUi.importPackage(
        context,
        onCompleted: _loadCacheInfo,
      );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadOfflineRegionRecords() async {
    await _storage.init();
    final raw = _storage.getString('offline_map_regions_v1');
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _exportOfflineMapPackage() async {
    if (!mounted) return;
    setState(() => _isExporting = true);
    try {
      final l10n = AppLocalizations.of(context)!;
      final regions = await _loadOfflineRegionRecords();
      if (!mounted) return;
      if (regions.isEmpty) {
        CustomAlert.showWarning(
          context,
          l10n.offlineMapNoDownloadedRegions,
          duration: const Duration(seconds: 2),
        );
        return;
      }

      final region = regions.length == 1
          ? regions.first
          : await _showExportRegionPicker(regions);
      if (!mounted || region == null) return;

      await OfflineMapPackageUi.exportRegion(context, region);
      await _loadCacheInfo();
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<Map<String, dynamic>?> _showExportRegionPicker(
    List<Map<String, dynamic>> regions,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(l10n.offlineMapExportPackage),
          content: SizedBox(
            width: double.maxFinite,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: regions.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (ctx, index) {
                  final region = regions[index];
                  final source = _regionSourceLabel(region['mapSource']);
                  final zoomMin = (region['zoomMin'] ?? '').toString();
                  final zoomMax = (region['zoomMax'] ?? '').toString();
                  final createdAt = (region['createdAt'] ?? '').toString();
                  final totalRequests =
                      (region['totalRequests'] ?? '').toString();
                  return ListTile(
                    leading: const Icon(Icons.map_outlined),
                    title: Text('$source  z$zoomMin-$zoomMax'),
                    subtitle: Text(
                      '${l10n.offlineMapRegionTime}: $createdAt\n'
                      '${l10n.offlineMapRegionRequests}: $totalRequests',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.of(ctx).pop(region),
                  );
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(l10n.cancel),
            ),
          ],
        );
      },
    );
  }

  String _regionSourceLabel(Object? value) {
    final index = (value as num?)?.toInt();
    switch (index) {
      case 1:
        return 'Google';
      case 2:
        return 'Gaode';
      default:
        return 'Tianditu';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AgcPageScaffold(
      title: l10n.mapCacheManagement,
      embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
      onBack: widget.onBack,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AgcSpacing.md,
                vertical: AgcSpacing.sm,
              ),
              children: [
                AgcSettingsSection(
                  title: l10n.cacheInformation,
                  children: [
                    AgcParameterRow(
                      name: l10n.cacheSize,
                      value: _formatFileSize(_cacheSize),
                    ),
                    AgcParameterRow(
                      name: _cacheFileCountLabel(l10n),
                      value: l10n.cacheFileCount(_cacheFileCount),
                    ),
                    if (_cacheService.cacheDir != null)
                      AgcParameterRow(
                        name: l10n.cachePath,
                        value: _cacheService.cacheDir!.path,
                      ),
                  ],
                ),
                AgcSettingsSection(
                  title: l10n.cacheOperations,
                  children: [
                    AgcSettingsTile(
                      icon: Icons.cleaning_services,
                      title: l10n.clearExpiredCache30Days,
                      onTap: _isClearing ? null : _cleanExpiredCache,
                    ),
                    AgcSettingsTile(
                      icon: Icons.delete_forever,
                      accentColor: AgcStatus.danger,
                      title: l10n.clearAllCache,
                      onTap: _isClearing ? null : _clearAllCache,
                    ),
                    AgcSettingsTile(
                      icon: Icons.refresh,
                      title: l10n.refreshCacheInformation,
                      onTap: _isClearing ? null : _loadCacheInfo,
                    ),
                    AgcSettingsTile(
                      icon: Icons.download_for_offline,
                      title: l10n.offlineMapDownload,
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: _isClearing || _isImporting || _isExporting
                          ? null
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const OfflineMapDownloadScreen(),
                                ),
                              ),
                    ),
                    AgcSettingsTile(
                      icon: Icons.folder_zip,
                      title: l10n.offlineMapImportPackage,
                      onTap: _isClearing || _isImporting || _isExporting
                          ? null
                          : _importOfflineMapPackage,
                    ),
                    AgcSettingsTile(
                      icon: Icons.upload_file,
                      title: l10n.offlineMapExportPackage,
                      onTap: _isClearing || _isImporting || _isExporting
                          ? null
                          : _exportOfflineMapPackage,
                    ),
                  ],
                ),
                if (_isClearing || _isImporting || _isExporting)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AgcSpacing.md),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                AgcSettingsSection(
                  title: l10n.description,
                  accentColor: AgcPalette.secondary,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AgcSpacing.lg),
                      child: Text(
                        l10n.cacheInfoDescription,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              height: 1.5,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  String _cacheFileCountLabel(AppLocalizations l10n) {
    final locale = l10n.localeName;
    if (locale.startsWith('en')) return 'Cache File Count';
    if (locale.startsWith('zh_TW') || locale.startsWith('zh-TW')) {
      return AppText.ui('快取檔案數');
    }
    return AppText.ui('缓存文件数');
  }
}
