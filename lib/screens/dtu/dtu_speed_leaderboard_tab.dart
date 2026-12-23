import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/dtu_cloud_api_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/dtu_cloud_error_localization.dart';
import '../../utils/dtu_pilot_label.dart';
import '../../widgets/cached_network_image.dart';
import '../../utils/app_text.dart';

/// RC 极速榜 Tab。
class DtuSpeedLeaderboardTab extends StatefulWidget {
  final bool compact;

  const DtuSpeedLeaderboardTab({super.key, this.compact = false});

  @override
  State<DtuSpeedLeaderboardTab> createState() => _DtuSpeedLeaderboardTabState();
}

class _DtuSpeedLeaderboardTabState extends State<DtuSpeedLeaderboardTab> {
  final DtuCloudApiService _api = DtuCloudApiService();
  List<DtuSpeedRankEntry> _entries = [];
  DtuSpeedRankMe? _me;
  bool _loading = false;
  String? _error;
  String _period = 'today';
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _api.init();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _api.syncUserProfile(
        nickname: auth.nickname ?? '',
        avatarUrl: auth.avatarUrl ?? '',
      );
      final bindings = await _api.listBindings();
      final byImei = {for (final b in bindings) b.imei: b};
      final entries = await _api.getSpeedRankings(period: _period);
      DtuSpeedRankMe? me;
      try {
        me = await _api.getMySpeedRanking(period: _period);
      } catch (_) {}
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _entries = entries.map((e) => _enrichEntry(e, auth, byImei)).toList();
        _me = me;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = localizeDtuCloudError(AppLocalizations.of(context)!, e);
      });
    }
  }

  DtuSpeedRankEntry _enrichEntry(
    DtuSpeedRankEntry entry,
    AuthProvider auth,
    Map<String, DtuImeiBinding> byImei,
  ) {
    var nickname = entry.nickname;
    var avatarUrl = entry.avatarUrl;
    final imei = entry.imei;
    if (imei.length == 15) {
      final binding = byImei[imei];
      final alias = dtuSanitizePilotLabel(binding?.alias ?? '');
      if (alias.isNotEmpty) nickname ??= alias;
    }
    if (entry.isMe) {
      nickname ??= auth.nickname;
      avatarUrl ??= auth.avatarUrl;
    }
    final label = dtuResolvePilotLabel(
      nickname: nickname,
      displayName: entry.displayName,
    );
    return DtuSpeedRankEntry(
      rank: entry.rank,
      displayName: label,
      imei: entry.imei,
      maxSpeedKmh: entry.maxSpeedKmh,
      isMe: entry.isMe,
      nickname: dtuSanitizePilotLabel(nickname ?? '').isNotEmpty
          ? dtuSanitizePilotLabel(nickname!)
          : null,
      avatarUrl: avatarUrl,
    );
  }

  String _nicknameForEntry(DtuSpeedRankEntry entry, AuthProvider auth) {
    final label = dtuResolvePilotLabel(
      nickname: entry.nickname,
      displayName: entry.displayName,
    );
    if (label != kDtuDefaultPilotLabel) return label;
    if (entry.isMe) {
      final me = auth.nickname?.trim();
      if (me != null && me.isNotEmpty && !dtuLooksLikeImei(me)) return me;
      final username = auth.userInfo?['username']?.toString().trim();
      if (username != null &&
          username.isNotEmpty &&
          !dtuLooksLikeImei(username)) {
        return username;
      }
    }
    return kDtuDefaultPilotLabel;
  }

  String? _avatarForEntry(DtuSpeedRankEntry entry, AuthProvider auth) {
    if (entry.avatarUrl != null && entry.avatarUrl!.isNotEmpty) {
      return entry.avatarUrl;
    }
    if (entry.isMe) return auth.avatarUrl;
    return null;
  }

  Widget _buildAvatar({
    required DtuSpeedRankEntry entry,
    required AuthProvider auth,
    required bool compact,
  }) {
    final radius = compact ? 14.0 : 18.0;
    final nickname = _nicknameForEntry(entry, auth);
    final avatarUrl = _avatarForEntry(entry, auth);
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Text(
        nickname.isNotEmpty ? nickname[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: compact ? 10 : 13,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
      ),
    );

    if (avatarUrl == null || avatarUrl.isEmpty) return fallback;

    return AppCachedNetworkAvatar(
      avatarUrl: avatarUrl,
      baseUrl: AppConfig.baseUrl,
      radius: radius,
      fallback: fallback,
    );
  }

  String _periodLabel() {
    switch (_period) {
      case 'week':
        return AppText.ui('本周');
      case 'all':
        return AppText.ui('历史');
      default:
        return AppText.ui('今日');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final c = widget.compact;

    if (!auth.isLoggedIn) {
      return Center(
        child: Text(
          AppText.ui('请先登录查看极速榜'),
          style: TextStyle(fontSize: c ? 11 : 14),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(c ? 8 : 16, c ? 4 : 12, c ? 8 : 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppText.ui('RC 极速榜'),
                style: TextStyle(
                  fontSize: c ? 12 : 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: c ? 4 : 8),
              SegmentedButton<String>(
                style: SegmentedButton.styleFrom(
                  visualDensity:
                      c ? VisualDensity.compact : VisualDensity.standard,
                  textStyle: TextStyle(fontSize: c ? 10 : 14, height: 1.1),
                  minimumSize: Size(0, c ? 32 : 40),
                  tapTargetSize: c
                      ? MaterialTapTargetSize.shrinkWrap
                      : MaterialTapTargetSize.padded,
                  padding: EdgeInsets.symmetric(
                    horizontal: c ? 6 : 12,
                    vertical: c ? 6 : 8,
                  ),
                ),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'today', label: Text(AppText.tr('今日', 'Today'))),
                  ButtonSegment(value: 'week', label: Text(AppText.tr('本周', 'This week'))),
                  ButtonSegment(value: 'all', label: Text(AppText.tr('历史', 'History'))),
                ],
                selected: {_period},
                onSelectionChanged: (s) {
                  if (s.isEmpty) return;
                  if (_period == s.first) return;
                  setState(() => _period = s.first);
                  _load();
                },
              ),
            ],
          ),
        ),
        if (_me != null && _me!.maxSpeedKmh > 0)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: c ? 8 : 16, vertical: 2),
            child: Text(
              '${_periodLabel()}${AppText.ui(' · 我的 #')}${_me!.rank}${' · '}${_me!.maxSpeedKmh.toStringAsFixed(1)}${' km/h'}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: c ? 10 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              _error!,
              style: TextStyle(color: AgcStatus.warning, fontSize: c ? 10 : 12),
            ),
          ),
        Expanded(
          child: _entries.isEmpty && !_loading
              ? Center(
                  child: Text(
                    _error == null ? '暂无排行数据' : AppText.ui('加载失败'),
                    style: TextStyle(
                      fontSize: c ? 10 : 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.all(c ? 6 : 12),
                  itemCount: _entries.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: Colors.grey.shade300),
                  itemBuilder: (context, i) {
                    final e = _entries[i];
                    final nickname = _nicknameForEntry(e, auth);
                    final rankRadius = c ? 10.0 : 14.0;
                    return ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: c ? 4 : 16,
                        vertical: 0,
                      ),
                      leading: SizedBox(
                        width: c ? 56 : 72,
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: rankRadius,
                              backgroundColor: i < 3
                                  ? Colors.amber.shade700
                                  : Theme.of(context)
                                      .colorScheme
                                      .primaryContainer,
                              child: Text(
                                '${e.rank}',
                                style: TextStyle(
                                  fontSize: c ? 9 : 12,
                                  fontWeight: FontWeight.bold,
                                  color: i < 3
                                      ? Colors.white
                                      : Theme.of(context)
                                          .colorScheme
                                          .onPrimaryContainer,
                                ),
                              ),
                            ),
                            SizedBox(width: c ? 4 : 8),
                            _buildAvatar(entry: e, auth: auth, compact: c),
                          ],
                        ),
                      ),
                      title: Text(
                        nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: c ? 11 : 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Text(
                        '${e.maxSpeedKmh.toStringAsFixed(1)} km/h',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: c ? 11 : 16,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
