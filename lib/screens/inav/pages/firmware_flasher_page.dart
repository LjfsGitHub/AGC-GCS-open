import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../providers/inav/inav_topbar_provider.dart';
import '../../../services/firmware_download_service.dart';
import '../../../services/inav/inav_cli_backup_service.dart';
import '../../../utils/app_text.dart';
import '../../flight_control_settings/firmware_update_settings.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 固件烧写页（对应官方 `tabs/firmware_flasher.html`，210 行 / 3 个 titlebar）。
///
/// ## 为什么不是照抄官方版面
///
/// 官方这一页是 Electron + `stm32flash`/DFU 的一整套实现（1191 行 JS）：在线固件清单、
/// 目标搜索、自动识别、擦除选项、刷写进度、CLI dump 备份与迁移预览。
///
/// 我方**已经有等价且经过验证的刷写实现**：
/// - `lib/services/dfu_service.dart`（MethodChannel → 原生 DFU，扫描/连接/上传/状态）
/// - `lib/services/firmware_download_service.dart`（在线固件清单与下载）
/// - `lib/screens/flight_control_settings/firmware_update_settings.dart`（完整 UI，1546 行）
///
/// 再造一套 INAV 版刷写只会得到两个都不完整的实现，还会互相抢 DFU 设备。
/// 因此这一页的做法是：**保留官方页面的语义分组与风险提示，主体直接复用现有刷写流程**。
/// 这样控件是活的（能真的刷），而不是一个"看起来像官方但不能用"的空壳。
///
/// R38 补的是官方页面里**纯文案**的两块（`firmware_flasher.html:155-176`）：
/// 红底「警告」块（`.gui_warning`，标题栏 `#dc0000`、底色 `#ffdddd`，
/// `src/css/main.css:1501-1516`）与白底「恢复/丢失通信」块（`.gui_note`，
/// `main.css:1505-1526`）。两块的内容分别取自 `firmwareFlasherWarningText` /
/// `firmwareFlasherTargetWarning` 与 `firmwareFlasherRecoveryText`。
///
/// 未实现且已登记：官方底部工具栏的「备份配置 / 恢复配置 / 打开备份文件夹」
/// 三个按钮（CLI dump 备份 + 迁移预览，`firmware_flasher.js` 里另有一整套实现），
/// 见 `docs/inav_deferred.md`。
class InavFirmwareFlasherPage extends StatelessWidget {
  const InavFirmwareFlasherPage({super.key});

  @override
  Widget build(BuildContext context) {
    return InavWebPage(
      title: AppText.tr('固件烧写', 'Firmware Flasher'),
      // 主体内部自带滚动容器，外层不能再套单列滚动，否则内层高度无界。
      scroll: false,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WarningBox(),
                SizedBox(height: 8),
                _RecoveryBox(),
                SizedBox(height: 8),
                // 官方底部工具栏三个按钮（CLI dump 备份 / 恢复 / 打开目录）。
                _BackupRestoreBar(),
              ],
            ),
          ),
          // 本页是 INAV 侧入口，网络加载直接锁定 INAV 固件目录，不再让用户选类型。
          Expanded(
              child: FirmwareUpdateSettings(
                  lockedFamily: FirmwareFamily.inav)),
        ],
      ),
    );
  }
}

/// 官方 `.gui_warning` 块：红底标题栏 + 浅红底正文（`firmware_flasher.html:155-166`）。
class _WarningBox extends StatelessWidget {
  const _WarningBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFDDDD),
        border: Border.all(color: const Color(0xFFE0B4B4)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFDC0000),
              borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
            ),
            child: Text(
              // 官方 i18n `firmwareFlasherWarningHead` = 「警告」
              AppText.tr('警告', 'Warning'),
              style: const TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bullet(
                  AppText.tr(
                    '刷写会清除飞控已有配置，请先备份。',
                    'Flashing erases the FC configuration — back it up first.',
                  ),
                  emphasize: true,
                ),
                _bullet(AppText.tr(
                  '不要把固件烧写到不适用 INAV 的硬件上；烧写时不要断开飞控或关闭电脑。',
                  'Never flash non-INAV hardware, and never unplug the FC or power '
                      'off the PC while flashing.',
                )),
                _bullet(AppText.tr(
                  'STM32 BootLoader 固化在芯片内不会被覆写：只要操作正确，刷坏的板子都能救回。',
                  'The STM32 bootloader is in ROM and cannot be overwritten: a board '
                      'can always be recovered if the steps are followed.',
                )),
                _bullet(AppText.tr(
                  '请选择与飞控对应的固件；烧错固件后果严重。',
                  'Pick the firmware that matches your board — the wrong one has '
                      'serious consequences.',
                )),
                const SizedBox(height: 4),
                Text(
                  AppText.tr(
                    '本页复用的是「飞行控制 → 固件升级」同一套 DFU 通道，两个入口不会同时占用设备。',
                    'This page reuses the same DFU channel as Flight Control → Firmware '
                        'Update, so the two entries never grab the device at once.',
                  ),
                  style: const TextStyle(
                      fontSize: 11, height: 1.4, color: Color(0xFF8A1F1F)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bullet(String text, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5, right: 6),
            child: Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: Color(0xFFDC0000),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                height: 1.45,
                color: const Color(0xFF5A1010),
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `.gui_note` 块：白底 + 灰标题栏，正文是「恢复/丢失通信」的 11 步清单
/// （`firmware_flasher.html:167-176`、`firmwareFlasherRecoveryText`）。
///
/// 官方默认全展开；这里默认收起 —— 它是排查手册，平时不需要占屏，
/// 展开后内容与官方逐条对应。
class _RecoveryBox extends StatefulWidget {
  const _RecoveryBox();

  @override
  State<_RecoveryBox> createState() => _RecoveryBoxState();
}

class _RecoveryBoxState extends State<_RecoveryBox> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.panelBg,
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: InavWebColors.panelHeaderBg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      // 官方 i18n `firmwareFlasherRecoveryHead` = 「恢复/丢失通信」
                      AppText.tr('恢复 / 丢失通信', 'Recovery / lost connection'),
                      style: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w700,
                        color: InavWebColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: InavWebColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        '${i + 1}. ${AppText.tr(_steps[i].$1, _steps[i].$2)}',
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.45,
                          color: InavWebColors.textPrimary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    AppText.tr(
                      'USB 刷写的驱动与 Zadig 说明见 INAV 文档「USB Flashing」。',
                      'See the INAV docs section "USB Flashing" for drivers and Zadig.',
                    ),
                    style: const TextStyle(
                        fontSize: 11, color: InavWebColors.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// `firmwareFlasherRecoveryText` 的 11 步（`(中文, English)`）。
  static const _steps = <(String, String)>[
    ('关闭电源', 'Power off'),
    ('开启选项：无重启序列 + 清空所有资料',
        'Enable "No reboot sequence" and "Full chip erase"'),
    ('短接 Boot 脚位，或按住板上的 Boot 键',
        'Short the boot pads or hold the board boot button'),
    ('开启电源（进对模式时 LED 不会闪烁）',
        'Power on (the LED will not blink when the bootloader is active)'),
    ('如有需要，安装 STM32 驱动与 Zadig',
        'Install the STM32 drivers and Zadig if needed'),
    ('关闭配置器及其它占用串口的程序，再重新打开',
        'Close the configurator and anything else holding the port, then reopen it'),
    ('松开 Boot 键（如果板上有的话）',
        'Release the boot button, if your board has one'),
    ('烧写正确的固件（必要时手动选择波特率）',
        'Flash the correct firmware (pick the baud rate manually if required)'),
    ('关闭电源', 'Power off'),
    ('移除 Boot 短接', 'Remove the boot jumper'),
    ('重新上电并正常连接（LED 应开始闪烁）',
        'Power on and connect normally (the LED should blink again)'),
  ];
}

/// 官方底部工具栏三个按钮（`firmware_flasher.html` 的 `a.backup_config` /
/// `a.restore_config` 与「打开备份目录」）。
///
/// 实现走 `InavCliBackupService`：备份 = 进 CLI 抓 `dump` 存文件；恢复 =
/// 读文件逐行写回 + `save`。官方的**迁移预览**没做（缺跨版本改名规则表），
/// 见 `docs/inav_deferred.md` D-47。
class _BackupRestoreBar extends StatefulWidget {
  const _BackupRestoreBar();

  @override
  State<_BackupRestoreBar> createState() => _BackupRestoreBarState();
}

class _BackupRestoreBarState extends State<_BackupRestoreBar> {
  bool _busy = false;
  String _status = '';

  /// 备份目录：`<文档>/AGC/InavBackups`（与 CLI 页导出的落盘位置同源）。
  Future<Directory> _backupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}AGC'
        '${Platform.pathSeparator}InavBackups');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  InavCliBackupService _service() {
    InavTopBarProvider? topBar;
    try {
      topBar = context.read<InavTopBarProvider>();
    } catch (_) {
      // 独立打开该页（无 INAV 壳）时没有顶栏 provider：不影响备份/恢复。
      topBar = null;
    }
    return InavCliBackupService(topBar: topBar);
  }

  void _say(String text) {
    if (!mounted) return;
    setState(() => _status = text);
  }

  Future<void> _backup() async {
    setState(() {
      _busy = true;
      _status = AppText.tr('正在抓取 dump…', 'Capturing dump…');
    });
    try {
      final text = await _service().captureDump();
      if (text.trim().isEmpty) {
        throw StateError(AppText.tr('飞控返回的 dump 为空', 'The dump was empty'));
      }
      final dir = await _backupDir();
      final ts = DateTime.now()
          .toIso8601String()
          .substring(0, 19)
          .replaceAll(':', '-');
      final file =
          File('${dir.path}${Platform.pathSeparator}inav_dump_$ts.txt');
      await file.writeAsString(text);
      _say(AppText.tr('已保存 ${plainFileName(file.path)}',
          'Saved ${plainFileName(file.path)}'));
    } catch (e) {
      _say(AppText.tr('备份失败：$e', 'Backup failed: $e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: AppText.tr('选择 INAV 备份文件', 'Pick an INAV backup file'),
      type: FileType.custom,
      allowedExtensions: const ['txt', 'diff'],
    );
    final path = picked?.files.single.path;
    if (path == null) return;

    final text = await File(path).readAsString();
    final commands = inavCliRestoreCommands(text);
    if (commands.isEmpty) {
      _say(AppText.tr('文件里没有可写入的命令', 'No commands found in the file'));
      return;
    }
    if (!mounted) return;
    // 官方恢复前有确认弹窗（会覆盖当前飞控设置）。
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(AppText.tr('恢复配置', 'Restore configuration')),
        content: Text(AppText.tr(
          '将向飞控写入 ${commands.length} 行配置并执行 save，'
          '飞控随后会重启。当前设置会被覆盖，确定继续？',
          'This will write ${commands.length} lines and run save; '
              'the flight controller reboots afterwards. '
              'Current settings will be overwritten. Continue?',
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(AppText.tr('取消', 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(AppText.tr('开始恢复', 'Restore'))),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _busy = true;
      _status = AppText.tr('正在写入 0/${commands.length}',
          'Writing 0/${commands.length}');
    });
    try {
      final result = await _service().restore(
        text,
        onProgress: (done, total) =>
            _say(AppText.tr('正在写入 $done/$total', 'Writing $done/$total')),
      );
      _say(result.ok
          ? AppText.tr('已写入 ${result.written} 行，飞控正在重启',
              'Wrote ${result.written} lines, FC is rebooting')
          : AppText.tr(
              '写入 ${result.written} 行，其中 ${result.errors.length} 行报错',
              'Wrote ${result.written} lines, ${result.errors.length} rejected'));
    } catch (e) {
      _say(AppText.tr('恢复失败：$e', 'Restore failed: $e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFolder() async {
    final dir = await _backupDir();
    if (Platform.isWindows) {
      await Process.run('explorer', [dir.path]);
    } else {
      await launchUrl(Uri.file(dir.path));
    }
  }

  static const TextStyle _statusStyle =
      TextStyle(fontSize: 11, color: InavWebColors.textSecondary);

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      OutlinedButton.icon(
        onPressed: _busy ? null : _backup,
        icon: const Icon(Icons.save_alt, size: 16),
        label: Text(AppText.tr('备份配置', 'Backup config')),
      ),
      OutlinedButton.icon(
        onPressed: _busy ? null : _restore,
        icon: const Icon(Icons.settings_backup_restore, size: 16),
        label: Text(AppText.tr('恢复配置', 'Restore config')),
      ),
      TextButton.icon(
        onPressed: _busy ? null : _openFolder,
        icon: const Icon(Icons.folder_open, size: 16),
        label: Text(AppText.tr('打开备份文件夹', 'Open backup folder')),
      ),
    ];

    // 官方这三个按钮在 `.content_toolbar` 里本就允许换行（工具栏是 flex-wrap），
    // 我方 390 宽下单行放不下（三个中文按钮 ≈ 456px），故窄屏走 Wrap + 状态另起一行。
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        if (wide) {
          return Row(
            children: [
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                buttons[i],
              ],
              if (_status.isNotEmpty) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_status,
                      overflow: TextOverflow.ellipsis, style: _statusStyle),
                ),
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, runSpacing: 4, children: buttons),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_status,
                    softWrap: true,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _statusStyle),
              ),
          ],
        );
      },
    );
  }
}

/// 只留文件名（状态行宽 27px 的标题条之外，也不该把整条路径摊开）。
String plainFileName(String path) =>
    path.split(Platform.pathSeparator).last;
