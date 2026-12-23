import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/dtu_speed_session.dart';
import '../../providers/dtu_tracking_provider.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/dtu_cloud_error_localization.dart';
import '../../widgets/dtu/speed_gauge_widget.dart';
import '../../utils/app_text.dart';

class _RecordViewEntry {
  final DateTime at;
  final DtuSpeedSession? pending;
  final DtuSpeedReport? uploaded;

  _RecordViewEntry._({required this.at, this.pending, this.uploaded});

  factory _RecordViewEntry.pending(DtuSpeedSession s) =>
      _RecordViewEntry._(at: s.testedAt, pending: s);

  factory _RecordViewEntry.uploaded(DtuSpeedReport r) =>
      _RecordViewEntry._(at: r.recordedAt, uploaded: r);
}

/// 测速仪表 Tab（开始/停止记录一段测试内的极速；可选上传排行）。
class DtuSpeedometerTab extends StatefulWidget {
  final bool compact;

  const DtuSpeedometerTab({super.key, this.compact = false});

  @override
  State<DtuSpeedometerTab> createState() => _DtuSpeedometerTabState();
}

class _DtuSpeedometerTabState extends State<DtuSpeedometerTab> {
  List<DtuSpeedSession> _pending = [];
  List<DtuSpeedReport> _uploaded = [];
  bool _loadingRecords = false;
  String? _recordsError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadRecords();
    });
  }

  String _formatDuration(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:'
          '${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    }
    return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  String _formatTime(DateTime t) {
    final local = t.toLocal();
    return '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  String _imeiShort(String imei) {
    if (imei.length <= 8) return imei;
    return '…${imei.substring(imei.length - 6)}';
  }

  Future<void> _loadRecords() async {
    final p = context.read<DtuTrackingProvider>();
    if (!mounted) return;
    setState(() {
      _loadingRecords = true;
      _recordsError = null;
    });
    try {
      final pending = await p.listPendingSpeedSessions();
      final result = await p.listMySpeedReports(limit: 100);
      if (!mounted) return;
      setState(() {
        _pending = pending;
        _uploaded = result.items;
        _loadingRecords = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRecords = false;
        _recordsError =
            localizeDtuCloudError(AppLocalizations.of(context)!, e);
      });
    }
  }

  // 通过 Provider 间接访问 API（避免在 State 中重复构造 Dio）。
  Future<void> _reloadPendingOnly() async {
    final p = context.read<DtuTrackingProvider>();
    final pending = await p.listPendingSpeedSessions();
    if (mounted) setState(() => _pending = pending);
  }

  Future<void> _onStopPressed(DtuTrackingProvider p) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await p.stopSpeedTest();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result != null) {
      await _showUploadDialog(result);
    }
    await _loadRecords();
  }

  Future<void> _showUploadDialog(SpeedTestStopResult result) async {
    final l10n = AppLocalizations.of(context)!;
    final dur = result.duration;
    final durSuffix =
        dur != null ? ' · ${_formatDuration(dur)}' : '';
    final upload = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('上传速度记录?', 'Upload speed record?')),
        content: Text(
          '${AppText.ui('是否将本次 ')}${result.maxSpeedKmh.toStringAsFixed(1)}${AppText.ui(' km/h 记录上传到云端排行？')}${durSuffix}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('跳过', 'Skip')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('上传', 'Upload')),
          ),
        ],
      ),
    );
    if (upload == true && mounted) {
      await _uploadPending(
        localId: result.localId,
        imei: result.imei,
        maxSpeedKmh: result.maxSpeedKmh,
      );
    }
  }

  Future<void> _uploadPending({
    required String localId,
    required String imei,
    required double maxSpeedKmh,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final p = context.read<DtuTrackingProvider>();
    setState(() => _busy = true);
    try {
      await p.uploadSpeedSessionToRankings(
        imei: imei,
        maxSpeedKmh: maxSpeedKmh,
        pendingLocalId: localId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppText.tr('速度记录已上传', 'Speed record uploaded'))),
      );
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeDtuCloudError(l10n, e).isNotEmpty
                ? localizeDtuCloudError(l10n, e)
                : AppText.ui('上传失败'),
          ),
        ),
      );
      await _reloadPendingOnly();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteUploaded(DtuSpeedReport report) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(AppText.tr('确认删除这条已上传的速度记录？', 'Delete this uploaded speed record?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('删除', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<DtuTrackingProvider>().deleteCloudSpeedReport(report.id);
      if (!mounted) return;
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeDtuCloudError(l10n, e)),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deletePending(DtuSpeedSession session) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(AppText.tr('确认删除这条本地速度记录？', 'Delete this local speed record?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('删除', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final p = context.read<DtuTrackingProvider>();
    await p.deletePendingSpeedSession(session.localId);
    if (!mounted) return;
    await _reloadPendingOnly();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DtuTrackingProvider>(
      builder: (context, p, _) {
        final speed = p.currentSpeedKmh();
        final scheme = Theme.of(context).colorScheme;
        final l10n = AppLocalizations.of(context)!;
        final c = widget.compact;

        String statusLine;
        if (p.speedTestActive) {
          statusLine =
              '${AppText.ui('测试中 · 极速 ')}${p.speedTestLiveMaxKmh.toStringAsFixed(1)}${' km/h'}';
        } else if (p.speedTestLastMaxKmh > 0) {
          final dur = p.speedTestLastDuration;
          final durText = dur != null ? ' · ${_formatDuration(dur)}' : '';
          statusLine =
              '${AppText.ui('本次极速 ')}${p.speedTestLastMaxKmh.toStringAsFixed(1)}${' km/h'}${durText}';
        } else {
          statusLine = AppText.ui('点击开始，行驶一段后停止以记录极速');
        }

        final recordCount = _pending.length + _uploaded.length;

        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(c ? 8 : 16),
                child: Column(
                  children: [
                    SizedBox(
                      height: c ? 120 : 200,
                      child: SpeedGaugeWidget(
                        speedKmh: speed,
                        maxSpeedKmh: 120,
                      ),
                    ),
                    SizedBox(height: c ? 6 : 12),
                    Text(
                      statusLine,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: c ? 11 : 15,
                        fontWeight: FontWeight.w600,
                        color: p.speedTestActive
                            ? scheme.primary
                            : scheme.onSurface,
                      ),
                    ),
                    if (!p.speedTestActive)
                      Padding(
                        padding: EdgeInsets.only(top: c ? 2 : 4),
                        child: Text(
                          '${AppText.ui('当日极速 ')}${p.stats.todayMaxSpeedKmh.toStringAsFixed(1)}${' km/h'}',
                          style: TextStyle(
                            fontSize: c ? 10 : 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    SizedBox(height: c ? 10 : 16),
                    SizedBox(
                      width: c ? 140 : 200,
                      height: c ? 36 : 44,
                      child: FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () {
                                if (p.speedTestActive) {
                                  _onStopPressed(p);
                                } else {
                                  p.startSpeedTest();
                                }
                              },
                        icon: Icon(
                          p.speedTestActive
                              ? Icons.stop_rounded
                              : Icons.play_arrow,
                          size: c ? 18 : 22,
                        ),
                        label: Text(
                          p.speedTestActive ? '停止' : AppText.ui('开始'),
                          style: TextStyle(fontSize: c ? 13 : 16),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.speedTestActive
                              ? Colors.red.shade700
                              : scheme.primary,
                        ),
                      ),
                    ),
                    if (p.speedTestActive) ...[
                      SizedBox(height: c ? 6 : 10),
                      Text(
                        '${AppText.ui('当前 ')}${speed.toStringAsFixed(0)}${' km/h'}',
                        style: TextStyle(
                          fontSize: c ? 10 : 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    SizedBox(height: c ? 12 : 20),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        AppText.ui('我的速度记录'),
                        style: TextStyle(
                          fontSize: c ? 12 : 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_loadingRecords)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (_recordsError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _recordsError!,
                          style: TextStyle(
                            color: Colors.orange.shade800,
                            fontSize: c ? 10 : 12,
                          ),
                        ),
                      ),
                    if (recordCount == 0 && !_loadingRecords && _recordsError == null)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: c ? 8 : 16),
                        child: Text(
                          AppText.ui('暂无记录'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: c ? 10 : 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ..._buildRecordTiles(context, c, l10n),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _buildRecordTiles(
    BuildContext context,
    bool c,
    AppLocalizations l10n,
  ) {
    final entries = <_RecordViewEntry>[];
    for (final s in _pending) {
      entries.add(_RecordViewEntry.pending(s));
    }
    for (final r in _uploaded) {
      entries.add(_RecordViewEntry.uploaded(r));
    }
    entries.sort((a, b) => b.at.compareTo(a.at));

    return entries.map((e) {
      if (e.pending != null) {
        final s = e.pending!;
        return _recordCard(
          compact: c,
          time: _formatTime(s.testedAt),
          speed: s.maxSpeedKmh,
          imei: _imeiShort(s.imei),
          statusLabel: AppText.ui('待上传'),
          statusColor: Colors.orange.shade800,
          onUpload: _busy
              ? null
              : () => _uploadPending(
                    localId: s.localId,
                    imei: s.imei,
                    maxSpeedKmh: s.maxSpeedKmh,
                  ),
          onDelete: _busy ? null : () => _deletePending(s),
          uploadLabel: AppText.ui('上传'),
          deleteLabel: AppText.ui('删除'),
        );
      }
      final r = e.uploaded!;
      return _recordCard(
        compact: c,
        time: _formatTime(r.recordedAt),
        speed: r.maxSpeedKmh,
        imei: _imeiShort(r.imei),
        statusLabel: AppText.ui('已上传'),
        statusColor: AgcStatus.success,
        onUpload: null,
        onDelete: _busy ? null : () => _deleteUploaded(r),
        uploadLabel: AppText.ui('上传'),
        deleteLabel: AppText.ui('删除'),
      );
    }).toList();
  }

  Widget _recordCard({
    required bool compact,
    required String time,
    required double speed,
    required String imei,
    required String statusLabel,
    required Color statusColor,
    required VoidCallback? onUpload,
    required VoidCallback? onDelete,
    required String uploadLabel,
    required String deleteLabel,
  }) {
    return Card(
      margin: EdgeInsets.only(top: compact ? 6 : 8),
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$time · ${_imeiShort(imei)}',
                    style: TextStyle(
                      fontSize: compact ? 10 : 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: compact ? 9 : 11,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${speed.toStringAsFixed(1)} km/h',
              style: TextStyle(
                fontSize: compact ? 16 : 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (onUpload != null)
                  TextButton(
                    onPressed: onUpload,
                    child: Text(uploadLabel),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: onDelete,
                  child: Text(
                    deleteLabel,
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
