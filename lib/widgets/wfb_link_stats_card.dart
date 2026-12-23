import 'dart:async';

import 'package:flutter/material.dart';

import '../services/video/wfb_link_stats_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';

/// 「链路体检」卡片：展示 WFB-NG 接收侧统计（丢包 / FEC 修复 / 收包速率）。
///
/// 数据来自 Android 端 `WfbNgLink` 每 500ms 一次的窗口统计，未启动图传时
/// 不会有数据，卡片按「无统计」降级显示，不阻塞其它 UI。
class WfbLinkStatsCard extends StatefulWidget {
  const WfbLinkStatsCard({
    super.key,
    this.statsStream,
    this.staleAfter = const Duration(milliseconds: 2500),
  });

  /// 测试用注入；为 null 时订阅平台事件通道。
  final Stream<WfbLinkStats>? statsStream;

  /// 超过该时长没有新样本即视为「无数据」。
  final Duration staleAfter;

  @override
  State<WfbLinkStatsCard> createState() => _WfbLinkStatsCardState();
}

class _WfbLinkStatsCardState extends State<WfbLinkStatsCard> {
  StreamSubscription<WfbLinkStats>? _subscription;
  Timer? _staleTimer;
  WfbLinkStats? _latest;
  final WfbLinkStatsSmoother _smoother = WfbLinkStatsSmoother();
  bool _channelFailed = false;

  @override
  void initState() {
    super.initState();
    _subscribe();
    _staleTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // 只用于刷新「是否有新样本」的判定，不主动拉数据。
      setState(() {});
    });
  }

  void _subscribe() {
    final stream = widget.statsStream ?? wfbLinkStatsStream();
    _subscription = stream.listen(
      (stats) {
        if (!mounted) return;
        setState(() {
          _latest = stats;
          _channelFailed = false;
          _smoother.add(stats);
        });
      },
      onError: (Object error) {
        debugPrint('⚠️ [链路体检] 统计通道错误: $error');
        if (!mounted) return;
        setState(() => _channelFailed = true);
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _staleTimer?.cancel();
    _staleTimer = null;
    super.dispose();
  }

  bool get _isStale {
    final stats = _latest;
    if (stats == null) return true;
    return DateTime.now().difference(stats.sampledAt) > widget.staleAfter;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final WfbLinkStats? stats = _isStale ? null : _latest;
    final WfbLinkQuality quality = stats?.quality ?? WfbLinkQuality.unavailable;
    final Color accent = _qualityColor(quality);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                AppText.tr('链路体检', 'Link health'),
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                _qualityLabel(quality),
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            AppText.tr(
              'WFB-NG 接收统计 · 每 0.5 秒采样',
              'WFB-NG RX stats · sampled every 0.5 s',
            ),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.micro,
            ),
          ),
          const SizedBox(height: 8),
          if (stats == null)
            Text(
              _channelFailed
                  ? AppText.tr(
                      '当前平台未提供链路统计（仅 Android 图传可用）',
                      'Link stats are unavailable on this platform (Android video link only)',
                    )
                  : AppText.tr(
                      '暂无统计：图传未启动，或 USB 网卡未识别',
                      'No stats yet: video link not started, or USB adapter not detected',
                    ),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11,
                height: 1.35,
              ),
            )
          else ...[
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _metric(
                  label: AppText.tr('丢包率', 'Loss'),
                  value: _percent(_smoother.lossRate ?? stats.lossRate),
                  color: _lossColor(_smoother.lossRate ?? stats.lossRate),
                ),
                _metric(
                  label: AppText.tr('FEC 修复', 'FEC fixed'),
                  value:
                      _percent(_smoother.fecRecoveryRate ?? stats.fecRecoveryRate),
                  color: scheme.onSurface,
                ),
                _metric(
                  label: AppText.tr('收包速率', 'Packet rate'),
                  value: '${stats.packetsPerSecond.toStringAsFixed(0)}/s',
                  color: scheme.onSurface,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${AppText.tr('解码失败', 'Decrypt err')} ${stats.decErr}'
              ' · ${AppText.tr('坏包', 'Bad')} ${stats.bad}'
              ' · ${AppText.tr('本窗口收包', 'Window packets')} ${stats.packetsAll}',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.micro,
                height: 1.3,
              ),
            ),
            if (_hint(stats) != null) ...[
              const SizedBox(height: 6),
              Text(
                _hint(stats)!,
                style: TextStyle(
                  color: accent,
                  fontSize: AgcType.micro,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _metric({
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: AgcType.micro,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  String _percent(double ratio) => '${(ratio * 100).toStringAsFixed(1)}%';

  Color _lossColor(double lossRate) {
    if (lossRate <= 0.02) return AgcStatus.success;
    if (lossRate <= 0.08) return AgcStatus.warning;
    return AgcStatus.danger;
  }

  Color _qualityColor(WfbLinkQuality quality) {
    switch (quality) {
      case WfbLinkQuality.good:
        return AgcStatus.success;
      case WfbLinkQuality.fair:
        return AgcStatus.warning;
      case WfbLinkQuality.poor:
        return AgcStatus.danger;
      case WfbLinkQuality.idle:
      case WfbLinkQuality.unavailable:
        return AgcStatus.neutral;
    }
  }

  String _qualityLabel(WfbLinkQuality quality) {
    switch (quality) {
      case WfbLinkQuality.good:
        return AppText.tr('良好', 'Good');
      case WfbLinkQuality.fair:
        return AppText.tr('一般', 'Fair');
      case WfbLinkQuality.poor:
        return AppText.tr('较差', 'Poor');
      case WfbLinkQuality.idle:
        return AppText.tr('等待数据', 'Waiting');
      case WfbLinkQuality.unavailable:
        return AppText.tr('无数据', 'No data');
    }
  }

  /// 只给「可操作」的提示，避免变成日志面板。
  String? _hint(WfbLinkStats stats) {
    if (stats.decodeErrorRate > 0.02) {
      return AppText.tr(
        '解密失败偏高：确认 gs.key 与机载端一致',
        'High decrypt failures: verify gs.key matches the air unit',
      );
    }
    if (stats.quality == WfbLinkQuality.poor) {
      return AppText.tr(
        '丢包偏高：先核对信道/频宽是否与机载一致，再检查天线方向与遮挡',
        'High packet loss: check channel/bandwidth against the air unit, then antenna aim and obstruction',
      );
    }
    if (stats.quality == WfbLinkQuality.fair) {
      return AppText.tr(
        '轻微丢包：可尝试抬高天线，或改用 20 MHz 频宽',
        'Slight packet loss: try raising the antenna, or switch to 20 MHz bandwidth',
      );
    }
    return null;
  }
}
