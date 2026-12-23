import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../../services/dfu_service.dart';
import '../../services/firmware_download_service.dart';
import '../../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// 用于从外部（例如点击地图关闭右侧面板）发起“请求关闭”。
/// 内部会复用固件升级页的返回逻辑：升级/下载中弹窗确认，确认则执行取消/断开。
class FirmwareUpdateController {
  Future<bool> Function()? _requestClose;

  Future<bool> requestClose() async {
    final cb = _requestClose;
    if (cb == null) return true;
    return await cb();
  }
}

/// 固件更新设置界面
class FirmwareUpdateSettings extends StatefulWidget {
  final VoidCallback? onBack;
  final FirmwareUpdateController? controller;

  /// 非空表示当前页面已限定固件类型（例如 INAV 标签页里的“固件烧写”），
  /// 点「网络加载」时不再询问 ArduPilot / INAV，直接进对应目录。
  final FirmwareFamily? lockedFamily;

  const FirmwareUpdateSettings({
    super.key,
    this.onBack,
    this.controller,
    this.lockedFamily,
  });

  @override
  State<FirmwareUpdateSettings> createState() => _FirmwareUpdateSettingsState();
}

class _FirmwareUpdateSettingsState extends State<FirmwareUpdateSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final DfuService _dfuService = DfuService();
  final FirmwareDownloadService _downloadService = FirmwareDownloadService();

  List<DfuDevice> _devices = [];
  DfuDevice? _selectedDevice;
  String? _firmwarePath;
  bool _isScanning = false;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String? _statusMessage;
  String? _errorMessage;
  bool _eraseAllData = false; // 清空所有资料选项
  bool _isDownloading = false; // 是否正在下载
  double _downloadProgress = 0.0; // 下载进度
  Timer? _deferredAutoScanTimer;
  Timer? _deviceAttachScanDebounce;

  String _formatHex(int value, {int width = 4}) {
    return value.toRadixString(16).toUpperCase().padLeft(width, '0');
  }

  /// 下拉框里显示短标签，避免设备名过长导致 UI 溢出
  String _dfuDropdownLabel(DfuDevice device) {
    return 'DFU 0x${_formatHex(device.vendorId)}:0x${_formatHex(device.productId)}';
  }

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [升级固件] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
    // 允许外部触发“请求关闭”，复用返回逻辑
    widget.controller?._requestClose = _handleBack;

    // 初始化 DFU 通道与自动扫描都放到首帧之后，避免进入工具页时同步触发原生 USB 枚举。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dfuService.initialize();
      _dfuService.onDeviceAttached = () {
        // 当 DFU 设备连接时，延迟防抖刷新设备列表，避免 USB attach 连续事件造成 UI 抖动。
        _scheduleDfuDeviceScan(delay: const Duration(milliseconds: 300));
      };
      if (Platform.isAndroid || Platform.isWindows) {
        _scheduleDfuDeviceScan(delay: const Duration(seconds: 2));
      }
    });
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    if (widget.controller?._requestClose == _handleBack) {
      widget.controller?._requestClose = null;
    }
    _deferredAutoScanTimer?.cancel();
    _deferredAutoScanTimer = null;
    _deviceAttachScanDebounce?.cancel();
    _deviceAttachScanDebounce = null;
    _dfuService.onDeviceAttached = null;
    super.dispose();
  }

  /// 固件升级页无可供 AI 校验的参数，返回“不支持验证”的上下文。
  ScreenContext _buildAiScreenContext() {
    return ScreenContext(
      type: ScreenType.flightControlFirmware,
      name: AppText.ui('飞控设置 - 固件更新'),
      description: AppText.ui('固件升级页，不支持 AI parameter validation'),
      relatedParameters: null,
    );
  }

  void _scheduleDfuDeviceScan({required Duration delay}) {
    if (!mounted || (!Platform.isAndroid && !Platform.isWindows)) return;
    final isDeviceAttach = delay <= const Duration(milliseconds: 350);
    final timer =
        isDeviceAttach ? _deviceAttachScanDebounce : _deferredAutoScanTimer;
    timer?.cancel();
    final nextTimer = Timer(delay, () {
      if (!mounted) return;
      _scanDevices();
    });
    if (isDeviceAttach) {
      _deviceAttachScanDebounce = nextTimer;
    } else {
      _deferredAutoScanTimer = nextTimer;
    }
  }

  /// 扫描DFU设备
  Future<void> _scanDevices() async {
    // 如果正在扫描中，直接返回，避免重复调用
    if (_isScanning) {
      debugPrint('⚠️ [DFU] 正在扫描中，跳过重复调用');
      return;
    }

    // 支持Android和Windows平台
    if (!Platform.isAndroid && !Platform.isWindows) {
      setState(() {
        final localizations = AppLocalizations.of(context)!;
        _errorMessage = localizations.platformNotSupportDfu;
      });
      return;
    }

    setState(() {
      _isScanning = true;
      _errorMessage = null;
      // 安全获取本地化字符串，如果无法访问则使用硬编码字符串
      try {
        _statusMessage = AppLocalizations.of(context)?.scanningDfuDevices ??
            'Scanning DFU devices...';
      } catch (e) {
        _statusMessage = 'Scanning DFU devices...';
      }
    });

    try {
      // 添加超时机制，防止扫描一直卡住（5秒超时）
      final devices = await _dfuService.scanDfuDevices().timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('⚠️ [DFU] 扫描DFU设备超时（5秒）');
          return <DfuDevice>[];
        },
      );

      // 检查widget是否仍然挂载
      if (!mounted) return;

      setState(() {
        _devices = devices;
        _isScanning = false;
        // 安全获取本地化字符串
        try {
          final localizations = AppLocalizations.of(context);
          if (devices.isEmpty) {
            _statusMessage = localizations?.noDfuDevicesDetected ??
                'No DFU devices detected';
            _selectedDevice = null;
          } else {
            final detected = localizations?.dfuDevicesDetected ?? 'Detected';
            final devicesText = localizations?.dfuDevices ?? 'DFU device(s)';
            _statusMessage = '$detected ${devices.length} $devicesText';
            // 如果只有一个设备，自动选择它
            if (devices.length == 1) {
              _selectedDevice = devices.first;
            } else if (_selectedDevice != null) {
              // 如果有多个设备，检查当前选择的设备是否还在列表中
              final found =
                  devices.any((d) => d.deviceId == _selectedDevice!.deviceId);
              if (!found) {
                _selectedDevice = null;
              }
            }
          }
        } catch (e) {
          // 如果无法访问Localizations，使用硬编码字符串
          if (devices.isEmpty) {
            _statusMessage = 'No DFU devices detected';
            _selectedDevice = null;
          } else {
            _statusMessage = 'Detected ${devices.length} DFU device(s)';
            if (devices.length == 1) {
              _selectedDevice = devices.first;
            } else if (_selectedDevice != null) {
              final found =
                  devices.any((d) => d.deviceId == _selectedDevice!.deviceId);
              if (!found) {
                _selectedDevice = null;
              }
            }
          }
        }
      });
    } catch (e) {
      debugPrint('❌ [DFU] 扫描DFU设备失败: $e');
      // 检查widget是否仍然挂载
      if (!mounted) return;

      setState(() {
        _isScanning = false;
        // 安全获取本地化字符串
        try {
          final localizations = AppLocalizations.of(context);
          _errorMessage =
              '${localizations?.scanDevicesFailed ?? 'Device scan failed'}: $e';
        } catch (e2) {
          _errorMessage = '${AppText.ui('扫描设备失败: ')}${e}';
        }
        _statusMessage = null;
      });
    }
  }

  /// 选择固件文件
  Future<void> _selectFirmwareFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['bin', 'hex'],
        dialogTitle: AppLocalizations.of(context)!.selectFirmwareFile,
      );

      if (result != null && result.files.single.path != null) {
        if (!mounted) return;
        setState(() {
          _firmwarePath = result.files.single.path;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = '${AppLocalizations.of(context)!.selectFileFailed}: $e';
      });
    }
  }

  /// 从网络下载固件
  Future<void> _downloadFirmwareFromNetwork() async {
    if (_isDownloading || _isUploading) {
      return;
    }

    // 第零步：先确定固件类型（ArduPilot / INAV）。
    // 已限定类型的入口（如 INAV 烧写页）直接用锁定值，不弹选择框。
    final family = widget.lockedFamily ?? await _pickFirmwareFamily();
    if (family == null) {
      return;
    }

    try {
      // 显示加载提示
      if (mounted) {
        setState(() {
          _statusMessage = AppLocalizations.of(context)!.gettingFirmwareList;
          _errorMessage = null;
        });
      }

      // 第一步：选择固件目录
      List<FirmwareDirectory> directories;
      try {
        directories =
            await _downloadService.listFirmwareDirectories(family: family);
      } catch (e) {
        debugPrint('❌ [固件下载] 获取目录列表失败: $e');
        if (mounted) {
          setState(() {
            _statusMessage = null;
            _errorMessage =
                '${AppLocalizations.of(context)!.getFirmwareDirectoryFailed}: ${e.toString().split('\n').first}';
          });
          CustomAlert.showError(context,
              '${AppLocalizations.of(context)!.getFirmwareDirectoryFailed}\n${AppLocalizations.of(context)!.checkNetworkConnection}');
        }
        return;
      }

      if (directories.isEmpty) {
        if (mounted) {
          setState(() {
            _statusMessage = null;
            _errorMessage =
                AppLocalizations.of(context)!.noFirmwareDirectoryFound;
          });
          CustomAlert.showError(
              context, AppLocalizations.of(context)!.noFirmwareDirectoryFound);
        }
        return;
      }

      // 清除状态消息
      if (mounted) {
        setState(() {
          _statusMessage = null;
        });
      }

      // 显示目录选择对话框（根级别，只显示AET-开头的飞控型号）
      if (!mounted) return;
      final selectedDirectory = await showDialog<FirmwareDirectory>(
        context: context,
        builder: (context) =>
            _buildDirectorySelectionDialog(directories, isRootLevel: true),
      );

      if (selectedDirectory == null) {
        return;
      }

      // 递归选择目录，直到找到固件文件
      FirmwareFile? selectedFile =
          await _selectFirmwareFileRecursively(selectedDirectory.url);

      if (selectedFile == null) {
        return;
      }

      // 第三步：下载固件文件
      if (!mounted) return;
      setState(() {
        _isDownloading = true;
        _downloadProgress = 0.0;
        _errorMessage = null;
        _statusMessage = AppLocalizations.of(context)!.downloadingFirmware;
      });

      final downloadedPath = await _downloadService.downloadFirmware(
        selectedFile.url,
        (progress) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = progress;
            _statusMessage =
                '${AppLocalizations.of(context)!.downloadingFirmware} ${progress.toStringAsFixed(1)}%';
          });
        },
      );

      // 下载完成，设置固件路径
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _firmwarePath = downloadedPath;
        _downloadProgress = 0.0;
        _statusMessage = AppLocalizations.of(context)!.firmwareDownloadComplete;
        _errorMessage = null;
      });

      if (mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.firmwareDownloadComplete);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [固件下载] 错误: $e');
      debugPrint('❌ [固件下载] 堆栈: $stackTrace');

      if (!mounted) return;
      final localizations = AppLocalizations.of(context)!;
      String errorMessage = localizations.operationFailed;

      // 解析错误信息，提供更友好的提示
      final errorString = e.toString();
      if (errorString.contains('404')) {
        errorMessage = localizations.fileNotFound404;
      } else if (errorString.contains('401') || errorString.contains('403')) {
        errorMessage =
            '${localizations.noPermissionAccess}（${errorString.contains('401') ? '401' : '403'}）';
      } else if (errorString.contains('timeout') ||
          errorString.contains('TimeoutException')) {
        errorMessage = localizations.networkTimeout;
      } else if (errorString.contains('SocketException') ||
          errorString.contains('网络')) {
        errorMessage = localizations.networkConnectionFailed;
      } else if (errorString.contains('解析') || errorString.contains('parse')) {
        errorMessage = localizations.parseWebpageFailed;
      } else {
        // 提取错误信息的第一行，避免显示过长的堆栈信息
        final firstLine = errorString.split('\n').first;
        if (firstLine.length > 100) {
          errorMessage =
              '${localizations.operationFailed}: ${firstLine.substring(0, 100)}...';
        } else {
          errorMessage = '${localizations.operationFailed}: $firstLine';
        }
      }

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadProgress = 0.0;
          _errorMessage = errorMessage;
          _statusMessage = null;
        });

        CustomAlert.showError(context, errorMessage);
      }
    }
  }

  /// 固件类型选择框（ArduPilot / INAV）。返回 null 表示用户取消。
  ///
  /// 只在未限定 [FirmwareUpdateSettings.lockedFamily] 的入口出现，
  /// 选完类型后再进入各自的机型层级。
  Future<FirmwareFamily?> _pickFirmwareFamily() async {
    if (!mounted) return null;
    final glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return showDialog<FirmwareFamily>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? glass.surfaceContainerHighest : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _t(zh: '选择固件类型', en: 'Select firmware type'),
          style: TextStyle(color: glass.onSurface, fontSize: 18),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildFamilyTile(
                icon: Icons.airplanemode_active,
                title: _t(zh: 'ArduPilot 固件', en: 'ArduPilot firmware'),
                subtitle: _t(
                    zh: '固定翼、垂起、多旋翼、车船',
                    en: 'Plane, VTOL, Copter, Rover'),
                isDark: isDark,
                onTap: () =>
                    Navigator.of(dialogContext).pop(FirmwareFamily.ardupilot),
              ),
              const SizedBox(height: 8),
              _buildFamilyTile(
                icon: Icons.memory,
                title: _t(zh: 'INAV 固件', en: 'INAV firmware'),
                subtitle: _t(
                    zh: '穿越机与固定翼，选完机型直接出 .hex',
                    en: 'Multirotor and wing, pick .hex right after the model'),
                isDark: isDark,
                onTap: () =>
                    Navigator.of(dialogContext).pop(FirmwareFamily.inav),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              AppLocalizations.of(dialogContext)!.cancel,
              style: TextStyle(color: glass.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  /// 固件类型卡片，视觉与目录选择框保持一致
  Widget _buildFamilyTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final glass = Theme.of(context).colorScheme;
    return Material(
      color: isDark
          ? glass.surfaceContainerHigh
          : glass.primary.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.primary.withValues(alpha: isDark ? 0.22 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 22, color: glass.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: glass.onSurface.withValues(alpha: isDark ? 0.8 : 0.6),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 递归选择固件文件（支持多级目录结构）
  Future<FirmwareFile?> _selectFirmwareFileRecursively(
      String directoryUrl) async {
    try {
      // 显示加载提示
      if (mounted) {
        setState(() {
          _statusMessage =
              AppLocalizations.of(context)!.gettingDirectoryContent;
          _errorMessage = null;
        });
      }

      // 获取目录内容（子目录和文件）
      final contents =
          await _downloadService.listDirectoryContents(directoryUrl);

      // 清除状态消息
      if (mounted) {
        setState(() {
          _statusMessage = null;
        });
      }

      // 如果有子目录，优先显示子目录选择对话框
      if (contents.subdirectories.isNotEmpty) {
        if (!mounted) return null;
        final selectedSubDir = await showDialog<FirmwareDirectory>(
          context: context,
          builder: (context) =>
              _buildDirectorySelectionDialog(contents.subdirectories),
        );

        if (selectedSubDir == null) {
          return null;
        }

        // 递归进入子目录
        return await _selectFirmwareFileRecursively(selectedSubDir.url);
      }
      // 如果没有子目录但有文件，显示文件选择对话框
      else if (contents.files.isNotEmpty) {
        if (!mounted) return null;
        final selectedFile = await showDialog<FirmwareFile>(
          context: context,
          builder: (context) => _buildFileSelectionDialog(contents.files),
        );

        return selectedFile;
      }
      // 如果既没有子目录也没有文件，显示错误
      else {
        if (mounted) {
          setState(() {
            _statusMessage = null;
            _errorMessage =
                AppLocalizations.of(context)!.noFirmwareFilesInDirectory;
          });
          CustomAlert.showError(context,
              AppLocalizations.of(context)!.noFirmwareFilesInDirectory);
        }
        return null;
      }
    } catch (e) {
      debugPrint('❌ [固件下载] 获取目录内容失败: $e');
      if (mounted) {
        setState(() {
          _statusMessage = null;
          _errorMessage =
              '${AppLocalizations.of(context)!.getDirectoryContentFailed}: ${e.toString().split('\n').first}';
        });
        CustomAlert.showError(context,
            '${AppLocalizations.of(context)!.getDirectoryContentFailed}\n${AppLocalizations.of(context)!.checkNetworkConnection}');
      }
      return null;
    }
  }

  /// 构建目录选择对话框
  /// [isRootLevel] 是否为根级别（第一级飞控型号选择），如果是，只显示AET-开头的目录
  Widget _buildDirectorySelectionDialog(List<FirmwareDirectory> directories,
      {bool isRootLevel = false}) {
    // 过滤掉不应该显示的目录（如当前目录、父目录等）
    final filteredDirectories = directories.where((dir) {
      final name = dir.name.trim();
      if (name.isEmpty) return false;

      // 排除明显无效的项
      if (name == '..' ||
          name == '.' ||
          name == '-' ||
          name == '—' ||
          name.contains('下载中心') ||
          name.contains('飞蛋科技') ||
          name.contains('ArduPilot固件') ||
          name.contains('INAV固件') ||
          name.contains('BetaFlight固件') ||
          name.contains('PX4固件')) {
        return false;
      }

      // 根级别（第一级）：只保留AET-开头的飞控型号
      if (isRootLevel) {
        if (name.length < 4 || !name.startsWith('AET-')) return false;

        // 排除日期时间格式
        if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(name) ||
            RegExp(r'^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}').hasMatch(name) ||
            RegExp(r'\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}').hasMatch(name) ||
            RegExp(r'^\d{1,2}:\d{2}:\d{2}').hasMatch(name) ||
            RegExp(r'\d{2}:\d{2}:\d{2}').hasMatch(name)) {
          return false;
        }

        // 排除纯数字、空格、时间字符的组合
        if (RegExp(r'^[\d\s:.-]+$').hasMatch(name)) {
          return false;
        }

        // 排除只有破折号的项
        if (RegExp(r'^[-—]+$').hasMatch(name)) {
          return false;
        }

        // 目录名称可带空格，例如服务器中的 "AET-H743-Basic -V2.0"。
        if (!RegExp(r'^AET-[A-Za-z0-9._ —–-]+$', caseSensitive: false)
            .hasMatch(name)) {
          return false;
        }
      }
      // 子级别：只排除明显的无效项（日期、表头等），允许所有其他有效目录
      else {
        // 排除日期格式的表头
        final localizations = AppLocalizations.of(context)!;
        if (name == localizations.fileName ||
            name == localizations.size ||
            name == localizations.date) {
          return false;
        }

        // 排除纯日期时间格式（但允许包含日期的目录名，如 "2025-01-16版本"）
        if (RegExp(r'^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}$').hasMatch(name)) {
          return false;
        }

        // 允许所有其他目录名，包括：
        // - plane(固定翼、垂起固定翼)
        // - copter(多旋翼)
        // - rover(无人车)
        // - 版本号
        // - 日期目录等
      }

      return true;
    }).toList();

    // 按名称排序
    filteredDirectories.sort((a, b) => a.name.compareTo(b.name));

    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (filteredDirectories.isEmpty) {
      return AlertDialog(
        backgroundColor: isDark ? glass.surfaceContainerHighest : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          AppLocalizations.of(context)!.selectFlightControllerModel,
          style: TextStyle(color: glass.onSurface),
        ),
        content: Text(
          AppLocalizations.of(context)!.firmwareDirectoryNotFound,
          style: TextStyle(color: glass.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              AppLocalizations.of(context)!.ok,
              style: TextStyle(color: glass.onSurface),
            ),
          ),
        ],
      );
    }

    return AlertDialog(
      backgroundColor: isDark ? glass.surfaceContainerHighest : Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(
        AppLocalizations.of(context)!.selectFlightControllerModel,
        style: TextStyle(color: glass.onSurface, fontSize: 18),
      ),
      content: Container(
        width: double.maxFinite,
        constraints: const BoxConstraints(maxHeight: 400),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: filteredDirectories.length,
          separatorBuilder: (context, index) => Divider(
            height: 1,
            color: glass.outlineVariant.withValues(alpha: 0.3),
          ),
          itemBuilder: (context, index) {
            final directory = filteredDirectories[index];
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  Navigator.of(context).pop(directory);
                },
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 第一行：目录名称
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              directory.name,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: glass.onSurface
                                .withValues(alpha: isDark ? 0.8 : 0.6),
                            size: 20,
                          ),
                        ],
                      ),
                      // 第二行：路径（如果有，显示多级目录结构）
                      if (directory.path != null &&
                          directory.path!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          directory.path!,
                          style: TextStyle(
                              color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      // 第三行：大小和日期（如果有）
                      if (directory.size != null || directory.date != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (directory.size != null) ...[
                              Text(
                                '${AppLocalizations.of(context)!.size}: ${directory.size}',
                                style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall),
                              ),
                              if (directory.date != null) ...[
                                const SizedBox(width: 16),
                                Text(
                                  '${AppLocalizations.of(context)!.date}: ${directory.date}',
                                  style: TextStyle(
                                      color: glass.onSurfaceVariant,
                                      fontSize: AgcType.bodySmall),
                                ),
                              ],
                            ] else if (directory.date != null) ...[
                              Text(
                                '${AppLocalizations.of(context)!.date}: ${directory.date}',
                                style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context)!.cancel,
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  /// 构建文件选择对话框
  Widget _buildFileSelectionDialog(List<FirmwareFile> files) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark ? glass.surfaceContainerHighest : Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(
        AppLocalizations.of(context)!.selectFirmwareFile,
        style: TextStyle(color: glass.onSurface, fontSize: 18),
      ),
      content: Container(
        width: double.maxFinite,
        constraints: const BoxConstraints(maxHeight: 400),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: files.length,
          separatorBuilder: (context, index) => Divider(
            height: 1,
            color: glass.outlineVariant.withValues(alpha: 0.3),
          ),
          itemBuilder: (context, index) {
            final file = files[index];
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  Navigator.of(context).pop(file);
                },
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 文件名（第一行）
                      Text(
                        file.name,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 文件信息（第二行开始，每行一个信息）
                      if (file.size != null) ...[
                        Text(
                          '${AppLocalizations.of(context)!.size}: ${file.size}',
                          style: TextStyle(
                              color: glass.onSurfaceVariant, fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                      ],
                      if (file.date != null) ...[
                        Text(
                          '${AppLocalizations.of(context)!.date}: ${file.date}',
                          style: TextStyle(
                              color: glass.onSurfaceVariant, fontSize: 14),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context)!.cancel,
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  /// 上传固件
  Future<void> _uploadFirmware() async {
    if (_selectedDevice == null) {
      setState(() {
        final localizations = AppLocalizations.of(context)!;
        _errorMessage = localizations.pleaseSelectDfuDevice;
      });
      return;
    }

    if (_firmwarePath == null || _firmwarePath!.isEmpty) {
      setState(() {
        _errorMessage =
            AppLocalizations.of(context)!.pleaseSelectFirmwareFileFirst;
      });
      return;
    }

    // 上传前再次确认固件文件存在，避免进入原生层后再报错
    final firmwareFile = File(_firmwarePath!);
    if (!await firmwareFile.exists()) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.firmwareFileNotFound;
        _statusMessage = null;
      });
      if (mounted) {
        CustomAlert.showError(
            context, AppLocalizations.of(context)!.firmwareFileNotFound);
      }
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
      _errorMessage = null;
      _statusMessage = AppLocalizations.of(context)!.connectingDevice;
    });

    try {
      // 连接设备
      final connected =
          await _dfuService.connectDevice(_selectedDevice!.deviceId);
      if (!connected) {
        if (!mounted) return;
        setState(() {
          _isUploading = false;
          final localizations = AppLocalizations.of(context)!;
          _errorMessage = (Platform.isWindows
                  ? _dfuService.lastConnectErrorMessage
                  : null) ??
              localizations.connectDeviceFailed;

          // Android: 需要用户在系统弹窗里授权 USB 权限
          // Windows: 不存在权限弹窗，通常是驱动/占用/不在DFU模式等原因
          if (Platform.isAndroid) {
            _statusMessage = localizations.clickAllowInPermissionDialog;
          } else if (Platform.isWindows) {
            _statusMessage =
                AppText.ui('连接failed: 请确认飞控仍处于DFU模式，已安装USB驱动（WinUSB/libusbK），并且未被其它软件占用；拔插后重试。');
          } else {
            _statusMessage = localizations.connectDeviceFailed;
          }
        });
        return;
      }

      setState(() {
        _statusMessage = AppLocalizations.of(context)!.startUploadingFirmware;
      });

      // 上传固件
      final success = await _dfuService.uploadFirmware(
        deviceId: _selectedDevice!.deviceId,
        firmwarePath: _firmwarePath!,
        eraseAll: _eraseAllData,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            // 进度更新不改变状态消息，状态消息由onStatus根据阶段处理
          });
        },
        onStatus: (status) {
          if (status != null) {
            final state = status.state;
            final errorMsg = status.errorMessage;

            // 如果是成功状态（manifestWaitReset），即使有errorMessage也不显示为错误
            if (state == DfuState.manifestWaitReset) {
              if (!mounted) return;
              setState(() {
                _statusMessage =
                    AppLocalizations.of(context)!.firmwareUploadCompleteRestart;
                _errorMessage = null; // 清除错误消息，不显示红色错误框
              });
            } else if (errorMsg != null && errorMsg.isNotEmpty) {
              if (!mounted) return;
              setState(() {
                _statusMessage =
                    '${AppLocalizations.of(context)!.error}: $errorMsg';
                _errorMessage = errorMsg;
              });
            } else if (state == DfuState.erasing) {
              // 擦除阶段
              setState(() {
                _statusMessage = AppLocalizations.of(context)!.erasing;
                _errorMessage = null;
              });
            } else if (state == DfuState.flashing ||
                state == DfuState.downloading ||
                state == DfuState.downloadingIdle) {
              // 刷写阶段
              setState(() {
                _statusMessage = AppLocalizations.of(context)!.flashing;
                _errorMessage = null;
              });
            } else if (state == DfuState.verifying) {
              // 验证阶段
              setState(() {
                _statusMessage = AppLocalizations.of(context)!.verifying;
                _errorMessage = null;
              });
            } else if (state == DfuState.manifest ||
                state == DfuState.manifestWaitReset) {
              // 完成阶段（成功）
              setState(() {
                _statusMessage = state == DfuState.manifestWaitReset
                    ? AppLocalizations.of(context)!
                        .firmwareUploadCompleteRestart
                    : AppLocalizations.of(context)!.completing;
                _errorMessage = null; // 清除错误消息，不显示红色错误框
              });
            } else if (state == DfuState.error) {
              if (!mounted) return;
              setState(() {
                _errorMessage =
                    errorMsg ?? AppLocalizations.of(context)!.uploadError;
                _statusMessage = AppLocalizations.of(context)!.uploadFailed;
              });
            }
          }
        },
      );

      await _dfuService.disconnectDevice();

      if (!mounted) return;
      if (success) {
        setState(() {
          _isUploading = false;
          _statusMessage = AppLocalizations.of(context)!.firmwareUploadSuccess;
          _errorMessage = null; // 确保清除错误消息，不显示红色错误框
        });

        if (mounted) {
          CustomAlert.showSuccess(
              context, AppLocalizations.of(context)!.firmwareUploadSuccess,
              duration: const Duration(seconds: 3));
        }
      } else {
        setState(() {
          _isUploading = false;
          // 如果已经有错误消息（从onStatus回调中设置），保留它；否则设置默认消息
          _errorMessage ??= AppLocalizations.of(context)!.uploadFirmwareFailed;
          if (_statusMessage == null || _statusMessage!.isEmpty) {
            _statusMessage = AppLocalizations.of(context)!.uploadFailed;
          }
        });
      }
    } catch (e) {
      setState(() {
        _isUploading = false;
        _errorMessage = '${AppLocalizations.of(context)!.uploadFailed}: $e';
        _statusMessage = null;
      });
      await _dfuService.disconnectDevice();
    }
  }

  /// 处理返回操作
  Future<bool> _handleBack() async {
    // 如果正在升级或下载，阻止退出
    if (_isUploading || _isDownloading) {
      final localizations = AppLocalizations.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) {
          final ColorScheme glass = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor:
                isDark ? glass.surfaceContainerHighest : Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              localizations?.warning ?? 'Warning',
              style: TextStyle(color: glass.onSurface, fontSize: 18),
            ),
            content: Text(
              'Firmware upgrade is in progress. Exiting may damage the device.\n\nAre you sure you want to exit?',
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  localizations?.cancel ?? 'Cancel',
                  style: TextStyle(color: glass.onSurfaceVariant),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  localizations?.exit ?? 'Exit',
                  style: const TextStyle(color: AgcStatus.danger),
                ),
              ),
            ],
          );
        },
      );

      // 如果用户确认退出，停止升级并断开连接
      if (confirmed == true) {
        if (_isUploading) {
          debugPrint('⚠️ [DFU] 用户强制退出，停止固件升级');
          try {
            await _dfuService.disconnectDevice();
          } catch (e) {
            debugPrint('❌ [DFU] 断开设备失败: $e');
          }
          if (!mounted) return true;
          setState(() {
            _isUploading = false;
            _errorMessage = 'Firmware upgrade cancelled';
            _statusMessage = null;
          });
        }
        if (_isDownloading) {
          setState(() {
            _isDownloading = false;
            _downloadProgress = 0.0;
            _errorMessage = 'Firmware download cancelled';
            _statusMessage = null;
          });
        }
        return true; // 允许退出
      }
      return false; // 阻止退出
    }

    // 如果不在升级中，正常退出
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    // 构建内容部分
    Widget content = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FcSettingsSectionCard(
        // 作为整页打开时外层已有标题栏，卡片再显示一次就是重复标题
        showTitle: widget.onBack == null,
        title: AppLocalizations.of(context)!.upgradeFirmware,
        icon: Icons.system_update,
        subtitle: AppLocalizations.of(context)!.firmwareUpgradeDescription,
        // 标题行整体隐藏时，trailing 也会单独渲染成一个孤立箭头，
        // 所以两者用同一个条件：只有「内嵌在飞控设置里」才显示标题与返回。
        titleTrailing: null,
        children: [
          const SizedBox(height: 4),

          // DFU设备和固件文件（响应式布局）
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;

              if (isNarrow) {
                // 手机：垂直布局
                return Column(
                  children: [
                    _buildDfuDeviceCard(),
                    const SizedBox(height: 12),
                    _buildFirmwareFileCard(),
                  ],
                );
              } else {
                // 平板/电脑：横向布局
                return Row(
                  children: [
                    Expanded(child: _buildDfuDeviceCard()),
                    const SizedBox(width: 12),
                    Expanded(child: _buildFirmwareFileCard()),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 12),

          // 清空所有资料选项
          _buildEraseAllOption(),
          const SizedBox(height: 12),

          // 状态信息和操作按钮（响应式布局）
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;

              if (isNarrow) {
                // 手机：垂直布局
                return Column(
                  children: [
                    _buildStatusCard(),
                    const SizedBox(height: 12),
                    _buildActionButtons(),
                  ],
                );
              } else {
                // 平板/电脑：横向布局
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _buildStatusCard()),
                    const SizedBox(width: 12),
                    _buildActionButtons(),
                  ],
                );
              }
            },
          ),
        ],
      ),
    );

    // 如果从主菜单进入（有onBack回调），使用BackdropFilter和主菜单背景样式
    // 如果从飞控设置进入（没有onBack回调），直接返回内容，使用父容器的背景
    if (widget.onBack != null) {
      return PopScope(
        canPop: !_isUploading && !_isDownloading,
        onPopInvoked: (didPop) async {
          if (!didPop && (_isUploading || _isDownloading)) {
            final shouldPop = await _handleBack();
            if (shouldPop && widget.onBack != null) {
              widget.onBack!();
            }
          }
        },
        // 不要再包 AgcFlatPanel：那是给「浮在别的页面上」的卡片用的实色面板。
        // 本页已经由路由的 AgcPageScaffold 提供整页外壳与标题栏，
        // 再套一层实色面板就成了「整页白块 + 重复标题」。
        child: content,
      );
    } else {
      // 从飞控设置进入，直接返回内容，使用父容器的背景
      return PopScope(
        canPop: !_isUploading && !_isDownloading,
        onPopInvoked: (didPop) async {
          if (!didPop && (_isUploading || _isDownloading)) {
            await _handleBack();
          }
        },
        child: content,
      );
    }
  }

  /// 构建DFU设备选择卡片
  Widget _buildDfuDeviceCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // 原来是实色 surfaceContainerHighest（浅色即一块灰），
        // 压在玻璃卡上像补丁。改成"文字色 5%"的浅内嵌，明暗都成立。
        color: glass.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: agcGlassEdge(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLocalizations.of(context)!.dfuDevice,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: glass.onSurface,
                ),
              ),
              IconButton(
                icon: Icon(Icons.refresh, color: glass.onSurface, size: 20),
                onPressed: _isScanning || _isUploading ? null : _scanDevices,
                tooltip: AppLocalizations.of(context)!.refreshDeviceList,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isScanning)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_devices.isEmpty)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Builder(
                builder: (context) => Text(
                  AppLocalizations.of(context)!.noDfuDeviceDetected,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
              ),
            )
          else
            DropdownButtonFormField<DfuDevice>(
              value: _selectedDevice,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.selectDevice,
                labelStyle: TextStyle(color: glass.onSurfaceVariant),
                // 黑色UI下下拉框本体背景不要透明
                filled: true,
                fillColor: isDark
                    ? AppTheme.darkDropdownFieldBackground
                    : Colors.white,
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                      color: glass.outlineVariant.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: AgcStatus.info),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                border: OutlineInputBorder(
                  borderSide: BorderSide(
                      color: glass.outlineVariant.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
              ),
              // 下拉菜单弹出层背景：暗色模式下必须不透明
              dropdownColor: AppTheme.dropdownMenuBackground(context),
              style: TextStyle(color: glass.onSurface),
              selectedItemBuilder: (context) {
                // 选中项同样使用短标签 + 省略号，避免溢出
                return _devices.map((device) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _dfuDropdownLabel(device),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(color: glass.onSurface),
                    ),
                  );
                }).toList();
              },
              items: _devices.map((device) {
                return DropdownMenuItem<DfuDevice>(
                  value: device,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      _dfuDropdownLabel(device),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(color: glass.onSurface),
                    ),
                  ),
                );
              }).toList(),
              onChanged: _isUploading
                  ? null
                  : (device) {
                      setState(() {
                        _selectedDevice = device;
                      });
                    },
            ),
        ],
      ),
    );
  }

  /// 构建操作按钮
  Widget _buildActionButtons() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      children: [
        ElevatedButton(
          onPressed: _isUploading
              ? null
              : () {
                  setState(() {
                    _selectedDevice = null;
                    _firmwarePath = null;
                    _errorMessage = null;
                    _statusMessage = null;
                    _uploadProgress = 0.0;
                    _eraseAllData = false;
                  });
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: glass.surfaceContainerHighest,
            foregroundColor: glass.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            minimumSize: const Size(80, 36),
          ),
          child: Text(AppLocalizations.of(context)!.reset,
              style: const TextStyle(fontSize: AgcType.bodySmall)),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: (_selectedDevice != null &&
                  _firmwarePath != null &&
                  !_isUploading &&
                  !_isDownloading)
              ? _uploadFirmware
              : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AgcStatus.info,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            minimumSize: const Size(80, 36),
          ),
          child: _isUploading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(AppLocalizations.of(context)!.startFlash,
                  style: const TextStyle(fontSize: AgcType.bodySmall)),
        ),
      ],
    );
  }

  /// 构建清空所有资料选项
  Widget _buildEraseAllOption() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // 实色 surfaceContainerHighest 在浅色下是一条纯白横条，
        // 压在半透明卡上格外扎眼 —— 改成浅内嵌。
        color: glass.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: agcGlassEdge(context)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: _eraseAllData,
            onChanged: _isUploading
                ? null
                : (value) {
                    setState(() {
                      _eraseAllData = value ?? false;
                    });
                  },
            activeColor: AgcStatus.info,
            checkColor: Colors.white,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.clearAllData,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: glass.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context)!.eraseEntireFlash,
                  style: TextStyle(
                    fontSize: 11,
                    color: glass.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建固件文件选择卡片
  Widget _buildFirmwareFileCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // 原来是实色 surfaceContainerHighest（浅色即一块灰），
        // 压在玻璃卡上像补丁。改成"文字色 5%"的浅内嵌，明暗都成立。
        color: glass.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: agcGlassEdge(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.firmwareFile,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: glass.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          // 路径独占整行宽度，避免与「本地/网络」并排时被 maxLines+ellipsis 截断
          if (_firmwarePath != null)
            SelectableText(
              _firmwarePath!,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: AgcType.bodySmall,
                height: 1.35,
              ),
            )
          else
            Text(
              AppLocalizations.of(context)!.fileNotSelected,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.bodySmall,
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                ElevatedButton.icon(
                  onPressed: (_isUploading || _isDownloading)
                      ? null
                      : _selectFirmwareFile,
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: Text(AppLocalizations.of(context)!.local,
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.info,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: (_isUploading || _isDownloading)
                      ? null
                      : _downloadFirmwareFromNetwork,
                  icon: const Icon(Icons.cloud_download, size: 16),
                  label: Text(AppLocalizations.of(context)!.network,
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.success,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.supportedFormats,
            style: TextStyle(
              fontSize: 11,
              color: glass.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建状态卡片
  Widget _buildStatusCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // 原来是实色 surfaceContainerHighest（浅色即一块灰），
        // 压在玻璃卡上像补丁。改成"文字色 5%"的浅内嵌，明暗都成立。
        color: glass.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: agcGlassEdge(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.status,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: glass.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (_statusMessage != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                ),
                if (_isUploading && _uploadProgress > 0)
                  Text(
                    ' ${_uploadProgress.toStringAsFixed(2)}%',
                    style: TextStyle(
                        color: glass.onSurface,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold),
                  ),
              ],
            )
          else
            Text(
              AppLocalizations.of(context)!.noDfuDevicesDetected,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          // 下载进度显示
          if (_isDownloading) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: _downloadProgress / 100,
                      minHeight: 6,
                      backgroundColor:
                          glass.outlineVariant.withValues(alpha: 0.3),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          AgcStatus.success),
                    ),
                  ),
                ),
                if (_downloadProgress > 0 && _downloadProgress < 100) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(AgcStatus.success),
                    ),
                  ),
                ],
              ],
            ),
          ],
          // 进度条显示（上传中时始终显示）
          if (_isUploading) ...[
            const SizedBox(height: 12),
            // 进度条容器（无背景）
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: _uploadProgress / 100,
                      minHeight: 6,
                      backgroundColor:
                          glass.outlineVariant.withValues(alpha: 0.3),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(AgcStatus.info),
                    ),
                  ),
                ),
                if (_uploadProgress > 0 && _uploadProgress < 100) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(AgcStatus.info),
                    ),
                  ),
                ],
              ],
            ),
          ] else if (_uploadProgress > 0 && _uploadProgress < 100) ...[
            // 如果不在上传中但进度大于0，也显示进度条（可能是暂停状态）
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: _uploadProgress / 100,
                minHeight: 6,
                backgroundColor: glass.outlineVariant.withValues(alpha: 0.3),
                valueColor: const AlwaysStoppedAnimation<Color>(
                    AgcSpaceColors.textTertiary),
              ),
            ),
          ],
          if (!_isUploading &&
              (_devices.isEmpty ||
                  _statusMessage == null ||
                  _statusMessage!.contains(
                      AppLocalizations.of(context)!.noDfuDeviceDetected))) ...[
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)!.pleaseEnsure,
              style: TextStyle(
                  color: glass.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: AgcType.bodySmall),
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                zh: AppText.ui('1. 飞控已进入 DFU 模式（连接 USB 时按住 BOOT）\n') +
                    AppText.ui('2. 已安装 USB 驱动（Windows 必需）\n') +
                    AppText.ui('3. 进入 DFU 模式后释放 BOOT'),
                en: '1. Flight controller is in DFU mode (hold BOOT while connecting USB)\n'
                    '2. USB driver is installed (required on Windows)\n'
                    '3. Release BOOT after entering DFU mode',
              ),
              style: TextStyle(
                  color: glass.onSurfaceVariant, fontSize: 11, height: 1.4),
            ),
          ],
          // 错误信息
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AgcStatus.danger.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error, color: AgcStatus.danger, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                          color: AgcStatus.danger, fontSize: AgcType.bodySmall),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
