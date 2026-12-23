import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/forum_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/forum_provider.dart';
import '../../screens/login_screen.dart';
import '../../utils/app_text.dart';

/// 论坛内容治理入口的统一实现：举报内容 / 屏蔽作者。
///
/// App Store Guideline 1.2 要求 UGC 应用必须提供「标记不当内容」和
/// 「屏蔽滥用用户」两项机制，且入口必须让审核员一眼能找到。帖子卡片、
/// 帖子详情、评论条目都复用这里的 [ForumModerationMenu]，保证行为一致：
///  - 举报：调用 /forum/report 通知开发者；
///  - 屏蔽：本地黑名单立即生效（内容马上从信息流消失），并同步上报开发者。
class ForumModerationMenu extends StatelessWidget {
  const ForumModerationMenu({
    super.key,
    required this.author,
    required this.targetType,
    required this.targetId,
    this.isOwnContent = false,
    this.iconSize = 20,
    this.onBlocked,
    this.extraReportData,
  });

  final ForumAuthor author;

  /// 'post' | 'comment' | 'config'
  final String targetType;
  final int targetId;

  /// 自己的内容不显示举报/屏蔽，只显示删除（由调用方处理）。
  final bool isOwnContent;
  final double iconSize;

  /// 屏蔽成功后的回调：详情页可用它退回列表，实现「内容立即消失」。
  final VoidCallback? onBlocked;

  /// 举报时附加的字段（配置分享用 config_key 兜底，避免无讨论串时无法定位）。
  final Map<String, dynamic>? extraReportData;

  @override
  Widget build(BuildContext context) {
    if (isOwnContent) return const SizedBox.shrink();
    final forum = context.watch<ForumProvider>();
    final blocked = forum.isUserBlocked(author.id);
    // 上传者 ID 未知（老配置没有 uploader_id）时无法按用户屏蔽，只保留举报。
    final canBlock = author.id > 0;
    return PopupMenuButton<String>(
      tooltip: AppText.tr('更多操作', 'More'),
      icon: Icon(Icons.more_horiz, size: iconSize),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 180),
      onSelected: (value) {
        if (value == 'report') {
          _report(context);
        } else if (value == 'block') {
          _block(context);
        } else if (value == 'unblock') {
          _unblock(context);
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'report',
          child: Row(
            children: [
              const Icon(Icons.flag_outlined, size: 18),
              const SizedBox(width: 8),
              Text(AppText.tr('举报该内容', 'Report content')),
            ],
          ),
        ),
        if (canBlock)
          PopupMenuItem(
            value: blocked ? 'unblock' : 'block',
            child: Row(
              children: [
                Icon(
                  blocked ? Icons.person_add_alt : Icons.block,
                  size: 18,
                  color: blocked ? null : Theme.of(ctx).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Text(
                  blocked
                      ? AppText.tr('取消屏蔽该用户', 'Unblock user')
                      : AppText.tr('屏蔽该用户', 'Block user'),
                  style: blocked
                      ? null
                      : TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _report(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      );
      return;
    }
    final reason = await showForumReportDialog(context);
    if (reason == null || !context.mounted) return;
    final forum = context.read<ForumProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await forum.report(
        targetType: targetType,
        targetId: targetId,
        reason: reason,
        extra: extraReportData,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppText.tr(
            '举报已提交，我们会尽快处理',
            'Report submitted. We will review it shortly.',
          )),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppText.tr('举报失败：$e', 'Report failed: $e')),
        ),
      );
    }
  }

  Future<void> _block(BuildContext context) async {
    final nickname = author.nickname.isEmpty
        ? AppText.tr('该用户', 'this user')
        : author.nickname;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('屏蔽该用户', 'Block user')),
        content: Text(
          AppText.tr(
            '屏蔽后，$nickname 发布的帖子和评论会立即从你的信息流中移除，'
            '该内容也会同步上报给开发者。你可以在「设置 → 屏蔽用户」中解除屏蔽。',
            'After blocking, posts and comments from $nickname will be '
            'removed from your feed immediately, and the content will be '
            'reported to the developer. You can unblock the user in '
            'Settings → Blocked users.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('屏蔽', 'Block')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final forum = context.read<ForumProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await forum.blockUser(userId: author.id, nickname: author.nickname);
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppText.tr(
            '已屏蔽 $nickname，其内容已从信息流移除',
            'Blocked $nickname. Their content is now hidden.',
          )),
        ),
      );
      onBlocked?.call();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppText.tr('屏蔽失败：$e', 'Block failed: $e')),
        ),
      );
    }
  }

  Future<void> _unblock(BuildContext context) async {
    final forum = context.read<ForumProvider>();
    final messenger = ScaffoldMessenger.of(context);
    await forum.unblockUser(author.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(AppText.tr(
          '已取消屏蔽 ${author.nickname}',
          'Unblocked ${author.nickname}',
        )),
      ),
    );
  }
}

/// 举报原因输入框（可选填）。
Future<String?> showForumReportDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppText.tr('举报内容', 'Report content')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppText.tr(
              '请说明该内容违反了哪些规定（选填），我们会尽快核实处理。',
              'Tell us what rule this content violates (optional). '
              'We will review it shortly.',
            ),
            style: Theme.of(ctx).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            maxLines: 3,
            maxLength: 200,
            decoration: InputDecoration(
              hintText: AppText.tr('举报原因（选填）', 'Reason (optional)'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(AppText.tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: Text(AppText.tr('提交举报', 'Submit')),
        ),
      ],
    ),
  );
}
