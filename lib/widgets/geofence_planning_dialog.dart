import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/geofence_plan.dart';
import '../services/geofence_service.dart';
import '../services/mission_service.dart';
import '../utils/app_text.dart';

/// 电子围栏规划：上传/下载/清除、启用参数说明。
class GeofencePlanningDialog extends StatefulWidget {
  final List<LatLng> polygon;
  final GeofenceService geofenceService;
  final Future<bool> Function()? onEnableParams;
  final Future<void> Function()? onClear;

  const GeofencePlanningDialog({
    super.key,
    required this.polygon,
    required this.geofenceService,
    this.onEnableParams,
    this.onClear,
  });

  @override
  State<GeofencePlanningDialog> createState() => _GeofencePlanningDialogState();
}

class _GeofencePlanningDialogState extends State<GeofencePlanningDialog> {
  bool _enableAfterUpload = true;
  bool _uploading = false;
  bool _downloading = false;
  bool _clearing = false;
  Function(MissionTransferState)? _prevUploadStateCb;
  Function(MissionTransferState)? _prevDownloadStateCb;

  String _t(String zh, String en) => AppText.pick(context, zh: zh, en: en);

  GeofencePlan get _plan => GeofencePlan.fromPoints(widget.polygon);

  @override
  void initState() {
    super.initState();
    _prevUploadStateCb = widget.geofenceService.onUploadStateChanged;
    _prevDownloadStateCb = widget.geofenceService.onDownloadStateChanged;
    widget.geofenceService.onUploadStateChanged = (s) {
      _prevUploadStateCb?.call(s);
      if (mounted) setState(() {});
    };
    widget.geofenceService.onDownloadStateChanged = (s) {
      _prevDownloadStateCb?.call(s);
      if (mounted) setState(() {});
    };
  }

  @override
  void dispose() {
    widget.geofenceService.onUploadStateChanged = _prevUploadStateCb;
    widget.geofenceService.onDownloadStateChanged = _prevDownloadStateCb;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uploadState = widget.geofenceService.uploadState;
    final downloadState = widget.geofenceService.downloadState;
    _uploading = uploadState == MissionTransferState.sending;
    _downloading = downloadState == MissionTransferState.requesting ||
        downloadState == MissionTransferState.receiving;

    return AlertDialog(
      title: Text(_t('电子围栏', 'Geofence')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _t(
                  '${AppText.ui('顶点数: ')}${widget.polygon.length}',
                  'Vertices: ${widget.polygon.length}',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _t(
                  AppText.ui('上传后需在飞控启用围栏才会生效：'),
                  'After upload, enable geofence on the FC:',
                ),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                _t(
                  AppText.ui('• FENCE_ENABLE = 1（启用围栏）\n') +
                  AppText.ui('• FENCE_TYPE 含多边形位（bit2，值 4）\n') +
                  AppText.ui('• 可选 FENCE_ACTION（越界动作：返航/降落等）'),
                  '• FENCE_ENABLE = 1\n'
                  '• FENCE_TYPE polygon bit (bit2, value 4)\n'
                  '• Optional FENCE_ACTION (RTL, Land, etc.)',
                ),
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _enableAfterUpload,
                onChanged: (v) => setState(() => _enableAfterUpload = v ?? true),
                title: Text(
                  _t('上传成功后自动写入 FENCE_ENABLE / FENCE_TYPE', 'Auto-set FENCE_ENABLE / FENCE_TYPE after upload'),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.onClear != null)
          TextButton(
            onPressed: (_clearing || _uploading || _downloading)
                ? null
                : _clearGeofence,
            child: Text(
              _clearing ? _t('清除中…', 'Clearing…') : _t('清除围栏', 'Clear'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        TextButton(
          onPressed: _downloading ? null : _downloadFromFc,
          child: Text(_downloading ? _t('下载中…', 'Downloading…') : _t('从飞控下载', 'Download')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(_t('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: _uploading || widget.polygon.length < 3 ? null : _uploadToFc,
          child: Text(_uploading ? _t('上传中…', 'Uploading…') : _t('上传到飞控', 'Upload')),
        ),
      ],
    );
  }

  Future<void> _uploadToFc() async {
    setState(() => _uploading = true);
    final ok = await widget.geofenceService.uploadGeofence(_plan);
    if (!mounted) return;
    if (!ok) {
      setState(() => _uploading = false);
      return;
    }

    for (var i = 0; i < 150; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      final st = widget.geofenceService.uploadState;
      if (st == MissionTransferState.completed) {
        if (_enableAfterUpload && widget.onEnableParams != null) {
          await widget.onEnableParams!();
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_t('电子围栏已上传并启用', 'Geofence uploaded and enabled')),
            ),
          );
          Navigator.pop(context, true);
        }
        return;
      }
      if (st == MissionTransferState.failed) {
        if (mounted) setState(() => _uploading = false);
        return;
      }
    }
    if (mounted) {
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('围栏上传超时', 'Geofence upload timed out'))),
      );
    }
  }

  Future<void> _downloadFromFc() async {
    await widget.geofenceService.downloadGeofence();
  }

  Future<void> _clearGeofence() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('确认清除围栏', 'Clear geofence?')),
        content: Text(
          _t(
            AppText.ui('将清除地图上的围栏；若已连接飞控，同时清除飞控围栏任务并关闭 FENCE_ENABLE。'),
            'This clears the map geofence; if connected, also clears the FC fence and sets FENCE_ENABLE=0.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              _t('确认', 'Confirm'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearing = true);
    try {
      await widget.onClear?.call();
      if (mounted) {
        Navigator.pop(context, 'cleared');
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }
}
