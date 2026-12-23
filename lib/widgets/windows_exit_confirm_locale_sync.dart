import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../platform/windows_host_channel.dart';

/// 将当前语言的退出确认文案同步到 Windows 原生层（标题栏关闭时的 MessageBox）。
class WindowsExitConfirmLocaleSync extends StatefulWidget {
  const WindowsExitConfirmLocaleSync({super.key, required this.child});

  final Widget child;

  @override
  State<WindowsExitConfirmLocaleSync> createState() =>
      _WindowsExitConfirmLocaleSyncState();
}

class _WindowsExitConfirmLocaleSyncState
    extends State<WindowsExitConfirmLocaleSync> {
  String? _lastTitle;
  String? _lastMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    final title = l10n.exitConfirmDialogTitle;
    final message = l10n.confirmExitApp;
    if (title == _lastTitle && message == _lastMessage) return;
    _lastTitle = title;
    _lastMessage = message;
    syncWindowsExitConfirmDialogStrings(title: title, message: message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
