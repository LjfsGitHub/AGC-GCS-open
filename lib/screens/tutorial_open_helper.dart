import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/feidan_doc_catalog.dart';
import '../services/tutorial_recent_store.dart';
import '../utils/platform_desktop.dart';
import 'doc_webview_screen.dart';
import 'local_markdown_tutorial_screen.dart';

/// 首页与资料库页共用的「打开」动作。
/// 桌面端走系统浏览器，移动端走应用内 WebView，与旧版行为一致。
Future<void> openTutorialDocument(
  BuildContext context, {
  required String url,
  String? title,
  String? recentKey,
}) async {
  if (recentKey != null) {
    unawaited(TutorialRecentStore.touch(recentKey));
  }
  if (isDesktopPlatform) {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.openSystemBrowserFailed),
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DocWebViewScreen(url: url, title: title),
    ),
  );
}

/// 打开应用内教程（Markdown 资源或外部视频）。
Future<void> openLocalTutorial(
  BuildContext context,
  LocalTutorialItem item, {
  required String recentKey,
}) async {
  unawaited(TutorialRecentStore.touch(recentKey));
  switch (item.kind) {
    case LocalTutorialKind.markdownAsset:
      final assetPath = item.assetPath;
      if (assetPath == null || !context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LocalMarkdownTutorialScreen(
            assetPath: assetPath,
            title: item.title,
          ),
        ),
      );
    case LocalTutorialKind.externalUrl:
      final uri = Uri.tryParse(item.externalUrl ?? '');
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
  }
}
