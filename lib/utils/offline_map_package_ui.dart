import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/offline_map_package_manifest.dart';
import '../services/map_tile_cache_service.dart';
import '../services/map_tile_package_service.dart';
import 'custom_alert.dart';

/// 离线地图包导入/导出 UI 辅助。
class OfflineMapPackageUi {
  OfflineMapPackageUi._();

  static final MapTilePackageService _service = MapTilePackageService();

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// 选择并导入离线地图包。成功返回 true。
  static Future<bool> importPackage(
    BuildContext context, {
    VoidCallback? onCompleted,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'agcmap'],
      dialogTitle: l10n.offlineMapPackageSelectFile,
    );
    if (picked == null || picked.files.isEmpty) return false;
    final path = picked.files.single.path;
    if (path == null || path.isEmpty) return false;
    if (!context.mounted) return false;

    final manifest = await _service.readManifestFromZip(path);
    if (manifest == null) {
      if (context.mounted) {
        CustomAlert.showError(context, l10n.offlineMapPackageInvalid);
      }
      return false;
    }

    final skipExisting = await _showImportConfirmDialog(context, manifest);
    if (skipExisting == null) return false;
    if (!context.mounted) return false;

    final result = await _runWithProgressDialog<MapTilePackageImportResult>(
      context,
      title: l10n.offlineMapPackageImporting,
      task: (onProgress) => _service.importPackage(
        zipPath: path,
        skipExisting: skipExisting,
        onProgress: onProgress,
      ),
    );

    if (!context.mounted || result == null) return false;

    if (result.success) {
      onCompleted?.call();
      if (result.tileCountMismatch) {
        CustomAlert.showWarning(
          context,
          l10n.offlineMapPackageTileCountMismatch,
          duration: const Duration(seconds: 3),
        );
      } else {
        CustomAlert.showSuccess(
          context,
          l10n.offlineMapPackageImportCompleted,
          duration: const Duration(seconds: 2),
        );
      }
      return true;
    }

    CustomAlert.showError(
      context,
      '${l10n.offlineMapPackageImportFailed}: ${result.error ?? ''}',
    );
    return false;
  }

  /// 导出区域为 `.agcmap.zip`。成功返回 true。
  static Future<bool> exportRegion(
    BuildContext context,
    Map<String, dynamic> regionRecord,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final exportMode = await _showExportModeDialog(context);
    if (exportMode == null) return false;
    if (!context.mounted) return false;

    final id = (regionRecord['id'] ?? 'region').toString();
    final suggestedName = 'agc_map_$id.agcmap.zip';

    if (_saveFileRequiresBytes) {
      final result = await _runWithProgressDialog<MapTilePackageBuildResult>(
        context,
        title: l10n.offlineMapPackageExporting,
        task: (onProgress) => _service.buildRegionPackageBytes(
          regionRecord: regionRecord,
          exportMode: exportMode,
          onProgress: onProgress,
        ),
      );
      if (!context.mounted || result == null) return false;

      if (!result.success || result.bytes == null) {
        _showExportError(context, l10n, result.error);
        return false;
      }

      String? savedPath;
      try {
        savedPath = await FilePicker.platform.saveFile(
          dialogTitle: l10n.offlineMapPackageSaveFile,
          fileName: suggestedName,
          type: FileType.custom,
          allowedExtensions: const ['zip'],
          bytes: result.bytes,
        );
      } catch (e) {
        if (context.mounted) {
          _showExportError(context, l10n, e.toString());
        }
        return false;
      }

      if (savedPath == null || savedPath.isEmpty) return false;
      if (!context.mounted) return false;
      CustomAlert.showSuccess(
        context,
        l10n.offlineMapPackageExportCompleted,
        duration: const Duration(seconds: 2),
      );
      return true;
    }

    String? outputPath;
    try {
      outputPath = await FilePicker.platform.saveFile(
        dialogTitle: l10n.offlineMapPackageSaveFile,
        fileName: suggestedName,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
    } catch (e) {
      if (context.mounted) {
        _showExportError(context, l10n, e.toString());
      }
      return false;
    }
    if (outputPath == null || outputPath.isEmpty) return false;
    if (!context.mounted) return false;
    final resolvedOutputPath = outputPath;

    final result = await _runWithProgressDialog<MapTilePackageExportResult>(
      context,
      title: l10n.offlineMapPackageExporting,
      task: (onProgress) => _service.exportRegion(
        regionRecord: regionRecord,
        outputPath: resolvedOutputPath,
        exportMode: exportMode,
        onProgress: onProgress,
      ),
    );

    if (!context.mounted || result == null) return false;

    if (result.success) {
      CustomAlert.showSuccess(
        context,
        l10n.offlineMapPackageExportCompleted,
        duration: const Duration(seconds: 2),
      );
      return true;
    }

    _showExportError(context, l10n, result.error);
    return false;
  }

  static bool get _saveFileRequiresBytes =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static void _showExportError(
    BuildContext context,
    AppLocalizations l10n,
    String? error,
  ) {
    final message = error == 'no tiles found'
        ? l10n.offlineMapPackageNoTiles
        : '${l10n.offlineMapPackageExportFailed}: ${error ?? ''}';
    CustomAlert.showError(context, message);
  }

  static Future<MapTileRegionExportMode?> _showExportModeDialog(
    BuildContext context,
  ) {
    final l10n = AppLocalizations.of(context)!;
    var selected = MapTileRegionExportMode.combined;

    return showDialog<MapTileRegionExportMode>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            Widget option(
              MapTileRegionExportMode mode,
              String title,
              String subtitle,
            ) {
              final isSelected = selected == mode;
              return ListTile(
                onTap: () => setState(() => selected = mode),
                leading: Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(title),
                subtitle: Text(subtitle),
                contentPadding: EdgeInsets.zero,
              );
            }

            return AlertDialog(
              title: Text(l10n.offlineMapPackageExportContent),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  option(
                    MapTileRegionExportMode.combined,
                    l10n.offlineMapPackageExportCombined,
                    l10n.offlineMapPackageExportCombinedHint,
                  ),
                  option(
                    MapTileRegionExportMode.offlinePrefetch,
                    l10n.offlineMapPackageExportPrefetch,
                    l10n.offlineMapPackageExportPrefetchHint,
                  ),
                  option(
                    MapTileRegionExportMode.volatileCache,
                    l10n.offlineMapPackageExportCache,
                    l10n.offlineMapPackageExportCacheHint,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(l10n.cancel),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(selected),
                  child: Text(l10n.confirm),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<bool?> _showImportConfirmDialog(
    BuildContext context,
    OfflineMapPackageManifest manifest,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    var skipExisting = true;

    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: Text(l10n.offlineMapPackageConfirmImport),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.offlineMapPackageInfo,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.offlineMapPackageSource(manifest.mapSource)),
                    Text(l10n.offlineMapPackageZoom(
                      manifest.zoomMin,
                      manifest.zoomMax,
                    )),
                    Text(l10n.offlineMapPackageTiles(manifest.tileCount)),
                    Text(l10n.offlineMapPackageSize(
                      formatFileSize(manifest.totalBytes),
                    )),
                    const SizedBox(height: 12),
                    Text(
                      l10n.offlineMapPackageImportHint,
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text(l10n.offlineMapPackageSkipExisting),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text(l10n.offlineMapPackageOverwriteExisting),
                        ),
                      ],
                      selected: {skipExisting},
                      onSelectionChanged: (selection) {
                        setState(() => skipExisting = selection.first);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(null),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(skipExisting),
                  child: Text(l10n.confirm),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<T?> _runWithProgressDialog<T>(
    BuildContext context, {
    required String title,
    required Future<T> Function(MapTilePackageProgressCallback onProgress) task,
  }) async {
    return showDialog<T>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _MapPackageProgressDialog<T>(
        title: title,
        task: task,
      ),
    );
  }
}

class _MapPackageProgressDialog<T> extends StatefulWidget {
  final String title;
  final Future<T> Function(MapTilePackageProgressCallback onProgress) task;

  const _MapPackageProgressDialog({
    required this.title,
    required this.task,
  });

  @override
  State<_MapPackageProgressDialog<T>> createState() =>
      _MapPackageProgressDialogState<T>();
}

class _MapPackageProgressDialogState<T>
    extends State<_MapPackageProgressDialog<T>> {
  MapTilePackageProgress? _progress;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    try {
      final result = await widget.task((p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    final ratio = p != null && p.total > 0 ? p.completed / p.total : null;

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Text('$_error')
          else ...[
            const Center(child: CircularProgressIndicator()),
            if (ratio != null) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: ratio.clamp(0.0, 1.0)),
              const SizedBox(height: 8),
              Text(
                '${p!.completed}/${p.total}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
