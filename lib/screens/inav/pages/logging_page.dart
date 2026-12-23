import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/gcs_logging_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../widgets/inav_rich_text.dart';
import '../widgets/inav_web_widgets.dart';

/// 绑线日志页，对齐官方 `tabs/logging.html`（78 行）+ `tabs/logging.js`（260 行）。
///
/// 结构（官方 `logging.css` 的尺寸原样搬过来）：
/// ```
/// div.tab-logging.toolbar_fixed_bottom
///   div.content_wrapper            ← 高度 calc(100% - 90px)，可滚动
///     div.tab_title[tabLogging]
///     div.note > div.note_spacer > p[loggingNote]      ← 黄底说明（带红字/粗体/<br>）
///     div.properties > dl          ← 8 组 dt(label>checkbox) + dd，dt 120px 宽粗体，
///                                    dd margin-left 130、行高 20、颜色 silver
///     select.speed                 ← 11 档，宽 80，1px silver 边
///     div.info > dl                ← 采样已保存 / 记录大小，dt 120 粗体
///   div.content_toolbar            ← 记录 / 选择文件（back 按钮在 CSS 里是 display:none）
/// ```
class InavLoggingPage extends StatefulWidget {
  const InavLoggingPage({super.key});

  @override
  State<InavLoggingPage> createState() => _InavLoggingPageState();
}

class _InavLoggingPageState extends State<InavLoggingPage> {
  @override
  void initState() {
    super.initState();
    // 官方在页面加载时先读 MSP_RC + MSP_MOTOR（`logging.js:25-36`），只为拿到
    // RC 通道数与电机数，表头才知道该列几列。这里做同一件事（非阻塞）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GcsLoggingProvider>().primeColumns();
    });
  }

  /// 官方 `logging.js:236-256` `prepare_file`：默认文件名
  /// `inav_data_log_YYYY-MM-DD_HHMMSS`，过滤器只有 TXT。
  String _defaultFileName() {
    final d = DateTime.now();
    String p2(int v) => v.toString().padLeft(2, '0');
    return 'inav_data_log_${d.year}-${p2(d.month)}-${p2(d.day)}_'
        '${p2(d.hour)}${p2(d.minute)}${p2(d.second)}';
  }

  Future<void> _pickLogFile(GcsLoggingProvider p) async {
    final path = await FilePicker.platform.saveFile(
      type: FileType.custom,
      allowedExtensions: ['txt'],
      fileName: _defaultFileName(),
    );
    if (path != null && path.isNotEmpty) {
      p.setLogFilePath(path.endsWith('.txt') ? path : '$path.txt');
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes Bytes';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  /// 官方三种 `GUI.log` 提示 + 我方两种补充，统一走页内提示条。
  String? _errorText(AppLocalizations l10n, InavLoggingError? e) {
    switch (e) {
      case InavLoggingError.oneProperty:
        return l10n.inavLoggingErrorOneProperty;
      case InavLoggingError.logFile:
        return l10n.inavLoggingErrorLogFile;
      case InavLoggingError.notConnected:
        return l10n.inavLoggingErrorNotConnected;
      case InavLoggingError.webUnsupported:
        return l10n.inavLoggingErrorWebUnsupported;
      case InavLoggingError.writeFailed:
        return l10n.inavLoggingErrorWriteFailed;
      case null:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('logging');

    final l10n = AppLocalizations.of(context)!;
    return Consumer<GcsLoggingProvider>(
      builder: (context, p, _) {
        final errorText = _errorText(l10n, p.lastError);
        return InavWebPage(
          title: l10n.inavTabLogging,
          scroll: false,
          bottomBar: InavWebToolbar(
            actions: [
              InavWebToolbarButton(
                label: p.isRecording
                    ? l10n.inavLoggingStop
                    : l10n.inavLoggingStart,
                onPressed: () => p.isRecording
                    ? p.stopRecording()
                    : p.startRecording(),
              ),
              InavWebToolbarButton(
                label: l10n.inavLoggingButtonLogFile,
                onPressed: () => _pickLogFile(p),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InavWebNoteBox(
                  child: Text.rich(
                    TextSpan(
                      children: inavRichSpans(
                        l10n.inavLoggingNote,
                        base: const TextStyle(
                          color: InavWebColors.textPrimary,
                          fontSize: 11,
                          height: 1.35,
                        ),
                        strong: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                if (errorText != null) ...[
                  InavWebWarning(text: errorText),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                // div.properties > dl
                for (final name in GcsLoggingProvider.propertyNames)
                  _PropertyRow(
                    name: name,
                    hint: GcsLoggingProvider
                            .propertyColumnHints[name] ??
                        '',
                    checked: p.selected.contains(name),
                    enabled: !p.isRecording,
                    onChanged: () => p.toggleSelected(name),
                  ),
                const SizedBox(height: 5),
                _SpeedSelect(
                  value: p.speedMs,
                  enabled: !p.isRecording,
                  onChanged: p.setSpeedMs,
                ),
                const SizedBox(height: 10),
                // div.info > dl
                _InfoRow(
                  label: l10n.inavLoggingSamplesSaved,
                  value: '${p.samplesSaved}',
                ),
                _InfoRow(
                  label: l10n.inavLoggingLogSize,
                  value: _formatBytes(p.logSizeBytes),
                ),
                if (p.logFilePath != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    p.logFilePath!,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 官方 `.properties dt/dd` 一行：左 120px 粗体标签（含复选框），右说明（silver）。
class _PropertyRow extends StatelessWidget {
  final String name;
  final String hint;
  final bool checked;
  final bool enabled;
  final VoidCallback onChanged;

  const _PropertyRow({
    required this.name,
    required this.hint,
    required this.checked,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 120,
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: Checkbox(
                    value: checked,
                    onChanged: enabled ? (_) => onChanged() : null,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    side: const BorderSide(color: Color(0xFF7A7A7A)),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: InavWebColors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // 官方 `logging.css:17-23` 用 `color: silver`（#c0c0c0），在浅底上
              // 几乎读不出来，这里压深到 #999 只为可读性。
              style: const TextStyle(
                color: Color(0xFF999999),
                fontSize: 11,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `select.speed`（`logging.css:25-29`）：宽 80、1px silver 边、上边距 5。
class _SpeedSelect extends StatelessWidget {
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _SpeedSelect({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 80,
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: enabled ? Colors.white : const Color(0xFFEFEFEF),
        border: Border.all(color: const Color(0xFFC0C0C0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isDense: true,
          isExpanded: true,
          itemHeight: null,
          menuMaxHeight: 320,
          style: const TextStyle(
              color: InavWebColors.textPrimary, fontSize: 11, height: 1.2),
          iconSize: 18,
          items: [
            for (final ms in GcsLoggingProvider.speedOptionsMs)
              DropdownMenuItem<int>(
                value: ms,
                child: Text('$ms ms',
                    style: const TextStyle(
                        color: InavWebColors.textPrimary, fontSize: 11)),
              ),
          ],
          onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
        ),
      ),
    );
  }
}

/// 官方 `.info dt/dd`：左 120px 粗体，右值。
class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: InavWebColors.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: InavWebColors.textPrimary,
                fontSize: 11,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
