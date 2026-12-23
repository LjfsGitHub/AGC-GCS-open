import 'package:flutter/material.dart';
import '../../config/app_breakpoints.dart';
import '../../config/app_theme.dart';
import '../flight_control/fc_settings_ui.dart' show FcSettingsUiScope;
import '../../theme/agc_tokens.dart';

/// 飞控设置子页通用布局（AP 共享页 + PX4 专属页）。
abstract final class FcSettingsUiKit {
  static EdgeInsets scrollPadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= AppBreakpoints.tablet) {
      return const EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    }
    if (w < AppBreakpoints.phone) {
      return const EdgeInsets.symmetric(horizontal: 8, vertical: 4);
    }
    return const EdgeInsets.symmetric(horizontal: 10, vertical: 6);
  }

  static bool isNarrow(BuildContext context) {
    final mq = MediaQuery.of(context);
    return mq.size.width < AppBreakpoints.phone ||
        mq.orientation == Orientation.portrait;
  }

  static double sectionTitleSize(BuildContext context) =>
      isNarrow(context) ? 14 : 15;

  static double bodySize(BuildContext context) => isNarrow(context) ? 12 : 13;
}

class FcSettingsScrollBody extends StatelessWidget {
  final List<Widget> children;

  const FcSettingsScrollBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: SingleChildScrollView(
        padding: FcSettingsUiKit.scrollPadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class FcSettingsSectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool? showTitle;

  const FcSettingsSectionCard({
    super.key,
    required this.title,
    required this.children,
    this.showTitle,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final narrow = FcSettingsUiKit.isNarrow(context);
    final effectiveShowTitle =
        showTitle ?? !FcSettingsUiScope.hideSectionTitlesOf(context);
    return Container(
      margin: EdgeInsets.only(bottom: narrow ? 8 : 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.panelBorder.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (effectiveShowTitle)
            Padding(
              padding: EdgeInsets.fromLTRB(12, narrow ? 10 : 12, 12, 8),
              child: Text(
                title,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: FcSettingsUiKit.sectionTitleSize(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}

class FcSettingsSwitchTile extends StatelessWidget {
  final String paramName;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const FcSettingsSwitchTile({
    super.key,
    required this.paramName,
    this.description,
    required this.value,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final desc = description;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  paramName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: FcSettingsUiKit.bodySize(context),
                  ),
                ),
                if (desc != null && desc.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      desc,
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: FcSettingsUiKit.bodySize(context) - 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged == null ? null : (v) => onChanged!(v),
            activeColor: Colors.green,
          ),
        ],
      ),
    );
  }
}

class FcSettingsResponsiveColumns extends StatelessWidget {
  final List<Widget> children;

  const FcSettingsResponsiveColumns({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < AppBreakpoints.phone ||
            MediaQuery.orientationOf(context) == Orientation.portrait;
        if (narrow || children.length <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }
}
