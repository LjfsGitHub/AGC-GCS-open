import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_config.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/mobile_orientation_helper.dart';
import '../widgets/agc/agc.dart';
import '../widgets/cached_network_image.dart';
import '../widgets/feedback/feedback_image_viewer.dart';
import '../widgets/forum/forum_login_gate.dart';
import 'login_screen.dart';
import '../utils/app_text.dart';

/// 问题反馈：提交反馈 + 我的反馈（需登录）
class FeedbackScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool fullWidth;
  final bool standalone;

  const FeedbackScreen({
    super.key,
    this.onBack,
    this.fullWidth = false,
    this.standalone = false,
  });

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _api = ApiService();

  static const _categories = [
    'software_bug',
    'product_issue',
    'service_attitude',
    'other',
  ];

  String _categoryLabel(AppLocalizations l10n, String category) {
    switch (category) {
      case 'software_bug':
        return l10n.feedbackCategorySoftwareBug;
      case 'product_issue':
        return l10n.feedbackCategoryProductIssue;
      case 'service_attitude':
        return l10n.feedbackCategoryServiceAttitude;
      case 'other':
        return l10n.feedbackCategoryOther;
      default:
        return category;
    }
  }

  String _statusLabel(AppLocalizations l10n, String status) {
    switch (status) {
      case 'open':
        return l10n.feedbackStatusOpen;
      case 'replied':
        return l10n.feedbackStatusReplied;
      case 'closed':
        return l10n.feedbackStatusClosed;
      default:
        return status;
    }
  }

  String _selectedCategory = 'software_bug';
  final _contentController = TextEditingController();
  List<File> _images = [];
  bool _isSubmitting = false;

  List<Map<String, dynamic>> _myList = [];
  bool _myListLoaded = false;
  bool _myListLoading = false;
  bool _myListRequested = false;
  bool _lockedPortrait = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabController.index == 1 && !_myListRequested) {
      _loadMyListIfLoggedIn();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_lockedPortrait && MobileOrientationHelper.isMobilePhone(context)) {
      _lockedPortrait = true;
      MobileOrientationHelper.lockPortraitOnMobilePhone(context);
    }
  }

  Future<void> _relockPortraitIfNeeded() async {
    if (!_lockedPortrait || !mounted) return;
    await MobileOrientationHelper.lockPortraitOnMobilePhone(context);
  }

  @override
  void dispose() {
    if (_lockedPortrait) {
      MobileOrientationHelper.restoreAppLandscape();
    }
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  bool get _isLoggedIn => context.read<AuthProvider>().isLoggedIn;

  String _platformLabel() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }

  Future<void> _loadMyListIfLoggedIn() async {
    if (_myListLoading) return;
    _myListRequested = true;
    if (!_isLoggedIn) {
      setState(() {
        _myList = [];
        _myListLoaded = true;
        _myListLoading = false;
      });
      return;
    }
    setState(() {
      _myListLoaded = false;
      _myListLoading = true;
    });
    try {
      final data = await _api.getMyFeedback();
      if (!mounted) return;
      final list = data['list'] as List<dynamic>? ?? [];
      setState(() {
        _myList = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _myListLoaded = true;
        _myListLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _myListLoaded = true;
          _myListLoading = false;
        });
      }
    }
  }

  Future<void> _pickImages() async {
    final l10n = AppLocalizations.of(context)!;
    if (_images.length >= 4) {
      _showSnack(l10n.feedbackMaxImages);
      return;
    }
    final picker = ImagePicker();
    final remaining = 4 - _images.length;
    final picks = await picker.pickMultiImage(imageQuality: 85);
    await _relockPortraitIfNeeded();
    if (!mounted || picks.isEmpty) return;
    setState(() {
      _images = [
        ..._images,
        ...picks.take(remaining).map((x) => File(x.path)),
      ];
    });
  }

  void _removeImage(int index) {
    setState(() => _images = List<File>.from(_images)..removeAt(index));
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_isLoggedIn) {
      _openLogin();
      return;
    }
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      _showSnack(l10n.feedbackDescribeRequired);
      return;
    }

    try {
      final myData = await _api.getMyFeedback(limit: 50, offset: 0);
      final rows = List<Map<String, dynamic>>.from(
        (myData['list'] as List<dynamic>?) ?? [],
      );
      final openTickets = rows
          .where((e) => e['status']?.toString() == 'open')
          .toList();
      if (openTickets.isNotEmpty && mounted) {
        final first = openTickets.first;
        final ticketNo = first['ticket_no']?.toString() ?? '';
        final idRaw = first['id'];
        final openId = idRaw is int ? idRaw : int.tryParse('$idRaw');
        final append = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.feedbackSubmitTab),
            content: Text(
              ticketNo.isEmpty
                  ? AppText.ui('您已有待处理工单，建议在原工单中追加说明，便于客服跟进。是否仍要新建？')
                  : '${AppText.ui('您已有待处理工单 ')}${ticketNo}${AppText.ui('，建议在原工单中追加说明。是否仍要新建？')}',
            ),
            actions: [
              if (openId != null)
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(null),
                  child: Text(AppText.tr('去追加', 'Append')),
                ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(AppText.tr('仍要新建', 'Create new anyway')),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (append == null && openId != null) {
          _openDetail(openId);
          return;
        }
        if (append != true) return;
      }
    } catch (_) {
      // 查询失败不阻断提交
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await _api.submitFeedback(
        category: _selectedCategory,
        content: content,
        images: _images,
        appVersion: AppConfig.appVersion,
        platform: _platformLabel(),
      );
      if (!mounted) return;
      _showSnack(l10n.feedbackSubmitSuccess);
      _contentController.clear();
      setState(() => _images = []);
      final id = res['id'];
      if (id != null) {
        _tabController.animateTo(1);
        await _loadMyListIfLoggedIn();
        if (mounted) {
          final ticketId = id is int ? id : int.tryParse(id.toString());
          if (ticketId != null) {
            _openDetail(ticketId);
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      String msg = l10n.feedbackSubmitFailed;
      if (e is DioException && e.response?.data is Map) {
        final data = e.response!.data! as Map<String, dynamic>;
        final serverMsg = data['message'] as String?;
        if (serverMsg != null && serverMsg.isNotEmpty) msg = serverMsg;
      }
      _showSnack(msg);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _openLogin() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
    if (mounted) setState(() {});
  }

  void _openDetail(int id) {
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => FeedbackDetailScreen(ticketId: id),
          ),
        )
        .then((_) => _loadMyListIfLoggedIn());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = Theme.of(context).colorScheme;
    final width =
        widget.fullWidth || widget.standalone ? double.infinity : 360.0;

    return SizedBox(
      width: width,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        // 整页模式下不要实色面板：浅色下那是一整块白
        fill: !(widget.fullWidth || widget.standalone),
        child: Column(
          children: [
            Row(
              children: [
                if (widget.onBack != null && !widget.standalone)
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: glass.onSurface),
                    onPressed: widget.onBack,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                  ),
                Expanded(
                  child: TabBar(
                    controller: _tabController,
                    // 选中项用品牌色，指示器同色并只覆盖文字宽度（M3 label）
                    labelColor: glass.primary,
                    unselectedLabelColor: glass.onSurfaceVariant,
                    indicatorColor: glass.primary,
                    indicatorSize: TabBarIndicatorSize.label,
                    tabs: [
                      Tab(text: l10n.feedbackSubmitTab),
                      Tab(text: l10n.feedbackMyTab),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  return IndexedStack(
                    index: _tabController.index,
                    children: [
                      _buildSubmitTab(l10n, glass),
                      _myListRequested
                          ? _buildMyListTab(l10n, glass)
                          : const SizedBox.shrink(),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitTab(AppLocalizations l10n, ColorScheme glass) {
    if (!_isLoggedIn) {
      return ForumLoginGate(
        message: l10n.feedbackSignInToSubmit,
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.feedbackCategory,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _categories.map((c) {
              final selected = _selectedCategory == c;
              return ChoiceChip(
                label: Text(_categoryLabel(l10n, c)),
                selected: selected,
                onSelected: (_) => setState(() => _selectedCategory = c),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.feedbackDescription,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _contentController,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: l10n.feedbackDescriptionHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.feedbackScreenshotsOptional,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          if (_images.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < _images.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            child: Image.file(
                              _images[i],
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: IconButton(
                              icon: const Icon(Icons.close, size: 16),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.all(4),
                                minimumSize: const Size(24, 24),
                              ),
                              onPressed: () => _removeImage(i),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: _isSubmitting ? null : _pickImages,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
            label: Text(l10n.feedbackAddScreenshot),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.feedbackSubmit),
          ),
        ],
      ),
    );
  }

  Widget _buildMyListTab(AppLocalizations l10n, ColorScheme glass) {
    if (!_isLoggedIn) {
      return ForumLoginGate(
        message: l10n.feedbackSignInToView,
      );
    }
    if (!_myListLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_myList.isEmpty) {
      return Center(
        child: Text(
          l10n.feedbackEmpty,
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadMyListIfLoggedIn,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _myList.length,
        itemBuilder: (context, index) {
          final e = _myList[index];
          final id = e['id'] as int?;
          final ticketNo = e['ticket_no']?.toString() ?? '';
          final category = e['category']?.toString() ?? '';
          final status = e['status']?.toString() ?? '';
          final createdAt = e['created_at']?.toString() ?? '';
          final preview = e['preview']?.toString() ?? '';
          return ListTile(
            title: Text(ticketNo, style: TextStyle(color: glass.onSurface)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_categoryLabel(l10n, category)} · ${_statusLabel(l10n, status)}',
                  style: TextStyle(
                    color: status == 'replied'
                        ? AgcStatus.success
                        : glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                if (preview.isNotEmpty)
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                if (createdAt.isNotEmpty)
                  Text(
                    createdAt,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                  ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: id != null ? () => _openDetail(id) : null,
          );
        },
      ),
    );
  }
}

/// 反馈详情：消息时间线 + 追加说明
class FeedbackDetailScreen extends StatefulWidget {
  const FeedbackDetailScreen({super.key, required this.ticketId});

  final int ticketId;

  @override
  State<FeedbackDetailScreen> createState() => _FeedbackDetailScreenState();
}

class _FeedbackDetailScreenState extends State<FeedbackDetailScreen> {
  final ApiService _api = ApiService();
  final _replyController = TextEditingController();
  List<File> _replyImages = [];
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  String _categoryLabel(AppLocalizations l10n, String category) {
    switch (category) {
      case 'software_bug':
        return l10n.feedbackCategorySoftwareBug;
      case 'product_issue':
        return l10n.feedbackCategoryProductIssue;
      case 'service_attitude':
        return l10n.feedbackCategoryServiceAttitude;
      case 'other':
        return l10n.feedbackCategoryOther;
      default:
        return category;
    }
  }

  String _statusLabel(AppLocalizations l10n, String status) {
    switch (status) {
      case 'open':
        return l10n.feedbackStatusOpen;
      case 'replied':
        return l10n.feedbackStatusReplied;
      case 'closed':
        return l10n.feedbackStatusClosed;
      default:
        return status;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.getFeedbackById(widget.ticketId);
      if (!mounted) return;
      setState(() {
        _detail = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  bool get _canReply {
    final status = _detail?['status']?.toString() ?? '';
    return status == 'open' || status == 'replied';
  }

  Future<void> _pickReplyImages() async {
    if (_replyImages.length >= 4) return;
    final picker = ImagePicker();
    final picks = await picker.pickMultiImage(imageQuality: 85);
    if (!mounted || picks.isEmpty) return;
    final remaining = 4 - _replyImages.length;
    setState(() {
      _replyImages = [
        ..._replyImages,
        ...picks.take(remaining).map((x) => File(x.path)),
      ];
    });
  }

  Future<void> _sendMessage() async {
    final l10n = AppLocalizations.of(context)!;
    final content = _replyController.text.trim();
    if (content.isEmpty) return;
    setState(() => _sending = true);
    try {
      await _api.addFeedbackMessage(
        widget.ticketId,
        content: content,
        images: _replyImages,
      );
      if (!mounted) return;
      _replyController.clear();
      setState(() => _replyImages = []);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.feedbackSendFailed)),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.feedbackDetailTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Column(
                  children: [
                    Expanded(child: _buildBody(l10n, glass)),
                    if (_canReply) _buildReplyBar(l10n, glass),
                  ],
                ),
    );
  }

  Widget _buildBody(AppLocalizations l10n, ColorScheme glass) {
    final d = _detail!;
    final messages = (d['messages'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: glass.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d['ticket_no']?.toString() ?? '',
                style: TextStyle(
                  color: glass.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_categoryLabel(l10n, d['category']?.toString() ?? '')} · ${_statusLabel(l10n, d['status']?.toString() ?? '')}',
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
              ),
              if (d['created_at'] != null)
                Text(
                  d['created_at'].toString(),
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...messages.map((m) => _buildMessageBubble(l10n, glass, m)),
      ],
    );
  }

  Widget _buildMessageBubble(
    AppLocalizations l10n,
    ColorScheme glass,
    Map<String, dynamic> m,
  ) {
    final isStaff = m['sender_type']?.toString() == 'staff';
    final body = m['body']?.toString() ?? '';
    final createdAt = m['created_at']?.toString() ?? '';
    final staffName = m['staff_username']?.toString();
    final images = (m['image_urls'] as List<dynamic>? ?? []).cast<String>();

    final bg = isStaff ? glass.primaryContainer : glass.surfaceContainerHighest;
    final align = isStaff ? Alignment.centerLeft : Alignment.centerRight;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: align,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.85,
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AgcRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isStaff)
                  Text(
                    staffName ?? l10n.feedbackStaffLabel,
                    style: TextStyle(
                      color: glass.onPrimaryContainer,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  body,
                  style: TextStyle(
                    color: isStaff ? glass.onPrimaryContainer : glass.onSurface,
                  ),
                ),
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < images.length; i++)
                        GestureDetector(
                          onTap: () => showFeedbackImageViewer(
                            context,
                            relativeUrls: images,
                            initialIndex: i,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: AppCachedNetworkImage(
                              imageUrl: ApiService.feedbackPhotoUrl(images[i]),
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (createdAt.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      createdAt,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReplyBar(AppLocalizations l10n, ColorScheme glass) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyImages.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < _replyImages.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.file(
                            _replyImages[i],
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                IconButton(
                  onPressed: _sending ? null : _pickReplyImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _replyController,
                    decoration: InputDecoration(
                      hintText: l10n.feedbackAddDetailsHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    maxLines: 3,
                    minLines: 1,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _sending ? null : _sendMessage,
                  icon: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
