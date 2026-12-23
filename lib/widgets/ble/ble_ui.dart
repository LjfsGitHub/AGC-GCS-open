import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 蓝牙页顶部视觉锚点：同心圆光环 + 蓝牙图标。
///
/// 扫描时外圈有一段弧在转（2.4s/圈），停止即停 —— 让"正在找设备"这件事
/// 有一个可见的动效，而不是一整块静止的空白。
class BleHeroHalo extends StatefulWidget {
  const BleHeroHalo({
    super.key,
    this.scanning = false,
    this.connected = false,
    this.size = 96,
  });

  final bool scanning;
  final bool connected;
  final double size;

  @override
  State<BleHeroHalo> createState() => _BleHeroHaloState();
}

class _BleHeroHaloState extends State<BleHeroHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.scanning) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant BleHeroHalo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scanning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.scanning && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.connected
        ? AgcStatus.connection(connected: true)
        : AgcPalette.connection;
    final outer = widget.size;
    final inner = widget.size * 0.68;
    return SizedBox(
      width: outer,
      height: outer,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: outer,
            height: outer,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.10),
            ),
          ),
          if (widget.scanning)
            RotationTransition(
              turns: _controller,
              child: CustomPaint(
                size: Size(outer, outer),
                painter: _ArcRingPainter(color: accent),
              ),
            ),
          Container(
            width: inner,
            height: inner,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AgcSurface.panel(context),
              border: Border.all(
                color: accent.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
            child: Icon(
              Icons.bluetooth,
              size: widget.size * 0.30,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _ArcRingPainter extends CustomPainter {
  const _ArcRingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.75);
    final rect = Offset.zero & size;
    canvas.drawArc(
      rect.deflate(1),
      -math.pi / 2,
      math.pi / 2.4,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ArcRingPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 主操作按钮：扫描 / 停止。整宽胶囊，比默认 FilledButton 更高更醒目。
class BleScanPill extends StatelessWidget {
  const BleScanPill({
    super.key,
    required this.scanning,
    required this.onTap,
  });

  final bool scanning;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AgcPalette.connection;
    return SizedBox(
      height: 40,
      width: double.infinity,
      child: Material(
        color: scanning ? Colors.transparent : accent,
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AgcRadius.pill),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AgcRadius.pill),
              border: scanning
                  ? Border.all(color: accent.withValues(alpha: 0.55))
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  scanning ? Icons.stop_circle_outlined : Icons.radar,
                  size: 16,
                  color: scanning ? accent : Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  scanning ? '停止扫描' : '扫描附近设备',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: AgcType.medium,
                    color: scanning ? accent : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 分组标题：11px 灰字，可带右侧动作。
class BleSectionLabel extends StatelessWidget {
  const BleSectionLabel({super.key, required this.text, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: AgcType.caption,
                color: AgcSurface.textTertiary(context),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 主功能色卡：图标 + 标题 + 副标题 + 箭头。
/// 副标题用来承载"参数已缓存 · 秒开"这类性能承诺。
class BleActionTile extends StatelessWidget {
  const BleActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accent,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? AgcPalette.connection;
    return Material(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(AgcRadius.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.md,
            vertical: AgcSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AgcSurface.panel(context),
                  borderRadius: BorderRadius.circular(AgcRadius.tile),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: AgcSpacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: AgcType.subtitle,
                        fontWeight: AgcType.medium,
                        color: AgcSurface.textPrimary(context),
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AgcType.caption,
                          color: AgcSurface.textSecondary(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: AgcSurface.textTertiary(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
