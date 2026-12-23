import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../providers/ai_feature_provider.dart';
import '../providers/auth_provider.dart';

/// AI 设置界面（AGC 扁平实色，嵌入式 300px 面板）。
class AISettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const AISettingsScreen({super.key, this.onBack});

  @override
  State<AISettingsScreen> createState() => _AISettingsScreenState();
}

class _AISettingsScreenState extends State<AISettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthProvider>();
    final aiProvider = context.watch<AIFeatureProvider>();
    final subSwitchesEnabled = auth.isLoggedIn && aiProvider.aiFeatureEnabled;

    return AgcPageScaffold(
      title: l10n.aiSettings,
      embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
      onBack: widget.onBack,
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AgcSpacing.md,
          vertical: AgcSpacing.sm,
        ),
        children: [
          if (!auth.isLoggedIn)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, AgcSpacing.sm),
              child: Text(
                l10n.aiRequiresLoginDescription,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
              ),
            ),
          AgcSettingsSection(
            title: l10n.featureSwitches,
            children: [
              AgcSwitchTile(
                title: l10n.enableAIFeature,
                subtitle: auth.isLoggedIn
                    ? l10n.enableAIFeatureDescription
                    : l10n.aiRequiresLoginDescription,
                icon: Icons.auto_awesome,
                value: aiProvider.aiFeatureEnabled,
                onChanged: !auth.isLoggedIn
                    ? (aiProvider.aiFeatureEnabled
                        ? (value) async {
                            if (!value) {
                              await context
                                  .read<AIFeatureProvider>()
                                  .setAIFeatureEnabled(false);
                            }
                          }
                        : null)
                    : (value) async {
                        await context
                            .read<AIFeatureProvider>()
                            .setAIFeatureEnabled(value);
                      },
              ),
              AgcSwitchTile(
                title: l10n.aiParameterValidation,
                subtitle: l10n.aiParameterValidationDescription,
                icon: Icons.fact_check_outlined,
                value: aiProvider.aiParameterValidationEnabled,
                onChanged: subSwitchesEnabled
                    ? (value) async {
                        await context
                            .read<AIFeatureProvider>()
                            .setAIParameterValidationEnabled(value);
                      }
                    : null,
              ),
              AgcSwitchTile(
                title: l10n.aiSmartQA,
                subtitle: l10n.aiSmartQADescription,
                icon: Icons.question_answer_outlined,
                value: aiProvider.aiQAEnabled,
                onChanged: subSwitchesEnabled
                    ? (value) async {
                        await context
                            .read<AIFeatureProvider>()
                            .setAIQAEnabled(value);
                      }
                    : null,
              ),
              AgcSwitchTile(
                title: l10n.aiReplySpeech,
                subtitle: l10n.aiReplySpeechDescription,
                icon: Icons.record_voice_over_outlined,
                value: aiProvider.aiReplySpeechEnabled,
                onChanged: subSwitchesEnabled
                    ? (value) async {
                        await context
                            .read<AIFeatureProvider>()
                            .setAIReplySpeechEnabled(value);
                      }
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
