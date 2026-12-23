import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';

/// QGC 风格地形负载进度（右上角 overlay）。
class TerrainLoadProgressWidget extends StatelessWidget {
  const TerrainLoadProgressWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final service = provider.terrainProtocolService;
    final loc = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.shouldShowProgress) {
          return const SizedBox.shrink();
        }

        final progress = service.progress.clamp(0.0, 1.0);
        final isComplete =
            service.justCompleted || (service.pending == 0 && service.spacing > 0);
        final statusText = isComplete
            ? loc.terrainLoadComplete
            : loc.terrainLoadProgress;
        final detailText = isComplete
            ? null
            : '${service.loaded}/${service.loaded + service.pending}';

        return Material(
          color: Colors.transparent,
          elevation: 4,
          shadowColor: Colors.black.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: 168,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: glass.panelBackground.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: glass.panelBorder.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: service.dismissProgress,
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: glass.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: isComplete ? 1.0 : (progress > 0 ? progress : null),
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                    color: isComplete
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFF4CAF50).withValues(alpha: 0.85),
                  ),
                ),
                if (detailText != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detailText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: AgcType.micro,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    loc.terrainLoadComplete,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF4CAF50),
                      fontSize: AgcType.micro,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
