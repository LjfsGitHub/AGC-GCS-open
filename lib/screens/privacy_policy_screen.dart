import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 隐私政策界面（AGC 扁平实色）。
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: l10n.privacyPolicy,
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        child: Text(
          l10n.privacyPolicyText,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurface,
                height: 1.6,
              ),
        ),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(AgcSpacing.lg),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(l10n.disagree),
              ),
            ),
            const SizedBox(width: AgcSpacing.lg),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(l10n.agreeAndContinue),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
