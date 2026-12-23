import 'package:flutter/material.dart';

import '../services/user_block_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';
import '../widgets/agc/agc_empty_state.dart';
import '../widgets/agc/agc_page_scaffold.dart';

/// 屏蔽用户管理页。
///
/// App Store Guideline 1.2 除了要求能屏蔽，还要求屏蔽是可管理的
/// （否则用户被永久困在单一视角里）。这里列出全部本地屏蔽记录并支持解除。
class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AgcPageScaffold(
      title: AppText.tr('屏蔽用户', 'Blocked users'),
      accentColor: AgcPalette.system,
      body: AnimatedBuilder(
        animation: UserBlockService.instance,
        builder: (context, _) {
          final service = UserBlockService.instance;
          final users = service.blockedUsers;
          if (users.isEmpty) {
            return AgcEmptyState(
              icon: Icons.block,
              title: AppText.tr('暂无屏蔽用户', 'No blocked users'),
              message: AppText.tr(
                '在帖子或评论的「更多操作」中选择「屏蔽该用户」，'
                '对方的内容会立即从你的信息流中移除。',
                'Choose "Block user" from the more menu on any post or '
                'comment to hide their content from your feed immediately.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: AgcSpacing.sm),
            itemCount: users.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: AgcSurface.line(context).withValues(alpha: 0.5),
            ),
            itemBuilder: (context, index) {
              final user = users[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      Theme.of(context).colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                  child: Text(
                    user.nickname.isNotEmpty ? user.nickname[0] : '?',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                title: Text(
                  user.nickname.isEmpty
                      ? AppText.tr('用户 ${user.id}', 'User ${user.id}')
                      : user.nickname,
                ),
                subtitle: Text(
                  AppText.tr(
                    '已于 ${_formatDate(user.blockedAt)} 屏蔽',
                    'Blocked on ${_formatDate(user.blockedAt)}',
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AgcSurface.textSecondary(context),
                      ),
                ),
                trailing: TextButton(
                  onPressed: () => _confirmUnblock(context, user),
                  child: Text(AppText.tr('解除屏蔽', 'Unblock')),
                ),
              );
            },
          );
        },
      ),
    );
  }

  static String _formatDate(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  }

  Future<void> _confirmUnblock(
    BuildContext context,
    BlockedUserRecord user,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('解除屏蔽', 'Unblock user')),
        content: Text(
          AppText.tr(
            '解除后，${user.nickname} 发布的帖子和评论会重新出现在你的信息流中。',
            'Posts and comments from ${user.nickname} will appear in your '
            'feed again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('解除屏蔽', 'Unblock')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await UserBlockService.instance.unblock(user.id);
  }
}
