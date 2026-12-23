import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/feidan_doc_catalog.dart';
import '../l10n/app_localizations.dart';
import '../utils/agc_user_interaction_gate.dart';
import '../utils/agc_startup_task_queue.dart';
import 'feidan_doc_catalog_fetcher.dart';
import 'tutorial_display_catalog.dart';
import '../utils/app_text.dart';

FeidanDocCatalog _parseFeidanCatalog(String raw) =>
    FeidanDocCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);

/// 解析目录 JSON；内容损坏（例如整串 0）时返回 null 而不是把异常抛给 UI。
@visibleForTesting
FeidanDocCatalog? parseCatalogOrNull(String raw) {
  try {
    return _parseFeidanCatalog(raw);
  } catch (_) {
    return null;
  }
}

class TutorialCatalogService extends ChangeNotifier {
  TutorialCatalogService._();
  static final TutorialCatalogService instance = TutorialCatalogService._();

  static const String _assetPath = 'assets/data/feidan_doc_catalog.json';
  static const String _cacheKey = 'tutorial_catalog.raw.v1';
  static const String _signatureKey = 'tutorial_catalog.signature.v1';
  static const Duration _backgroundRefreshDelay = Duration(seconds: 8);

  final FeidanDocCatalogFetcher _fetcher = FeidanDocCatalogFetcher();

  FeidanDocCatalog? _cached;
  bool _backgroundRefreshScheduled = false;
  bool _refreshInProgress = false;

  FeidanDocCatalog? get cachedCatalog => _cached;

  /// 展示层映射（人工维护的分类 / 用途标签 / 显示标题）。
  /// 与目录缓存完全解耦：后台刷新只换 [_cached]，映射每次渲染重新套用，
  /// 因此文档中心返回的原始标题与错误分类不会回流到界面。
  Future<void> loadDisplayMapping() =>
      TutorialDisplayCatalog.instance.load();

  List<TutorialDisplayGroup> displayGroups(FeidanDocCatalog catalog) =>
      TutorialDisplayCatalog.instance.build(catalog);

  Future<FeidanDocCatalog> loadCatalog() async {
    final cached = _cached;
    if (cached != null) return cached;

    // SharedPreferences 本身损坏时（异常关机/磁盘错误导致文件被 0 填充），
    // getInstance 会直接抛 FormatException。此时跳过缓存，只用内置 asset。
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('TutorialCatalogService: prefs 不可用，改用内置目录: $e');
    }

    if (prefs != null) {
      final cachedRaw = prefs.getString(_cacheKey);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final parsed = await _parseCatalog(cachedRaw);
        if (parsed != null) {
          _cached = parsed;
          unawaited(_refreshAssetCache(prefs));
          return parsed;
        }
        // 坏缓存直接丢弃；不要让它有机会再次被写回。
        try {
          await prefs.remove(_cacheKey);
          await prefs.remove(_signatureKey);
        } catch (_) {
          // 缓存清理失败不影响本次回退。
        }
      }
    }

    final raw = await rootBundle.loadString(_assetPath);
    final assetCatalog = await _parseCatalog(raw);
    if (assetCatalog == null) {
      // 安装包的 asset 也可能损坏。此时给一个空目录，保证首页教程区不崩，
      // 应用内图文教程与「最近查看」仍可正常使用。
      debugPrint('TutorialCatalogService: 内置目录损坏，已回退为空目录');
      const empty = FeidanDocCatalog(
        updatedAt: '',
        source: '',
        categories: <FeidanDocCategory>[],
        books: <FeidanDocBook>[],
      );
      _cached = empty;
      return empty;
    }

    _cached = assetCatalog;
    final writablePrefs = prefs;
    if (writablePrefs != null) {
      // 必须先解析成功再写缓存，避免把坏内容固化到下一次启动。
      unawaited(() async {
        try {
          await writablePrefs.setString(_cacheKey, raw);
          await writablePrefs.setString(
            _signatureKey,
            FeidanDocCatalogFetcher.catalogSignature(assetCatalog),
          );
        } catch (_) {
          // 缓存写入失败不影响本次展示。
        }
      }());
    }
    return assetCatalog;
  }

  /// 首屏展示后延迟从文档中心抓取目录；有变化时静默写入缓存并 [notifyListeners]。
  /// 在用户首次滑动/点击后再执行，避免与 Hub 教程列表滚动争用主线程。
  void scheduleBackgroundRefresh() {
    if (_backgroundRefreshScheduled) return;
    _backgroundRefreshScheduled = true;
    AgcUserInteractionGate.runAfterFirstInteraction(
      () => AgcStartupTaskQueue.enqueue(
        'tutorial_catalog_refresh',
        _refreshCatalogInBackground,
        timeout: const Duration(seconds: 14),
        delay: const Duration(seconds: 8),
      ),
      fallbackDelay: const Duration(seconds: 45),
    );
  }

  Future<void> _refreshCatalogInBackground() async {
    if (_refreshInProgress) return;
    _refreshInProgress = true;
    try {
      await Future<void>.delayed(_backgroundRefreshDelay);

      final remote = await _fetcher.fetchCatalog();
      final remoteSignature = FeidanDocCatalogFetcher.catalogSignature(remote);

      final prefs = await SharedPreferences.getInstance();
      final localSignature = prefs.getString(_signatureKey);
      if (localSignature == remoteSignature) {
        return;
      }

      final raw = encodeCatalog(remote);
      await prefs.setString(_cacheKey, raw);
      await prefs.setString(_signatureKey, remoteSignature);
      _cached = remote;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'TutorialCatalogService: doc center background refresh failed: $e',
        );
      }
    } finally {
      _refreshInProgress = false;
    }
  }

  Future<FeidanDocCatalog?> _parseCatalog(String raw) async {
    try {
      return await compute(parseCatalogOrNull, raw);
    } catch (_) {
      return parseCatalogOrNull(raw);
    }
  }

  Future<void> _refreshAssetCache(SharedPreferences prefs) async {
    try {
      final raw = await rootBundle.loadString(_assetPath);
      if (raw.isEmpty || raw == prefs.getString(_cacheKey)) return;
      final assetCatalog = await _parseCatalog(raw);
      if (assetCatalog == null) return;
      final assetSignature =
          FeidanDocCatalogFetcher.catalogSignature(assetCatalog);
      final cachedSignature = prefs.getString(_signatureKey);
      if (cachedSignature == assetSignature) return;
      await prefs.setString(_cacheKey, raw);
      await prefs.setString(_signatureKey, assetSignature);
      _cached = assetCatalog;
      notifyListeners();
    } catch (_) {
      // Keep the last good local catalog.
    }
  }

  List<LocalTutorialItem> localItemsFor(AppLocalizations l10n) => [
        LocalTutorialItem(
          title: l10n.tutorialArdupilotWingTitle,
          subtitle: l10n.tutorialArdupilotWingSubtitle,
          kind: LocalTutorialKind.markdownAsset,
          assetPath: 'docs/AGC_ArduPilot固定翼教程.md',
        ),
        LocalTutorialItem(
          title: l10n.tutorialUomAuthTitle,
          subtitle: l10n.tutorialUomAuthSubtitle,
          kind: LocalTutorialKind.externalUrl,
          externalUrl:
              'https://www.bilibili.com/video/BV1YbSSBnErk/?share_source=copy_web',
        ),
      ];

  /// @deprecated 使用 [localItemsFor] 以支持多语言。
  List<LocalTutorialItem> get localItems => [
        LocalTutorialItem(
          title: AppText.tr('AGC + ArduPilot 固定翼教程', 'AGC + ArduPilot fixed-wing tutorial'),
          subtitle: AppText.tr('应用内图文教程', 'In-app illustrated tutorials'),
          kind: LocalTutorialKind.markdownAsset,
          assetPath: 'docs/AGC_ArduPilot固定翼教程.md',
        ),
        LocalTutorialItem(
          title: AppText.tr('实名认证教程', 'Real-name registration tutorial'),
          subtitle: AppText.tr('UOM 无人机实名登记', 'UOM drone real-name registration'),
          kind: LocalTutorialKind.externalUrl,
          externalUrl:
              'https://www.bilibili.com/video/BV1YbSSBnErk/?share_source=copy_web',
        ),
      ];

  // 旧的 categoryColorIndex() 已移除：分组颜色原先按 hubTileColors 序号取，
  // 与文档内容无关且造成多处同色噪音；现由 tutorial_screen 统一使用主题色。
}
