import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AgcPageScaffold(
      title: AppLocalizations.of(context)!.userCenter,
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AgcSurface.panel(context),
                borderRadius: BorderRadius.circular(AgcRadius.lg),
                border: Border.all(color: AgcSurface.line(context)),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: AgcSurface.panelElevated(context),
                    child: Icon(
                      Icons.person,
                      size: 60,
                      color: AgcSurface.accent(context),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.username,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AgcSurface.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'user@example.com',
                    style: TextStyle(
                      fontSize: 16,
                      color: AgcSurface.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _buildMenuItem(
              context,
              icon: Icons.edit,
              title: AppLocalizations.of(context)!.editProfile,
              onTap: () {},
            ),
            _buildMenuItem(
              context,
              icon: Icons.history,
              title: AppLocalizations.of(context)!.history,
              onTap: () {},
            ),
            _buildMenuItem(
              context,
              icon: Icons.favorite,
              title: AppLocalizations.of(context)!.myFavorites,
              onTap: () {},
            ),
            _buildMenuItem(
              context,
              icon: Icons.download,
              title: AppLocalizations.of(context)!.downloadManagement,
              onTap: () {},
            ),
            _buildMenuItem(
              context,
              icon: Icons.help,
              title: AppLocalizations.of(context)!.helpCenter,
              onTap: () {},
            ),
            _buildMenuItem(
              context,
              icon: Icons.info,
              title: AppLocalizations.of(context)!.aboutUs,
              onTap: () {},
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    // 退出登录
                    context.pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.danger,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: Text(AppLocalizations.of(context)!.logout),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
