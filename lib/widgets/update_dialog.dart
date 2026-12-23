import 'dart:io';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_update_info.dart';
import '../services/update_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import 'dart:math' as math;
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// Apply更新对话框
class UpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final PackageInfo? currentPackageInfo;

  const UpdateDialog({
    super.key,
    required this.updateInfo,
    this.currentPackageInfo,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _errorMessage;

  /// 本站内更新失败后的兜底入口：直接用系统浏览器下载同一个 APK。
  /// 部分 ROM 会拦截「应用内拉起安装器」，但允许从「下载」目录安装。
  String? _fallbackUrl;

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return WillPopScope(
      onWillPop: () async {
        // 更新进行中（下载/启动安装）时，不允许关闭，避免用户回到主界面继续操作。
        if (_isDownloading) return false;
        // 如果是强制更新，不允许关闭
        return !widget.updateInfo.isForced;
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        // 固定 40 在小屏/大字体时容易导致竖向空间不足，改为更保守的内边距。
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxHeight = constraints.maxHeight.isFinite
                  ? math.min(600.0, constraints.maxHeight)
                  : 600.0;

              return FrostedGlassContainer(
                borderRadius: BorderRadius.circular(AgcRadius.md),
                backgroundColor: glass.panelBackground,
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: 500, maxHeight: maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 标题和版本信息（同一行）
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: glass.iconBackground,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(Icons.system_update,
                                  color: glass.iconColor, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Builder(
                              builder: (context) {
                                final localizations =
                                    AppLocalizations.of(context)!;
                                return Text(
                                  localizations.newVersionFound,
                                  style: TextStyle(
                                    color: glass.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                );
                              },
                            ),
                            const Spacer(), // 填充空间
                            // 版本对比（紧凑版，放在标题右侧）
                            _buildCompactVersionComparison(),
                          ],
                        ),
                        const SizedBox(height: 16),

                        Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return Text(
                              localizations.updateContent,
                              style: TextStyle(
                                color: glass.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            );
                          },
                        ),
                        // Android 且服务端提供补丁、当前版本匹配时，提示可增量更新
                        if (Platform.isAndroid &&
                            widget.currentPackageInfo != null &&
                            widget.updateInfo.canUsePatch('android',
                                widget.currentPackageInfo!.version)) ...[
                          const SizedBox(height: 8),
                          Text(
                            _t(context,
                                zh: '${AppText.ui('检测到可用增量更新，下载大小约 ')}${_formatSize(widget.updateInfo.getPatchSize() ?? 0)}',
                                en: 'Incremental update available, download size is about ${_formatSize(widget.updateInfo.getPatchSize() ?? 0)}'),
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),

                        // 关键：让更新内容占用“剩余高度”，避免整体 Column 竖向溢出。
                        Flexible(
                          fit: FlexFit.loose,
                          child: _buildUpdateContent(),
                        ),
                        const SizedBox(height: 16),

                        // 下载进度（如果正在下载）
                        if (_isDownloading) ...[
                          _buildDownloadProgress(),
                          const SizedBox(height: 16),
                        ],

                        // 错误信息
                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                              border: Border.all(
                                color: Colors.red.withOpacity(0.5),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline,
                                    color: Colors.red, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                        color: Colors.red, fontSize: AgcType.bodySmall),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // 按钮
                        _buildActionButtons(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// 构建紧凑版版本对比（用于标题右侧）
  Widget _buildCompactVersionComparison() {
    final glass = FrostedGlassTheme.of(context);
    final currentVersion = widget.currentPackageInfo?.version ?? 'Unknown';
    final newVersion = widget.updateInfo.latestVersion;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            currentVersion,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.arrow_forward, size: 16),
          ),
          Text(
            newVersion,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建更新内容列表
  Widget _buildUpdateContent() {
    final glass = FrostedGlassTheme.of(context);
    if (widget.updateInfo.updateContent.isEmpty) {
      return Center(
        child: Text(
          _t(context, zh: '暂无更新说明', en: 'No update notes available'),
          style: TextStyle(
            color: glass.textSecondary,
            fontSize: 14,
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: false, // 不使用shrinkWrap，让ListView可以滚动
      physics: const AlwaysScrollableScrollPhysics(), // 始终可滚动
      itemCount: widget.updateInfo.updateContent.length,
      itemBuilder: (context, index) {
        final content = widget.updateInfo.updateContent[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(top: 6, right: 12),
                decoration: BoxDecoration(
                    color: glass.iconColor, shape: BoxShape.circle),
              ),
              Expanded(
                child: Text(
                  content,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 14,
                    height: 1.5, // 增加行高，提高可读性
                  ),
                  maxLines: null, // 不限制行数，允许换行
                  overflow: TextOverflow.visible, // 允许文本溢出可见（会换行）
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建下载进度
  Widget _buildDownloadProgress() {
    final glass = FrostedGlassTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _t(context, zh: '下载中...', en: 'Downloading...'),
              style: TextStyle(fontSize: 14),
            ),
            Text(
              '${(_downloadProgress * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: LinearProgressIndicator(
            value: _downloadProgress,
            backgroundColor: glass.panelBorder.withOpacity(0.2),
            valueColor: AlwaysStoppedAnimation<Color>(glass.iconColor),
            minHeight: 6,
          ),
        ),
      ],
    );
  }

  /// 构建操作按钮
  Widget _buildActionButtons() {
    final glass = FrostedGlassTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 应用内更新失败后：用系统浏览器下载同一个包（绕开 ROM 对应用内安装器的限制）
        if (_fallbackUrl != null && !_isDownloading) ...[
          TextButton(
            onPressed: () async {
              final url = _fallbackUrl;
              if (url == null) return;
              try {
                await launchUrl(Uri.parse(url),
                    mode: LaunchMode.externalApplication);
              } catch (e) {
                debugPrint('打开下载链接失败: $e');
              }
            },
            child: Text(
              _t(context,
                  zh: '改用浏览器下载', en: 'Download in browser'),
              style: TextStyle(color: glass.textPrimary, fontSize: 14),
            ),
          ),
          const SizedBox(width: 4),
        ],
        // 如果不是强制更新，显示"稍后更新"按钮
        if (!widget.updateInfo.isForced && !_isDownloading)
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                Navigator.of(context).pop(false);
              },
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: glass.panelBorder,
                    width: 1,
                  ),
                ),
                child: Text(
                  _t(context, zh: '稍后', en: 'Later'),
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        if (!widget.updateInfo.isForced && !_isDownloading)
          const SizedBox(width: 12),
        // 立即更新按钮
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _isDownloading ? null : _handleUpdate,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: glass.buttonBackground,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                  color: glass.panelBorder,
                  width: 1,
                ),
              ),
              child: _isDownloading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(glass.iconColor),
                      ),
                    )
                  : Text(
                      _t(context, zh: '立即更新', en: 'Update now'),
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// 处理更新
  Future<void> _handleUpdate() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _errorMessage = null;
      _fallbackUrl = null;
    });

    try {
      final updateService = UpdateService();
      final success = await updateService.downloadAndInstall(
        widget.updateInfo,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = progress;
          });
        },
      );

      if (success) {
        // 下载成功，关闭对话框
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        // 把服务里的具体失败原因透出来，别再只显示一句无法定位的通用文案
        final detail = updateService.lastErrorMessage;
        final hasDetail = detail != null && detail.trim().isNotEmpty;
        setState(() {
          _isDownloading = false;
          _errorMessage = hasDetail
              ? _t(context,
                  zh: '下载或安装失败：' + detail,
                  en: 'Download or install failed: $detail')
              : _t(context,
                  zh: AppText.ui('下载或安装失败，请稍后重试'),
                  en: 'Download or install failed, please try again later');
          // 失败后给一个不依赖应用内安装器的兜底入口
          if (Platform.isAndroid) {
            final url = widget.updateInfo.getDownloadUrl('android');
            _fallbackUrl =
                (url != null && url.trim().isNotEmpty) ? url.trim() : null;
          }
        });
      }
    } catch (e) {
      setState(() {
        _isDownloading = false;
        _errorMessage = _t(context, zh: '更新失败：$e', en: 'Update failed: $e');
      });
    }
  }
}
