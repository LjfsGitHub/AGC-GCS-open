import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/custom_card.dart';
import '../widgets/agc/agc.dart';
import '../theme/agc_tokens.dart';
import '../l10n/app_localizations.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    return AgcPageScaffold(
      title: localizations.homePage,
      accentColor: AgcPalette.system,
      actions: [
        IconButton(
          icon: const Icon(Icons.settings),
          onPressed: () => context.push('/settings'),
        ),
      ],
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.welcomeToAgcFlutter,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              localizations.crossPlatformFramework,
              style: TextStyle(
                fontSize: 16,
                color: AgcSurface.textSecondary(context),
              ),
            ),
            const SizedBox(height: 24),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.5,
              children: [
                CustomCard(
                  title: localizations.functionModule,
                  icon: Icons.apps,
                  color: AgcPalette.connection,
                  onTap: () {
                    // 导航到功能模块
                  },
                ),
                CustomCard(
                  title: localizations.dataManagement,
                  icon: Icons.data_usage,
                  color: AgcStatus.success,
                  onTap: () {
                    // 导航到数据管理
                  },
                ),
                CustomCard(
                  title: localizations.userCenter,
                  icon: Icons.person,
                  color: AgcStatus.warning,
                  onTap: () => context.push('/profile'),
                ),
                CustomCard(
                  title: localizations.systemSettings,
                  icon: Icons.settings,
                  color: AgcSpaceColors.orbitalPurple,
                  onTap: () => context.push('/settings'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              localizations.recentActivity,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 5,
              itemBuilder: (context, index) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue[100],
                      child: Icon(
                        Icons.notifications,
                        color: Colors.blue[700],
                      ),
                    ),
                    title: Text('${localizations.activityItem} ${index + 1}'),
                    subtitle: Text(
                        '${localizations.activityDescription} ${index + 1}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/detail/${index + 1}'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
