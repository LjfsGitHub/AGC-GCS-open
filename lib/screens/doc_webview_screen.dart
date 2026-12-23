import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../services/doc_html_translator.dart';
import '../services/doc_locale_resolver.dart';
import '../widgets/agc/agc.dart';
import '../theme/agc_tokens.dart';
import '../utils/webview_macos_compat.dart';

/// 通用文档 WebView 页：飞蛋文档中心、接线图、教程章节等共用。
class DocWebViewScreen extends StatefulWidget {
  const DocWebViewScreen({
    super.key,
    required this.url,
    this.title,
    this.showAppBar = false,
  });

  final String url;
  final String? title;
  final bool showAppBar;

  @override
  State<DocWebViewScreen> createState() => _DocWebViewScreenState();
}

class _DocWebViewScreenState extends State<DocWebViewScreen> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _hasError = false;
  String? _errorMessage;
  int _initRetryCount = 0;
  Timer? _initRetryTimer;
  int _loadingProgress = 0;
  bool _isTranslating = false;
  bool _translationFailed = false;
  bool _webViewInitFailed = false;
  late String _currentUrl;
  bool _controllerReady = false;
  int _webViewGeneration = 0;
  Timer? _viewportScaleTimer;
  Timer? _closeAfterLaunchTimer;

  final DocLocaleResolver _resolver = DocLocaleResolver.instance;
  final DocHtmlTranslator _translator = DocHtmlTranslator.instance;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    if (Platform.isAndroid) {
      _initWebView();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initWebView();
      });
    }
  }

  void _injectViewportScale() {
    if (!mounted || !_controllerReady || _controller == null) return;
    _controller?.runJavaScript('''
      (function() {
        var meta = document.querySelector('meta[name=viewport]');
        var c = 'width=device-width, initial-scale=0.5, minimum-scale=0.3, maximum-scale=3, user-scalable=yes';
        if (meta) {
          meta.setAttribute('content', c);
        } else {
          var m = document.createElement('meta');
          m.name = 'viewport';
          m.content = c;
          if (document.head) {
            document.head.appendChild(m);
          }
        }
        if (window.dispatchEvent) {
          window.dispatchEvent(new Event('resize'));
        }
      })();
    ''');
  }

  Future<void> _initWebView() async {
    final generation = ++_webViewGeneration;
    try {
      if (Platform.isWindows) {
        if (WebViewPlatform.instance == null) {
          if (_initRetryCount < 5) {
            _initRetryCount++;
            final delayMs =
                (1000 + (_initRetryCount - 1) * 500).clamp(1000, 3000);
            _initRetryTimer?.cancel();
            _initRetryTimer = Timer(Duration(milliseconds: delayMs), () {
              if (mounted) _initWebView();
            });
            return;
          }
          if (mounted) {
            setState(() {
              _webViewInitFailed = true;
              _hasError = true;
              _isLoading = false;
              _errorMessage = AppLocalizations.of(context)?.webviewInitFailed ??
                  'WebView initialization failed';
            });
          }
          return;
        }
      }

      if (!mounted || generation != _webViewGeneration) return;

      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted);
      applyWebViewBackgroundColor(controller, const Color(0xFF1A1A1A));
      controller
        ..enableZoom(true)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              _viewportScaleTimer?.cancel();
              _viewportScaleTimer =
                  Timer(const Duration(milliseconds: 100), () {
                _injectViewportScale();
              });
              if (mounted) {
                setState(() {
                  _isLoading = true;
                  _loadingProgress = 0;
                  _hasError = false;
                  _errorMessage = null;
                });
              }
            },
            onProgress: (int progress) {
              if (mounted) {
                setState(() => _loadingProgress = progress);
              }
            },
            onPageFinished: (_) {
              _injectViewportScale();
              _viewportScaleTimer?.cancel();
              _viewportScaleTimer =
                  Timer(const Duration(milliseconds: 300), () {
                _injectViewportScale();
              });
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _loadingProgress = 100;
                });
              }
            },
            onWebResourceError: (WebResourceError error) {
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _hasError = true;
                  _errorMessage = error.description;
                });
              }
            },
            onNavigationRequest: (NavigationRequest request) {
              final target = _resolver.normalizeUrl(request.url);
              final current = _resolver.normalizeUrl(_currentUrl);
              if (_resolver.isDocSiteUrl(request.url) && target != current) {
                _navigateToDocUrl(request.url);
                return NavigationDecision.prevent;
              }
              // 站外链接一律交给系统浏览器。App 内只承载文档站，
              // 否则等于内置了一个可加载任意页面的浏览器（Guideline 2.5.6 / 4.2）。
              if (!_resolver.isDocSiteUrl(request.url)) {
                unawaited(_openInSystemBrowser(request.url));
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        );

      if (!mounted || generation != _webViewGeneration) return;
      _controller = controller;
      _controllerReady = true;
      await _loadCurrentUrl();
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _navigateToDocUrl(String url) async {
    _currentUrl = url;
    await _loadCurrentUrl();
  }

  Future<void> _loadCurrentUrl() async {
    if (!_controllerReady || _controller == null || !mounted) return;

    final locale = Localizations.localeOf(context);
    final plan = await _resolver.resolve(locale, _currentUrl);
    if (!_controllerReady || _controller == null || !mounted) return;

    setState(() {
      _translationFailed = false;
      _isTranslating = plan.mode == DocLoadMode.machineTranslate;
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });

    switch (plan.mode) {
      case DocLoadMode.direct:
      case DocLoadMode.officialLocale:
        await _controller!.loadRequest(Uri.parse(plan.loadUrl));
      case DocLoadMode.machineTranslate:
        final result = await _translator.translate(locale, plan.sourceUrl);
        if (!mounted || _controller == null) return;

        if (result.translationFailed || result.html.isEmpty) {
          setState(() {
            _isTranslating = false;
            _translationFailed = true;
          });
          await _controller!.loadRequest(Uri.parse(plan.sourceUrl));
        } else {
          setState(() => _isTranslating = false);
          await _controller!.loadHtmlString(
            result.html,
            baseUrl: plan.htmlBaseUrl,
          );
        }
    }
  }

  Future<void> _openInSystemBrowser([String? url]) async {
    try {
      final uri = Uri.parse(url ?? _currentUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        _closeAfterLaunchTimer?.cancel();
        _closeAfterLaunchTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) Navigator.pop(context);
        });
      } else if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
          _errorMessage = AppLocalizations.of(context)!.unableToOpenUrl;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _webViewGeneration++;
    _controllerReady = false;
    _initRetryTimer?.cancel();
    _viewportScaleTimer?.cancel();
    _closeAfterLaunchTimer?.cancel();
    super.dispose();
  }

  Widget _buildBackButton(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Material(
      color: glass.surface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: () => Navigator.pop(context),
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            Icons.arrow_back,
            color: glass.onSurface,
            size: 24,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner(AppLocalizations l10n, ColorScheme glass) {
    if (!_isTranslating && !_translationFailed) {
      return const SizedBox.shrink();
    }

    final message =
        _isTranslating ? l10n.docTranslating : l10n.docTranslationFailed;
    final color = _isTranslating ? glass.primary : glass.tertiary;

    return Material(
      color: color.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              _isTranslating ? Icons.translate : Icons.info_outline,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;

    if (widget.showAppBar) {
      return AgcPageScaffold(
        title: widget.title ?? l10n.flightControllerManual,
        accentColor: AgcPalette.system,
        body: _buildBody(context, l10n, glass),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBody(context, l10n, glass),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 8, left: 8),
                child: _buildBackButton(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme glass,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStatusBanner(l10n, glass),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_controller != null && !_hasError)
                WebViewWidget(controller: _controller!),
              if (_isLoading)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: glass.onSurface.withValues(alpha: 0.8),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _isTranslating
                            ? l10n.docTranslating
                            : (_loadingProgress > 0
                                ? '${l10n.loading} $_loadingProgress%'
                                : l10n.loading),
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_hasError && !_isLoading)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: glass.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.loadFailed,
                          style: TextStyle(
                            color: glass.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage ?? l10n.unknownError,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color:
                                glass.onSurfaceVariant.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (_webViewInitFailed)
                          OutlinedButton.icon(
                            onPressed: _openInSystemBrowser,
                            icon: Icon(
                              Icons.open_in_browser,
                              color: glass.onSurface,
                              size: 18,
                            ),
                            label: Text(
                              l10n.openInSystemBrowser,
                              style: TextStyle(color: glass.onSurface),
                            ),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _isLoading = true;
                                _hasError = false;
                                _errorMessage = null;
                                _initRetryCount = 0;
                                _loadingProgress = 0;
                                _webViewInitFailed = false;
                              });
                              _initWebView();
                            },
                            icon: Icon(
                              Icons.refresh,
                              color: glass.onSurface,
                              size: 18,
                            ),
                            label: Text(
                              l10n.retry,
                              style: TextStyle(color: glass.onSurface),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
