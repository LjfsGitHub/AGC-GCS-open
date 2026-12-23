import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../providers/forum_provider.dart';
import '../services/api_service.dart';
import '../services/param_config_upload_service.dart';
import 'forum_config_detail_screen.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

bool _isZhLocale(BuildContext context) =>
    Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

Widget _configCardPlaceholder(ColorScheme glass) {
  return Container(
    color: glass.surface,
    child: Icon(Icons.photo_library_outlined,
        size: 36, color: glass.onSurfaceVariant),
  );
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error,
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.surface),
      ),
    );
  }
}

/// 卡片图片区高度（与「从网络下载」配置列表一致，图片占比更大）
const double _kMyUploadedCardImageHeight = 180.0;

/// 卡片文字区高度
const double _kMyUploadedCardTextHeight = 100.0;

/// 在 isolate 中解码并缩略图片，避免主线程解码大图导致界面假死
/// 返回 PNG 字节，主线程仅做轻量解码（入参需为 Uint8List 以符合 compute 要求）
/// 替换配置封面图：压缩为 JPEG，限制边长，避免 PATCH JSON(base64) 超过服务端限制。
Uint8List? _compressImageForConfigUpload(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  const maxW = 1280;
  const maxH = 1280;
  int w = decoded.width;
  int h = decoded.height;
  img.Image work = decoded;
  if (w > maxW || h > maxH) {
    if (w * maxH > h * maxW) {
      h = (h * maxW / w).round();
      w = maxW;
    } else {
      w = (w * maxH / h).round();
      h = maxH;
    }
    work = img.copyResize(decoded, width: w, height: h);
  }
  return Uint8List.fromList(img.encodeJpg(work, quality: 80));
}

List<int> _decodeAndResizeImageInIsolate(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return <int>[];
  const maxW = 600;
  const maxH = 360;
  int w = decoded.width;
  int h = decoded.height;
  if (w <= maxW && h <= maxH) {
    return img.encodePng(decoded);
  }
  if (w * maxH > h * maxW) {
    h = (h * maxW / w).round();
    w = maxW;
  } else {
    w = (w * maxH / h).round();
    h = maxH;
  }
  final resized = img.copyResize(decoded, width: w, height: h);
  return img.encodePng(resized);
}

/// 图片路径 -> 下载并解码后的缩略图 Future 缓存
final Map<String, Future<Uint8List?>> _myUploadedImageCache = {};

Future<Uint8List?> _getCachedConfigImageBytes(String encodedPath) {
  return _myUploadedImageCache.putIfAbsent(
    encodedPath,
    () async {
      final raw = await ApiService().getConfigRawBytes(encodedPath);
      if (raw == null || raw.isEmpty) return null;
      final decoded = await compute(
          _decodeAndResizeImageInIsolate, Uint8List.fromList(raw));
      return decoded.isEmpty ? null : Uint8List.fromList(decoded);
    },
  );
}

/// 我上传的配置二级页（卡片布局，参考从网络下载的卡片；支持上下滚动）
/// 后端按登录用户昵称自动匹配 JSON 中的 uploader，旧数据也会显示
class MyUploadedConfigsTab extends StatefulWidget {
  const MyUploadedConfigsTab({super.key});

  @override
  State<MyUploadedConfigsTab> createState() => _MyUploadedConfigsTabState();
}

class _MyUploadedConfigsTabState extends State<MyUploadedConfigsTab> {
  late Future<List<Map<String, dynamic>>> _listFuture;

  @override
  void initState() {
    super.initState();
    _listFuture = ApiService().getMyUploadedConfigs();
  }

  void _refreshList() {
    setState(() {
      _listFuture = ApiService().getMyUploadedConfigs();
    });
  }

  Future<String> _loadParamContent(String dirPath, String baseName) async {
    final encodedPath =
        '${dirPath.split('/').map((s) => Uri.encodeComponent(s)).join('/')}/${Uri.encodeComponent('$baseName.param')}';
    final bytes = await ApiService().getConfigRawBytes(encodedPath);
    if (bytes == null || bytes.isEmpty) return '';
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<void> _showEditDialog(Map<String, dynamic> item) async {
    final pageContext = context;
    final dirPath = item['path']?.toString() ?? '';
    final baseName = item['baseName']?.toString() ?? '';
    if (dirPath.isEmpty || baseName.isEmpty) return;
    final descController =
        TextEditingController(text: item['description']?.toString() ?? '');
    String initialParam = '';
    try {
      initialParam = await _loadParamContent(dirPath, baseName);
    } catch (_) {
      if (pageContext.mounted) {
        ScaffoldMessenger.of(pageContext).showSnackBar(SnackBar(
            content: Text(_t(pageContext,
                zh: AppText.ui('参数加载失败，将使用空内容'),
                en: 'Failed to load parameters, using empty content'))));
      }
    }
    final paramController = TextEditingController(text: initialParam);
    Uint8List? newImageBytes;
    String? imageExt;
    bool saving = false;
    if (pageContext.mounted) {
      showDialog(
        context: pageContext,
        barrierDismissible: false,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setLocalState) {
              Future<void> pickImage() async {
                final picker = ImagePicker();
                final xFile = await picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1600,
                  maxHeight: 1600,
                  imageQuality: 80,
                );
                if (xFile == null) return;
                final fileBytes = await File(xFile.path).readAsBytes();
                final compressed = _compressImageForConfigUpload(
                    Uint8List.fromList(fileBytes));
                if (compressed == null || compressed.isEmpty) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                        content: Text(_t(ctx,
                            zh: AppText.ui('图片无法处理，请重新选择'),
                            en: 'Image cannot be processed, please choose another one'))));
                  }
                  return;
                }
                setLocalState(() {
                  newImageBytes = compressed;
                  imageExt = 'jpg';
                });
              }

              Future<void> submit() async {
                setLocalState(() => saving = true);
                try {
                  await ApiService().updateMyUploadedConfig(
                    dirPath: dirPath,
                    baseName: baseName,
                    description: descController.text.trim(),
                    paramContent: paramController.text,
                    imageBase64: newImageBytes != null
                        ? base64Encode(newImageBytes!)
                        : null,
                    imageExt: imageExt,
                  );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                  if (pageContext.mounted) {
                    ScaffoldMessenger.of(pageContext).showSnackBar(SnackBar(
                        content: Text(_t(pageContext,
                            zh: AppText.ui('配置已更新'), en: 'Configuration updated'))));
                    _refreshList();
                  }
                } catch (e) {
                  if (pageContext.mounted) {
                    ScaffoldMessenger.of(pageContext).showSnackBar(SnackBar(
                        content: Text(_t(pageContext,
                            zh: '${AppText.ui('更新失败: ')}${e}', en: 'Update failed: $e'))));
                  }
                } finally {
                  if (ctx.mounted) setLocalState(() => saving = false);
                }
              }

              return AlertDialog(
                title: Text(_t(context, zh: '编辑配置', en: 'Edit configuration')),
                content: SizedBox(
                  width: 560,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: descController,
                          decoration: InputDecoration(
                              labelText:
                                  _t(context, zh: '描述', en: 'Description')),
                          maxLines: 2,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: saving ? null : pickImage,
                              icon: const Icon(Icons.image),
                              label: Text(
                                  _t(context, zh: '替换图片', en: 'Replace image')),
                            ),
                            const SizedBox(width: 10),
                            if (newImageBytes != null)
                              Text(
                                  _t(context,
                                      zh: AppText.ui('已选择新图片'), en: 'New image selected'),
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(_t(context,
                            zh: AppText.ui('飞控参数（.param 完整文本）'),
                            en: 'Flight controller parameters (.param full text)')),
                        const SizedBox(height: 6),
                        TextField(
                          controller: paramController,
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            hintText: _t(context,
                                zh: AppText.ui('请输入 .param 文本内容'),
                                en: 'Please enter .param text content'),
                          ),
                          minLines: 12,
                          maxLines: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                    child: Text(_t(context, zh: '取消', en: 'Cancel')),
                  ),
                  FilledButton(
                    onPressed: saving ? null : submit,
                    child: Text(saving
                        ? _t(context, zh: '保存中...', en: 'Saving...')
                        : _t(context, zh: '保存', en: 'Save')),
                  ),
                ],
              );
            },
          );
        },
      );
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> item) async {
    final dirPath = item['path']?.toString() ?? '';
    final baseName = item['baseName']?.toString() ?? '';
    if (dirPath.isEmpty || baseName.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t(context, zh: '删除配置', en: 'Delete configuration')),
        content: Text(_t(
          context,
          zh: '${AppText.ui('确认删除“')}${baseName}${AppText.ui('”吗？参数、元数据和图片将被删除且不可恢复。')}',
          en: 'Confirm delete "$baseName"? Parameters, metadata, and image will be deleted and cannot be recovered.',
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(_t(context, zh: '取消', en: 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(_t(context, zh: '删除', en: 'Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService()
          .deleteMyUploadedConfig(dirPath: dirPath, baseName: baseName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(_t(context, zh: '配置已删除', en: 'Configuration deleted'))));
      _refreshList();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t(context, zh: '删除失败: $e', en: 'Delete failed: $e'))));
    }
  }

  void _openConfigDetail(Map<String, dynamic> item) {
    final path = item['path']?.toString() ?? '';
    final baseName = item['baseName']?.toString() ?? '';
    if (path.isEmpty || baseName.isEmpty) return;
    final imageFileName = item['imageFileName']?.toString() ?? '';
    final config = ParamConfigInfo(
      baseName: baseName,
      subDir: item['subDir']?.toString() ?? item['category']?.toString() ?? '',
      fullPath: path,
      meta: Map<String, dynamic>.from(item),
      imagePath: imageFileName.isNotEmpty ? '$path/$imageFileName' : null,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForumConfigDetailScreen(
          config: config,
          service: ParamConfigUploadService(),
        ),
      ),
    );
  }

  static int _crossAxisCountForWidth(double width) {
    if (width < 400) return 1;
    if (width < 600) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _listFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
              child: CircularProgressIndicator(color: glass.onSurface));
        }
        final list = snapshot.data ?? [];
        if (list.isEmpty) {
          return Center(
            child: Text(
                _t(context, zh: '暂无已上传配置', en: 'No uploaded configurations'),
                style: TextStyle(color: glass.onSurfaceVariant)),
          );
        }
        final width = MediaQuery.sizeOf(context).width;
        final crossAxisCount = _crossAxisCountForWidth(width);
        const mainAxisExtent =
            _kMyUploadedCardImageHeight + _kMyUploadedCardTextHeight;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: mainAxisExtent,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: list.length,
          itemBuilder: (context, index) {
            final item = list[index];
            final path = item['path']?.toString() ?? '';
            final baseName = item['baseName']?.toString() ?? '';
            final imageFileName = item['imageFileName']?.toString() ?? '';
            final subDir = item['subDir']?.toString() ??
                item['category']?.toString() ??
                '';
            final downloadCount = item['downloadCount'] is int
                ? item['downloadCount'] as int
                : (item['downloadCount'] is num
                    ? (item['downloadCount'] as num).toInt()
                    : 0);
            final uploadTime = item['uploadTime']?.toString() ?? '';
            final aircraftModel = item['aircraftModel']?.toString() ?? baseName;
            final description = item['description']?.toString() ?? '';
            final configKey = '$path/$baseName'.replaceAll(r'\', '/');
            final unreadCount =
                context.watch<ForumProvider>().unreadForConfig(configKey);
            final imagePathEncoded = imageFileName.isNotEmpty && path.isNotEmpty
                ? '${path.split('/').map((s) => Uri.encodeComponent(s)).join('/')}/${Uri.encodeComponent(imageFileName)}'
                : null;
            return Card(
              clipBehavior: Clip.antiAlias,
              margin: EdgeInsets.zero,
              color: glass.surfaceContainerHighest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AgcRadius.md),
                side: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Stack(
                children: [
                  InkWell(
                    onTap: () => _openConfigDetail(item),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: _kMyUploadedCardImageHeight,
                          width: double.infinity,
                          child: imagePathEncoded != null
                              ? FutureBuilder<Uint8List?>(
                                  future: _getCachedConfigImageBytes(
                                      imagePathEncoded),
                                  builder: (context, snap) {
                                    if (snap.connectionState ==
                                        ConnectionState.waiting) {
                                      return Container(
                                        color: glass.surface,
                                        child: Center(
                                            child: SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                        color: glass.onSurface,
                                                        strokeWidth: 2))),
                                      );
                                    }
                                    final bytes = snap.data;
                                    if (bytes != null && bytes.isNotEmpty) {
                                      return RepaintBoundary(
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                          errorBuilder: (_, __, ___) =>
                                              _configCardPlaceholder(glass),
                                        ),
                                      );
                                    }
                                    return _configCardPlaceholder(glass);
                                  },
                                )
                              : _configCardPlaceholder(glass),
                        ),
                        ClipRect(
                          child: SizedBox(
                            height: _kMyUploadedCardTextHeight,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    padding:
                                        const EdgeInsets.fromLTRB(10, 6, 10, 0),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          aircraftModel,
                                          style: TextStyle(
                                            color: glass.onSurface,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if (subDir.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            subDir,
                                            style: TextStyle(
                                                color: glass.onSurfaceVariant,
                                                fontSize: 11),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Text(
                                          _t(context,
                                              zh: '${AppText.ui('下载 ')}${downloadCount}${AppText.ui(' 次')}',
                                              en: 'Downloaded $downloadCount times'),
                                          style: TextStyle(
                                              color: glass.onSurface,
                                              fontSize: AgcType.bodySmall),
                                        ),
                                        if (uploadTime.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            uploadTime.length > 16
                                                ? '${uploadTime.substring(0, 16)}…'
                                                : uploadTime,
                                            style: TextStyle(
                                                color: glass.onSurfaceVariant,
                                                fontSize: AgcType.micro),
                                          ),
                                        ],
                                        if (description.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            description,
                                            style: TextStyle(
                                                color: glass.onSurfaceVariant,
                                                fontSize: 11),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(6, 2, 6, 2),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        tooltip:
                                            _t(context, zh: '编辑', en: 'Edit'),
                                        onPressed: () => _showEditDialog(item),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 18),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      IconButton(
                                        tooltip:
                                            _t(context, zh: '删除', en: 'Delete'),
                                        onPressed: () => _confirmDelete(item),
                                        icon: const Icon(Icons.delete_outline,
                                            size: 18),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (unreadCount > 0)
                    const Positioned(
                      top: 10,
                      right: 10,
                      child: _UnreadDot(),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
