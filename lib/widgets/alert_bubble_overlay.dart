import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/alert_info.dart';
import '../services/alert_service.dart';
import '../utils/statustext_localizer.dart';

/// 飞控 STATUSTEXT 瞬时透明气泡：新消息弹出后自动淡出，不占用顶栏。
class AlertBubbleOverlay extends StatefulWidget {
  const AlertBubbleOverlay({
    super.key,
    required this.alertService,
    required this.top,
    this.horizontalPadding = 12,
    this.maxVisible = 3,
  });

  final AlertService alertService;
  final double top;
  final double horizontalPadding;
  final int maxVisible;

  @override
  State<AlertBubbleOverlay> createState() => _AlertBubbleOverlayState();
}

class _AlertBubbleOverlayState extends State<AlertBubbleOverlay> {
  final Set<String> _seenKeys = <String>{};
  final List<_BubbleEntry> _bubbles = <_BubbleEntry>[];
  bool _primed = false;

  @override
  void initState() {
    super.initState();
    widget.alertService.addListener(_onAlertsChanged);
    _primeSeenKeys();
    // 首帧留给地图绘制，避免连接瞬间大量 STATUSTEXT 触发 setState 与地图抢 UI 线程。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _primed = true;
    });
  }

  @override
  void didUpdateWidget(covariant AlertBubbleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alertService != widget.alertService) {
      oldWidget.alertService.removeListener(_onAlertsChanged);
      widget.alertService.addListener(_onAlertsChanged);
      _seenKeys.clear();
      _bubbles.clear();
      _primeSeenKeys();
    }
  }

  @override
  void dispose() {
    widget.alertService.removeListener(_onAlertsChanged);
    for (final entry in _bubbles) {
      entry.timer?.cancel();
    }
    super.dispose();
  }

  void _primeSeenKeys() {
    for (final alert in widget.alertService.alertHistory) {
      if (alert.source == 'STATUSTEXT') {
        _seenKeys.add(_alertKey(alert));
      }
    }
  }

  String _alertKey(AlertInfo alert) =>
      '${alert.source}|${alert.text}|${alert.timestamp.millisecondsSinceEpoch}';

  void _onAlertsChanged() {
    if (!_primed) return;

    final history = widget.alertService.alertHistory;
    if (history.isEmpty) {
      for (final entry in _bubbles) {
        entry.timer?.cancel();
      }
      _seenKeys.clear();
      if (_bubbles.isNotEmpty) {
        setState(() => _bubbles.clear());
      }
      return;
    }

    final newAlerts = <AlertInfo>[];
    for (final alert in history) {
      if (alert.source != 'STATUSTEXT') continue;
      final key = _alertKey(alert);
      if (_seenKeys.add(key)) {
        newAlerts.add(alert);
      }
    }
    if (newAlerts.isEmpty) return;
    setState(() {
      for (final alert in newAlerts) {
        _bubbles.add(_BubbleEntry(alert: alert, key: _alertKey(alert)));
      }
      while (_bubbles.length > widget.maxVisible) {
        final removed = _bubbles.removeAt(0);
        removed.timer?.cancel();
      }
    });
  }

  void _dismiss(String key) {
    if (!mounted) return;
    setState(() {
      _bubbles.removeWhere((entry) {
        if (entry.key == key) {
          entry.timer?.cancel();
          return true;
        }
        return false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bubbles.isEmpty) return const SizedBox.shrink();

    final maxBubbleWidth = math.min(
      300.0,
      MediaQuery.sizeOf(context).width * 0.48,
    );

    return Positioned(
      top: widget.top,
      left: widget.horizontalPadding,
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in _bubbles)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                  child: _AlertBubbleItem(
                    key: ValueKey(entry.key),
                    alert: entry.alert,
                    onDismissed: () => _dismiss(entry.key),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BubbleEntry {
  _BubbleEntry({required this.alert, required this.key});

  final AlertInfo alert;
  final String key;
  Timer? timer;
}

class _AlertBubbleItem extends StatefulWidget {
  const _AlertBubbleItem({
    super.key,
    required this.alert,
    required this.onDismissed,
  });

  final AlertInfo alert;
  final VoidCallback onDismissed;

  @override
  State<_AlertBubbleItem> createState() => _AlertBubbleItemState();
}

class _AlertBubbleItemState extends State<_AlertBubbleItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  Timer? _holdTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 480),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _controller.forward();
    _holdTimer = Timer(_holdDuration(widget.alert.severity), _startDismiss);
  }

  Duration _holdDuration(int severity) {
    if (severity <= 2) return const Duration(seconds: 8);
    if (severity <= 4) return const Duration(seconds: 5);
    return const Duration(seconds: 3);
  }

  void _startDismiss() {
    if (!mounted) return;
    _controller.reverse().then((_) {
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final text = StatusTextLocalizer.localize(
      widget.alert.text,
      loc: localizations,
    );
    final severityColor = Color(widget.alert.severityColor);

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Material(
          color: Colors.transparent,
          elevation: 4,
          shadowColor: Colors.black.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xA6111A24),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: severityColor.withValues(alpha: 0.55),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  widget.alert.severityIcon,
                  size: 14,
                  color: severityColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF2F7FA),
                      fontSize: 11,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                    ),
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
