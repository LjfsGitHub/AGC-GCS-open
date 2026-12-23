import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/inav/inav_osd_font.dart';
import '../../../providers/msp_provider.dart';
import '../../../services/inav/osd_font_service.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/osd_font_renderer.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// OSD 字库管理器弹窗。
///
/// 对应官方 `tabs/osd.html:455-479` 的 `#fontmanagercontent`：
/// 8 套内置字体按钮 + 「载入字库文件」+ 预览 + 「上传字库」进度条。
/// 上传行为见 [InavOsdFontService]（固定 512 字符、先第二页、写完重启）。
class InavOsdFontDialog extends StatefulWidget {
  /// 直接给一份已解析的字库，跳过 asset 读取。
  ///
  /// 生产路径永远是 null（自己从 `assets/inav/osd/analogue/*.mcm` 读）；
  /// 测试里用它避免依赖真实 IO 时序（`rootBundle` 在 fake-async 下不完成）。
  final InavOsdFont? initialFont;

  /// 飞控连接。**必须由调用方传入**：
  ///
  /// `MspProvider` 是在 `InavConfiguratorScreen` 里 provide 的（在根 Navigator
  /// 之下），而 `showDialog` 默认 push 到**根 Navigator**，弹窗的 context 是
  /// Navigator 的 overlay —— 往上找不到 `MspProvider`。之前这里偷懒用
  /// `context.read<MspProvider>()`，结果抛 `ProviderNotFoundException` 把
  /// `_loading` 永久停在 true，预览一直转圈、上传按钮永远灰（crash.log 里
  /// 09:27 那条）。
  ///
  /// 允许为 null 只为兼容测试与「字库本地预览」这类无连接场景。
  final MspProvider? mspProvider;

  const InavOsdFontDialog({super.key, this.initialFont, this.mspProvider});

  @override
  State<InavOsdFontDialog> createState() => _InavOsdFontDialogState();
}

class _InavOsdFontDialogState extends State<InavOsdFontDialog> {
  static const String _prefsKey = 'inav_osd_font';

  /// 调用方没传时再试一次祖先查找（测试里 provider 在 MaterialApp 之上，
  /// 能找到）。找不到就返回 null —— 预览照常本地加载，只是不能上传。
  late final MspProvider? _msp = _resolveMsp();

  MspProvider? _resolveMsp() {
    final passed = widget.mspProvider;
    if (passed != null) return passed;
    try {
      return context.read<MspProvider>();
    } catch (_) {
      return null;
    }
  }

  late final InavOsdFontService _service = InavOsdFontService(_msp?.client);

  String? _selected;
  InavOsdFont? _font;
  bool _loading = false;
  bool _uploading = false;
  int _done = 0;
  int _total = InavOsdFontService.uploadCharCount;
  String? _error;

  @override
  void initState() {
    super.initState();
    final preset = widget.initialFont;
    if (preset != null) {
      _font = preset;
      _selected = InavOsdFontService.bundledFonts.first;
    } else {
      _restoreSelection();
    }
  }

  Future<void> _restoreSelection() async {
    // 先用默认字库把预览铺上 —— 不要等 SharedPreferences：某些宿主
    // （测试、未注册插件的桌面环境）里 getInstance() 会一直挂着，
    // 那样弹窗会永远停在「未载入字库」。
    await _pickBundled(InavOsdFontService.bundledFonts.first, persist: false);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null &&
          saved != InavOsdFontService.bundledFonts.first &&
          InavOsdFontService.bundledFonts.contains(saved)) {
        await _pickBundled(saved, persist: false);
      }
    } catch (_) {
      // 没有本地偏好就用默认字库，不影响功能。
    }
  }

  Future<void> _pickBundled(String name, {bool persist = true}) async {
    // OSD 页已经用 OsdFontRenderer 解析过 default.mcm（与官方字库逐字节
    // 相同），先塞进服务缓存：这样打开弹窗时不会卡在 rootBundle 读取上。
    final preloaded = name == InavOsdFontService.bundledFonts.first
        ? OsdFontRenderer.mcmFont
        : null;
    if (preloaded != null) {
      InavOsdFontService.primeBundled(name, preloaded);
    }
    setState(() {
      _loading = true;
      _error = null;
      _selected = name;
    });
    // 任何异常都必须落到 _error 并解开 _loading —— 让这里吞掉一次异常，
    // 用户看到的是「读取失败，点字体按钮重试」，而不是永远转圈。
    InavOsdFont? font;
    Object? failure;
    try {
      font = await _service.loadBundled(name);
    } catch (e) {
      failure = e;
    }
    if (!mounted) return;
    setState(() {
      _font = font;
      _loading = false;
      if (font == null) {
        _error = failure == null
            ? AppText.tr('字库读取失败或超时：请重新点击字体按钮重试',
                'Font load failed or timed out: tap the font button again to retry')
            : AppText.tr('字库读取失败：$failure',
                'Font load failed: $failure');
      }
    });
    if (persist && font != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsKey, name);
      } catch (_) {}
    }
  }

  Future<void> _loadFromFile() async {
    String? path;
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: AppText.tr('选择 OSD 字库文件', 'Select an OSD font file'),
        type: FileType.custom,
        allowedExtensions: const ['mcm'],
        withData: false,
      );
      path = picked?.files.single.path;
    } catch (_) {
      path = null;
    }
    if (path == null || path.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _selected = null;
    });
    InavOsdFont? font;
    Object? failure;
    try {
      font = await _service.loadFromFile(path);
    } catch (e) {
      failure = e;
    }
    if (!mounted) return;
    setState(() {
      _font = font;
      _loading = false;
      if (font == null) {
        _error = failure == null
            ? AppText.tr('这不是有效的 .mcm 字库（首行必须是 MAX7456）',
                'Not a valid .mcm font (first line must be MAX7456)')
            : AppText.tr('字库读取失败：$failure', 'Font load failed: $failure');
      }
    });
  }

  Future<void> _upload() async {
    if (_uploading) return;
    final msp = _msp;
    if (msp == null) {
      setState(() => _error = AppText.tr(
          '未连接飞控：请先连接再上传字库', 'Not connected to FC — connect first, then upload'));
      return;
    }
    setState(() {
      _uploading = true;
      _done = 0;
      _error = null;
    });
    // 先探一下 OSD 能力：固件没编 OSD 时（MSP_OSD_CONFIG 不支持或驱动为 0），
    // INAV 对字库写入是「静默忽略但照样 ACK」，上传 512 次也没有意义。
    final driver = await _service.probeOsdDriver();
    if (!mounted) return;
    if (driver != null && driver == 0) {
      setState(() {
        _uploading = false;
        _error = AppText.tr(
            '飞控固件未启用 OSD（MSP_OSD_CONFIG 显示无 OSD 驱动），字库无法写入',
            'FC firmware has no OSD driver (MSP_OSD_CONFIG); font upload is not possible');
      });
      return;
    }
    try {
      await _service.upload(_font, onProgress: (done, total) {
        if (!mounted) return;
        setState(() {
          _done = done;
          _total = total;
        });
      });
      if (!mounted) return;
      setState(() => _uploading = false);
      Navigator.of(context).pop();
      // 写完字库飞控已重启，自动重连（官方 `osd.js:376-379` 也是 reboot）。
      await msp.reconnectAfterReboot();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(AppText.tr(
            '字库已发送并重启飞控；若重启后 OSD 字体未变化，请检查飞控 OSD 硬件',
            'Font sent and FC rebooted; if the OSD font is unchanged, check the FC OSD hardware')),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxWidth = (size.width - 48).clamp(280.0, 620.0);
    final maxHeight = size.height * 0.86;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    AppText.tr('OSD 字体管理器', 'OSD Font Manager'),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _uploading
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: AppText.tr('关闭', 'Close'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // 8 套内置字体 + 载入文件（官方 9 个按钮，Wrap 自动换行适配窄屏）。
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in InavOsdFontService.bundledFonts)
                    _FontButton(
                      label: InavOsdFontService.fontLabels[name] ?? name,
                      selected: _selected == name,
                      onTap: _uploading ? null : () => _pickBundled(name),
                    ),
                  _FontButton(
                    label: AppText.tr('载入字库文件…', 'Load font file…'),
                    selected: _selected == null && _font != null,
                    icon: Icons.folder_open,
                    onTap: _uploading ? null : _loadFromFile,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 22,
                child: Row(
                  children: [
                    Text(
                      AppText.tr('预览', 'Preview'),
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: InavWebColors.textSecondary),
                    ),
                    const SizedBox(width: 6),
                    if (_loading)
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    if (_font != null)
                      Text(
                        AppText.tr('${_font!.charCount} 个字符',
                            '${_font!.charCount} characters'),
                        style: const TextStyle(
                            fontSize: AgcType.micro,
                            color: InavWebColors.textSecondary),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              // 预览区：16 列网格，只画前 128 个（够看风格，也不至于一次铺 512 个）。
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(AgcRadius.xs),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: _font == null
                      ? Center(
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white70),
                                )
                              : Text(
                                  AppText.tr('未载入字库', 'No font loaded'),
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 11),
                                ),
                        )
                      : GridView.builder(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 16,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            childAspectRatio: 12 / 18,
                          ),
                          itemCount:
                              _font!.charCount.clamp(0, 128),
                          itemBuilder: (context, i) => CustomPaint(
                            painter: _OsdFontGlyphPainter(
                                font: _font!, charCode: i),
                          ),
                        ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, color: InavWebColors.warningText),
                ),
              ],
              const SizedBox(height: 10),
              if (_uploading) ...[
                LinearProgressIndicator(
                  value: _total == 0 ? null : _done / _total,
                  minHeight: 4,
                ),
                const SizedBox(height: 4),
                Text(
                  AppText.tr('正在上传字符 $_done/$_total',
                      'Uploading characters $_done/$_total'),
                  style: const TextStyle(
                      fontSize: AgcType.micro, color: InavWebColors.textSecondary),
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppText.tr(
                          '上传会覆盖整个字库（512 个字符）并重启飞控。若重启后 OSD 字体未变化，说明飞控没有可用的 OSD 硬件（INAV 会忽略字库写入），请检查 `feature OSD` 与图传。',
                          'Uploading overwrites the whole font (512 characters) and reboots the FC. If the OSD font is unchanged after reboot, the FC has no working OSD hardware (INAV silently ignores font writes) — check "feature OSD" and your video link.'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AgcType.micro, color: InavWebColors.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InavWebPrimaryButton(
                    label: _uploading
                        ? AppText.tr('上传中…', 'Uploading…')
                        : AppText.tr('上传字库', 'Upload font'),
                    icon: Icons.upload,
                    onPressed:
                        (_uploading || _loading || _font == null) ? null : _upload,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FontButton extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;

  const _FontButton({
    required this.label,
    required this.selected,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE3F2FD) : const Color(0xFFF2F2F2),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: selected ? InavWebColors.accent : const Color(0xFFD6D6D6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: InavWebColors.textSecondary),
              const SizedBox(width: 4),
            ],
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

/// 单个字形预览（12×18，白/透明两态）。
class _OsdFontGlyphPainter extends CustomPainter {
  final InavOsdFont font;
  final int charCode;

  _OsdFontGlyphPainter({required this.font, required this.charCode});

  @override
  void paint(Canvas canvas, Size size) {
    final glyph = font.glyph(charCode);
    if (glyph == null) return;
    final w = size.width / InavOsdFont.charWidth;
    final h = size.height / InavOsdFont.charHeight;
    final paint = Paint()..color = Colors.white;
    for (var y = 0; y < InavOsdFont.charHeight; y++) {
      for (var x = 0; x < InavOsdFont.charWidth; x++) {
        final v = glyph[y * InavOsdFont.charWidth + x];
        if (!InavOsdFont.isWhite(v)) continue;
        canvas.drawRect(Rect.fromLTWH(x * w, y * h, w, h), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_OsdFontGlyphPainter old) =>
      old.charCode != charCode || !identical(old.font, font);
}
