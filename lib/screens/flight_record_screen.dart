import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import '../services/flight_log_service.dart';
import '../models/flight_log_metadata.dart';
import 'ardupilot_pid_tune_analysis_screen.dart';
import 'flight_log_replay_screen.dart';
import '../utils/custom_alert.dart';
import '../services/flight_log_download_service.dart';
import '../widgets/log_download_dialog.dart';
import '../providers/telemetry_provider.dart';
import '../protocol/mavlink_command_builder.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:open_file/open_file.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import '../config/app_breakpoints.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/ai_assistant_button_icon.dart';
import '../utils/app_text.dart';

/// 飞行记录界面
class FlightRecordScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const FlightRecordScreen({
    super.key,
    this.onBack,
  });

  @override
  State<FlightRecordScreen> createState() => _FlightRecordScreenState();
}

class _FlightRecordScreenState extends State<FlightRecordScreen> {
  final FlightLogService _flightLogService = FlightLogService();
  final FlightLogDownloadService _downloadService = FlightLogDownloadService();
  List<File> _logFiles = [];
  bool _isLoading = true;
  bool _isRecording = false;
  int _currentEntryCount = 0;
  bool _autoRecordOnArm = false;
  int _disarmDelayUi = 0;

  // 日志来源切换
  int _currentTabIndex = 0; // 0=本地记录, 1=飞控日志
  List<_LogEntryInfo> _flightControllerLogs = [];
  bool _isLoadingFlightControllerLogs = false;

  // 临时加载的外部BIN文件（不保存到日志目录）
  final List<_ExternalLogFile> _externalLogFiles = [];
  bool _isLoadingExternalFile = false;

  // 批量删除（多选）模式
  bool _selectionMode = false;
  final Set<String> _selectedLogPaths = <String>{};
  bool _isBatchDeleting = false;

  List<File> get _selectedLocalFiles => _logFiles
      .where((f) => _selectedLogPaths.contains(f.path))
      .toList(growable: false);

  bool get _allLocalSelected =>
      _logFiles.isNotEmpty && _selectedLogPaths.length >= _logFiles.length;

  void _enterSelectionMode() => setState(() {
        _selectionMode = true;
        _selectedLogPaths.clear();
      });

  void _exitSelectionMode() => setState(() {
        _selectionMode = false;
        _selectedLogPaths.clear();
      });

  void _toggleSelected(File file) => setState(() {
        if (!_selectedLogPaths.remove(file.path)) {
          _selectedLogPaths.add(file.path);
        }
      });

  void _toggleSelectAll() => setState(() {
        if (_allLocalSelected) {
          _selectedLogPaths.clear();
        } else {
          _selectedLogPaths
            ..clear()
            ..addAll(_logFiles.map((f) => f.path));
        }
      });

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadLogFiles());
    });
    _isRecording = _flightLogService.isRecording;
    _currentEntryCount = _flightLogService.currentEntryCount;
    _flightLogService.ensureAutoRecordPrefsLoaded().then((_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _autoRecordOnArm = _flightLogService.autoRecordOnArmEnabled;
        _disarmDelayUi = FlightLogService.coerceDisarmStopDelaySec(
          _flightLogService.autoRecordDisarmDelaySeconds,
        );
      });
    });

    // 初始化下载服务
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    _downloadService.initialize(
      telemetryProvider.connectionService,
      telemetryProvider,
    );

    // 设置日志列表回调
    _downloadService.onLogListReceived = (entries) {
      if (mounted) {
        setState(() {
          _flightControllerLogs = entries
              .map((e) => _LogEntryInfo(
                    id: e.id,
                    size: e.size,
                    timeUtc: e.timeUtc,
                  ))
              .toList();
          _isLoadingFlightControllerLogs = false;
        });
      }
    };

    // 监听记录状态变化
    _flightLogService.onRecordingStateChanged = (isRecording) {
      if (mounted) {
        setState(() {
          _isRecording = isRecording;
        });
      }
    };

    _flightLogService.onEntryRecorded = (count) {
      if (mounted) {
        setState(() {
          _currentEntryCount = count;
        });
      }
    };
  }

  /// 加载飞控日志列表
  Future<void> _loadFlightControllerLogs() async {
    setState(() {
      _isLoadingFlightControllerLogs = true;
    });

    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();

    await _downloadService.requestLogList(
      targetSystem: fcT.$1,
      targetComponent: fcT.$2,
    );
  }

  Future<void> _loadLogFiles() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final files = await _flightLogService.getLogFiles();
      if (mounted) {
        setState(() {
          _logFiles = files;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('加载日志文件失败: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      final success = await _flightLogService.stopRecording();
      if (success && mounted) {
        await _loadLogFiles();
        if (!mounted) return;
        CustomAlert.showInfo(
            context, AppLocalizations.of(context)!.recordingStopped,
            duration: const Duration(seconds: 2));
      }
    } else {
      final success = await _flightLogService.startRecording();
      if (success && mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.recordingStarted,
            duration: const Duration(seconds: 2));
      }
    }
  }

  Future<void> _deleteLogFile(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.confirmDelete),
        content: Text(AppLocalizations.of(context)!.confirmDeleteFlightRecord),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.delete,
                style: const TextStyle(color: AgcStatus.danger)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _flightLogService.deleteLogFile(file);
      if (success && mounted) {
        await _loadLogFiles();
        if (!mounted) return;
        CustomAlert.showSuccess(context, AppLocalizations.of(context)!.deleted,
            duration: const Duration(seconds: 2));
      }
    }
  }

  /// 批量删除选中的本地日志（工单#31：多选批量删除）
  Future<void> _deleteSelectedLogs() async {
    final files = _selectedLocalFiles;
    if (files.isEmpty || _isBatchDeleting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.confirmDelete),
        content: Text(_t(
          zh: '确定删除选中的 ${files.length} 条飞行记录吗？删除后不可恢复。',
          en: 'Delete ${files.length} selected flight records? This cannot be undone.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.delete,
                style: const TextStyle(color: AgcStatus.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBatchDeleting = true);
    var failed = 0;
    final ok = await _flightLogService.deleteLogFiles(
      files,
      onError: (_, __) => failed++,
    );
    await _loadLogFiles();
    if (!mounted) return;
    setState(() {
      _isBatchDeleting = false;
      _selectionMode = false;
      _selectedLogPaths.clear();
    });
    if (failed == 0) {
      CustomAlert.showSuccess(context,
          '${AppLocalizations.of(context)!.deleted} ($ok)',
          duration: const Duration(seconds: 2));
    } else {
      CustomAlert.showWarning(
        context,
        _t(
          zh: '已删除 $ok 条，$failed 条删除失败（文件可能被占用）',
          en: 'Deleted $ok, failed $failed (file may be in use)',
        ),
      );
    }
  }

  void _replayLogFile(File file) {
    final lower = file.path.toLowerCase();
    if (lower.endsWith('.tlog') || lower.endsWith('.mavlink')) {
      CustomAlert.showInfo(
        context,
        _t(
          zh: AppText.ui('地图回放仍需 DataFlash .bin；.tlog 请点「AI 日志分析」。'),
          en: 'Map replay still needs a DataFlash .bin. Use AI log analysis for .tlog.',
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FlightLogReplayScreen(logFile: file),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 右栏在 [Positioned] 下有明确宽高；须把 maxHeight 传给 [CustomScrollView]，否则仅设宽度时
    // 子级在部分机型上视口高度异常，纵向滑动手势不生效。LayoutBuilder 显式占满父约束。
    final mq = MediaQuery.sizeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.hasBoundedWidth && constraints.maxWidth > 0
            ? constraints.maxWidth
            : (mq.width < 400 ? mq.width : 400.0);
        final h = constraints.hasBoundedHeight && constraints.maxHeight > 0
            ? constraints.maxHeight
            : mq.height;

        return SizedBox(
          width: w,
          height: h,
          child: Material(
            type: MaterialType.transparency,
            child: AgcFlatPanel(
              radius: AgcRadius.md,
              child: CustomScrollView(
                // 内容不足一屏时仍允许纵向拖动（并走平台默认回弹/阻尼）
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader()),
                  SliverToBoxAdapter(child: _buildRecordingControl()),
                  SliverToBoxAdapter(child: _buildTabBar()),
                  ..._buildTabBodySlivers(),
                  SliverToBoxAdapter(
                      child: SizedBox(
                          height: MediaQuery.paddingOf(context).bottom + 12)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 标签页下方主体：统一放进 [CustomScrollView]，与顶栏一起滚动。
  List<Widget> _buildTabBodySlivers() {
    if (_currentTabIndex == 0) {
      if (_isLoading) {
        return [
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
                child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator())),
          ),
        ];
      }
      if (_logFiles.isEmpty && _externalLogFiles.isEmpty) {
        return [_buildEmptyStateSliver()];
      }
      return _buildLocalLogSlivers();
    }
    return _buildFlightControllerLogSlivers();
  }

  Widget _buildHeader() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.flightRecord,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingControl() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _isRecording
            ? AgcStatus.danger.withOpacity(0.2)
            : AgcSpaceColors.textTertiary.withOpacity(0.1),
        border: Border(
          bottom: BorderSide(
            color: glass.outlineVariant.withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording
                      ? AgcStatus.danger
                      : AgcSpaceColors.textTertiary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isRecording ? l10n.recording : l10n.notRecording,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_isRecording)
                      Text(
                        '${l10n.recordedEntries} $_currentEntryCount ${l10n.entries}',
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _toggleRecording,
                icon:
                    Icon(_isRecording ? Icons.stop : Icons.fiber_manual_record),
                label: Text(_isRecording ? l10n.stop : l10n.start),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _isRecording ? AgcStatus.danger : AgcStatus.success,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.flightLogAutoRecordByArm,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      l10n.flightLogAutoRecordByArmSubtitle,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _autoRecordOnArm,
                onChanged: (v) async {
                  await _flightLogService.setAutoRecordOnArmEnabled(v);
                  if (mounted) {
                    setState(() => _autoRecordOnArm = v);
                  }
                },
              ),
            ],
          ),
          if (_autoRecordOnArm)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.flightLogDisarmStopDelayLabel,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                  DropdownButton<int>(
                    value: _disarmDelayUi,
                    underline: const SizedBox.shrink(),
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    style: TextStyle(color: glass.onSurface, fontSize: 13),
                    items: FlightLogService.kDisarmStopDelayChoices
                        .map(
                          (s) => DropdownMenuItem<int>(
                            value: s,
                            child: Text('$s${l10n.flightLogSecondUnit}'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) async {
                      if (v == null) {
                        return;
                      }
                      await _flightLogService
                          .setAutoRecordDisarmDelaySeconds(v);
                      if (mounted) {
                        setState(() => _disarmDelayUi = v);
                      }
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 空状态（本地无记录）：作为 sliver，与顶栏同一滚动视图。
  Widget _buildEmptyStateSliver() {
    return SliverToBoxAdapter(
      child: _buildEmptyStateColumn(),
    );
  }

  /// 无本地文件时的 BIN 按钮 + 空状态文案（不含外层滚动，供 [CustomScrollView] 使用）。
  Widget _buildEmptyStateColumn() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: ElevatedButton.icon(
            onPressed: _isLoadingExternalFile ? null : _loadBinFile,
            icon: _isLoadingExternalFile
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open),
            label: Text(_isLoadingExternalFile
                ? AppLocalizations.of(context)!.loading
                : AppLocalizations.of(context)!.loadBinFile),
            style: ElevatedButton.styleFrom(
              backgroundColor: AgcStatus.info,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: glass.surfaceContainerHighest,
                ),
                child: const Center(
                  child: Icon(
                    Icons.flight,
                    size: 60,
                    color: Color(0xFFFF9800),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                AppLocalizations.of(context)!.noFlightRecords,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.normal,
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  AppLocalizations.of(context)!.clickStartToRecord,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<_FileItem> _collectAllFileItems() {
    final allFiles = <_FileItem>[];
    for (final file in _logFiles) {
      allFiles.add(_FileItem(file: file, isExternal: false));
    }
    for (final externalFile in _externalLogFiles) {
      allFiles.add(_FileItem(
          file: externalFile.file,
          isExternal: true,
          metadata: externalFile.metadata));
    }
    return allFiles;
  }

  int _localLogColumnCount(double width) {
    if (width < 640) return 1;
    if (width < 1000) return 2;
    if (width < 1400) return 3;
    return 4;
  }

  List<Widget> _buildLocalLogSlivers() {
    final allFiles = _collectAllFileItems();
    if (allFiles.isEmpty) {
      return [_buildEmptyStateSliver()];
    }
    return [
      SliverToBoxAdapter(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= AppBreakpoints.phone;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: wide ? Alignment.centerLeft : Alignment.center,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: wide ? 360 : double.infinity,
                  ),
                  child: SizedBox(
                    width: wide ? null : double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isLoadingExternalFile ? null : _loadBinFile,
                      icon: _isLoadingExternalFile
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.folder_open),
                      label: Text(
                        _isLoadingExternalFile
                            ? AppLocalizations.of(context)!
                                .loadingBinFileProgress
                            : AppLocalizations.of(context)!.loadingBinFile,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AgcStatus.info,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              if (!_selectionMode)
                TextButton.icon(
                  onPressed: _logFiles.isEmpty || _isBatchDeleting
                      ? null
                      : _enterSelectionMode,
                  icon: const Icon(Icons.checklist, size: 20),
                  label: Text(_t(zh: '多选删除', en: 'Select')),
                )
              else ...[
                TextButton.icon(
                  onPressed: _isBatchDeleting ? null : _toggleSelectAll,
                  icon: Icon(
                    _allLocalSelected ? Icons.deselect : Icons.select_all,
                    size: 20,
                  ),
                  label: Text(_allLocalSelected
                      ? _t(zh: '取消全选', en: 'Clear all')
                      : _t(zh: '全选', en: 'Select all')),
                ),
                const Spacer(),
                Text(
                  _t(zh: '已选 ${_selectedLogPaths.length} 项', en: '${_selectedLogPaths.length} selected'),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _selectedLogPaths.isEmpty || _isBatchDeleting
                      ? null
                      : _deleteSelectedLogs,
                  icon: _isBatchDeleting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete, size: 18),
                  label: Text(_t(zh: '删除', en: 'Delete')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.danger,
                    foregroundColor: Colors.white,
                  ),
                ),
                TextButton(
                  onPressed:
                      _isBatchDeleting ? null : _exitSelectionMode,
                  child: Text(_t(zh: '完成', en: 'Done')),
                ),
              ],
            ],
          ),
        ),
      ),
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = _localLogColumnCount(constraints.crossAxisExtent);
          final isGrid = columns > 1;
          final pad = isGrid ? 12.0 : 8.0;
          final gap = 10.0;

          if (!isGrid) {
            return SliverPadding(
              padding: EdgeInsets.all(pad),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = allFiles[index];
                    return _buildLogFileItem(
                        item.file, item.isExternal, item.metadata);
                  },
                  childCount: allFiles.length,
                ),
              ),
            );
          }

          final buckets = List.generate(columns, (_) => <_FileItem>[]);
          for (var i = 0; i < allFiles.length; i++) {
            buckets[i % columns].add(allFiles[i]);
          }

          return SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    if (c > 0) SizedBox(width: gap),
                    Expanded(
                      child: Column(
                        children: [
                          for (final item in buckets[c])
                            _buildLogFileItem(
                              item.file,
                              item.isExternal,
                              item.metadata,
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    ];
  }

  /// 加载外部BIN文件
  Future<void> _loadBinFile() async {
    try {
      setState(() {
        _isLoadingExternalFile = true;
      });

      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['bin', 'tlog', 'mavlink'],
        dialogTitle: _t(
          zh: AppText.ui('选择 ArduPilot 日志（.bin / .tlog）'),
          en: 'Select ArduPilot log (.bin / .tlog)',
        ),
      );

      if (result == null || result.files.single.path == null) {
        if (!mounted) return;
        setState(() {
          _isLoadingExternalFile = false;
        });
        return;
      }

      final filePath = result.files.single.path!;
      final file = File(filePath);

      if (!await file.exists()) {
        if (mounted) {
          CustomAlert.showError(
              context, AppLocalizations.of(context)!.fileNotFound);
        }
        setState(() {
          _isLoadingExternalFile = false;
        });
        return;
      }

      // 显示加载提示
      if (mounted) {
        // 解析进度弹窗已禁用
        // CustomAlert.showInfo(context, '正在解析BIN文件，请稍候...', duration: const Duration(seconds: 2));
      }

      // 加载并解析BIN文件
      final metadata = await FlightLogService.loadExternalLogFile(file);

      if (metadata == null) {
        if (mounted) {
          CustomAlert.showError(
              context, AppLocalizations.of(context)!.cannotParseBinFile);
        }
        setState(() {
          _isLoadingExternalFile = false;
        });
        return;
      }

      // 添加到外部文件列表
      setState(() {
        _externalLogFiles.add(_ExternalLogFile(
          file: file,
          metadata: metadata,
        ));
        _isLoadingExternalFile = false;
      });

      if (mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.binFileLoadSuccess,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      debugPrint('❌ [FlightRecordScreen] 加载BIN文件失败: $e');
      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.loadBinFileFailed}: $e');
      }
      setState(() {
        _isLoadingExternalFile = false;
      });
    }
  }

  Widget _buildLogFileItem(File file,
      [bool isExternal = false, FlightLogMetadata? metadata]) {
    if (isExternal && metadata != null) {
      // 外部文件，直接使用已有元数据
      final fileName = file.path.split(Platform.pathSeparator).last;
      return _buildLogFileItemWidget(file, fileName, metadata, isExternal);
    }

    // 本地文件，异步加载元数据
    return FutureBuilder<FlightLogMetadata?>(
      future: _flightLogService.getLogMetadata(file),
      builder: (context, snapshot) {
        final fileMetadata = snapshot.data ?? metadata;
        final fileName = file.path.split(Platform.pathSeparator).last;
        return _buildLogFileItemWidget(
            file, fileName, fileMetadata, isExternal);
      },
    );
  }

  Widget _buildLogFileItemWidget(File file, String fileName,
      FlightLogMetadata? metadata, bool isExternal) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final selectable = _selectionMode && !isExternal; // 外部临时文件不参与真实删除
    final selected = selectable && _selectedLogPaths.contains(file.path);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      color: selected
          ? AgcStatus.danger.withOpacity(0.18)
          : (isExternal
              ? AgcStatus.info.withOpacity(0.15)
              : glass.surfaceContainerHighest),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wideCard = constraints.maxWidth >= 520;
          final actions = _buildLogItemActions(
            file: file,
            isExternal: isExternal,
            l10n: l10n,
            horizontal: wideCard,
          );

          final metaBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      fileName,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: wideCard ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isExternal)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AgcStatus.info.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(AgcRadius.xs),
                        ),
                        child: Text(
                          l10n.external,
                          style: const TextStyle(
                            color: AgcStatus.info,
                            fontSize: AgcType.micro,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (metadata != null) ...[
                const SizedBox(height: 6),
                if (wideCard)
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _logMetaChip(
                        glass,
                        '${l10n.duration}: ${_formatDuration(metadata.duration)}',
                      ),
                      _logMetaChip(
                        glass,
                        '${l10n.record}: ${metadata.entryCount}',
                      ),
                      if (metadata.flightMode != null)
                        _logMetaChip(
                          glass,
                          '${l10n.mode}: ${metadata.flightMode}',
                        ),
                      _logMetaChip(
                        glass,
                        _formatDateTime(metadata.startTime),
                      ),
                    ],
                  )
                else ...[
                  Text(
                    '${l10n.duration}: ${_formatDuration(metadata.duration)} | ${l10n.record}: ${metadata.entryCount}',
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (metadata.flightMode != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${l10n.mode}: ${metadata.flightMode}',
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _formatDateTime(metadata.startTime),
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l10n.loading,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                ),
            ],
          );

          return InkWell(
            onLongPress: isExternal
                ? null
                : () {
                    if (!_selectionMode) _enterSelectionMode();
                    _toggleSelected(file);
                  },
            onTap: selectable ? () => _toggleSelected(file) : null,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 10, wideCard ? 10 : 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (selectable)
                    Checkbox(
                      value: selected,
                      onChanged: (_) => _toggleSelected(file),
                      visualDensity: VisualDensity.compact,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Icon(
                      isExternal ? Icons.insert_drive_file : Icons.description,
                      color: isExternal ? AgcStatus.info : glass.onSurface,
                      size: 28,
                    ),
                  ),
                  Expanded(child: metaBlock),
                  if (!_selectionMode) ...[const SizedBox(width: 6), actions],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _logMetaChip(ColorScheme glass, String text) {
    return Text(
      text,
      style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildLogItemActions({
    required File file,
    required bool isExternal,
    required AppLocalizations l10n,
    required bool horizontal,
  }) {
    final children = [
      _logItemActionIcon(
        icon: Icons.play_arrow,
        color: AgcStatus.success,
        tooltip: l10n.replay,
        onPressed: () => _replayLogFile(file),
      ),
      _logItemActionIcon(
        icon: Icons.share,
        color: AgcStatus.info,
        tooltip: _t(zh: '分享', en: 'Share'),
        onPressed: () => _shareLogFile(file),
      ),
      _logItemActionIcon(
        tooltip: _t(zh: 'AI 日志分析', en: 'AI log analysis'),
        onPressed: () => _openPidTuneAnalysis(file),
        child: const AiLogAnalysisActionIcon(size: 26),
      ),
      _logItemActionIcon(
        icon: Icons.delete,
        color: AgcStatus.danger,
        tooltip: _t(zh: '删除', en: 'Delete'),
        onPressed: () =>
            isExternal ? _removeExternalFile(file) : _deleteLogFile(file),
      ),
    ];

    if (horizontal) {
      return Row(mainAxisSize: MainAxisSize.min, children: children);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }

  /// 窄条日志卡片右侧操作：纵向或横向排列，避免与 ListTile 横向 trailing 挤爆宽度
  Widget _logItemActionIcon({
    IconData? icon,
    Color? color,
    required String tooltip,
    required VoidCallback onPressed,
    Widget? child,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          child: child ?? Icon(icon, color: color, size: 26),
        ),
      ),
    );
  }

  void _openPidTuneAnalysis(File file) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (provider.telemetryData.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      CustomAlert.showInfo(
          context, AppText.ui('PID 分析当前仅支持 ArduPilot .bin / .tlog（PX4 请使用 QGC 分析工具）。'));
      return;
    }
    final lower = file.path.toLowerCase();
    if (!lower.endsWith('.bin') &&
        !lower.endsWith('.tlog') &&
        !lower.endsWith('.mavlink')) {
      CustomAlert.showError(
          context,
          _t(
              zh: AppText.ui('请选择 ArduPilot DataFlash .bin 或地面站 .tlog 日志'),
              en: 'Please select an ArduPilot .bin or .tlog log'));
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ArdupilotPidTuneAnalysisScreen(logFile: file),
      ),
    );
  }

  /// 移除外部文件（不删除文件，只从列表中移除）
  void _removeExternalFile(File file) {
    setState(() {
      _externalLogFiles.removeWhere((e) => e.file.path == file.path);
    });
    CustomAlert.showSuccess(context, AppLocalizations.of(context)!.removed,
        duration: const Duration(seconds: 1));
  }

  String _formatDuration(double seconds) {
    final duration = Duration(seconds: seconds.toInt());
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return _t(
          zh: '${hours}${AppText.ui('时 ')}${minutes}${AppText.ui('分 ')}${secs}${AppText.ui('秒')}',
          en: '${hours}h ${minutes}m ${secs}s');
    } else if (minutes > 0) {
      return _t(zh: '${minutes}分 ${secs}秒', en: '${minutes}m ${secs}s');
    } else {
      return _t(zh: '${secs}秒', en: '${secs}s');
    }
  }

  String _formatDateTime(String isoString) {
    try {
      final dateTime = DateTime.parse(isoString);
      final formatter = DateFormat('yyyy-MM-dd HH:mm:ss');
      return formatter.format(dateTime.toLocal());
    } catch (e) {
      return isoString;
    }
  }

  /// 构建标签页切换栏
  Widget _buildTabBar() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: glass.outlineVariant.withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child:
                _buildTabButton(0, AppLocalizations.of(context)!.localRecord),
          ),
          Expanded(
            child: _buildTabButton(
                1, AppLocalizations.of(context)!.flightControllerLog),
          ),
        ],
      ),
    );
  }

  /// 构建标签页按钮
  Widget _buildTabButton(int index, String label) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isSelected = _currentTabIndex == index;
    return InkWell(
      onTap: () {
        setState(() {
          _currentTabIndex = index;
          if (index == 1 &&
              _flightControllerLogs.isEmpty &&
              !_isLoadingFlightControllerLogs) {
            _loadFlightControllerLogs();
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color:
              isSelected ? AgcStatus.info.withOpacity(0.3) : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: isSelected ? AgcStatus.info : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isSelected ? glass.onSurface : glass.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// 飞控日志 tab：刷新 + 列表与顶栏同一滚动视图。
  List<Widget> _buildFlightControllerLogSlivers() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final refreshHeader = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: TextButton.icon(
          onPressed:
              _isLoadingFlightControllerLogs ? null : _loadFlightControllerLogs,
          icon: Icon(Icons.refresh, size: 20, color: glass.onSurface),
          label: Text(AppLocalizations.of(context)!.refreshList),
        ),
      ),
    );
    if (_isLoadingFlightControllerLogs) {
      return [
        refreshHeader,
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_flightControllerLogs.isEmpty) {
      return [
        refreshHeader,
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildEmptyFlightControllerState(),
        ),
      ];
    }
    return [
      refreshHeader,
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) =>
              _buildFlightControllerLogItem(_flightControllerLogs[index]),
          childCount: _flightControllerLogs.length,
        ),
      ),
    ];
  }

  /// 构建飞控日志项
  Widget _buildFlightControllerLogItem(_LogEntryInfo logInfo) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final dateTime =
        DateTime.fromMillisecondsSinceEpoch(logInfo.timeUtc * 1000);
    final sizeMB = (logInfo.size / 1024 / 1024).toStringAsFixed(2);
    // 飞控未设置 RTC 时 timeUtc 常为 0 或 1980 等默认值，显示为「时间未知」
    final bool timeValid = logInfo.timeUtc > 0 && dateTime.year >= 2000;
    final String timeStr = timeValid
        ? _formatDateTime(dateTime.toUtc().toIso8601String())
        : AppLocalizations.of(context)!.logTimeUnknown;

    return ListTile(
      title: Text(
        _t(zh: '日志 #${logInfo.id}', en: 'Log #${logInfo.id}'),
        style: TextStyle(color: glass.onSurface),
      ),
      subtitle: Text(
        _t(zh: '$timeStr | ${sizeMB} MB', en: '$timeStr | ${sizeMB} MB'),
        style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.download, color: AgcStatus.info),
            onPressed: () => _downloadLog(logInfo),
            tooltip: _t(zh: '下载', en: 'Download'),
          ),
        ],
      ),
    );
  }

  /// Download log
  Future<void> _downloadLog(_LogEntryInfo logInfo) async {
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    if (!telemetryProvider.isConnected) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(_t(zh: '下载日志', en: 'Download log')),
            content: Text(_t(
                zh: AppText.ui('请等待飞控连接稳定后再下载。'),
                en: 'Please wait until the flight controller connection is stable before downloading.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(_t(zh: '确认', en: 'Confirm')),
              ),
            ],
          ),
        );
      }
      return;
    }
    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    // 与请求列表一致：使用当前飞控的 systemId/componentId，否则飞控不响应 LOG_DATA
    final int sys = targetSystem;
    final int comp = targetComponent;
    final result = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      // 下载过程中误点弹窗外部不应关闭：避免用户不小心点空白处就让下载在后台“消失”。
      // 关闭只能通过弹窗内的「取消 / 确定」按钮。
      barrierDismissible: false,
      builder: (context) => LogDownloadDialog(
        logId: logInfo.id,
        logSize: logInfo.size,
        downloadService: _downloadService,
        targetSystem: sys,
        targetComponent: comp,
      ),
    );

    if (result == true && mounted) {
      // 下载完成，切换到本地记录标签页并刷新文件列表
      setState(() {
        _currentTabIndex = 0; // 切换到本地记录标签页
      });
      await _loadLogFiles();
      if (!mounted) return;
      // 等当前帧/弹层稳定后再用根 Overlay 提示，避免 Navigator 切换后找不到 Overlay 黑屏
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final savedPath = _downloadService.lastDownloadedFilePath;
        final msg = savedPath != null && savedPath.isNotEmpty
            ? _t(
                zh: '${AppText.ui('下载完成\n保存位置：\n')}${savedPath}',
                en: 'Download complete\nSaved to:\n$savedPath',
              )
            : AppLocalizations.of(context)!.downloadComplete;
        CustomAlert.showSuccess(
          context,
          msg,
          duration: const Duration(seconds: 4),
        );
      });
    }
  }

  Future<void> _shareLogFile(File file) async {
    if (!await file.exists()) {
      if (!mounted) return;
      CustomAlert.showError(
        context,
        _t(zh: '文件不存在', en: 'File not found'),
      );
      return;
    }
    final name = file.path.split(Platform.pathSeparator).last;
    await Share.shareXFiles([XFile(file.path)], subject: name);
    if (Platform.isWindows) {
      await Process.run('explorer.exe', ['/select,', file.path]);
    } else if (Platform.isMacOS || Platform.isLinux) {
      await OpenFile.open(file.parent.path);
    }
  }

  /// 构建空状态（飞控日志，刷新按钮已在顶部）
  Widget _buildEmptyFlightControllerState() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.flight,
              size: 64, color: glass.onSurfaceVariant.withOpacity(0.6)),
          const SizedBox(height: 16),
          Text(
            AppLocalizations.of(context)!.noFlightControllerLogs,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

/// 飞控日志条目信息
class _LogEntryInfo {
  final int id;
  final int size;
  final int timeUtc;

  _LogEntryInfo({
    required this.id,
    required this.size,
    required this.timeUtc,
  });
}

/// 外部日志文件（临时加载）
class _ExternalLogFile {
  final File file;
  final FlightLogMetadata metadata;

  _ExternalLogFile({
    required this.file,
    required this.metadata,
  });
}

/// 文件项（用于统一显示本地和外部文件）
class _FileItem {
  final File file;
  final bool isExternal;
  final FlightLogMetadata? metadata;

  _FileItem({
    required this.file,
    required this.isExternal,
    this.metadata,
  });
}
