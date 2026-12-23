import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../widgets/agc/agc.dart';
import '../theme/agc_tokens.dart';

/// 应用内 Markdown 教程阅读页。
class LocalMarkdownTutorialScreen extends StatefulWidget {
  const LocalMarkdownTutorialScreen({
    super.key,
    required this.assetPath,
    required this.title,
  });

  final String assetPath;
  final String title;

  @override
  State<LocalMarkdownTutorialScreen> createState() =>
      _LocalMarkdownTutorialScreenState();
}

class _LocalMarkdownTutorialScreenState
    extends State<LocalMarkdownTutorialScreen> {
  String? _content;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final text = await rootBundle.loadString(widget.assetPath);
      if (mounted) setState(() => _content = text);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: widget.title,
      accentColor: AgcPalette.system,
      body: _error != null
          ? Center(child: Text(_error!))
          : _content == null
              ? const Center(child: CircularProgressIndicator())
              : Markdown(
                  data: _content!,
                  padding: const EdgeInsets.all(16),
                  styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                      .copyWith(
                    p: TextStyle(color: scheme.onSurface, height: 1.5),
                    h1: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                    h2: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
    );
  }
}
