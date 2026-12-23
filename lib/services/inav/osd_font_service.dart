import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../../models/inav/inav_osd_font.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

/// OSD 字库管理器（官方 `tabs/osd.js:334-380` 的 `FONT.msp.encode` /
/// `FONT.upload`）。
///
/// 官方流程：
/// 1. 从 `resources/osd/analogue/<font>.mcm` 读字模（也可用户自选文件）；
/// 2. 点「上传」后**固定发 512 个字符** —— 多的用空白补齐，
///    这样「1 页字库覆盖到 2 页字库」时第二页会被清掉（`osd.js:350-364`）；
/// 3. 顺序是**先 256..511，再 0..255**：只支持一页的芯片会把第二页写成
///    第一页的内容，随后 0..255 再覆盖一遍（`osd.js:356-363`）；
/// 4. 每个字符一条 `MSP_OSD_CHAR_WRITE(87)`，载荷 = 地址（1 或 2 字节）+
///    字模前 54 字节；地址 ≤255 走 MSPv1，>255 走 MSPv2（`osd.js:372`）；
/// 5. 全部写完 `MSP_SET_REBOOT` 重启（`osd.js:378`）。
class InavOsdFontService {
  /// 可以为 null：字库的读取/解析是纯本地操作（弹窗预览只需要这个），
  /// 只有上传/探测才需要真的连着飞控。强制要求 client 会让「弹窗挂在
  /// 拿不到 MspProvider 的地方」直接抛异常，预览永远转圈。
  final MspClient? _client;
  InavOsdFontService([this._client]);

  /// 官方上传固定字符数。
  static const int uploadCharCount = 512;

  /// 已解析字库的内存缓存。生产机上 `rootBundle.loadString` 偶发不返回
  /// （Windows 桌面弹窗里表现为预览一直转圈、上传按钮永远灰），命中缓存后
  /// 不再走异步资源通道。
  static final Map<String, InavOsdFont> _bundledCache = <String, InavOsdFont>{};

  /// 把外部已解析的同名内置字库塞进缓存。
  ///
  /// OSD 页预览用的 `OsdFontRenderer` 已经加载过 `default.mcm`（与
  /// `assets/inav/osd/analogue/default.mcm` 逐字节相同），字体弹窗打开时
  /// 直接用它，避免再等一次资源读取。
  static void primeBundled(String name, InavOsdFont font) =>
      _bundledCache.putIfAbsent(name, () => font);

  static InavOsdFont? cachedBundled(String name) => _bundledCache[name];

  /// 官方 `tabs/osd.html:459-467` 的 8 套内置字体（按钮顺序）。
  static const List<String> bundledFonts = <String>[
    'default',
    'bold',
    'clarity',
    'clarity_medium',
    'impact',
    'impact_mini',
    'large',
    'vision',
  ];

  /// 字体展示名（官方 `osd_font_*` 的英文文案，中文界面保留原名 —— 字库是固件
  /// 里的固定资源，官方中文也只翻译了「默认」）。
  static const Map<String, String> fontLabels = <String, String>{
    'default': 'Default',
    'bold': 'Bold',
    'clarity': 'Clarity',
    'clarity_medium': 'Clarity Medium',
    'impact': 'Impact',
    'impact_mini': 'Impact Mini',
    'large': 'Large',
    'vision': 'Vision',
  };

  /// 读内置字库。资源缺失、格式不对或读取超时返回 null。
  ///
  /// 桌面端优先从磁盘同步读取：Windows 构建产物和 Inno 安装包里
  /// `data/flutter_assets/` 与 exe 同目录，资源文件真实存在；源码调试时
  /// 再退到项目根目录。这样即使 `rootBundle` 的平台通道卡住也不会把弹窗
  /// 永久锁在 loading。移动端仍走 `rootBundle`，并加超时兜底。
  Future<InavOsdFont?> loadBundled(String name) async {
    final cached = _bundledCache[name];
    if (cached != null) return cached;

    const asset = 'assets/inav/osd/analogue/';
    final assetPath = '$asset$name.mcm';
    String? raw;
    if (Platform.isWindows) {
      raw = _readAssetFileSync(assetPath);
    }
    raw ??= await _loadViaRootBundle(assetPath);
    if (raw == null) return null;

    final font = InavOsdFont.parse(raw);
    if (font != null) _bundledCache[name] = font;
    return font;
  }

  static Future<String?> _loadViaRootBundle(String assetPath) async {
    try {
      return await rootBundle
          .loadString(assetPath)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  /// Windows 下按「exe 旁 data/flutter_assets → cwd/data/flutter_assets →
  /// cwd（源码调试）」顺序找资源，找到就同步读，避免异步通道卡死。
  static String? _readAssetFileSync(String assetPath) {
    try {
      final rel = assetPath.replaceAll('/', Platform.pathSeparator);
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final cwd = Directory.current.path;
      final candidates = <String>[
        p.join(exeDir, 'data', 'flutter_assets', rel),
        p.join(cwd, 'data', 'flutter_assets', rel),
        p.join(cwd, rel),
      ];
      for (final path in candidates) {
        final file = File(path);
        if (file.existsSync()) return file.readAsStringSync();
      }
    } catch (_) {
      // 落到 rootBundle 兜底。
    }
    return null;
  }

  /// 读用户自选的 `.mcm` 文件（官方 `FONT.openFontFile`）。
  Future<InavOsdFont?> loadFromFile(String path) async {
    try {
      final raw = await File(path).readAsString();
      return InavOsdFont.parse(raw);
    } catch (_) {
      return null;
    }
  }

  /// 探测飞控 OSD 能力：`MSP_OSD_CONFIG(84)` 首字节。
  ///
  /// 返回 null = 未知（命令不支持/超时/固件已移除），放行由用户尝试；
  /// 0 = 固件明确回了 `OSD_DRIVER_NONE`；≥1 = 有 OSD 驱动（INAV 只发 1 = MAX7456）。
  ///
  /// 注意：`MSP_OSD_CONFIG` 被 INAV 9.1 标记 deprecated、10.0 移除。
  /// unsupported **不等于** "无 OSD"——若据此返回 0，会把 10.x 上正常的
  /// 字库上传永久阻断，并给出误导性的"固件未启用 OSD"提示。
  ///
  /// 注意：这只能证明**编译期**有 OSD。运行期如果板上没有可用的 OSD 显示
  /// 设备（MAX7456 缺失/初始化失败），INAV 的 `MSP_OSD_CHAR_WRITE` 会
  /// **静默忽略写入但照样 ACK**（`fc_msp.c` 里 `osdGetDisplayPort()` 为空
  /// 就跳过），协议层无法区分 —— 上传成功后如果眼镜里字体没变，就是这个情况。
  Future<int?> probeOsdDriver() async {
    final client = _client;
    if (client == null) return null;
    try {
      final resp = await client.request(
        code: MspCodes.mspOsdConfig,
        timeout: const Duration(milliseconds: 1200),
        retries: 1,
      );
      if (resp.isUnsupported) return null; // 未知，不阻断（10.x 已移除该命令）
      return resp.payload.isEmpty ? null : resp.payload[0];
    } on MspException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 单个字符的 MSP 载荷：地址（1 或 2 字节）+ 字模前 54 字节。
  ///
  /// 官方 `FONT.msp.encode`（`osd.js:335-347`）：地址 >255 时用 `push16`，
  /// 否则 `push8`；随后 `data.slice(0, MAX_NVM_FONT_CHAR_SIZE=54)`。
  /// 固件侧按 `dataSize` 反推编码（`fc_msp.c:3221-3244`）：
  /// 55 字节 = 8 位地址 + 54 字节；56 字节 = 16 位地址 + 54 字节。
  static Uint8List encodeCharPayload(int addr, Uint8List raw) {
    final out = BytesBuilder()
      ..add(addr > 255
          ? <int>[(addr >> 8) & 0xFF, addr & 0xFF]
          : <int>[addr & 0xFF]);
    final body = raw.length >= InavOsdFont.uploadBytesPerChar
        ? raw.sublist(0, InavOsdFont.uploadBytesPerChar)
        : (Uint8List(InavOsdFont.uploadBytesPerChar)..setRange(0, raw.length, raw));
    out.add(body);
    return out.toBytes();
  }

  /// 把字库写进飞控并重启。
  ///
  /// [onProgress] 参数是 (已发送, 总数)。单个字符写入失败会就地重试
  /// [maxRetryPerChar] 次；累计失败超过 [maxFailedChars] 个字符才放弃
  /// （蓝牙链路偶发丢包不该让整次上传前功尽弃），异常里带上已完成的
  /// 进度。与官方一致：中途失败不重启。
  Future<void> upload(
    InavOsdFont? font, {
    void Function(int done, int total)? onProgress,
    int maxRetryPerChar = 3,
    int maxFailedChars = 8,
  }) async {
    final client = _client;
    if (client == null) {
      throw StateError(
          '未连接飞控（拿不到 MspProvider），无法写 OSD 字库 / not connected to FC');
    }
    final blank = Uint8List(InavOsdFont.mcmBytesPerChar);
    var failed = 0;
    Object? lastError;
    for (var i = 0; i < uploadCharCount; i++) {
      // 先第二页再第一页（官方 osd.js:362）。
      final addr = i < 256 ? i + 256 : i - 256;
      final bytes = (font != null && addr < font.rawBytes.length)
          ? font.rawBytes[addr]
          : blank;
      var ok = false;
      for (var attempt = 0; attempt < maxRetryPerChar && !ok; attempt++) {
        try {
          await client.request(
            code: MspCodes.mspOsdCharWrite,
            payload: encodeCharPayload(addr, bytes),
            version: addr > 255
                ? MspProtocolVersion.v2
                : MspProtocolVersion.v1,
            timeout: const Duration(seconds: 2),
            retries: 1,
            // 写字符是「大块非幂等写」，不能去重也不能被别的高频轮询挤掉。
            dedupe: false,
            highPriority: true,
          );
          ok = true;
        } catch (e) {
          lastError = e;
        }
      }
      if (!ok) {
        failed++;
        if (failed > maxFailedChars) {
          throw Exception(
              '连续 $failed 个字符写入失败（进度 $i/$uploadCharCount）：$lastError');
        }
      }
      onProgress?.call(i + 1, uploadCharCount);
    }
    // 官方 `osd.js:378`：写完必须重启，否则 MAX7456 里还是旧字模。
    await client.request(
      code: MspCodes.mspSetReboot,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
  }
}
