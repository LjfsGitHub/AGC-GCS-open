import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import 'inav_web_widgets.dart';

enum InavPidSubtab { pidMain, pidOther, rates, filters, mechanics }

class InavPidSubtabHeader extends StatelessWidget {
  final InavPidSubtab tab;
  final ValueChanged<InavPidSubtab> onSelect;

  const InavPidSubtabHeader(
      {super.key, required this.tab, required this.onSelect});

  String label(BuildContext context, InavPidSubtab t) {
    final l10n = AppLocalizations.of(context)!;
    return switch (t) {
      InavPidSubtab.pidMain => l10n.inavPidTabMain,
      InavPidSubtab.pidOther => l10n.inavPidTabOther,
      InavPidSubtab.rates => l10n.inavPidTabRates,
      InavPidSubtab.filters => l10n.inavPidTabFilters,
      InavPidSubtab.mechanics => l10n.inavPidTabMechanics,
    };
  }

  @override
  Widget build(BuildContext context) {
    Widget item(InavPidSubtab t) {
      final selected = t == tab;
      return InkWell(
        onTap: () => onSelect(t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? InavWebColors.panelBg : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                  color: selected
                      ? InavWebColors.accent
                      : InavWebColors.panelBorder,
                  width: selected ? 2 : 1),
            ),
          ),
          child: Text(
            label(context, t),
            style: TextStyle(
              color: selected
                  ? InavWebColors.textPrimary
                  : InavWebColors.textSecondary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.panelHeaderBg,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      // 手机 390 下五个标签总宽约 396px，官方靠浮动 label 自然挤开；
      // 这里改成横向滚动条，宁可横滑也不让标题条溢出。
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            item(InavPidSubtab.pidMain),
            item(InavPidSubtab.pidOther),
            item(InavPidSubtab.rates),
            item(InavPidSubtab.filters),
            item(InavPidSubtab.mechanics),
          ],
        ),
      ),
    );
  }
}
