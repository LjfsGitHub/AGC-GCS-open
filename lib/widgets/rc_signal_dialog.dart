import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../theme/agc_tokens.dart';

/// RC信号对话框，完全按照参考样式实现
class RcSignalDialog extends StatefulWidget {
  final double rssi; // RSSI值（百分比）
  final double lq; // LQ值（百分比）
  final bool initialRssiSelected; // 初始RSSI是否选中
  final ValueChanged<bool>? onSignalTypeChanged; // 信号类型改变回调

  const RcSignalDialog({
    super.key,
    this.rssi = 0.0,
    this.lq = 0.0,
    this.initialRssiSelected = true, // 默认RSSI选中
    this.onSignalTypeChanged,
  });

  @override
  State<RcSignalDialog> createState() => _RcSignalDialogState();
}

class _RcSignalDialogState extends State<RcSignalDialog> {
  late bool _isRssiSelected;

  @override
  void initState() {
    super.initState();
    _isRssiSelected = widget.initialRssiSelected;
  }

  @override
  Widget build(BuildContext context) {
    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(12),
      showBorder: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // RSSI面板
          _buildPanel(
            label: 'RSSI',
            value: widget.rssi,
            icon: Icons.signal_cellular_alt,
            isSelected: _isRssiSelected,
            onTap: () {
              if (!_isRssiSelected) {
                setState(() {
                  _isRssiSelected = true;
                });
                widget.onSignalTypeChanged?.call(true);
              }
            },
          ),
          const SizedBox(width: 8),
          // LQ面板
          _buildPanel(
            label: 'LQ',
            value: widget.lq,
            icon: Icons.signal_cellular_alt,
            isSelected: !_isRssiSelected,
            onTap: () {
              if (_isRssiSelected) {
                setState(() {
                  _isRssiSelected = false;
                });
                widget.onSignalTypeChanged?.call(false);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPanel({
    required String label,
    required double value,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 80,
        constraints: const BoxConstraints(
          minHeight: 80,
          maxHeight: 100, // 增加最大高度以适应Windows平台的文本渲染
        ),
        padding: const EdgeInsets.symmetric(
            horizontal: 8, vertical: 6), // 减小垂直padding
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF00BFFF)
              : Colors.transparent, // 选中时蓝色背景，未选中时透明
          border: Border.all(
            color: glass.panelBorder, // 主题边框
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AgcRadius.sm),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min, // 使用min以适应内容
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22, // 稍微减小图标尺寸
              color: isSelected ? Colors.white : glass.iconColor,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : glass.textPrimary,
                fontSize: 11, // 稍微减小字体
                height: 1.2, // 设置行高以减小实际高度
                decoration: TextDecoration.none, // 去掉下划线
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${value.toStringAsFixed(0)}%',
              style: TextStyle(
                color: isSelected ? Colors.white : glass.textPrimary,
                fontSize: 13, // 稍微减小字体
                fontWeight: FontWeight.bold,
                height: 1.2, // 设置行高以减小实际高度
                decoration: TextDecoration.none, // 去掉下划线
              ),
            ),
          ],
        ),
      ),
    );
  }
}
