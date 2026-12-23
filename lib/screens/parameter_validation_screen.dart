import 'package:flutter/material.dart';
import '../services/ai_assistant/parameter_validation_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 参数验证结果界面（AGC 扁平实色）。
class ParameterValidationScreen extends StatefulWidget {
  final List<ParameterValidationResult> validationResults;
  final List<String> optimizationSuggestions;

  const ParameterValidationScreen({
    super.key,
    required this.validationResults,
    required this.optimizationSuggestions,
  });

  @override
  State<ParameterValidationScreen> createState() =>
      _ParameterValidationScreenState();
}

class _ParameterValidationScreenState extends State<ParameterValidationScreen> {
  Color _levelColor(ValidationLevel level) {
    switch (level) {
      case ValidationLevel.error:
        return AgcStatus.danger;
      case ValidationLevel.warning:
        return AgcStatus.warning;
      case ValidationLevel.info:
        return AgcStatus.info;
    }
  }

  IconData _levelIcon(ValidationLevel level) {
    switch (level) {
      case ValidationLevel.error:
        return Icons.error;
      case ValidationLevel.warning:
        return Icons.warning;
      case ValidationLevel.info:
        return Icons.info;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AgcPageScaffold(
      title: AppLocalizations.of(context)!.parameterValidation,
      accentColor: AgcPalette.data,
      body: Column(
        children: [
          _buildSummaryCard(),
          Expanded(
            child: widget.validationResults.isEmpty
                ? AgcEmptyState(
                    icon: Icons.check_circle,
                    title: AppLocalizations.of(context)!.allParametersValidated,
                  )
                : _buildResultsList(),
          ),
          if (widget.optimizationSuggestions.isNotEmpty)
            _buildSuggestionsCard(),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final errorCount = widget.validationResults
        .where((r) => r.level == ValidationLevel.error)
        .length;
    final warningCount = widget.validationResults
        .where((r) => r.level == ValidationLevel.warning)
        .length;
    final infoCount = widget.validationResults
        .where((r) => r.level == ValidationLevel.info)
        .length;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.all(AgcSpacing.lg),
      padding: const EdgeInsets.all(AgcSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
              AppLocalizations.of(context)!.error, errorCount, AgcStatus.danger),
          _buildStatItem(AppLocalizations.of(context)!.warning, warningCount,
              AgcStatus.warning),
          _buildStatItem(
              AppLocalizations.of(context)!.info, infoCount, AgcStatus.info),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, int count, Color color) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              count.toString(),
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
        ),
      ],
    );
  }

  Widget _buildResultsList() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.lg),
      itemCount: widget.validationResults.length,
      itemBuilder: (context, index) {
        return _buildResultItem(widget.validationResults[index]);
      },
    );
  }

  Widget _buildResultItem(ParameterValidationResult result) {
    final scheme = Theme.of(context).colorScheme;
    final levelColor = _levelColor(result.level);
    final levelIcon = _levelIcon(result.level);

    return Container(
      margin: const EdgeInsets.only(bottom: AgcSpacing.md),
      padding: const EdgeInsets.all(AgcSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: levelColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(levelIcon, color: levelColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.parameterName,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.message,
            style: TextStyle(color: scheme.onSurface, fontSize: 14),
          ),
          if (result.suggestion != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(AgcSpacing.md),
              decoration: BoxDecoration(
                color: levelColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb, color: levelColor, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result.suggestion!,
                      style: TextStyle(color: levelColor, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSuggestionsCard() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(AgcSpacing.lg),
      padding: const EdgeInsets.all(AgcSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: AgcStatus.info.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AgcStatus.info, size: 20),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.optimizationSuggestions,
                style: const TextStyle(
                  color: AgcStatus.info,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AgcSpacing.md),
          ...widget.optimizationSuggestions.map((suggestion) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.arrow_right, color: AgcStatus.info, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        suggestion,
                        style: TextStyle(color: scheme.onSurface, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}
