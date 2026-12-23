import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'services/ap_enum_catalog_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'config/app_theme.dart';
import 'config/app_config.dart';
import 'config/app_performance_hints.dart';
import 'providers/theme_provider.dart';
import 'providers/language_provider.dart';
import 'providers/app_provider.dart';
import 'providers/telemetry_provider.dart';
import 'providers/dtu_tracking_provider.dart';
import 'providers/mission_editor_controller.dart';
import 'providers/ai_feature_provider.dart';
import 'providers/ai_context_registry_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/forum_provider.dart';
import 'providers/broadcast_ticker_provider.dart';
import 'services/automation/agc_automation_telemetry.dart';
import 'services/api_service.dart';
import 'services/crash_log_service.dart';
import 'routes/app_router.dart';
import 'package:go_router/go_router.dart';
import 'services/rid_nearby_scan_controller.dart';
import 'widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import 'providers/telemetry_speed_unit_provider.dart';
import 'widgets/virtual_joystick_overlay_manager.dart';
import 'widgets/elrs_transmitter_control_overlay_manager.dart';
import 'screens/physical_joystick_settings_screen.dart';
import 'widgets/navigator_modal_barrier_observer.dart';
import 'providers/crsf_usb_provider.dart';
import 'features/uom/uom_report_controller.dart';
import 'widgets/windows_exit_confirm_locale_sync.dart';
import 'widgets/connection_exit_release.dart';
import 'utils/statustext_dialog_helper.dart';
import 'utils/keyboard_state_recovery.dart';
import 'utils/agc_startup_scheduler.dart';
import 'utils/agc_shared_preferences_guard.dart';
import 'providers/connection_status_provider.dart';
import 'utils/release_log_policy.dart';
import 'utils/agc_system_ui.dart';
import 'agc_rtk_entry_stub.dart' if (dart.library.io) 'agc_rtk_entry_io.dart'
    as agc_rtk;
import 'utils/app_text.dart';

/// Windows/macOS 等桌面端 HardwareKeyboard 键状态同步已知问题。
bool _isKnownWindowsKeyboardAssertion(Object error) =>
    isKnownDesktopKeyboardAssertion(error);

void _onDesktopKeyboardAssertionSuppressed() {
  if (kDebugMode) {
    debugPrint('⚠️ [键盘] 桌面端键状态同步异常，已忽略并尝试恢复');
  }
  recoverHardwareKeyboardStateIfPossible();
}

/// DevTools / 调试通道偶发空 JSON，可安全忽略。
bool _isBenignEmptyJsonPlatformMessage(Object error) {
  final text = error.toString();
  return text.contains('Unable to parse JSON message') &&
      text.contains('document is empty');
}

class _AgcMemoryPressureObserver with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() {
    AppPerformanceHints.trimCachesOnMemoryPressure();
  }
}

final _agcMemoryPressureObserver = _AgcMemoryPressureObserver();

/// 共享启动逻辑：默认 [main] 与 [package:agc_flutter/main_windows.dart] 均调用此函数。
/// Windows 下 RTK：见 [agcRegisterRtkBindingIfNeeded]（默认 [main] 也会注册）；
/// 仍可使用 [package:agc_flutter/main_windows.dart] 作为显式入口。

/// [runApp] 之后异步执行：存储、方向、登录恢复等，避免白屏等待。
Future<void> _agcDeferredStartup(AuthProvider authProvider) =>
    AgcStartupScheduler.runDeferred(authProvider);

Future<void> agcSharedApplicationEntry() async {
  // 捕获所有未处理的异常（仅在 debug 模式下详细打印）
  FlutterError.onError = (FlutterErrorDetails details) {
    // Apply切后台或地图拖动/缩放时，未完成的地图瓦片请求会被取消，属预期情况，不刷屏
    final e = details.exception;
    final msg = e is http.ClientException ? e.message : e.toString();
    if (e is http.ClientException &&
        (msg.contains('Client is already closed') ||
            msg.contains('Connection closed before full header was received') ||
            msg.contains('Connection attempt cancelled'))) {
      if (kDebugMode && details.context != null) {
        debugPrint('⚠️ [地图瓦片] 请求已取消（${e.message}）');
      }
      return;
    }
    // Windows 平台已知问题：Alt 等修饰键在启动/切换窗口时可能产生异常 KeyDown，导致键盘断言失败，不影响运行
    if (_isKnownWindowsKeyboardAssertion(e)) {
      _onDesktopKeyboardAssertionSuppressed();
      return;
    }
    if (_isBenignEmptyJsonPlatformMessage(e)) {
      if (kDebugMode) {
        debugPrint('⚠️ [平台通道] 空 JSON 消息（调试通道），已忽略');
      }
      return;
    }
    // Flutter 框架已知问题：FrameTiming 回调时 debugFrameWasSentToEngine 断言失败，导致状态栏/姿态球等不渲染，忽略以恢复正常显示
    if (e is AssertionError &&
        e.message != null &&
        (e.message as String).contains('debugFrameWasSentToEngine')) {
      if (kDebugMode) {
        debugPrint('⚠️ [框架] FrameTiming 断言已知问题，已忽略以恢复 UI 渲染');
      }
      return;
    }
    // 布局溢出只记一句话没有定位价值（crash.log 里全是「overflowed by N pixels」）。
    // 把 FlutterErrorDetails 自带的 context 与 informationCollector（creator 链）
    // 一并落盘，事后能直接看到是哪一行 Row/Column。
    if (details.library == 'rendering library' &&
        '${details.exception}'.contains('overflowed')) {
      final buf = StringBuffer();
      final ctx = details.context;
      if (ctx != null) buf.writeln('context: ${ctx.toDescription()}');
      final info = details.informationCollector;
      if (info != null) {
        for (final node in info()) {
          buf.writeln(node.toStringDeep());
        }
      }
      CrashLogService.instance
          .recordEvent('overflow_detail', buf.toString().trimRight());
    }
    // 落盘记录（Release 下亦记录），便于事后取证：无第三方崩溃 SDK 时也能采集线上异常。
    CrashLogService.instance.recordError(
      details.exception,
      details.stack,
      type: 'flutter:${details.library ?? ''}',
    );
    if (kDebugMode) {
      debugPrint('❌ [Flutter错误] ${details.exception}');
      debugPrint('   库: ${details.library}');
      debugPrint('   上下文: ${details.context}');
      if (details.stack != null) {
        debugPrint('   堆栈: ${details.stack}');
      }
      // details.toString() 里带 "The relevant error-causing widget was" 和
      // 构建链，溢出这类布局错误没它就只剩一句"overflowed by N pixels"。
      debugPrint('   完整信息: $details');
      FlutterError.presentError(details);
    }
    // 不重新抛出，避免Apply退出
  };

  // 捕获异步错误
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    final msg =
        error is http.ClientException ? error.message : error.toString();
    if (error is http.ClientException &&
        (msg.contains('Client is already closed') ||
            msg.contains('Connection closed before full header was received') ||
            msg.contains('Connection attempt cancelled'))) {
      if (kDebugMode) debugPrint('⚠️ [地图瓦片] 请求已取消（${error.message}）');
      return true;
    }
    // Windows 平台 HardwareKeyboard / RawKeyboard 键状态同步已知问题
    if (_isKnownWindowsKeyboardAssertion(error)) {
      _onDesktopKeyboardAssertionSuppressed();
      return true;
    }
    if (_isBenignEmptyJsonPlatformMessage(error)) {
      if (kDebugMode) debugPrint('⚠️ [平台通道] 空 JSON 消息（调试通道），已忽略');
      return true;
    }
    // Flutter 框架 FrameTiming 断言（debugFrameWasSentToEngine），忽略以恢复 UI
    if (error is AssertionError &&
        error.message != null &&
        (error.message as String).contains('debugFrameWasSentToEngine')) {
      if (kDebugMode) debugPrint('⚠️ [框架] FrameTiming 断言已知问题，已忽略');
      return true;
    }
    // 落盘记录（Release 下亦记录），便于事后取证线上闪退/异步异常。
    CrashLogService.instance.recordError(error, stack, type: 'platform');
    if (kDebugMode) {
      debugPrint('❌ [平台错误] $error');
      debugPrint('   堆栈: $stack');
    }
    return true; // 返回true表示错误已处理，不会导致Apply退出
  };

  WidgetsFlutterBinding.ensureInitialized();
  // 2026-11-28：异常关机可能把 SharedPreferences 文件写成非法 JSON，
  // 导致首页教程区直接抛 FormatException。先自检并隔离坏文件。
  await ensureSharedPreferencesUsable();
  // 参数枚举目录（机型/版本感知）在首帧前加载完，避免参数页先按旧表渲染。
  await ApEnumCatalogService.instance.ensureLoaded();
  WidgetsBinding.instance.addObserver(_agcMemoryPressureObserver);
  AppPerformanceHints.applyImageCacheLimits();
  // 崩溃日志异步初始化，不阻塞首帧（path_provider 在部分 ROM 上较慢）。
  unawaited(
    CrashLogService.instance
        .init()
        .timeout(const Duration(seconds: 3))
        .then((_) => CrashLogService.instance.recordAndroidDeviceProfile())
        .catchError((_) {}),
  );
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      recoverHardwareKeyboardStateIfPossible();
    });
  }

  try {
    unawaited(
      AgcSystemUi.applyImmersiveFullscreen().catchError((e) {
        debugPrint('设置全屏模式失败: $e');
      }),
    );

    try {
      ApiService().init();
    } catch (e) {
      debugPrint('初始化API服务失败: $e');
    }

    final authProvider = AuthProvider();
    runApp(MyApp(authProvider: authProvider));
    unawaited(_agcDeferredStartup(authProvider));
  } catch (e) {
    // 打印错误信息以便调试（使用 debugPrint）
    // debugPrint('❌ Apply初始化失败: $e');
    // debugPrint('堆栈跟踪: $stackTrace');

    // 即使初始化失败也运行Apply，但显示错误界面
    runApp(MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Scaffold(
            backgroundColor: scheme.surface,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.red,
                      size: 64,
                    ),
                    const SizedBox(height: 24),
                    Builder(
                      builder: (context) {
                        final scheme = Theme.of(context).colorScheme;
                        // 注意：这里可能无法获取本地化，因为Apply初始化失败
                        // 使用默认文本或尝试获取本地化
                        try {
                          final localizations = AppLocalizations.of(context);
                          if (localizations != null) {
                            return Column(
                              children: [
                                Text(
                                  localizations.appInitializationFailed,
                                  style: TextStyle(
                                    color: scheme.onSurface,
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  '${localizations.errorMessage}: $e',
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 14,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 24),
                                ElevatedButton(
                                  onPressed: () {
                                    agcSharedApplicationEntry();
                                  },
                                  child: Text(localizations.retry),
                                ),
                              ],
                            );
                          }
                        } catch (_) {
                          // 如果无法获取本地化，使用默认文本
                        }
                        return Column(
                          children: [
                            Text(
                              'App initialization failed', // i18n:ignore fallback when localization is unavailable
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Error message: $e', // i18n:ignore fallback when localization is unavailable
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 14,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: () {
                                agcSharedApplicationEntry();
                              },
                              child: const Text('Retry'), // i18n:ignore fallback when localization is unavailable
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ));
  }
}

void main() async {
  agc_rtk.agcRegisterRtkBindingIfNeeded();
  await runWithReleaseLogPolicy(agcSharedApplicationEntry);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.authProvider});
  final AuthProvider? authProvider;

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// 与 [MaterialApp.navigatorObservers] 共用，使顶层 RC overlay 在对话框打开时让出命中测试。
  static final NavigatorModalBarrierObserver navigatorModalBarrierObserver =
      NavigatorModalBarrierObserver();

  static final GoRouter appRouter = AppRouter.createRouter(
    navigatorKey: navigatorKey,
    observers: [navigatorModalBarrierObserver],
  );

  @override
  Widget build(BuildContext context) {
    StatustextDialogHelper.setNavigatorKey(navigatorKey);
    try {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) {
            try {
              return ThemeProvider();
            } catch (e) {
              // debugPrint('ThemeProvider创建失败: $e');
              return ThemeProvider(); // 重试一次
            }
          }),
          ChangeNotifierProvider(create: (_) {
            try {
              return LanguageProvider();
            } catch (e) {
              // debugPrint('LanguageProvider创建失败: $e');
              return LanguageProvider();
            }
          }),
          ChangeNotifierProvider(create: (_) {
            try {
              return AppProvider();
            } catch (e) {
              // debugPrint('AppProvider创建失败: $e');
              return AppProvider();
            }
          }),
          ChangeNotifierProvider(
            create: (_) {
              try {
                return TelemetryProvider();
              } catch (e) {
                return TelemetryProvider();
              }
            },
            lazy: true,
          ),
          ChangeNotifierProvider(create: (_) => ConnectionStatusProvider()),
          ChangeNotifierProvider(create: (_) => CrsfUsbProvider()),
          ChangeNotifierProvider(
            create: (_) => RidNearbyScanController(),
            lazy: true,
          ),
          ChangeNotifierProvider(
            create: (_) => UomReportController(),
            lazy: true,
          ),
          ChangeNotifierProvider(create: (_) => MissionEditorController()),
          if (authProvider != null)
            ChangeNotifierProvider<AuthProvider>.value(value: authProvider!)
          else
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProxyProvider<AuthProvider, AIFeatureProvider>(
            create: (_) {
              try {
                return AIFeatureProvider();
              } catch (_) {
                return AIFeatureProvider();
              }
            },
            update: (_, auth, ai) {
              final provider = ai ?? AIFeatureProvider();
              provider.bindAuth(auth);
              return provider;
            },
          ),
          ChangeNotifierProvider(
            create: (_) {
              try {
                return AiContextRegistryProvider();
              } catch (e) {
                return AiContextRegistryProvider();
              }
            },
            lazy: true,
          ),
          ChangeNotifierProvider(
            create: (_) => DtuTrackingProvider(),
            lazy: true,
          ),
          ChangeNotifierProvider(
            create: (_) => ForumProvider(),
            lazy: true,
          ),
          ChangeNotifierProvider(
            create: (_) => BroadcastTickerProvider(),
          ),
          ChangeNotifierProvider(
            create: (_) => TelemetryHudTopBarConfig(),
          ),
          ChangeNotifierProvider(
            create: (_) => TelemetrySpeedUnitProvider()..load(),
          ),
        ],
        child: Consumer2<ThemeProvider, LanguageProvider>(
          builder: (context, themeProvider, languageProvider, child) {
            try {
              // 让拿不到 BuildContext 的代码（服务层/规则表）也能取到当前语言
              AppText.syncLocale(languageProvider.locale);
              return MaterialApp.router(
                routerConfig: MyApp.appRouter,
                title: AppConfig.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme(
                  glassStrength: themeProvider.glassStrength,
                  lowPerformanceMode: themeProvider.lowPerformanceMode,
                ),
                darkTheme: AppTheme.darkTheme(
                  glassStrength: themeProvider.glassStrength,
                  lowPerformanceMode: themeProvider.lowPerformanceMode,
                ),
                themeMode: themeProvider.themeMode,
                locale: languageProvider.locale,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: LanguageProvider.supportedLocales,
                // 确保 MaterialApp 不会添加额外的安全区；虚拟摇杆管理器放在此处避免进入地面站 Stack 导致黑屏
                // viewInsets 不在此处置零，以便登录页点击密码框时键盘参与布局，避免黑屏；地面站内再单独置零
                builder: (context, child) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    try {
                      final telemetry = context.read<TelemetryProvider>();
                      AgcAutomationTelemetry.register(telemetry);
                    } catch (_) {}
                  });
                  return AgcImmersiveHost(
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        padding: EdgeInsets.zero,
                        viewPadding: EdgeInsets.zero,
                      ),
                      child: PhysicalJoystickBootstrap(
                        child: Stack(
                          fit: StackFit.expand,
                          textDirection: TextDirection.ltr,
                          children: [
                            // 背景光斑已下沉到「每条路由」自己身上
                            // （见 AgcBackdropPageTransitionsBuilder）：
                            // 页面仍透明、光斑仍只有一层，但路由之间不再互相透视。
                            // 这里再铺一层就会叠出双倍亮度，所以删掉。
                            ConnectionExitRelease(
                              child: WindowsExitConfirmLocaleSync(
                                child: child!,
                              ),
                            ),
                            Positioned.fill(
                              child: VirtualJoystickOverlayManager(
                                navigatorKey: MyApp.navigatorKey,
                                modalBarrierDepth: MyApp
                                    .navigatorModalBarrierObserver.modalDepth,
                              ),
                            ),
                            Positioned.fill(
                              child: ElrsTransmitterControlOverlayManager(
                                navigatorKey: MyApp.navigatorKey,
                                modalBarrierDepth: MyApp
                                    .navigatorModalBarrierObserver.modalDepth,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            } catch (e) {
              // debugPrint('MaterialApp构建失败: $e');
              // debugPrint('堆栈: $stackTrace');
              // 返回一个简单的错误界面
              return MaterialApp(
                title: AppConfig.appName,
                home: Scaffold(
                  body: Center(
                    child: Text('UI build failed: $e'), // i18n:ignore fallback before localization is stable
                  ),
                ),
              );
            }
          },
        ),
      );
    } catch (e) {
      // debugPrint('MyApp构建失败: $e');
      // debugPrint('堆栈: $stackTrace');
      // 返回一个最基本的Apply
      return MaterialApp(
        title: AppConfig.appName,
        home: Scaffold(
          body: Center(
            child: Text('App startup failed: $e'), // i18n:ignore fallback before localization init
          ),
        ),
      );
    }
  }
}

// _AuthGate 已由 go_router + AgcAdaptiveRootScreen 替代。
