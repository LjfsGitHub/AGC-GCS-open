import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/main.dart' show MyApp;
import '../services/flight_log_download_service.dart';
import '../utils/app_text.dart';

/// 日志下载对话框
/// 显示下载进度和取消功能
class LogDownloadDialog extends StatefulWidget {
  final int logId;
  final int logSize;
  final FlightLogDownloadService downloadService;
  final int? targetSystem;
  final int? targetComponent;

  const LogDownloadDialog({
    super.key,
    required this.logId,
    required this.logSize,
    required this.downloadService,
    this.targetSystem,
    this.targetComponent,
  });

  @override
  State<LogDownloadDialog> createState() => _LogDownloadDialogState();
}

class _LogDownloadDialogState extends State<LogDownloadDialog> {
  double _progress = 0.0;
  bool _isDownloading = true;
  bool _isCancelled = false;
  String? _errorMessage;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    // 延后到首帧之后执行，避免在 initState 中访问 AppLocalizations.of(context)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startDownload();
    });
  }

  @override
  void dispose() {
    // 避免对话框关闭后仍回调 setState，或误关 Overlay 导致下层黑屏
    widget.downloadService.onDownloadProgress = null;
    widget.downloadService.onDownloadComplete = null;
    super.dispose();
  }

  /// 与 [showDialog(..., useRootNavigator: true)] 成对：必须用根 [NavigatorState] 关闭，
  /// 勿用 maybeOf 回退到内层 Navigator，否则会多 pop 掉地面站路由 → 整屏黑。
  void _popWithResult(bool value) {
    final root = MyApp.navigatorKey.currentState;
    if (root != null && root.canPop()) {
      root.pop(value);
      return;
    }
    if (!mounted) return;
    try {
      Navigator.of(context, rootNavigator: true).pop(value);
    } catch (e) {
      debugPrint('⚠️ [LogDownloadDialog] Failed to close dialog: $e');
    }
  }

  void _startDownload() async {
    if (!mounted) return;
    // 设置进度回调
    widget.downloadService.onDownloadProgress = (logId, progress) {
      if (mounted && logId == widget.logId) {
        setState(() {
          _progress = progress;
        });
      }
    };

    // 设置完成回调（服务会传入具体错误原因，便于用户排查）
    final l10n = AppLocalizations.of(context)!;
    widget.downloadService.onDownloadComplete = (logId, success, error) {
      if (mounted && logId == widget.logId) {
        setState(() {
          _isDownloading = false;
          if (!success) {
            _errorMessage = error ?? l10n.downloadFailed;
          }
        });

        // 不再延迟自动 pop：与「确定」竞态会二次 pop；由用户点「确定」关闭即可。
      }
    };

    // 开始下载（使用与列表一致的 target，否则飞控不响应 LOG_DATA）
    final success = await widget.downloadService.downloadLog(
      logId: widget.logId,
      size: widget.logSize,
      targetSystem: widget.targetSystem ?? 1,
      targetComponent: widget.targetComponent ?? 1,
    );

    if (!success && mounted) {
      setState(() {
        _isDownloading = false;
        if (_errorMessage == null) {
          _errorMessage = AppLocalizations.of(context)!.downloadFailed;
        }
      });
    }
  }

  void _cancelDownload() {
    setState(() {
      _isCancelled = true;
      _isDownloading = false;
    });
    // 通知服务真正中止后台下载：清理资源、删除半成品文件、发送 LOG_REQUEST_END。
    widget.downloadService.cancelDownload(widget.logId);
    _popWithResult(false);
  }

  @override
  Widget build(BuildContext context) {
    // 下载中禁止系统返回键直接关闭（避免误触中断下载）；下载结束后才允许返回。
    return PopScope(
      canPop: !_isDownloading,
      child: _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    return AlertDialog(
      title: Text(_t(zh: '下载日志', en: 'Download log')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isDownloading) ...[
            Text(_t(
                zh: '${AppText.ui('正在下载日志 #')}${widget.logId}${'...'}',
                en: 'Downloading log #${widget.logId}...')),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text('${(_progress * 100).toStringAsFixed(1)}%'),
          ] else if (_errorMessage != null) ...[
            const Icon(Icons.error, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ] else ...[
            const Icon(Icons.check_circle, color: Colors.green, size: 48),
            const SizedBox(height: 16),
            Text(_t(zh: '下载完成', en: 'Download complete')),
          ],
        ],
      ),
      actions: [
        if (_isDownloading)
          TextButton(
            onPressed: _cancelDownload,
            child: Text(_t(zh: '取消', en: 'Cancel')),
          )
        else
          TextButton(
            onPressed: () => _popWithResult(true),
            child: Text(_t(zh: '确定', en: 'Confirm')),
          ),
      ],
    );
  }
}
