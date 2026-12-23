import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 单商品配置：rewardType、展示名称、所需积分、图片资源路径
class _RewardItem {
  const _RewardItem({
    required this.rewardType,
    required this.title,
    required this.points,
    required this.imageAsset,
  });
  final String rewardType;

  /// Localized display title (built with [AppLocalizations] each frame).
  final String title;
  final int points;
  final String imageAsset;
}

/// 积分兑换页：多商品卡片（50 无门槛券 + 三款飞控）、兑换记录。
class PointsRedeemScreen extends StatefulWidget {
  const PointsRedeemScreen({super.key});

  @override
  State<PointsRedeemScreen> createState() => _PointsRedeemScreenState();
}

class _PointsRedeemScreenState extends State<PointsRedeemScreen> {
  List<_RewardItem> _rewardItems(AppLocalizations l10n) => [
        _RewardItem(
          rewardType: 'coupon_50',
          title: l10n.pointsRedeemRewardCoupon50,
          points: 50,
          imageAsset: 'assets/images/points_redeem/coupon_50.png',
        ),
        _RewardItem(
          rewardType: 'AET-405',
          title: l10n.pointsRedeemRewardAet405aWing,
          points: 189,
          imageAsset: 'assets/images/connection_devices/aet_405a_spp.webp',
        ),
        _RewardItem(
          rewardType: 'AET-H743',
          title: l10n.pointsRedeemRewardAetH743Basic,
          points: 289,
          imageAsset: 'assets/images/connection_devices/aet_h743_spp.webp',
        ),
        _RewardItem(
          rewardType: 'AET-H743-AIR',
          title: 'AET-H743-AIR',
          points: 269,
          imageAsset: 'assets/images/connection_devices/aet_h743_air.webp',
        ),
        _RewardItem(
          rewardType: 'AET-U7',
          title: l10n.pointsRedeemRewardAetU7,
          points: 1299,
          imageAsset: 'assets/images/connection_devices/aet_u7.webp',
        ),
      ];

  List<Map<String, dynamic>> _history = [];
  bool _historyLoading = true;
  bool _redeemLoading = false;
  String? _lastRedeemedCode;
  String? _lastRedeemedAt;
  String? _lastRedeemedTitle;

  int _availablePoints(BuildContext context) =>
      context.read<AuthProvider>().points;

  String _rewardTypeToTitle(String? rewardType, AppLocalizations l10n) {
    if (rewardType == null || rewardType.isEmpty)
      return l10n.pointsRedeemUnknownReward;
    for (final e in _rewardItems(l10n)) {
      if (e.rewardType == rewardType) return e.title;
    }
    return rewardType;
  }

  Future<void> _loadHistory() async {
    setState(() {
      _historyLoading = true;
      _history = [];
    });
    try {
      final list = await ApiService().getRedemptionHistory();
      if (mounted) {
        setState(() {
          _history = list;
          _historyLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _historyLoading = false);
    }
  }

  Future<void> _redeem(_RewardItem item) async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (_availablePoints(context) < item.points) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final d = AppLocalizations.of(ctx)!;
        return AlertDialog(
          title: Text(d.pointsRedeemConfirmTitle),
          content: Text(d.pointsRedeemConfirmMessage(item.points, item.title)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(d.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(d.pointsRedeemConfirmSubmit),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _redeemLoading = true;
      _lastRedeemedCode = null;
      _lastRedeemedAt = null;
      _lastRedeemedTitle = null;
    });
    try {
      final data = await ApiService().redeemPoints(item.rewardType);
      final code = data['code']?.toString();
      final createdAt = data['created_at']?.toString();
      if (mounted && code != null) {
        await auth.fetchUser();
        await _loadHistory();
        if (!mounted) return;
        setState(() {
          _lastRedeemedCode = code;
          _lastRedeemedAt = createdAt;
          _lastRedeemedTitle = item.title;
          _redeemLoading = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.pointsRedeemSuccessSnack)),
          );
        }
      } else {
        if (mounted) setState(() => _redeemLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _redeemLoading = false);
        final msg = e.toString().replaceFirst(RegExp(r'^Exception:?\s*'), '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text(AppLocalizations.of(context)!.pointsRedeemFailed(msg))),
        );
      }
    }
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(AppLocalizations.of(context)!.pointsRedeemCopied)),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final rewards = _rewardItems(l10n);

    return AgcPageScaffold(
      title: l10n.pointsRedeemScreenTitle,
      accentColor: AgcPalette.data,
      body: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final total = auth.points;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AgcFlatPanel(
                  radius: AgcRadius.md,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.pointsRedeemCurrentPoints(total),
                        style: TextStyle(
                            color: glass.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.pointsRedeemCodeUsageHint,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 12.0;
                    const maxCardWidth = 120.0;
                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: rewards.map((item) {
                        final canRedeem =
                            total >= item.points && !_redeemLoading;
                        return SizedBox(
                          width: maxCardWidth,
                          child: AgcFlatPanel(
                            radius: AgcRadius.badge,
                            padding: EdgeInsets.zero,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: ClipRRect(
                                    borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(10)),
                                    child: Image.asset(
                                      item.imageAsset,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        color: glass.surfaceContainerHighest,
                                        child: Center(
                                          child: Text(
                                            item.title,
                                            style: TextStyle(
                                                color: glass.onSurfaceVariant,
                                                fontSize: 11),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(8, 6, 8, 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: TextStyle(
                                            color: glass.onSurface,
                                            fontSize: AgcType.bodySmall,
                                            fontWeight: FontWeight.w600),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        l10n.pointsRedeemPointsCost(
                                            item.points),
                                        style: TextStyle(
                                            color: glass.onSurfaceVariant,
                                            fontSize: 11),
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        width: double.infinity,
                                        child: FilledButton(
                                          onPressed: canRedeem
                                              ? () => _redeem(item)
                                              : null,
                                          style: FilledButton.styleFrom(
                                            foregroundColor: glass.onSurface,
                                            backgroundColor:
                                                glass.surfaceContainerHigh,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 6),
                                            minimumSize: Size.zero,
                                          ),
                                          child: Text(
                                              canRedeem
                                                  ? l10n.pointsRedeemAction
                                                  : l10n
                                                      .pointsRedeemInsufficient,
                                              style: const TextStyle(
                                                  fontSize: AgcType.bodySmall)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 20),
                if (_lastRedeemedCode != null) ...[
                  AgcFlatPanel(
                    radius: AgcRadius.md,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_lastRedeemedTitle != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              l10n.pointsRedeemLastRedemption(
                                  _lastRedeemedTitle!),
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText(
                                    _lastRedeemedCode!,
                                    style: TextStyle(
                                        color: glass.onSurface,
                                        fontSize: 13,
                                        fontFamily: 'monospace'),
                                  ),
                                  if (_lastRedeemedAt != null &&
                                      _lastRedeemedAt!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        l10n.pointsRedeemRedeemedAt(
                                          _lastRedeemedAt!.length > 19
                                              ? _lastRedeemedAt!
                                                  .substring(0, 19)
                                              : _lastRedeemedAt!,
                                        ),
                                        style: TextStyle(
                                            color: glass.onSurfaceVariant,
                                            fontSize: 11),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _copyCode(_lastRedeemedCode!),
                              icon: Icon(Icons.copy,
                                  size: 18, color: glass.onSurface),
                              label: Text(l10n.pointsRedeemCopy),
                              style: TextButton.styleFrom(
                                foregroundColor: glass.onSurface,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Text(
                  l10n.pointsRedeemHistoryTitle,
                  style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                if (_historyLoading)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: CircularProgressIndicator(color: glass.onSurface),
                    ),
                  )
                else if (_history.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.pointsRedeemEmptyHistory,
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 14),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _history.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = _history[index];
                      final code = item['code']?.toString() ?? '';
                      final createdAt = item['created_at']?.toString() ?? '';
                      final verifiedAt = item['verified_at']?.toString();
                      final isVerified =
                          verifiedAt != null && verifiedAt.isNotEmpty;
                      final rewardType = item['reward_type']?.toString();
                      final typeTitle = _rewardTypeToTitle(rewardType, l10n);
                      return AgcFlatPanel(
                        radius: AgcRadius.sm,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        typeTitle,
                                        style: TextStyle(
                                            color: glass.onSurface,
                                            fontSize: AgcType.bodySmall),
                                      ),
                                      if (isVerified) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AgcStatus.success
                                                .withValues(alpha: 0.2),
                                            borderRadius:
                                                BorderRadius.circular(AgcRadius.xs),
                                          ),
                                          child: Text(
                                              l10n.pointsRedeemStatusVerified,
                                              style: TextStyle(
                                                  color: Colors.green.shade700,
                                                  fontSize: 11)),
                                        ),
                                      ],
                                    ],
                                  ),
                                  SelectableText(
                                    code,
                                    style: TextStyle(
                                        color: glass.onSurface,
                                        fontSize: 13,
                                        fontFamily: 'monospace'),
                                  ),
                                  if (createdAt.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        l10n.pointsRedeemRedeemedAt(
                                            createdAt.length > 19
                                                ? createdAt.substring(0, 19)
                                                : createdAt),
                                        style: TextStyle(
                                            color: glass.onSurfaceVariant,
                                            fontSize: 11),
                                      ),
                                    ),
                                  if (isVerified)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        l10n.pointsRedeemVerifiedAt(
                                            verifiedAt.length > 19
                                                ? verifiedAt.substring(0, 19)
                                                : verifiedAt),
                                        style: TextStyle(
                                            color: Colors.green.shade700,
                                            fontSize: 11),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _copyCode(code),
                              icon: Icon(Icons.copy,
                                  size: 20, color: glass.onSurface),
                              tooltip: l10n.pointsRedeemCopy,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
