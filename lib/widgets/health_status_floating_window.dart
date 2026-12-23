import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/telemetry_data.dart';
import '../services/ai_assistant/flight_controller_health_service.dart';
import '../services/ai_assistant/health_text_localizer.dart';
import '../services/storage_service.dart';
import '../providers/telemetry_provider.dart';
import '../config/app_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 健康状态悬浮窗口状态
enum HealthStatusWindowState {
  normal, // 正常显示
  minimized, // Minimize
}

/// 健康状态悬浮窗口组件
class HealthStatusFloatingWindow extends StatefulWidget {
  final TelemetryData telemetryData;
  final bool isConnected;
  final VoidCallback? onClose;

  const HealthStatusFloatingWindow({
    super.key,
    required this.telemetryData,
    required this.isConnected,
    this.onClose,
  });

  @override
  State<HealthStatusFloatingWindow> createState() =>
      _HealthStatusFloatingWindowState();
}

class _HealthStatusFloatingWindowState
    extends State<HealthStatusFloatingWindow> {
  HealthStatusWindowState _windowState =
      HealthStatusWindowState.minimized; // 默认Minimize
  final StorageService _storageService = StorageService();
  HealthStatusReport? _report;
  bool _isLoading = true;

  bool _isEnglishLocale(BuildContext context) {
    return Localizations.localeOf(context).languageCode.toLowerCase() == 'en';
  }

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  // clamp 辅助：避免 upper < lower 触发 ArgumentError
  double _clampTo(double value, double lower, double upper) {
    if (upper < lower) return upper;
    return value.clamp(lower, upper);
  }

  // 位置 clamp：upper 可能为负（窗口大于屏幕），此时退化为 0
  double _clampPos(double value, double upper) {
    final safeUpper = upper < 0 ? 0.0 : upper;
    return value.clamp(0.0, safeUpper);
  }

  // 窗口位置和大小
  Offset _position = Offset.zero;
  Size _size = const Size(400, 600); // 默认大小（桌面端）
  final Size _minSize = const Size(280, 350); // 最小大小（适配手机）
  final Size _maxSize = const Size(800, 1000); // 最大大小

  // 拖动相关
  bool _isDragging = false;
  Offset _dragStartPosition = Offset.zero;
  Offset _dragStartOffset = Offset.zero;

  // 悬浮按键大小
  static const double _floatingButtonSize = 56.0;

  @override
  void initState() {
    super.initState();
    _loadWindowPosition();
    _loadHealthReport();
  }

  /// 加载窗口位置
  Future<void> _loadWindowPosition() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }

    final savedX = _storageService.getDouble('health_status_window_x', 0.0);
    final savedY = _storageService.getDouble('health_status_window_y', 0.0);
    if (savedX > 0 || savedY > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final screenSize = MediaQuery.of(context).size;
          // 验证保存的位置是否有效
          final isMobile = screenSize.width < 600;
          final actualWidth = isMobile
              ? (screenSize.width * 0.95)
                  .clamp(_minSize.width, screenSize.width - 20)
              : _size.width;
          final actualHeight = isMobile
              ? (screenSize.height * 0.75)
                  .clamp(_minSize.height, screenSize.height * 0.85)
              : _size.height;

          // 如果保存的位置会导致窗口超出屏幕，则Center view
          if (savedX + actualWidth > screenSize.width ||
              savedY + actualHeight > screenSize.height) {
            setState(() {
              _position = Offset(
                (screenSize.width - actualWidth) / 2,
                (screenSize.height - actualHeight) / 2,
              );
            });
          } else {
            setState(() {
              _position = Offset(savedX, savedY);
            });
          }
        }
      });
    } else {
      // 如果没有保存的位置，在首次显示时居中
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final screenSize = MediaQuery.of(context).size;
          final isMobile = screenSize.width < 600;
          final actualWidth = isMobile
              ? (screenSize.width * 0.95)
                  .clamp(_minSize.width, screenSize.width - 20)
              : _size.width;
          final actualHeight = isMobile
              ? (screenSize.height * 0.75)
                  .clamp(_minSize.height, screenSize.height * 0.85)
              : _size.height;

          setState(() {
            _position = Offset(
              (screenSize.width - actualWidth) / 2,
              (screenSize.height - actualHeight) / 2,
            );
          });
        }
      });
    }
  }

  /// 保存窗口位置
  Future<void> _saveWindowPosition() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }
    await _storageService.setDouble('health_status_window_x', _position.dx);
    await _storageService.setDouble('health_status_window_y', _position.dy);
  }

  /// 加载健康报告
  Future<void> _loadHealthReport() async {
    setState(() {
      _isLoading = true;
    });

    final report =
        await FlightControllerHealthService.instance.performHealthCheck(
      widget.telemetryData,
      isConnected: widget.isConnected,
    );

    if (mounted) {
      setState(() {
        _report = report;
        _isLoading = false;
      });
    }
  }

  /// 切换窗口状态
  void _toggleWindowState() {
    setState(() {
      if (_windowState == HealthStatusWindowState.normal) {
        _windowState = HealthStatusWindowState.minimized;
      } else {
        _windowState = HealthStatusWindowState.normal;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_windowState == HealthStatusWindowState.minimized) {
      return _buildFloatingButton();
    } else {
      return _buildNormalWindow();
    }
  }

  /// 构建悬浮按键
  Widget _buildFloatingButton() {
    final statusColor =
        _report != null ? _getLevelColor(_report!.overallLevel) : Colors.grey;

    return Positioned(
      left: _position.dx,
      top: _position.dy,
      child: GestureDetector(
        onPanStart: (details) {
          _isDragging = true;
          _dragStartPosition = details.globalPosition;
          _dragStartOffset = _position;
        },
        onPanUpdate: (details) {
          if (_isDragging) {
            final delta = details.globalPosition - _dragStartPosition;
            setState(() {
              final screenSize = MediaQuery.of(context).size;
              final newX = (_dragStartOffset.dx + delta.dx).clamp(
                0.0,
                screenSize.width - _floatingButtonSize,
              );
              final newY = (_dragStartOffset.dy + delta.dy).clamp(
                0.0,
                screenSize.height - _floatingButtonSize,
              );
              _position = Offset(newX, newY);
            });
          }
        },
        onPanEnd: (_) {
          _isDragging = false;
          _saveWindowPosition();
        },
        onTap: _toggleWindowState,
        child: Container(
          width: _floatingButtonSize,
          height: _floatingButtonSize,
          decoration: BoxDecoration(
            color: statusColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: _report != null &&
                  (_report!.errorCount > 0 || _report!.warningCount > 0)
              ? Center(
                  child: Text(
                    '${_report!.errorCount + _report!.warningCount}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              : Icon(
                  _getLevelIcon(_report?.overallLevel ?? HealthLevel.healthy),
                  color: Theme.of(context).colorScheme.onPrimary,
                  size: 28,
                ),
        ),
      ),
    );
  }

  /// 构建正常窗口
  Widget _buildNormalWindow() {
    final glass = FrostedGlassTheme.of(context);
    final screenSize = MediaQuery.of(context).size;
    final isMobile = screenSize.shortestSide < 600; // 判断是否为手机（兼容横屏手机）

    // 根据屏幕大小动态调整窗口大小
    Size actualSize = _size;
    if (isMobile) {
      // 手机端：使用屏幕宽度的95%，高度不超过屏幕的75%（留出更多空间）
      final minWidth =
          _minSize.width > screenSize.width ? screenSize.width : _minSize.width;
      final minHeight = _minSize.height > screenSize.height
          ? screenSize.height
          : _minSize.height;
      final maxWidthCandidate = (screenSize.width - 20) > 0
          ? (screenSize.width - 20)
          : screenSize.width;
      final maxHeightCandidate = (screenSize.height * 0.85) > 0
          ? (screenSize.height * 0.85)
          : screenSize.height;
      actualSize = Size(
        _clampTo(screenSize.width * 0.95, minWidth, maxWidthCandidate), // 留出边距
        _clampTo(screenSize.height * 0.75, minHeight, maxHeightCandidate),
      );
    } else {
      // 兜底：避免横屏/小窗口高度不足导致位置 clamp 崩溃
      actualSize = Size(
        actualSize.width > screenSize.width
            ? screenSize.width
            : actualSize.width,
        actualSize.height > screenSize.height
            ? screenSize.height
            : actualSize.height,
      );
    }

    // 确保窗口位置在屏幕范围内
    final clampedX =
        _clampPos(_position.dx, screenSize.width - actualSize.width);
    final clampedY =
        _clampPos(_position.dy, screenSize.height - actualSize.height);

    // 如果位置为0或超出范围，Center view
    final finalX = (clampedX == 0.0 && _position.dx == 0.0)
        ? (screenSize.width - actualSize.width) / 2
        : clampedX;
    final finalY = (clampedY == 0.0 && _position.dy == 0.0)
        ? (screenSize.height - actualSize.height) / 2
        : clampedY;

    // 确保窗口大小和位置有效
    if (actualSize.width <= 0 || actualSize.height <= 0) {
      return const SizedBox.shrink();
    }

    // 确保位置在屏幕范围内
    final safeX = _clampPos(finalX, screenSize.width - actualSize.width);
    final safeY = _clampPos(finalY, screenSize.height - actualSize.height);

    return Positioned(
      left: safeX,
      top: safeY,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onPanStart: (details) {
            // 检查是否点击在标题栏区域
            if (details.localPosition.dy < 50) {
              _isDragging = true;
              _dragStartPosition = details.globalPosition;
              _dragStartOffset = _position;
            }
          },
          onPanUpdate: (details) {
            if (_isDragging) {
              final delta = details.globalPosition - _dragStartPosition;
              setState(() {
                final isMobile = screenSize.shortestSide < 600;
                final minWidth = _minSize.width > screenSize.width
                    ? screenSize.width
                    : _minSize.width;
                final minHeight = _minSize.height > screenSize.height
                    ? screenSize.height
                    : _minSize.height;
                final actualWidth = isMobile
                    ? _clampTo(
                        screenSize.width * 0.9, minWidth, screenSize.width)
                    : _size.width;
                final actualHeight = isMobile
                    ? _clampTo(screenSize.height * 0.8, minHeight,
                        screenSize.height * 0.9)
                    : _size.height;

                final newX = _clampPos(_dragStartOffset.dx + delta.dx,
                    screenSize.width - actualWidth);
                final newY = _clampPos(_dragStartOffset.dy + delta.dy,
                    screenSize.height - actualHeight);
                _position = Offset(newX, newY);
              });
            }
          },
          onPanEnd: (_) {
            _isDragging = false;
            _saveWindowPosition();
          },
          child: Container(
            width: actualSize.width,
            height: actualSize.height,
            decoration: BoxDecoration(
              color: glass.panelBackground,
              borderRadius: BorderRadius.circular(AgcRadius.md),
              border: Border.all(
                color: glass.panelBorder.withValues(alpha: 0.3),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                // 标题栏
                _buildTitleBar(),
                // 内容区域
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _report == null
                          ? _buildEmptyState()
                          : _buildContent(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 构建标题栏
  Widget _buildTitleBar() {
    final glass = FrostedGlassTheme.of(context);
    final isEnglish = _isEnglishLocale(context);
    final statusColor =
        _report != null ? _getLevelColor(_report!.overallLevel) : Colors.grey;
    final statusIcon =
        _report != null ? _getLevelIcon(_report!.overallLevel) : Icons.help;

    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: Row(
        children: [
          Icon(statusIcon, color: statusColor, size: 20),
          const SizedBox(width: 8),
          Text(
            _t(zh: '健康状态', en: 'Health Status'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          // 刷新按钮
          IconButton(
            icon: Icon(Icons.refresh, color: glass.iconColor, size: 18),
            onPressed: _loadHealthReport,
            tooltip: _t(zh: '刷新', en: 'Refresh'),
          ),
          // Minimize按钮
          IconButton(
            icon: Icon(Icons.minimize, color: glass.iconColor, size: 20),
            onPressed: _toggleWindowState,
            tooltip: _t(zh: '最小化', en: 'Minimize'),
          ),
          // 关闭按钮
          IconButton(
            icon: Icon(Icons.close, color: glass.iconColor, size: 20),
            onPressed: () {
              widget.onClose?.call();
            },
            tooltip: _t(zh: '关闭', en: 'Close'),
          ),
        ],
      ),
    );
  }

  /// 构建内容
  Widget _buildContent() {
    if (_report == null) {
      return _buildEmptyState();
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 统计信息
          _buildSummaryCard(_report!),
          const SizedBox(height: 16),
          // 检查结果列表
          if (_report!.checks.isEmpty)
            _buildEmptyState()
          else
            ..._report!.checks.map((check) => _buildCheckResultItem(check)),
        ],
      ),
    );
  }

  /// 构建统计信息卡片
  Widget _buildSummaryCard(HealthStatusReport report) {
    final statusColor = _getLevelColor(report.overallLevel);
    final glass = FrostedGlassTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(_t(zh: '总计', en: 'Total'), report.checks.length,
              glass.textPrimary),
          _buildStatItem(_t(zh: '严重', en: 'Critical'), report.errorCount,
              Colors.red),
          _buildStatItem(_t(zh: '警告', en: 'Warnings'), report.warningCount,
              Colors.orange),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, int count, Color color) {
    final glass = FrostedGlassTheme.of(context);
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            color: color,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: glass.textSecondary,
            fontSize: AgcType.bodySmall,
          ),
        ),
      ],
    );
  }

  /// 构建空状态
  Widget _buildEmptyState() {
    final glass = FrostedGlassTheme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.check_circle,
            size: 64,
            color: Colors.green.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            _t(zh: '所有检查通过！', en: 'All checks passed!'),
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建检查结果项
  Widget _buildCheckResultItem(HealthCheckResult result) {
    final glass = FrostedGlassTheme.of(context);
    final isEnglish = _isEnglishLocale(context);
    final levelColor = _getLevelColor(result.level);
    final levelIcon = _getLevelIcon(result.level);
    final category = HealthTextLocalizer.localizeCategory(
      result.category,
      isEnglish: isEnglish,
    );
    final message = HealthTextLocalizer.localizeMessage(
      result.message,
      isEnglish: isEnglish,
    );
    final suggestion = result.suggestion == null
        ? null
        : HealthTextLocalizer.localizeSuggestion(
            result.suggestion!,
            isEnglish: isEnglish,
          );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: levelColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(levelIcon, color: levelColor, size: 18),
              const SizedBox(width: 8),
              Text(
                category,
                style: TextStyle(
                  color: levelColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 13,
            ),
          ),
          if (suggestion != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: levelColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb, color: levelColor, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      suggestion,
                      style: TextStyle(
                        color: levelColor,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getLevelColor(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return Colors.green;
      case HealthLevel.warning:
        return Colors.orange;
      case HealthLevel.critical:
        return Colors.red;
    }
  }

  IconData _getLevelIcon(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return Icons.check_circle;
      case HealthLevel.warning:
        return Icons.warning;
      case HealthLevel.critical:
        return Icons.error;
    }
  }
}
