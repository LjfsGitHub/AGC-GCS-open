import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart' as wvf;
import 'package:webview_windows/webview_windows.dart' as wvw;

import '../../providers/telemetry_provider.dart';
import '../../services/local_asset_http_server.dart';
import '../../utils/webview_macos_compat.dart';
import '../../utils/app_text.dart';
import '../../utils/latency_probe.dart';
import 'webview_windows_lifecycle.dart';
import '../../theme/agc_tokens.dart';

String _setup3dText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

/// WebView + Three.js based 3D attitude/model view.
/// Shared infrastructure: used by INAV configurator, device attitude card,
/// compass calibration dialog and flight log / live 3D viewers.
///
/// Loads `assets/inav/setup_3d/index.html` which exposes:
/// - window.inavSetup3d.setModel(modelName)
/// - window.inavSetup3d.setMagModel(modelName)
/// - window.inavSetup3d.setAttitude({rollDeg,pitchDeg,yawDeg,yawFixDeg[, boardRollDeg,boardPitchDeg,boardYawDeg][, magRollDeg,magPitchDeg,magYawDeg]})
/// When board* are provided, 3D shows aircraft + FC (飞控) and applies align_board to FC.
/// When mag* are additionally provided, a magnetometer element model is also shown
/// and rotated by align_mag — and the aircraft itself stays level (装配关系预览，
/// 官方罗盘页就是这么做的：模型不跟随实时姿态)。
class Attitude3DView extends StatefulWidget {
  final String modelName;
  final double rollDeg;
  final double pitchDeg;
  final double yawDeg;
  final double yawFixDeg;

  /// 飞控对齐角（度）。若任意非 null 则进入罗盘双模型模式：飞机 + 飞控，右侧通道条可驱动此组角度。
  final double? boardRollDeg;
  final double? boardPitchDeg;
  final double? boardYawDeg;

  /// 磁力计对齐角（度，align_mag_*）。与 [boardRollDeg] 同时给出时，
  /// 罗盘模式会再叠加一个磁力计元素模型。
  final double? magRollDeg;
  final double? magPitchDeg;
  final double? magYawDeg;

  /// 磁力计元素模型名（对应 `assets/inav/models/model_<name>.glb`，
  /// 名字取自官方 `magnetometer.js` 的 `magModelNames`）。null 表示不加载。
  final String? magModelName;

  /// 是否允许拖拽旋转、滚轮缩放（设置页 false，罗盘页 true）
  final bool enableCameraControl;

  /// 当前页面是否可见。
  ///
  /// 页面切走后（`IndexedStack` 保活）3D 仍会收到新姿态并 `executeScript`
  /// 打到 WebView2 —— 这是一条跨进程异步调用，若此时窗口/页面正在销毁，
  /// 原生侧会命中已释放的宿主（`flutter_windows.dll` 访问冲突，闪退）。
  /// 不可见时不再推送，等于把「在途调用」的窗口压到最小。
  final bool active;

  final ValueChanged<String>? onError;

  const Attitude3DView({
    super.key,
    required this.modelName,
    required this.rollDeg,
    required this.pitchDeg,
    required this.yawDeg,
    required this.yawFixDeg,
    this.boardRollDeg,
    this.boardPitchDeg,
    this.boardYawDeg,
    this.magRollDeg,
    this.magPitchDeg,
    this.magYawDeg,
    this.magModelName,
    this.enableCameraControl = true,
    this.active = true,
    this.onError,
  });

  /// 把机型名放进 URL，WebView 因尺寸变化重载时页面首帧就加载正确模型，
  /// 不再依赖 JS 消息通道的时序（无 query 时 index.html 仍默认 fallback）。
  static Uri setup3dUrl(Uri base, String modelName) {
    final name = modelName.isEmpty ? 'fallback' : modelName;
    return base
        .resolve('assets/inav/setup_3d/index.html')
        .replace(queryParameters: <String, String>{'model': name});
  }

  @override
  State<Attitude3DView> createState() => _Attitude3DViewState();
}

class _Attitude3DViewState extends State<Attitude3DView> {
  wvf.WebViewController? _controller;
  wvw.WebviewController? _winController;
  StreamSubscription? _winMsgSub;
  Timer? _readyProbeTimer;
  Timer? _modelRetryTimer;
  int _modelRetryCount = 0;
  bool _ready = false;
  int _probeLogCount = 0;
  String? _error;
  String? _appliedModel;
  String? _appliedMagModel;

  /// 姿态推送背压。
  ///
  /// Windows 上 `executeScript` 是跨进程异步 IPC。按 20Hz 无条件 fire-and-forget
  /// 推送时，一旦 WebView 渲染变慢（高 DPI、模型面数大），脚本调用会排队堆积，
  /// 姿态越推越落后 —— 表现就是「卡顿 + 拖尾」，而不是丢帧。
  /// 这里保证同一时刻只有一次在途，期间只保留「最新值」，完成后再补推最新帧，
  /// 从而把「排队积压」变成「丢中间帧、永远跟手」。
  bool _attitudeInFlight = false;

  /// 在途期间只保留最新一帧 JS，避免 executeScript 排队。
  String? _pendingAttitudeJs;

  /// 参数加载期间主动降频/暂停 camera control，避免 WebView2 IPC 与 MAVFTP
  /// 解码/通知争用主线程。取值 0 表示不额外限制，否则为两次发送最小间隔。
  static const Duration _paramLoadAttitudeThrottle = Duration(milliseconds: 150);
  DateTime? _lastAttitudeSentAt;

  /// 已进入 `dispose()`：此后不再新建/调用任何原生 WebView 能力。
  ///
  /// 异步初始化（`_initWebView`）与 20Hz 姿态推送都可能在页面销毁后才回到
  /// Dart 侧；对已释放的 `WebviewController` 调 `executeScript` 会在原生侧
  /// 派发窗口消息，正是 flutter_windows.dll +0x391c6 的崩溃落点。
  bool _disposed = false;

  /// Windows 侧 3D 首帧导航的自动重试计数与目标地址。
  ///
  /// 实测 WebView2 158：初始化完立刻导航到本地 HTTP，首帧偶发
  /// `WebErrorStatus.ConnectionAborted`（同一个 URL 用 curl / Edge 打开都是
  /// 200，服务端日志能看到 200），同进程内再导航一次多半就成功。以前靠用户
  /// 手点「重试」，现在自动补一次，仍失败才报错。
  int _navRetries = 0;
  String? _navUrl;


  bool get _isWindows => !kIsWeb && Platform.isWindows;

  /// iOS 的 WKWebView 和 Windows 的 WebView2 都会把 `runJavaScript` 排成队列。
  /// 队列一深，3D 模型还在播一秒前的姿态，数字刷新看起来却仍然顺。
  /// INAV 配置器没有这条桥，所以又顺又跟手。这里只留最新一帧。
  bool get _coalesceAttitudeJs =>
      !kIsWeb && (Platform.isWindows || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  Future<void> _initWebView() async {
    try {
      if (_isWindows) {
        final ver = await wvw.WebviewController.getWebViewVersion();
        debugPrint('🧊 [3D-Win] WebView2 版本: $ver');
        if (ver == null) {
          throw StateError(
              'WebView2 Runtime 未安装或不可用（webview_windows.getWebViewVersion=null）');
        }

        final c = wvw.WebviewController();
        final sw = Stopwatch()..start();
        await c.initialize();
        debugPrint('🧊 [3D-Win] initialize 完成 ${sw.elapsedMilliseconds}ms');
        // 诊断：WebView2 的导航失败/加载状态/标题此前完全没接，
        // 页面 404 或 WebGL 初始化失败时界面只会永远停在「3D 加载中…」。
        c.onLoadError.listen((e) {
          debugPrint('❌ [3D-Win] 导航失败: $e');
          // 导航被中断（`WebErrorStatus.ConnectionAborted`，实测 WebView2 158
          // 在部分机器/宿主上跑本地 HTTP 会这样）以前只打日志：界面永久停在
          // 「3D 加载中…」，现场分不清是没网、没运行时还是被拦。这里直接把
          // 状态贴到浮层上，并保留「重试 / 切换到 2D」两个出口。
          if (_disposed) return;
          final s = e.toString();
          final isAborted = s.toLowerCase().contains('aborted');
          if (isAborted && _navRetries < 1 && _navUrl != null) {
            _navRetries++;
            debugPrint('♻️ [3D-Win] 首次导航被中断，自动重试 #$_navRetries');
            Timer(const Duration(milliseconds: 350), () async {
              if (_disposed || !mounted) return;
              try {
                await c.loadUrl(_navUrl!);
                debugPrint('♻️ [3D-Win] 重试导航已发起并返回');
                if (!_disposed && mounted) _scheduleReadyProbe();
              } catch (err) {
                debugPrint('❌ [3D-Win] 重试导航抛错: $err');
              }
            });
            return;
          }
          _setError(
            '${AppText.ui('3D 场景加载失败')}\n'
            '$s\n'
            '${isAborted ? AppText.tr('导航被中断：本地资源服务可达（curl/Edge 正常），多为 WebView2 宿主/运行时状态异常。可点「重试」，仍失败请完全退出 AGC 并重启后再试。', 'Navigation aborted: the local asset server is reachable (curl/Edge work). Usually a WebView2 host/runtime state issue. Try Retry; if it persists, fully quit AGC and reboot.') : ''}',
          );
        }, onError: (_) {});
        c.loadingState.listen((s) {
          debugPrint('🧊 [3D-Win] loading=$s');
        }, onError: (_) {});
        c.title.listen((t) {
          debugPrint('🧊 [3D-Win] title=$t');
        }, onError: (_) {});
        // 初始化是异步的：页面可能已经销毁。此控制器从未进过 widget 树
        // （没有 Webview element 持着它），直接释放是安全的。
        if (_disposed || !mounted) {
          try {
            c.dispose();
          } catch (_) {}
          return;
        }
        _winMsgSub = c.webMessage.listen((event) {
          if (event is Map) {
            _handleMessageObj(event.cast<String, dynamic>());
          } else if (event is String) {
            _handleMessage(event);
          }
        }, onError: (_) {});

        final base = await LocalAssetHttpServer.ensureStarted();
        final url =
            Attitude3DView.setup3dUrl(base, widget.modelName).toString();
        debugPrint('🧊 [3D-Win] loadUrl → $url');
        _navUrl = url;
        await c.loadUrl(url);
        debugPrint('🧊 [3D-Win] loadUrl 返回 ${sw.elapsedMilliseconds}ms');

        if (_disposed || !mounted) {
          await _winMsgSub?.cancel();
          _winMsgSub = null;
          try {
            c.dispose();
          } catch (_) {}
          return;
        }
        setState(() => _winController = c);
        _scheduleReadyProbe();
      } else {
        // Android/iOS: loadFlutterAsset 会导致 js/three.min.js、../models/*.glb 等
        // 相对路径 404，改用本地 HTTP 服务（与 Windows 一致）确保路径正确解析
        final base = await LocalAssetHttpServer.ensureStarted();
        final url =
            Attitude3DView.setup3dUrl(base, widget.modelName).toString();

        final controller = wvf.WebViewController()
          ..setJavaScriptMode(wvf.JavaScriptMode.unrestricted);
        applyWebViewBackgroundColor(controller, const Color(0x00000000));
        controller
          ..addJavaScriptChannel(
            'InavSetup3D',
            onMessageReceived: (msg) => _handleMessage(msg.message),
          )
          ..loadRequest(Uri.parse(url));

        if (_disposed || !mounted) return;
        setState(() => _controller = controller);
        _scheduleReadyProbe();
      }
    } catch (e) {
      _setError(_platformHintError(e.toString()));
    }
  }

  void _handleMessage(String message) {
    try {
      final obj = jsonDecode(message);
      if (obj is Map) {
        _handleMessageObj(obj.cast<String, dynamic>());
      }
    } catch (_) {
      // non-JSON, ignore
    }
  }

  void _handleMessageObj(Map<String, dynamic> obj) {
    final type = obj['type'];
    if (type == 'sceneReady') {
      _ready = true;
      _readyProbeTimer?.cancel();
      // 每次 sceneReady 都代表全新的 JS 上下文（WebView 重载也走这里）。
      // 必须清缓存强制重放，否则 _appliedModel 短路，页面停在 boot 的 fallback。
      _appliedModel = null;
      _applyAll();
      if (mounted) setState(() {});
      return;
    }
    if (type == 'modelLoaded') {
      final loaded = (obj['modelName'] ?? '').toString();
      final wanted = widget.modelName.isEmpty ? 'fallback' : widget.modelName;
      if (loaded == wanted) {
        _modelRetryCount = 0;
      } else if (loaded == 'fallback' &&
          wanted != 'fallback' &&
          _modelRetryCount < 2) {
        // 目标模型加载失败被 JS 自动回落，延迟重试，避免偶发重载后永久显示 BACK 卡片。
        _modelRetryCount++;
        _modelRetryTimer?.cancel();
        _modelRetryTimer = Timer(const Duration(milliseconds: 900), () {
          if (!mounted || !_ready) return;
          _appliedModel = null;
          _applyModel();
        });
      }
      return;
    }
    if (type == 'error') {
      final m = (obj['message'] ?? '3D error').toString();
      final d = (obj['detail'] ?? '').toString();
      _setError(d.isEmpty ? m : '$m\n$d');
      return;
    }
  }

  String _platformHintError(String raw) {
    if (!kIsWeb && Platform.isWindows) {
      return '${AppText.ui('Windows WebView 初始化失败（需要 WebView2 Runtime + Windows WebView2 宿主）。\n')}${raw}';
    }
    return raw;
  }

  void _setError(String e) {
    _error = e;
    widget.onError?.call(e);
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant Attitude3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready) return;
    if (!oldWidget.active && widget.active) {
      // 刚切回可见：补一次模型与姿态。
      _applyModel();
      _applyMagModel();
      _applyAttitude();
    }
    if (oldWidget.modelName != widget.modelName) {
      _applyModel();
    }
    if (oldWidget.magModelName != widget.magModelName) {
      _applyMagModel();
      _applyAttitude();
    }
    if (oldWidget.rollDeg != widget.rollDeg ||
        oldWidget.pitchDeg != widget.pitchDeg ||
        oldWidget.yawDeg != widget.yawDeg ||
        oldWidget.yawFixDeg != widget.yawFixDeg ||
        oldWidget.boardRollDeg != widget.boardRollDeg ||
        oldWidget.boardPitchDeg != widget.boardPitchDeg ||
        oldWidget.boardYawDeg != widget.boardYawDeg ||
        oldWidget.magRollDeg != widget.magRollDeg ||
        oldWidget.magPitchDeg != widget.magPitchDeg ||
        oldWidget.magYawDeg != widget.magYawDeg) {
      _applyAttitude();
    }
    if (oldWidget.enableCameraControl != widget.enableCameraControl) {
      _applyCameraControl();
    }
  }

  void _applyAll() {
    _applyModel();
    _applyMagModel();
    _applyAttitude();
    _applyCameraControl();
  }

  void _applyCameraControl() {
    if (!widget.active) return;
    final enabled = widget.enableCameraControl;
    _runJs(
        'window.inavSetup3d && window.inavSetup3d.setCameraControl(${enabled ? "true" : "false"});');
  }

  void _applyModel() {
    if (!widget.active) return;
    final name = widget.modelName.isEmpty ? 'fallback' : widget.modelName;
    if (_appliedModel == name) return;
    _appliedModel = name;

    _runJs(
        'window.inavSetup3d && window.inavSetup3d.setModel(${jsonEncode(name)});');
  }

  void _applyMagModel() {
    if (!widget.active) return;
    final name = widget.magModelName;
    if (name == null || name.isEmpty) return;
    if (_appliedMagModel == name) return;
    _appliedMagModel = name;

    _runJs(
        'window.inavSetup3d && window.inavSetup3d.setMagModel(${jsonEncode(name)});');
  }

  void _runJs(String js) {
    if (_disposed) return;
    if (_isWindows) {
      final c = _winController;
      if (c == null) return;
      c.executeScript(js);
      return;
    }
    final c = _controller;
    if (c == null) return;
    c.runJavaScript(js);
  }

  void _applyAttitude() {
    // 不可见时不推送（见 [active] 注释）；切回可见时 didUpdateWidget 会补一帧。
    if (!widget.active) return;
    _scheduleAttitudeEncode();
  }

  Map<String, dynamic> _attitudePayload() {
    final payload = <String, dynamic>{
      'rollDeg': widget.rollDeg,
      'pitchDeg': widget.pitchDeg,
      'yawDeg': widget.yawDeg,
      'yawFixDeg': widget.yawFixDeg,
    };
    if (widget.boardRollDeg != null) {
      payload['boardRollDeg'] = widget.boardRollDeg;
    }
    if (widget.boardPitchDeg != null) {
      payload['boardPitchDeg'] = widget.boardPitchDeg;
    }
    if (widget.boardYawDeg != null) {
      payload['boardYawDeg'] = widget.boardYawDeg;
    }
    if (widget.magRollDeg != null) payload['magRollDeg'] = widget.magRollDeg;
    if (widget.magPitchDeg != null) payload['magPitchDeg'] = widget.magPitchDeg;
    if (widget.magYawDeg != null) payload['magYawDeg'] = widget.magYawDeg;
    return payload;
  }

  bool get _shouldThrottleAttitudeForParamLoad {
    if (_disposed || !mounted) return false;
    try {
      final telemetry = context.read<TelemetryProvider>();
      if (!telemetry.isLoadingParameters) return false;
      final last = _lastAttitudeSentAt;
      if (last == null) return false;
      return DateTime.now().difference(last) < _paramLoadAttitudeThrottle;
    } catch (_) {
      return false;
    }
  }

  /// 姿态 JSON 编码 + 发送（同步编码）。
  ///
  /// payload 只有 4~10 个 double，`jsonEncode` 耗时约 2µs；此前用
  /// `compute(jsonEncode, payload)` 丢到 Isolate，单次创建/销毁要 1~3ms
  /// 外加一条 OS 线程。50Hz 姿态下等于每秒生灭 50 个 Isolate —— 弱机上
  /// 线程数剧烈波动、单核被吃掉 15~30%，属负优化。
  /// 这里改回同步编码，背压仍由 [_attitudeInFlight] / [_pendingAttitudeJs] 负责。
  void _scheduleAttitudeEncode() {
    if (!_ready || _disposed) return;
    final String encoded;
    try {
      encoded = jsonEncode(_attitudePayload());
    } catch (_) {
      return;
    }
    final js =
        'window.inavSetup3d && window.inavSetup3d.setAttitude($encoded);';
    if (!_coalesceAttitudeJs) {
      // Android 的 runJavaScript 很快，连续发不会积压，直接 fire-and-forget。
      _execJsAsync(js);
      return;
    }
    if (_attitudeInFlight) {
      _pendingAttitudeJs = js;
    } else {
      _sendAttitudeJs(js);
    }
  }

  void _sendAttitudeJs(String js) {
    if (_disposed || !mounted) return;
    if (_shouldThrottleAttitudeForParamLoad) {
      // 参数加载中：把 50Hz 的父级采样再过滤掉，避免 IPC 轰炸主线程。
      _pendingAttitudeJs = js;
      return;
    }
    final fut = _execJsAsync(js);
    if (fut == null) return;
    if (LatencyProbe.enabled) {
      final started = DateTime.now();
      fut.whenComplete(() {
        LatencyProbe.onJs(DateTime.now().difference(started).inMilliseconds);
      });
    }
    _attitudeInFlight = true;
    _lastAttitudeSentAt = DateTime.now();
    final timeoutMs = _isWindows ? 60 : 30;
    fut.timeout(Duration(milliseconds: timeoutMs), onTimeout: () {}).whenComplete(() {
      _attitudeInFlight = false;
      final pending = _pendingAttitudeJs;
      _pendingAttitudeJs = null;
      if (pending != null) {
        _sendAttitudeJs(pending);
      }
    });
  }

  /// 返回 null 表示当前没有可用的 WebView 控制器。
  Future<void>? _execJsAsync(String js) {
    if (_disposed) return null;
    if (_isWindows) {
      final c = _winController;
      if (c == null) return null;
      return c.executeScript(js).then<void>((_) {}).catchError((_) {});
    }
    final c = _controller;
    if (c == null) return null;
    return c.runJavaScript(js).catchError((_) {});
  }

  void _scheduleReadyProbe() {
    _readyProbeTimer?.cancel();
    // If the JS channel is blocked on some devices/runtimes, we still want to
    // become "ready" once `window.inavSetup3d` exists so we can start applying
    // model + attitude and avoid an infinite "3D loading…" state.
    var attempts = 0;
    _readyProbeTimer =
        Timer.periodic(const Duration(milliseconds: 250), (t) async {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_ready) {
        t.cancel();
        return;
      }
      attempts++;
      final ok = await _probeJsReady();
      if (ok) {
        _ready = true;
        t.cancel();
        _appliedModel = null;
        _applyAll();
        if (mounted) setState(() {});
        return;
      }
      // 诊断：探针失败时此前完全静默，页面没加载出来也无从判断。
      if (attempts <= 4 || attempts % 10 == 0) {
        debugPrint('🧊 [3D] 就绪探针第 $attempts 次仍为 false'
            '（win=${_winController != null}, mobile=${_controller != null}）');
      }
      if (attempts >= 40) {
        // ~10 seconds
        debugPrint('❌ [3D] 探针 10s 超时，放弃（页面始终没有 window.inavSetup3d）');
        t.cancel();
        unawaited(_diagnoseNeverReady());
      }
    });
  }

  /// 探针 10s 未能就绪时的自检。
  ///
  /// 此前这里只是静默停表，界面留在「3D 加载中…」且没有任何原因 —— 现场无法
  /// 区分「页面 404 / WebGL 不可用 / JS 提前抛异常 / 通道被拦」。这里把
  /// WebView 内的真实状态取回来贴到错误浮层上，宁可给一串技术细节，
  /// 也不给一个永远转圈的假象。
  Future<void> _diagnoseNeverReady() async {
    if (_disposed || _error != null) return;
    const probe = '[location.href,'
        '"ready="+document.readyState,'
        '"three="+(typeof window.THREE),'
        '"setup="+(typeof window.inavSetup3d),'
        '"webgl="+(function(){try{var c=document.createElement("canvas");'
        'return !!(c.getContext("webgl2")||c.getContext("webgl"));}'
        'catch(e){return "err:"+e;}})(),'
        '"overlay="+String(((document.getElementById("overlay")||{}).textContent)||"").slice(0,300)'
        '].join(" | ")';
    String detail = '';
    try {
      if (_isWindows) {
        final c = _winController;
        if (c == null) {
          detail = 'WebView2 控制器为空（initialize 未完成）';
        } else {
          detail = (await c.executeScript(probe)).toString();
        }
      } else {
        final c = _controller;
        if (c == null) {
          detail = 'WebViewController 为空';
        } else {
          detail = (await c.runJavaScriptReturningResult(probe)).toString();
        }
      }
    } catch (e) {
      detail = '自检脚本执行失败: $e';
    }
    debugPrint('❌ [3D] 未就绪自检: $detail');
    _setError('${AppText.ui('3D 场景 10 秒未能就绪')}\n$detail');
  }

  Future<bool> _probeJsReady() async {
    if (_disposed) return false;
    const js = 'typeof window.inavSetup3d !== "undefined"';
    final log = _probeLogCount < 4;
    try {
      if (_isWindows) {
        final c = _winController;
        if (c == null) return false;
        final r = await c.executeScript(js);
        if (log) {
          _probeLogCount++;
          debugPrint('🧊 [3D-Win] 探针原始返回: ${r.runtimeType} / $r');
        }
        final s = (r ?? '').toString().toLowerCase();
        return s.contains('true');
      } else {
        final c = _controller;
        if (c == null) return false;
        final r = await c.runJavaScriptReturningResult(js);
        if (r is bool) return r;
        final s = r.toString().toLowerCase();
        return s.contains('true');
      }
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _ErrorOverlay(text: _error!);
    }

    if (_isWindows) {
      final c = _winController;
      if (c == null) {
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          wvw.Webview(c),
          if (!_ready)
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _HintPill(
                    text: _setup3dText(context, zh: AppText.tr('3D 加载中…', 'Loading 3D…'), en: '3D loading…')),
              ),
            ),
        ],
      );
    }

    final controller = _controller;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        wvf.WebViewWidget(controller: controller),
        if (!_ready)
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _HintPill(
                  text: _setup3dText(context, zh: AppText.tr('3D 加载中…', 'Loading 3D…'), en: '3D loading…')),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _readyProbeTimer?.cancel();
    _readyProbeTimer = null;
    _modelRetryTimer?.cancel();
    _modelRetryTimer = null;
    _winMsgSub?.cancel();
    _winMsgSub = null;
    // 不同步销毁：此刻 `wvw.Webview` element 还没 unmount，原生宿主 HWND 仍在
    // 接收窗口消息，同步 dispose 会让引擎按已释放的宿主句柄派发而崩溃
    // （flutter_windows.dll +0x391c6，0xc0000005）。延后两帧释放，见工具函数。
    final win = _winController;
    _winController = null;
    disposeWinWebviewDeferred(win);
    _controller = null;
    super.dispose();
  }
}

class _HintPill extends StatelessWidget {
  final String text;
  const _HintPill({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child:
          Text(text, style: const TextStyle(color: Colors.white, fontSize: AgcType.bodySmall)),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  final String text;
  const _ErrorOverlay({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.05),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_setup3dText(context, zh: AppText.tr('3D 不可用', '3D unavailable'), en: '3D unavailable'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              child: Text(text,
                  style: const TextStyle(fontSize: AgcType.bodySmall, color: Colors.black87)),
            ),
          ),
        ],
      ),
    );
  }
}
