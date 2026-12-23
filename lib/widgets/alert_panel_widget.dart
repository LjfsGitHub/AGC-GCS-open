import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/alert_info.dart';
import '../utils/statustext_localizer.dart';
import '../theme/agc_tokens.dart';

/// 报警信息面板组件
/// 参考：AGC/android工程 MainActivity.java 第2563-2749行
class AlertPanelWidget extends StatefulWidget {
  final List<AlertInfo> alerts;
  final VoidCallback? onClearAlerts;
  final ValueChanged<bool>? onExpandedChanged; // 展开状态变化回调
  final bool compact;
  /// 顶栏极简：仅图标，完整文案由 Tooltip 展示。
  final bool iconOnly;

  const AlertPanelWidget({
    super.key,
    this.alerts = const [],
    this.onClearAlerts,
    this.onExpandedChanged,
    this.compact = false,
    this.iconOnly = false,
  });

  @override
  State<AlertPanelWidget> createState() => _AlertPanelWidgetState();
}

class _AlertPanelWidgetState extends State<AlertPanelWidget> {
  bool _isExpanded = false;
  AlertInfo? _currentAlert;

  // 暴露展开状态，供外部使用
  bool get isExpanded => _isExpanded;

  // 暴露展开/收起方法，供外部调用
  void toggleExpanded() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
    // 通知外部展开状态变化
    widget.onExpandedChanged?.call(_isExpanded);
  }

  @override
  void initState() {
    super.initState();
    _updateCurrentAlert();
  }

  @override
  void didUpdateWidget(AlertPanelWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateCurrentAlert();
  }

  void _updateCurrentAlert() {
    // 只显示飞控发送的系统信息（STATUSTEXT），其他软件的信息不显示
    final filteredAlerts =
        widget.alerts.where((alert) => alert.source == 'STATUSTEXT').toList();

    if (filteredAlerts.isNotEmpty) {
      // 按严重程度和时间排序，获取最重要的报警
      final sortedAlerts = List<AlertInfo>.from(filteredAlerts);
      sortedAlerts.sort((a1, a2) {
        int severityCompare = a1.severity.compareTo(a2.severity);
        if (severityCompare != 0) {
          return severityCompare;
        }
        return a2.timestamp.compareTo(a1.timestamp);
      });

      final newTopAlert = sortedAlerts.first;
      if (_currentAlert != newTopAlert) {
        setState(() {
          _currentAlert = newTopAlert;
        });
      }
    } else {
      if (_currentAlert != null) {
        setState(() {
          _currentAlert = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final horizontalPadding =
        widget.iconOnly ? 4.0 : (widget.compact ? 5.0 : 8.0);
    final verticalPadding =
        widget.iconOnly ? 3.0 : (widget.compact ? 4.0 : 6.0);
    final iconSize =
        widget.iconOnly ? 13.0 : (widget.compact ? 14.0 : 16.0);
    final fontSize = widget.compact ? 11.0 : 12.0;
    final maxWidth = widget.iconOnly
        ? 28.0
        : (widget.compact ? 88.0 : 300.0);
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth), // 限制最大宽度，避免占用太多空间
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 当前报警横幅
          // 参考：AGC/android工程 MainActivity.java 第2496-2558行
          if (_currentAlert != null)
            Tooltip(
              message: StatusTextLocalizer.localize(
                _currentAlert!.text,
                loc: localizations,
              ),
              child: Material(
                color: Colors.transparent, // 透明背景，确保可以点击
                child: InkWell(
                  onTap: () {
                    toggleExpanded();
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: verticalPadding,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      border: Border.all(
                        color: Color(_currentAlert!.severityColor)
                            .withValues(alpha: 0.5),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _currentAlert!.severityIcon,
                          size: iconSize,
                          color: Color(_currentAlert!.severityColor),
                        ),
                        if (!widget.iconOnly) ...[
                          SizedBox(width: widget.compact ? 4 : 6),
                          Flexible(
                            child: Text(
                              _compactAlertText(
                                StatusTextLocalizer.localize(
                                  _currentAlert!.text,
                                  loc: localizations,
                                ),
                                localizations,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(_currentAlert!.severityColor),
                                fontSize: fontSize,
                                fontWeight: FontWeight.w500,
                                shadows: [
                                  Shadow(
                                    offset: const Offset(0, 0),
                                    blurRadius: 2,
                                    color: Colors.black.withValues(alpha: 0.8),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            )
          // 无报警信息时不显示任何内容

          // 历史报警信息面板不再在这里显示，改为在GroundStationScreen中使用Positioned显示
          // 这里只显示当前报警横幅
        ],
      ),
    );
  }

  String _compactAlertText(String localizedText, AppLocalizations localizations) {
    if (!widget.compact) return localizedText;
    if (localizedText.isEmpty) return '...';
    const maxLength = 8;
    if (localizedText.length <= maxLength) return localizedText;
    return '${localizedText.substring(0, maxLength)}…';
  }
}
