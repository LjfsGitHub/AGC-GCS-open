import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../providers/language_provider.dart';
import '../utils/custom_alert.dart';
import '../widgets/agc/agc_page_scaffold.dart';
import '../widgets/agc/agc_settings_section.dart';
import '../widgets/agc/agc_settings_tile.dart';

class LanguageSettingsScreen extends StatelessWidget {
  final VoidCallback? onBack;
  final bool embedded;

  const LanguageSettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
  });

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final languageProvider = Provider.of<LanguageProvider>(context);

    final content = ListView(
      children: [
        AgcSettingsSection(
          title: localizations.languageSettings,
          children: LanguageProvider.supportedLocales.map((locale) {
            final isSelected = languageProvider.locale == locale;
            final languageName = languageProvider.getLanguageName(locale);
            return AgcSettingsTile(
              title: languageName,
              icon: Icons.language,
              isSelected: isSelected,
              onTap: () async {
                if (languageProvider.locale != locale) {
                  await languageProvider.setLocale(locale);
                  if (context.mounted) {
                    CustomAlert.showSuccess(
                      context,
                      '${localizations.languageSettings}: $languageName',
                      duration: const Duration(seconds: 1),
                    );
                  }
                }
              },
            );
          }).toList(),
        ),
      ],
    );

    return AgcPageScaffold(
      title: localizations.languageSettings,
      onBack: onBack,
      embedded: embedded,
      body: content,
    );
  }
}
