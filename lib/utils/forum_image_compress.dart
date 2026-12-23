import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

const int _kForumMaxBytes = 4 * 1024 * 1024;
const int _kForumMaxEdge = 1280;

/// 发帖前压缩图片，避免超过服务端单张 5MB 限制。
Future<List<File>> compressForumImagesForUpload(List<File> files) async {
  if (files.isEmpty) return const [];
  final dir = await getTemporaryDirectory();
  final out = <File>[];
  for (var i = 0; i < files.length; i++) {
    final raw = await files[i].readAsBytes();
    final compressed = await compute(_compressForumImageBytes, raw);
    if (compressed == null || compressed.isEmpty) {
      throw Exception('无法处理第 ${i + 1} 张图片');
    }
    final path =
        '${dir.path}/forum_${DateTime.now().millisecondsSinceEpoch}_$i.jpg';
    final file = File(path);
    await file.writeAsBytes(compressed);
    out.add(file);
  }
  return out;
}

Uint8List? _compressForumImageBytes(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  img.Image work = decoded;
  if (decoded.width > _kForumMaxEdge || decoded.height > _kForumMaxEdge) {
    int w = decoded.width;
    int h = decoded.height;
    if (w * _kForumMaxEdge > h * _kForumMaxEdge) {
      h = (h * _kForumMaxEdge / w).round();
      w = _kForumMaxEdge;
    } else {
      w = (w * _kForumMaxEdge / h).round();
      h = _kForumMaxEdge;
    }
    work = img.copyResize(decoded, width: w, height: h);
  }

  var quality = 82;
  var jpeg = img.encodeJpg(work, quality: quality);
  while (jpeg.length > _kForumMaxBytes && quality > 45) {
    quality -= 8;
    jpeg = img.encodeJpg(work, quality: quality);
  }
  if (jpeg.length > _kForumMaxBytes) {
    work = img.copyResize(work, width: (work.width * 0.75).round());
    jpeg = img.encodeJpg(work, quality: 70);
  }
  if (jpeg.length > _kForumMaxBytes) return null;
  return Uint8List.fromList(jpeg);
}
