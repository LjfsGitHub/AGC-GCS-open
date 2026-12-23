import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/blackbox_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// Blackbox / 板载日志页 —— 逐控件对齐官方 `tabs/onboard_logging.html`（166 行）。
///
/// 官方 6 个 `gui_box_titlebar`（`grep -c` 实测）与顺序：
///   1. Blackbox Configuration（HTML:7-25）—— **仅当**「固件不支持 blackbox 配置」
///      时显示：一句说明 + `BLACKBOX`(bit19) 复选框 + `Save and Reboot` 按钮
///   2. Blackbox Configuration（HTML:29-51）—— 支持时显示，左栏：
///      `BLACKBOX` 复选框 / `blackbox_device` / `blackbox_rate`
///   3. Blackbox fields（HTML:54-60）—— 右栏，14 个复选框由 JS 动态生成
///   4. Outboard serial logging device（HTML:63-71）—— 只有一段说明
///   5. Onboard dataflash chip（HTML:73-131）—— 说明 + 占用条 + 擦除/导出按钮
///   6. Onboard SD card（HTML:133-158）—— 图标 + 状态 + 说明 + 占用条
///
/// 左右两栏各占 50%（`onboard_logging.css:301-309`：左 `calc(50% - 20px)`）。
/// 底部工具栏只有一颗 `Save and Reboot`（HTML:161-165）。
String _t(BuildContext context, String zh, String en) =>
    AppText.pick(context, zh: zh, en: en);

class InavBlackboxPage extends StatefulWidget {
  const InavBlackboxPage({super.key});

  @override
  State<InavBlackboxPage> createState() => _InavBlackboxPageState();
}

class _InavBlackboxPageState extends State<InavBlackboxPage> {
  /// 缓存 provider 引用：`dispose()` 时树可能已经摘掉 Provider，
  /// 直接 `context.read` 会抛 ProviderNotFoundException（测试里踩到过）。
  InavBlackboxProvider? _p;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _p = context.read<InavBlackboxProvider>();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final p = _p;
      if (p == null || !mounted) return;
      await p.load();
      if (!mounted) return; // 页面已切走就别起轮询（否则定时器泄漏）
      // 官方 `onboard_logging.js:298-308`：SD 卡状态 2s 轮询
      p.startSdcardPolling();
    });
  }

  @override
  void dispose() {
    _p?.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cap =
        context.watch<InavCapabilitiesProvider>().stateOf('onboard_logging');
    final readOnly = cap.isReadOnly;

    return Consumer<InavBlackboxProvider>(
      builder: (context, p, _) {
        return InavWebPage(
          title: l10n.inavTabOnboardLogging,
          bottomBar: InavWebSaveBar(
            // 官方底层 Save 仅当 FC.BLACKBOX.supported 时绑定事件
            // （`onboard_logging.js:119-133`）；不支持时这颗按钮点了没反应，
            // 我们改为置灰并保留占位（A1 控件存在，行为等价）。
            enabled: !readOnly && !p.isBusy && p.blackboxConfigSupported,
            busy: p.isSaving,
            onSave: () => p.save(),
            label: _t(context, '保存并重启', 'Save and Reboot'),
            busyLabel: _t(context, '保存中…', 'Saving…'),
          ),
          child: p.isLoading && p.config == null && p.dataflash == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: InavWebColors.accent),
                    ),
                  ),
                )
              : _buildBody(context, p, readOnly),
        );
      },
    );
  }

  Widget _buildBody(
      BuildContext context, InavBlackboxProvider p, bool readOnly) {
    // 官方页面没有错误条，但我们的 MSP 链路可能直接失败；只在真有错误时
    // 追加一条信息块，不改变官方 6 个区块的结构与顺序。
    final errorBlock = p.error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InavWebInfoBlock(text: '${_t(context, '错误', 'Error')}：${p.error}'),
          );

    // 官方 `onboard_logging.js:88-99`：黑盒既「固件支持」又「feature 位已开」
    // 才渲染完整版面，否则整页只剩「去开启 BLACKBOX」那一块。
    if (!p.blackboxSupported) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          errorBlock,
          InavWebSection(
            title: _t(context, 'Blackbox 配置', 'Blackbox Configuration'),
            child: _buildUnsupportedBox(context, p, readOnly),
          ),
        ],
      );
    }

    final layout = InavLayout.of(context);
    final left = InavWebSection(
      title: _t(context, 'Blackbox 配置', 'Blackbox Configuration'),
      child: _buildConfigBox(context, p, readOnly),
    );
    final right = InavWebSection(
      title: _t(context, 'Blackbox 记录字段', 'Blackbox fields'),
      child: _buildFieldsBox(context, p, readOnly),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        errorBlock,
        if (layout.isPhone)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 10), right],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 14),
              Expanded(child: right),
            ],
          ),
        const SizedBox(height: 10),
        // 4. 外置串口记录设备：官方整块只有一段说明（HTML:63-71）
        InavWebSection(
          title:
              _t(context, '外置串口记录设备', 'Outboard serial logging device'),
          child: const _NoteText(
            zh: '可通过串口把日志记录到外部记录设备（如 OpenLog 或兼容设备）。'
                '请在「端口」页配置该串口。',
            en: 'You can log to an external logging device (such as an OpenLog '
                'or compatible clone) by using a serial port. Configure the '
                'port on the Ports tab.',
          ),
        ),
        const SizedBox(height: 10),
        // 5. 板载 dataflash 芯片
        InavWebSection(
          title: _t(context, '板载 Dataflash 芯片', 'Onboard dataflash chip'),
          child: _buildDataflashBox(context, p, readOnly),
        ),
        // 6. 板载 SD 卡：官方整块由 `.require-sdcard-supported` 包裹
        if (p.sdcardSupported) ...[
          const SizedBox(height: 10),
          InavWebSection(
            title: _t(context, '板载 SD 卡', 'Onboard SD card'),
            child: _buildSdcardBox(context, p),
          ),
        ],
      ],
    );
  }

  /// 官方 HTML:5-26 —— 不支持时的提示 + BLACKBOX 复选框 + 保存按钮。
  Widget _buildUnsupportedBox(
      BuildContext context, InavBlackboxProvider p, bool readOnly) {
    final layout = InavLayout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _NoteText(
          zh: '你的飞控固件不支持 Blackbox 记录，或 Blackbox 特性未开启。',
          en: "Your flight controller's firmware does not support Blackbox "
              'logging or Blackbox feature is not enabled',
        ),
        const SizedBox(height: 8),
        _CompactCheck(
          label: _t(context, 'Blackbox 飞行数据记录器',
              'Blackbox flight data recorder'),
          value: p.isFeatureEnabled(InavBlackboxProvider.blackboxFeatureBit),
          enabled: !readOnly,
          rowHeight: layout.isPhone ? 40 : 28,
          onChanged: (v) => p.setFeatureEnabled(
              InavBlackboxProvider.blackboxFeatureBit, v),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InavWebOutlinedButton(
            label: p.isSaving
                ? _t(context, '保存中…', 'Saving…')
                : _t(context, '保存并重启', 'Save and Reboot'),
            icon: Icons.save,
            onPressed: (readOnly || p.isBusy) ? null : () => p.saveFeatureOnly(),
          ),
        ),
      ],
    );
  }

  /// 官方 HTML:29-51 —— 复选框 + 设备下拉 + 速率下拉（下拉后紧跟说明文字，
  /// `onboard_logging.css:215-226`：select 浮左 180px，span 行高 20px）。
  Widget _buildConfigBox(
      BuildContext context, InavBlackboxProvider p, bool readOnly) {
    final layout = InavLayout.of(context);
    final cfg = p.config!;
    final devices = p.deviceOptions;
    final rates = p.rateOptions;
    final currentRate = p.currentRateValue;
    final rateValues = rates.map((r) => r.value).toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CompactCheck(
          label: _t(context, 'Blackbox 飞行数据记录器',
              'Blackbox flight data recorder'),
          value: p.isFeatureEnabled(InavBlackboxProvider.blackboxFeatureBit),
          enabled: !readOnly,
          rowHeight: layout.isPhone ? 40 : 28,
          onChanged: (v) => p.setFeatureEnabled(
              InavBlackboxProvider.blackboxFeatureBit, v),
        ),
        const SizedBox(height: 4),
        _SelectRow(
          label: _t(context, 'Blackbox 记录设备', 'Blackbox logging device'),
          fieldWidth: layout.isPhone ? 148 : 180,
          child: DropdownButtonFormField<int>(
            initialValue: devices.contains(cfg.device) ? cfg.device : null,
            isDense: true,
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            items: devices
                .map((d) => DropdownMenuItem<int>(
                      value: d,
                      child: Text(p.deviceLabel(d, (zh, en) => _t(context, zh, en)),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: AgcType.bodySmall)),
                    ))
                .toList(),
            onChanged:
                readOnly ? null : (v) => p.setDevice(v ?? cfg.device),
            decoration: InavWebInputDecorations.flat(),
          ),
        ),
        const SizedBox(height: 4),
        _SelectRow(
          label: _t(context, '参与记录的飞行循环比例（记录速率）',
              'Portion of flight loop iterations to log (logging rate)'),
          fieldWidth: layout.isPhone ? 148 : 180,
          child: DropdownButtonFormField<String>(
            initialValue: rateValues.contains(currentRate) ? currentRate : null,
            isDense: true,
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            items: rates
                .map((r) => DropdownMenuItem<String>(
                      value: r.value,
                      child: Text(r.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: AgcType.bodySmall)),
                    ))
                .toList(),
            onChanged: readOnly
                ? null
                : (v) {
                    final idx = rates.indexWhere((r) => r.value == v);
                    if (idx >= 0) p.setRate(rates[idx]);
                  },
            decoration: InavWebInputDecorations.flat(),
          ),
        ),
      ],
    );
  }

  /// 官方 HTML:58-59 的空容器，14 个复选框由 `onboard_logging.js:136-156` 生成。
  Widget _buildFieldsBox(
      BuildContext context, InavBlackboxProvider p, bool readOnly) {
    final layout = InavLayout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < kInavBlackboxFieldKeys.length; i++)
          _CompactCheck(
            label: _blackboxFieldLabel(context, kInavBlackboxFieldKeys[i]),
            value: p.isFieldEnabled(i),
            enabled: !readOnly,
            rowHeight: layout.isPhone ? 40 : 24,
            onChanged: (v) => p.setField(i, v),
          ),
      ],
    );
  }

  /// 官方 HTML:78-130。dataflash 不存在时官方显示
  /// `require-dataflash-not-present` 那句提示（HTML:128）。
  Widget _buildDataflashBox(
      BuildContext context, InavBlackboxProvider p, bool readOnly) {
    if (!p.dataflashPresent) {
      return const _NoteText(
        zh: '你的飞控没有可用的兼容 Dataflash 芯片。',
        en: 'Your flight controller does not have a compatible dataflash '
            'chip available.',
      );
    }
    final total = p.dataflashTotal;
    final used = p.dataflashUsed;
    final free = (total - used).clamp(0, total);
    final empty = used == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _NoteText(
          zh: '飞行日志可以记录到飞控的板载 Dataflash 芯片。',
          en: "Flight logs can be recorded to your flight controller's onboard "
              'dataflash chip.',
        ),
        const SizedBox(height: 10),
        _UsageBar(
          segments: [
            if (used > 0)
              _BarSegment(
                fraction: total == 0 ? 0 : used / total,
                color: const Color(0xFF37A8DB), // onboard_logging.css:111
                text: _formatFilesizeBytes(used),
                label: '${_t(context, '已用空间', 'Used space')} '
                    '${_formatFilesizeBytes(used)}',
              ),
            if (free > 0)
              _BarSegment(
                fraction: total == 0 ? 0 : free / total,
                color: const Color(0xFFEEEEEE), // css:82 容器底色（空余段）
                text: _formatFilesizeBytes(free),
                label: '${_t(context, '可用空间', 'Free space')} '
                    '${_formatFilesizeBytes(free)}',
                darkText: true,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            InavWebOutlinedButton(
              label: p.isErasing
                  ? _t(context, '擦除中…', 'Erasing…')
                  : _t(context, '擦除 flash', 'Erase flash'),
              icon: Icons.delete_forever,
              // 官方 `JS:271`：usedSize == 0 时给 `.disabled`
              onPressed: (readOnly || p.isBusy || empty)
                  ? null
                  : () => _askErase(context, p),
            ),
            InavWebOutlinedButton(
              label: _t(context, '保存 flash 到文件…', 'Save flash to file…'),
              icon: Icons.download,
              onPressed: (p.isBusy || empty)
                  ? null
                  : () => _saveFlashToFile(context, p),
            ),
          ],
        ),
      ],
    );
  }

  /// 官方 HTML:133-158 —— 90px 圆图标（`css:248-261`）+ 状态文字 +
  /// 说明 + 就绪时的占用条。
  Widget _buildSdcardBox(BuildContext context, InavBlackboxProvider p) {
    final state = p.sdcardState;
    final freeKb = p.sdcardFreeKb;
    final totalKb = p.sdcardTotalKb;
    final otherKb = (totalKb - freeKb).clamp(0, totalKb);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SdCardIcon(state: state),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _sdcardStatusText(context, state),
                  style: const TextStyle(
                      fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const _NoteText(
          zh: '飞行日志可以记录到飞控的板载 SD 卡槽。',
          en: "Flight logs can be recorded to your flight controller's onboard "
              'SD card slot.',
        ),
        // `.require-sdcard-ready`：仅 state==READY 时显示占用条（css:189）
        if (state == 4 && totalKb > 0) ...[
          const SizedBox(height: 10),
          _UsageBar(
            segments: [
              if (freeKb > 0)
                _BarSegment(
                  fraction: freeKb / totalKb,
                  color: const Color(0xFFEEEEEE),
                  text: _formatFilesizeKilobytes(freeKb),
                  label: '${_t(context, '日志可用空间', 'Free space for logs')} '
                      '${_formatFilesizeKilobytes(freeKb)}',
                  darkText: true,
                ),
              if (otherKb > 0)
                _BarSegment(
                  fraction: otherKb / totalKb,
                  color: const Color(0xFF37A8DB),
                  text: _formatFilesizeKilobytes(otherKb),
                  label:
                      '${_t(context, '不可用空间', 'Unavailable space')} '
                      '${_formatFilesizeKilobytes(otherKb)}',
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// 状态文案照官方 `onboard_logging.js:278-296`，状态码照 `js/msp.js:76-80`。
  String _sdcardStatusText(BuildContext context, int state) {
    switch (state) {
      case 0:
        return _t(context, '未插入卡', 'No card inserted');
      case 1:
        return _t(context, '致命错误\n请重启后重试', 'Fatal error\nReboot to retry');
      case 2:
        return _t(context, '卡启动中…', 'Card starting...');
      case 3:
        return _t(context, '文件系统启动中…', 'Filesystem starting...');
      case 4:
        return _t(context, '卡就绪', 'Card ready');
      default:
        return _t(context, '未知状态 $state', 'Unknown state $state');
    }
  }

  Future<void> _askErase(
      BuildContext context, InavBlackboxProvider p) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _EraseDialog(provider: p),
    );
    if (!mounted) return;
    await p.load();
  }

  Future<void> _saveFlashToFile(
      BuildContext context, InavBlackboxProvider p) async {
    final now = DateTime.now();
    String z(int v, [int w = 2]) => v.toString().padLeft(w, '0');
    // 官方文件名格式：blackbox_log_YYYY-MM-DD_HHMMSS.TXT（JS:406-408）
    final name = 'blackbox_log_${now.year}-${z(now.month)}-${z(now.day)}_'
        '${z(now.hour)}${z(now.minute)}${z(now.second)}.TXT';
    String? path;
    try {
      path = await FilePicker.platform.saveFile(
        dialogTitle: _t(context, '保存 Blackbox 日志', 'Save Blackbox log'),
        fileName: name,
        type: FileType.custom,
        allowedExtensions: const ['txt'],
      );
    } catch (_) {
      path = null;
    }
    if (path == null || path.isEmpty) return; // 用户取消
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _DownloadDialog(provider: p, path: path!),
    );
  }

  String _blackboxFieldLabel(BuildContext context, String key) {
    // 文案取自官方 `locale/en/messages.json` 的 BLACKBOX_FEATURE_* 条目
    switch (key) {
      case 'BLACKBOX_FEATURE_NAV_ACC':
        return _t(context, '导航加速度计', 'Navigation accelerometer');
      case 'BLACKBOX_FEATURE_NAV_POS':
        return _t(context, '导航位置估计', 'Navigation position estimation');
      case 'BLACKBOX_FEATURE_NAV_PID':
        return _t(context, '导航 PID', 'Navigation PID');
      case 'BLACKBOX_FEATURE_MAG':
        return _t(context, '磁力计', 'Magnetometer');
      case 'BLACKBOX_FEATURE_ACC':
        return _t(context, '加速度计', 'Accelerometer');
      case 'BLACKBOX_FEATURE_ATTITUDE':
        return _t(context, '姿态', 'Attitude');
      case 'BLACKBOX_FEATURE_RC_DATA':
        return _t(context, '遥控数据', 'RC data');
      case 'BLACKBOX_FEATURE_RC_COMMAND':
        return _t(context, '遥控指令', 'RC command');
      case 'BLACKBOX_FEATURE_MOTORS':
        return _t(context, '电机输出', 'Motors output');
      case 'BLACKBOX_FEATURE_GYRO_RAW':
        return _t(context, '陀螺仪原始值（未滤波）', 'Gyro RAW (no filtering)');
      case 'BLACKBOX_FEATURE_GYRO_PEAKS_ROLL':
        return _t(context, '陀螺噪声峰值频率 横滚',
            'Gyro Noise peak freq. Roll');
      case 'BLACKBOX_FEATURE_GYRO_PEAKS_PITCH':
        return _t(context, '陀螺噪声峰值频率 俯仰',
            'Gyro Noise peak freq. Pitch');
      case 'BLACKBOX_FEATURE_GYRO_PEAKS_YAW':
        return _t(context, '陀螺噪声峰值频率 偏航', 'Gyro Noise peak freq. Yaw');
      case 'BLACKBOX_FEATURE_SERVOS':
        return _t(context, '舵机输出', 'Servos output');
      default:
        return key;
    }
  }
}

/// 官方 `.note`（`div.note p`，12px 灰字）。
class _NoteText extends StatelessWidget {
  final String zh;
  final String en;

  const _NoteText({required this.zh, required this.en});

  @override
  Widget build(BuildContext context) {
    return Text(
      _t(context, zh, en),
      style: const TextStyle(
          fontSize: AgcType.bodySmall, height: 1.35, color: InavWebColors.textPrimary),
    );
  }
}

/// 官方 `.checkbox` 行（`input.toggle` + `label`）。
class _CompactCheck extends StatelessWidget {
  final String label;
  final bool value;
  final bool enabled;
  final double rowHeight;
  final ValueChanged<bool> onChanged;

  const _CompactCheck({
    required this.label,
    required this.value,
    required this.enabled,
    required this.rowHeight,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: rowHeight),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Checkbox(
                value: value,
                onChanged: enabled ? (v) => onChanged(v ?? false) : null,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: const BorderSide(color: InavWebColors.panelBorder),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 官方 `.select.line`：`<select>` 浮左（180px / 20px 高）+ 右侧说明文字
/// （`onboard_logging.css:212-226`）。
class _SelectRow extends StatelessWidget {
  final String label;
  final Widget child;
  final double fieldWidth;

  const _SelectRow({
    required this.label,
    required this.child,
    this.fieldWidth = 180,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: fieldWidth, child: child),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  color: InavWebColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarSegment {
  final double fraction;
  final Color color;
  final String text;
  final String label;

  /// 浅色段（空余/可用）用深色字，蓝底段用白字。
  final bool darkText;

  const _BarSegment({
    required this.fraction,
    required this.color,
    required this.text,
    required this.label,
    this.darkText = false,
  });
}

/// 官方 `.dataflash-contents` / `.sdcard-contents`（`onboard_logging.css:77-113`）：
/// 26px 高、银边、#eee 底、圆角 6 的横条，各段按比例宽度铺满，
/// 段内居中写容量，段下方 4px 处写图例文案。
class _UsageBar extends StatelessWidget {
  final List<_BarSegment> segments;

  const _UsageBar({required this.segments});

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    // 用 flex 而不是「百分比 × 容器宽」：容器带 1px 边框，按像素算会差出
    // 2px 把 Row 顶溢出（测试里就是这么炸的）。flex 由 Row 自己分配，天然贴合。
    final flexes = segments
        .map((s) => (s.fraction * 1000).round().clamp(1, 1000))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 26,
          decoration: BoxDecoration(
            color: const Color(0xFFEEEEEE),
            border: Border.all(color: const Color(0xFFC0C0C0)),
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (var i = 0; i < segments.length; i++)
                Expanded(
                  flex: flexes[i],
                  child: Container(
                    decoration: BoxDecoration(
                      color: segments[i].color,
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                    ),
                    alignment: Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        segments[i].text,
                        style: TextStyle(
                          fontSize: AgcType.micro,
                          fontWeight: FontWeight.w600,
                          color: segments[i].darkText
                              ? InavWebColors.textPrimary
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < segments.length; i++)
              Expanded(
                flex: flexes[i],
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    segments[i].label,
                    style: const TextStyle(
                        fontSize: 11, color: InavWebColors.textSecondary),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// 官方 `.sdcard-icon`：90×90 圆，底色按状态切换（`onboard_logging.css:236-261`）。
class _SdCardIcon extends StatelessWidget {
  final int state;

  const _SdCardIcon({required this.state});

  @override
  Widget build(BuildContext context) {
    late final Color color;
    if (state == 1) {
      color = const Color(0xFFE60000); // css:237 致命错误
    } else if (state == 2 || state == 3) {
      color = const Color(0xFF64A5F6); // css:241 初始化中
    } else if (state == 4) {
      color = const Color(0xFF37A8DB); // css:245 就绪
    } else {
      color = const Color(0xFF808080); // css:257 默认（无卡）
    }
    return Container(
      width: 90,
      height: 90,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Color(0x59000000), offset: Offset(0, 1), blurRadius: 2)
        ],
      ),
      child: const Icon(Icons.sd_storage, size: 50, color: Colors.white),
    );
  }
}

/// 官方 `.dataflash-confirm-erase` 对话框（HTML:82-94）：
/// 确认态 = 标题 + 说明 + 两颗按钮；`erasing` 态 = 只剩「擦除进行中」提示。
class _EraseDialog extends StatefulWidget {
  final InavBlackboxProvider provider;

  const _EraseDialog({required this.provider});

  @override
  State<_EraseDialog> createState() => _EraseDialogState();
}

class _EraseDialogState extends State<_EraseDialog> {
  bool _erasing = false;

  Future<void> _start() async {
    setState(() => _erasing = true);
    await widget.provider.eraseDataflash();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: _erasing
          ? null
          : Text(_t(context, '确认擦除 dataflash', 'Confirm dataflash erase')),
      content: _erasing
          ? SizedBox(
              height: 90,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: InavWebColors.accent),
                    ),
                    const SizedBox(height: 12),
                    Text(_t(context, '擦除进行中，请稍候…',
                        'Erase in progress, please wait...')),
                  ],
                ),
              ),
            )
          : Text(
              _t(
                context,
                '这会擦除 dataflash 里的全部 Blackbox 日志和其它数据，约需 20 秒，确认继续？',
                'This will erase any Blackbox logs or other data contained in '
                    'the dataflash which will take about 20 seconds, are you sure?',
              ),
              style: const TextStyle(fontSize: AgcType.bodySmall),
            ),
      actions: _erasing
          ? <Widget>[
              // 官方 `onboard_logging.js:446-449` 的 `flash_erase_cancel`：
              // 置 eraseCancelled 停掉 500ms 轮询，不再干等 1 分钟。
              TextButton(
                onPressed: () {
                  widget.provider.cancelErase();
                  Navigator.of(context).pop();
                },
                child: Text(_t(context, '取消', 'Cancel')),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(_t(context, '取消', 'Cancel')),
              ),
              FilledButton(
                onPressed: _start,
                child: Text(_t(context, '是，擦除 dataflash',
                    'Yes, erase dataflash')),
              ),
            ],
    );
  }
}

/// 官方 `.dataflash-saving` 对话框（HTML:96-111）：
/// 进行中显示进度条 + 取消；完成后切换到「保存完成」提示。
class _DownloadDialog extends StatefulWidget {
  final InavBlackboxProvider provider;
  final String path;

  const _DownloadDialog({required this.provider, required this.path});

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.provider.downloadToFile(widget.path);
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        final p = widget.provider;
        final done = p.downloadDone;
        return AlertDialog(
          title: Text(done
              ? _t(context, '保存完成', 'Save completed')
              : _t(context, '正在保存 dataflash 到文件',
                  'Saving dataflash to file')),
          content: done
              ? Text(
                  _t(context, '保存完成！点击「确定」继续。',
                      'Save completed! Press "Ok" to continue.'),
                  style: const TextStyle(fontSize: AgcType.bodySmall),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LinearProgressIndicator(
                        value: p.downloadProgress,
                        minHeight: 10,
                        color: InavWebColors.accent),
                    const SizedBox(height: 10),
                    Text(
                      '${(p.downloadProgress * 100).round()}%',
                      style: const TextStyle(fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _t(context, '保存可能需要几分钟，请稍候。',
                          'Saving could take several minutes, please wait.'),
                      style: const TextStyle(
                          fontSize: 11, color: InavWebColors.textSecondary),
                    ),
                    if (p.error != null) ...[
                      const SizedBox(height: 6),
                      Text(p.error!,
                          style: const TextStyle(
                              fontSize: 11, color: Color(0xFFCC0000))),
                    ],
                  ],
                ),
          actions: done
              ? [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(_t(context, '确定', 'Ok')),
                  ),
                ]
              : [
                  TextButton(
                    onPressed: () {
                      p.cancelDownload();
                      Navigator.of(context).pop();
                    },
                    child: Text(_t(context, '取消', 'Cancel')),
                  ),
                ],
        );
      },
    );
  }
}

/// 官方 `onboard_logging.js:224-247` 的容量格式化（kB / MB / GB，MB<900 前
/// 保留 1 位小数）。
String _formatFilesizeKilobytes(num kilobytes) {
  if (kilobytes < 1024) return '${kilobytes.round()}kB';
  final megabytes = kilobytes / 1024;
  if (megabytes < 900) return '${megabytes.toStringAsFixed(1)}MB';
  return '${(megabytes / 1024).toStringAsFixed(1)}GB';
}

String _formatFilesizeBytes(int bytes) {
  if (bytes < 1024) return '${bytes}B';
  return _formatFilesizeKilobytes(bytes / 1024);
}
