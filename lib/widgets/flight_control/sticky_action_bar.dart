import 'package:flutter/material.dart';

import '../../config/mobile_layout_tokens.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

class StickyActionBar extends StatelessWidget {
  const StickyActionBar({
    super.key,
    required this.onSave,
    this.onDiscard,
    this.onRestoreDefaults,
    this.isSaving = false,
  });

  final Future<void> Function() onSave;
  final VoidCallback? onDiscard;
  final VoidCallback? onRestoreDefaults;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: MobileLayoutTokens.stickyBarHeight,
      margin: const EdgeInsets.fromLTRB(
        MobileLayoutTokens.compactPadding,
        0,
        MobileLayoutTokens.compactPadding,
        MobileLayoutTokens.stickyBottomInset,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          if (onDiscard != null)
            TextButton(onPressed: onDiscard, child: Text(AppText.tr('取消', 'Cancel'))),
          if (onRestoreDefaults != null)
            TextButton(onPressed: onRestoreDefaults, child: Text(AppText.tr('默认', 'Default'))),
          const Spacer(),
          FilledButton.icon(
            onPressed: isSaving ? null : () => onSave(),
            icon: isSaving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(isSaving ? AppText.tr('保存中...', 'Saving...') : AppText.tr('保存', 'Save')),
          ),
        ],
      ),
    );
  }
}
