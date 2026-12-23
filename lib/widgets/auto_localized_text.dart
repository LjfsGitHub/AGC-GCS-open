import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/dynamic_content_localizer.dart';

/// 展示服务端下发的动态文案，非中文界面时自动翻译。
///
/// 先显示原文，翻译完成后平滑替换；命中缓存时不触发额外重建。
class AutoLocalizedText extends StatefulWidget {
  const AutoLocalizedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;

  @override
  State<AutoLocalizedText> createState() => _AutoLocalizedTextState();
}

class _AutoLocalizedTextState extends State<AutoLocalizedText> {
  final DynamicContentLocalizer _localizer = DynamicContentLocalizer.instance;

  late String _display;
  Locale? _locale;
  int _resolveGeneration = 0;

  @override
  void initState() {
    super.initState();
    _display = widget.text;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (_locale != locale) {
      _locale = locale;
      _scheduleResolve();
    }
  }

  @override
  void didUpdateWidget(covariant AutoLocalizedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _scheduleResolve();
    }
  }

  void _scheduleResolve() {
    final locale = Localizations.localeOf(context);
    final text = widget.text;

    if (!_localizer.needsLocalization(locale, text)) {
      if (_display != text) {
        setState(() => _display = text);
      }
      return;
    }

    final cached = _localizer.peekCached(locale, text);
    if (cached != null) {
      if (_display != cached) {
        setState(() => _display = cached);
      }
      return;
    }

    if (_display != text) {
      setState(() => _display = text);
    }

    final generation = ++_resolveGeneration;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (!mounted || generation != _resolveGeneration) return;
      unawaited(_resolve(locale, text, generation));
    });
  }

  Future<void> _resolve(Locale locale, String text, int generation) async {
    final translated = await _localizer.localizeForLocale(locale, text);
    if (!mounted || generation != _resolveGeneration) return;
    if (translated == _display) return;

    // 合并同一帧内的多次翻译更新，减少列表滚动时的连续重建。
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _resolveGeneration) return;
      if (translated == _display) return;
      setState(() => _display = translated);
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Text(
        _display,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        textAlign: widget.textAlign,
        softWrap: widget.softWrap,
      ),
    );
  }
}
