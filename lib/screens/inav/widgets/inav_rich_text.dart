import 'package:flutter/material.dart';

/// 官方 i18n 文案里的轻量 HTML（`<strong>` / `<u>` / `<br/>` / `<span>`）转 TextSpan。
///
/// 官方 `locale/en|zh_CN/messages.json` 的说明文字直接带这些标签（例如
/// `magnetometerHelp`、`cliInfo`），Flutter 侧不能直接渲染，这里做最小解析：
/// - `<br/>`(`<br>`) → 换行；
/// - `<strong>…</strong>` → [strong] 样式（加粗）；
/// - `<u>…</u>` → [underline] 样式（下划线）；
/// - `<span …>…</span>` → 按内联属性着色，见 [inavSpanStyleOf]；
/// - 其余标签原样丢弃。
///
/// `<span>` 的取值来自官方 `messages.json` 的实际统计（en 44 处 `color: red`、
/// 28 处 `color: #37a8db`，另有 `font-weight: bold`、`class="blue"`、
/// `class="message-positive|negative"`、`class="fix2d|fix3d|fixnone"`）。
/// `fix2d/fix3d` 在官方 CSS 里是**背景色徽标**（`main.css:1848-1864`），
/// 用在 GPS 页的卫星状态徽标上，属于占位标记，这里不上色保持正文样式。
TextStyle? inavSpanStyleOf(String openTag) {
  final tag = openTag.toLowerCase();
  var style = const TextStyle();
  var touched = false;

  final isRed = RegExp(r'color:\s*red').hasMatch(tag) ||
      tag.contains('message-negative');
  final isBlue = tag.contains('#37a8db') ||
      RegExp(r'class="[^"]*\bblue\b').hasMatch(tag);
  final isGreen = tag.contains('message-positive');
  if (isRed) {
    style = style.copyWith(color: const Color(0xFFC00000));
    touched = true;
  } else if (isBlue) {
    style = style.copyWith(color: const Color(0xFF37A8DB));
    touched = true;
  } else if (isGreen) {
    style = style.copyWith(color: const Color(0xFF3C763D));
    touched = true;
  }
  if (tag.contains('font-weight: bold')) {
    style = style.copyWith(fontWeight: FontWeight.w700);
    touched = true;
  }
  return touched ? style : null;
}

List<TextSpan> inavRichSpans(
  String text, {
  required TextStyle base,
  TextStyle? strong,
  TextStyle? underline,
}) {
  final normalized =
      text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  final out = <TextSpan>[];
  var isStrong = false;
  var isUnderline = false;
  TextStyle? spanStyle;
  final tag = RegExp(r'<strong>|</strong>|<u>|</u>|<span[^>]*>|</span>');
  var i = 0;

  void emit(String chunk) {
    if (chunk.isEmpty) return;
    var style = base;
    if (isStrong && strong != null) style = style.merge(strong);
    if (isUnderline && underline != null) style = style.merge(underline);
    if (spanStyle != null) style = style.merge(spanStyle);
    out.add(TextSpan(text: chunk, style: style));
  }

  for (final m in tag.allMatches(normalized)) {
    if (m.start > i) emit(normalized.substring(i, m.start));
    final raw = m.group(0)!;
    if (raw == '<strong>') {
      isStrong = true;
    } else if (raw == '</strong>') {
      isStrong = false;
    } else if (raw == '<u>') {
      isUnderline = true;
    } else if (raw == '</u>') {
      isUnderline = false;
    } else if (raw.startsWith('<span')) {
      spanStyle = inavSpanStyleOf(raw);
    } else if (raw == '</span>') {
      spanStyle = null;
    }
    i = m.end;
  }
  if (i < normalized.length) emit(normalized.substring(i));
  return out;
}
