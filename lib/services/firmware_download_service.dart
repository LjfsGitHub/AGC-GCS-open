import 'dart:io';
import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// 固件目录信息
class FirmwareDirectory {
  final String name;
  final String url;
  final String? size; // 目录大小（如果有）
  final String? date; // 修改日期（如果有）
  final String? path; // 完整路径（多级目录结构）

  FirmwareDirectory({
    required this.name,
    required this.url,
    this.size,
    this.date,
    this.path,
  });

  @override
  String toString() => name;
}

/// 固件文件信息
class FirmwareFile {
  final String name;
  final String url;
  final String? size;
  final String? date;

  FirmwareFile({
    required this.name,
    required this.url,
    this.size,
    this.date,
  });

  @override
  String toString() => name;
}

/// 固件类型：对应服务器上下载中心的根目录
enum FirmwareFamily {
  /// ArduPilot 固件：机型 → 机型类别（Plane/copter…） → .hex
  ardupilot('ArduPilot固件'),

  /// INAV 固件：机型 → .hex（没有机型类别这一层）
  inav('INAV固件');

  const FirmwareFamily(this.dirName);

  /// 下载中心里的目录名（未做 URL 编码）
  final String dirName;
}

/// 固件下载服务
class FirmwareDownloadService {
  static const String _baseUrl = 'https://download.example.com';

  /// 匹配 AET- 开头的目录名，允许版本号中的 `.`、`_` 及 `—`/`–` 等字符
  static final RegExp _aetDirNamePattern =
      RegExp(r'(AET-[^\s/\n]+)', caseSensitive: false);

  final Dio _dio = Dio();

  /// 从 ?dir= 链接中提取目录名（最可靠，可保留如 AET-H743-BasicV1.8—V2.0 的完整名称）
  static String? extractDirNameFromHref(String href) {
    if (!href.startsWith('?dir=')) return null;
    final dirParam = href
        .replaceFirst('?dir=', '')
        .split('&')
        .first
        .split('#')
        .first;
    if (dirParam.isEmpty || dirParam == '..' || dirParam.endsWith('/..')) {
      return null;
    }

    String decoded;
    try {
      decoded = Uri.decodeComponent(dirParam);
    } catch (_) {
      decoded = dirParam;
    }

    final parts =
        decoded.split('/').where((p) => p.isNotEmpty && p != '..').toList();
    if (parts.isEmpty) return null;

    final name = parts.last.trim();
    return name.isEmpty ? null : name;
  }

  /// 从链接文本中提取 AET- 开头的目录名（备用）
  static String? extractAetNameFromLinkText(String rawText) {
    final aetMatch = _aetDirNamePattern.firstMatch(rawText);
    if (aetMatch != null) {
      return aetMatch.group(1)!.trim();
    }

    String firstLine = rawText.contains('\n')
        ? rawText.split('\n').first
        : rawText;
    firstLine = firstLine.trim();

    final datePattern = RegExp(r'\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}');
    final dateMatch = datePattern.firstMatch(firstLine);
    if (dateMatch != null) {
      final dateIndex = firstLine.indexOf(dateMatch.group(0)!);
      if (dateIndex > 0) {
        firstLine = firstLine.substring(0, dateIndex).trim();
      } else {
        return null;
      }
    }

    final cleaned = firstLine
        .replaceAll(RegExp(r'[\n\r\t]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[-—]+$'), '')
        .trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  /// 获取固件目录列表
  /// 返回指定固件类型下所有可用的飞控型号目录
  ///
  /// [family] 默认 ArduPilot，保持既有调用方的行为不变。
  Future<List<FirmwareDirectory>> listFirmwareDirectories({
    FirmwareFamily family = FirmwareFamily.ardupilot,
  }) async {
    try {
      final url = '$_baseUrl/?dir=${Uri.encodeComponent(family.dirName)}';
      debugPrint('📥 [固件下载] 正在获取固件目录列表: $url');

      final response = await _dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 15),
        ),
      );

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: 无法获取固件目录列表');
      }

      final htmlContent = response.data;
      if (htmlContent == null || htmlContent.isEmpty) {
        throw Exception('服务器返回空内容');
      }

      // 解析HTML
      final document = html_parser.parse(htmlContent);
      final directories = <FirmwareDirectory>[];

      // 优先尝试从表格中解析（目录列表页面通常使用表格）
      final rows = document.querySelectorAll('tr');
      for (final row in rows) {
        final cells = row.querySelectorAll('td');
        if (cells.isEmpty) continue;

        final firstCell = cells.first;
        final link = firstCell.querySelector('a');
        if (link == null) continue;

        final href = link.attributes['href'];
        if (href == null || href.isEmpty) continue;

        // 只处理?dir=格式的链接（确保是目录链接）
        if (!href.startsWith('?dir=')) {
          continue;
        }

        // 优先从 href 提取完整目录名，避免版本号中的 `.` 被正则截断
        String linkText = extractDirNameFromHref(href) ?? '';
        if (linkText.isNotEmpty) {
          debugPrint('✅ [固件下载] 从 href 提取目录名: "$linkText"');
        } else {
          linkText = extractAetNameFromLinkText(link.text) ?? '';
          if (linkText.isEmpty) {
            debugPrint('❌ [固件下载] 提取的目录名为空，跳过');
            continue;
          }
          debugPrint('✅ [固件下载] 从链接文本提取目录名: "$linkText"');
        }

        debugPrint('🔍 [固件下载] 最终清理后的目录名: "$linkText"');

        // 跳过父目录链接
        if (href == '../' || href == '..' || linkText == '..') continue;

        // 跳过明显是文件的项目（包含扩展名）
        if (linkText.contains('.') &&
            (linkText.toLowerCase().endsWith('.bin') ||
                linkText.toLowerCase().endsWith('.hex') ||
                linkText.toLowerCase().endsWith('.txt') ||
                linkText.toLowerCase().endsWith('.zip'))) {
          continue;
        }

        // 跳过日期格式的文本（如 2025-12-02 09:53:50）
        if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(linkText) ||
            RegExp(r'^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}')
                .hasMatch(linkText) ||
            RegExp(r'\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}')
                .hasMatch(linkText)) {
          continue;
        }

        // 跳过"文件名"、"大小"、"日期"等表头
        if (linkText == '文件名' || linkText == '大小' || linkText == '日期') {
          continue;
        }

        // 提取目录名和URL
        final dirUrl = '$_baseUrl$href';
        final dirName = linkText.trim();

        // 从URL中提取完整路径（多级目录结构）
        String? dirPath;
        if (href.startsWith('?dir=')) {
          final dirParam = href.replaceFirst('?dir=', '');
          if (dirParam.isNotEmpty) {
            // 解码路径，显示完整的多级目录结构
            dirPath = Uri.decodeComponent(dirParam);
          }
        }

        // 从表格的其他列提取大小和日期信息（用于显示）
        String? dirSize;
        String? dirDate;
        if (cells.length >= 2) {
          dirSize = cells[1].text.trim();
          if (dirSize.isEmpty || dirSize == '—' || dirSize == '-') {
            dirSize = null;
          }
        }
        if (cells.length >= 3) {
          dirDate = cells[2].text.trim();
          if (dirDate.isEmpty || dirDate == '—' || dirDate == '-') {
            dirDate = null;
          }
        }

        // 基本验证：只保留以AET-开头的有效目录名
        if (dirName.isNotEmpty &&
            dirName.length >= 4 && // 至少4个字符（AET-至少4个字符）
            dirName.startsWith('AET-') && // 必须以AET-开头
            dirName != '..' &&
            dirName != '.' &&
            dirName != '-' &&
            dirName != '—' &&
            !dirName.contains('下载中心') &&
            !dirName.contains('飞蛋科技') &&
            !dirName.contains('ArduPilot固件')) {
          // 避免重复添加
          if (!directories.any((d) => d.name == dirName)) {
            directories.add(FirmwareDirectory(
              name: dirName,
              url: dirUrl,
              size: dirSize,
              date: dirDate,
              path: dirPath,
            ));
          }
        }
      }

      // 如果表格解析没有结果，尝试从链接中解析
      if (directories.isEmpty) {
        final links = document.querySelectorAll('a');

        for (final link in links) {
          final href = link.attributes['href'];
          if (href == null || href.isEmpty) continue;

          // 跳过父目录链接和其他非目录链接
          if (href == '../' ||
              href == '..' ||
              href.startsWith('http') ||
              href.startsWith('#')) {
            continue;
          }

          // 只处理 ?dir= 格式的链接
          if (href.startsWith('?dir=')) {
            final dirUrl = '$_baseUrl$href';

            String dirName = extractDirNameFromHref(href) ?? '';
            if (dirName.isNotEmpty) {
              debugPrint('✅ [固件下载] 备用路径-从 href 提取目录名: "$dirName"');
            } else {
              dirName = extractAetNameFromLinkText(link.text) ?? '';
              if (dirName.isNotEmpty) {
                debugPrint('✅ [固件下载] 备用路径-从链接文本提取目录名: "$dirName"');
              } else {
                continue;
              }
            }

            // 跳过日期、表头等
            if (dirName.isEmpty ||
                RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dirName) ||
                dirName == '文件名' ||
                dirName == '大小' ||
                dirName == '日期') {
              continue;
            }

            // 从URL中提取完整路径（多级目录结构）
            String? dirPath;
            if (href.startsWith('?dir=')) {
              final dirParam = href.replaceFirst('?dir=', '');
              if (dirParam.isNotEmpty) {
                // 解码路径，显示完整的多级目录结构
                dirPath = Uri.decodeComponent(dirParam);
              }
            }

            // 尝试从表格的其他列提取大小和日期信息（用于显示）
            String? dirSize;
            String? dirDate;

            // 查找链接所在的表格行
            var parent = link.parent;
            while (parent != null && parent.localName != 'tr') {
              parent = parent.parent;
            }

            if (parent != null) {
              final cells = parent.querySelectorAll('td');
              // 通常格式：文件名 | 大小 | 日期
              if (cells.length >= 2) {
                dirSize = cells[1].text.trim();
                if (dirSize.isEmpty || dirSize == '—' || dirSize == '-') {
                  dirSize = null;
                }
              }
              if (cells.length >= 3) {
                dirDate = cells[2].text.trim();
                if (dirDate.isEmpty || dirDate == '—' || dirDate == '-') {
                  dirDate = null;
                }
              }
            }

            // 过滤掉不应该显示的项
            if (dirName.isNotEmpty &&
                dirName != '..' &&
                dirName != '.' &&
                dirName != '-' &&
                dirName != '—' &&
                dirName.trim() != '-' &&
                !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dirName) && // 日期格式
                !RegExp(r'^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}')
                    .hasMatch(dirName) && // 完整日期时间格式
                !RegExp(r'^\d{1,2}:\d{2}:\d{2}').hasMatch(dirName) && // 时间格式
                !dirName.contains('下载中心') &&
                !dirName.contains('飞蛋科技') &&
                !dirName.contains('ArduPilot固件') &&
                !RegExp(r'^[\d\s:.-]+$').hasMatch(dirName) && // 纯数字、空格、时间字符的组合
                !RegExp(r'^[-—]+$').hasMatch(dirName) && // 只有破折号的项
                dirName.length > 1 && // 至少2个字符
                dirName.startsWith('AET-')) {
              // 只保留以AET-开头的目录

              if (!directories.any((d) => d.name == dirName)) {
                directories.add(FirmwareDirectory(
                  name: dirName,
                  url: dirUrl,
                  size: dirSize,
                  date: dirDate,
                  path: dirPath,
                ));
              }
            }
          }
        }
      }

      // 如果还是为空，尝试更宽松的解析
      if (directories.isEmpty) {
        // 使用正则表达式直接从HTML中提取 ?dir= 链接
        final dirPattern = RegExp(r'href="(\?dir=[^"]+)"', multiLine: true);
        final matches = dirPattern.allMatches(htmlContent);

        for (final match in matches) {
          final href = match.group(1)!;
          if (href == '?dir=..' || href.contains('/../')) continue;

          final dirUrl = '$_baseUrl$href';
          final dirPath = href.replaceFirst('?dir=', '');
          final dirParts = dirPath.split('/');

          if (dirParts.isNotEmpty) {
            String dirName = Uri.decodeComponent(dirParts.last);

            // 进一步过滤
            if (dirName.isNotEmpty &&
                dirName != '..' &&
                dirName != '.' &&
                dirName != '-' &&
                dirName != '—' &&
                dirName.trim() != '-' &&
                !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dirName) && // 日期格式
                !RegExp(r'^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}')
                    .hasMatch(dirName) && // 完整日期时间格式
                !RegExp(r'^\d{1,2}:\d{2}:\d{2}').hasMatch(dirName) && // 时间格式
                !dirName.contains('下载中心') &&
                !dirName.contains('飞蛋科技') &&
                !dirName.contains('ArduPilot固件') &&
                !RegExp(r'^[\d\s:.-]+$').hasMatch(dirName) && // 纯数字、空格、时间字符的组合
                !RegExp(r'^[-—]+$').hasMatch(dirName) && // 只有破折号的项
                dirName.length > 1 && // 至少2个字符
                dirName.startsWith('AET-')) {
              // 只保留以AET-开头的目录

              // 从URL中提取完整路径（多级目录结构）
              String? dirPath;
              final dirParam = href.replaceFirst('?dir=', '');
              if (dirParam.isNotEmpty) {
                // 解码路径，显示完整的多级目录结构
                dirPath = Uri.decodeComponent(dirParam);
              }

              // 尝试从表格的其他列提取大小和日期信息（用于显示）
              String? dirSize;
              String? dirDate;

              // 从HTML中查找对应的表格行（通过href匹配）
              final matchingLink = document.querySelector('a[href="$href"]');
              if (matchingLink != null) {
                var parent = matchingLink.parent;
                while (parent != null && parent.localName != 'tr') {
                  parent = parent.parent;
                }

                if (parent != null) {
                  final cells = parent.querySelectorAll('td');
                  if (cells.length >= 2) {
                    dirSize = cells[1].text.trim();
                    if (dirSize.isEmpty || dirSize == '—' || dirSize == '-') {
                      dirSize = null;
                    }
                  }
                  if (cells.length >= 3) {
                    dirDate = cells[2].text.trim();
                    if (dirDate.isEmpty || dirDate == '—' || dirDate == '-') {
                      dirDate = null;
                    }
                  }
                }
              }

              if (!directories.any((d) => d.name == dirName)) {
                directories.add(FirmwareDirectory(
                  name: dirName,
                  url: dirUrl,
                  size: dirSize,
                  date: dirDate,
                  path: dirPath,
                ));
              }
            }
          }
        }
      }

      // 最终过滤：只保留以AET-开头的有效目录
      final validDirectories = directories.where((dir) {
        final name = dir.name.trim();

        // 调试：打印所有目录名
        debugPrint('🔍 [固件下载] 检查目录: "$name"');

        // 基本检查
        if (name.isEmpty || name.length < 4) {
          debugPrint('   ❌ 长度不足');
          return false;
        }

        // 必须以AET-开头
        if (!name.startsWith('AET-')) {
          debugPrint('   ❌ 不以AET-开头');
          return false;
        }

        // 排除明显无效的项
        if (name == '..' || name == '.' || name == '-' || name == '—') {
          debugPrint('   ❌ 是无效符号');
          return false;
        }

        // 排除包含特定文本的项
        if (name.contains('下载中心') ||
            name.contains('飞蛋科技') ||
            name.contains('ArduPilot固件')) {
          debugPrint('   ❌ 包含无效文本');
          return false;
        }

        // 排除日期格式（但允许AET-405A-WING这样的格式）
        if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(name) &&
            !name.startsWith('AET-')) {
          debugPrint('   ❌ 是日期格式');
          return false;
        }

        // 排除完整日期时间格式
        if (RegExp(r'\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}').hasMatch(name)) {
          debugPrint('   ❌ 包含日期时间');
          return false;
        }

        // 排除只有破折号的项
        if (RegExp(r'^[-—]+$').hasMatch(name)) {
          debugPrint('   ❌ 只有破折号');
          return false;
        }

        // 排除纯数字、空格、时间字符的组合（但不排除AET-405A-WING）
        // 这个正则只匹配完全由数字、空格、冒号、点、破折号组成的字符串
        if (RegExp(r'^[\d\s:.-]+$').hasMatch(name) &&
            !name.contains(RegExp(r'[A-Za-z]'))) {
          debugPrint('   ❌ 纯数字字符组合');
          return false;
        }

        debugPrint('   ✅ 通过所有检查');
        return true;
      }).toList();

      debugPrint(
          '✅ [固件下载] 找到 ${validDirectories.length} 个有效固件目录（过滤前: ${directories.length}）');
      for (final dir in validDirectories) {
        debugPrint('   - ${dir.name}');
      }

      // 如果过滤后为空，打印所有原始目录名用于调试
      if (validDirectories.isEmpty && directories.isNotEmpty) {
        debugPrint('⚠️ [固件下载] 所有目录都被过滤，原始目录列表:');
        for (final dir in directories) {
          debugPrint('   - "${dir.name}" (长度: ${dir.name.length})');
        }
      }

      return validDirectories;
    } catch (e) {
      debugPrint('❌ [固件下载] 获取目录列表失败: $e');
      rethrow;
    }
  }

  /// 获取指定目录下的内容（子目录和文件）
  /// [directoryUrl] 目录的完整URL
  /// 返回该目录下的子目录列表和固件文件列表
  Future<({List<FirmwareDirectory> subdirectories, List<FirmwareFile> files})>
      listDirectoryContents(String directoryUrl) async {
    try {
      debugPrint('📥 [固件下载] ========== 开始获取目录内容 ==========');
      debugPrint('📥 [固件下载] directoryUrl: $directoryUrl');

      final response = await _dio.get<String>(
        directoryUrl,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 15),
        ),
      );

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: 无法获取目录内容');
      }

      final htmlContent = response.data;
      if (htmlContent == null || htmlContent.isEmpty) {
        throw Exception('服务器返回空内容');
      }

      // 解析HTML
      final document = html_parser.parse(htmlContent);
      final subdirectories = <FirmwareDirectory>[];
      final files = <FirmwareFile>[];

      // 优先尝试从表格中解析
      final rows = document.querySelectorAll('tr');
      for (final row in rows) {
        final cells = row.querySelectorAll('td');
        if (cells.isEmpty) continue;

        final firstCell = cells.first;
        final link = firstCell.querySelector('a');
        if (link == null) continue;

        final href = link.attributes['href'];
        if (href == null || href.isEmpty) continue;

        // 处理目录链接（?dir=格式）
        if (href.startsWith('?dir=')) {
          // 跳过父目录
          if (href == '?dir=..' || href.contains('/../')) continue;

          // 构建完整的目录URL和路径
          String fullDirParam = '';
          String dirUrl = '';

          // 如果href是相对路径（如 ?dir=AET-405A-WING 或 ?dir=plane(固定翼、垂起固定翼)），需要基于当前directoryUrl构建完整路径
          final dirParam = href.replaceFirst('?dir=', '');
          debugPrint(
              '🔍 [固件下载] 解析目录链接: href=$href, dirParam=$dirParam, directoryUrl=$directoryUrl');

          if (directoryUrl.contains('?dir=')) {
            try {
              final uri = Uri.parse(directoryUrl);
              // queryParameters 返回的是解码后的字符串
              final currentDirParam = uri.queryParameters['dir'] ?? '';
              debugPrint('🔍 [固件下载] 当前路径: currentDirParam=$currentDirParam');

              // 构建完整路径：当前路径 + 子目录
              if (currentDirParam.isNotEmpty) {
                // 解码dirParam以检查是否是完整路径
                String decodedDirParam;
                try {
                  decodedDirParam = Uri.decodeComponent(dirParam);
                } catch (e) {
                  decodedDirParam = dirParam;
                }

                // 检查dirParam是否是完整路径（包含当前路径或更长）
                bool isFullPath = false;

                // 如果dirParam等于当前路径，说明是当前目录，应该跳过
                if (decodedDirParam == currentDirParam) {
                  debugPrint('🔍 [固件下载] dirParam等于当前路径，跳过: $decodedDirParam');
                  continue; // 跳过当前目录
                }

                // 检查是否是父目录（当前路径的任何父级，包括根级父级）
                final currentParts = currentDirParam.split('/');
                // 检查所有可能的父级路径（从直接父级到根级）
                for (int i = currentParts.length - 1; i > 0; i--) {
                  final parentPath = currentParts.sublist(0, i).join('/');
                  if (decodedDirParam == parentPath) {
                    debugPrint(
                        '🔍 [固件下载] dirParam是父目录（层级${currentParts.length - i}），跳过: $decodedDirParam');
                    continue; // 跳过父目录（使用外层循环的continue）
                  }
                }
                // 如果decodedDirParam是当前路径的某个父级，上面的循环会continue，这里不会执行
                // 但如果decodedDirParam不是父级，继续处理

                // 如果dirParam是完整路径（以当前路径开头），直接使用
                if (decodedDirParam.startsWith('$currentDirParam/')) {
                  isFullPath = true;
                  fullDirParam = dirParam; // 保持编码状态
                  debugPrint(
                      '🔍 [固件下载] dirParam是完整路径（以当前路径开头）: $decodedDirParam');
                } else if (dirParam.contains('/')) {
                  // dirParam包含/，可能是完整路径
                  // 检查是否是当前路径的一部分（父级或同级）
                  final dirParts = decodedDirParam.split('/');

                  // 如果dirParam的路径长度小于等于当前路径，可能是父级或同级，应该跳过
                  if (dirParts.length <= currentParts.length) {
                    // 检查是否是当前路径的前缀（父级）
                    bool isParent = true;
                    for (int i = 0; i < dirParts.length; i++) {
                      if (i >= currentParts.length ||
                          dirParts[i] != currentParts[i]) {
                        isParent = false;
                        break;
                      }
                    }
                    if (isParent) {
                      debugPrint(
                          '🔍 [固件下载] dirParam是父级路径，跳过: $decodedDirParam');
                      continue;
                    }
                  }

                  // 否则视为完整路径
                  isFullPath = true;
                  fullDirParam = dirParam;
                  debugPrint('🔍 [固件下载] dirParam包含/，视为完整路径: $dirParam');
                }

                if (!isFullPath) {
                  // dirParam是相对路径（如 plane(固定翼、垂起固定翼)）
                  // 注意：dirParam可能已经是编码的，也可能未编码
                  String decodedDirParam;
                  try {
                    decodedDirParam = Uri.decodeComponent(dirParam);
                    debugPrint(
                        '🔍 [固件下载] dirParam解码成功: "$dirParam" -> "$decodedDirParam"');
                  } catch (e) {
                    // 如果解码失败，说明dirParam可能包含特殊字符但未编码（如括号）
                    decodedDirParam = dirParam;
                    debugPrint(
                        '🔍 [固件下载] dirParam解码失败，直接使用: "$decodedDirParam"');
                  }

                  // 拼接路径：当前路径 + 子目录
                  // 然后分别编码每个部分，避免编码问题
                  final currentParts = currentDirParam.split('/');
                  final allParts = [...currentParts, decodedDirParam];
                  debugPrint('🔍 [固件下载] 路径部分: $allParts');

                  final encodedParts = allParts.map((part) {
                    try {
                      return Uri.encodeComponent(part);
                    } catch (e) {
                      debugPrint('⚠️ [固件下载] 编码部分失败: $part, 错误: $e');
                      return part;
                    }
                  }).toList();

                  fullDirParam = encodedParts.join('/');
                  debugPrint('🔍 [固件下载] 编码后完整路径: $fullDirParam');
                }
              } else {
                // 当前路径为空，dirParam就是完整路径
                try {
                  final decoded = Uri.decodeComponent(dirParam);
                  fullDirParam = Uri.encodeComponent(decoded);
                  debugPrint(
                      '🔍 [固件下载] 当前路径为空，编码dirParam: "$dirParam" -> "$fullDirParam"');
                } catch (e) {
                  fullDirParam = Uri.encodeComponent(dirParam);
                  debugPrint(
                      '🔍 [固件下载] 当前路径为空，直接编码dirParam: "$dirParam" -> "$fullDirParam"');
                }
              }

              // 构建URL：使用编码后的完整路径
              dirUrl = '$_baseUrl/?dir=$fullDirParam';
              debugPrint('✅ [固件下载] 构建目录URL成功: dirUrl=$dirUrl');
            } catch (e, stackTrace) {
              debugPrint('❌ [固件下载] URL构建失败: $e');
              debugPrint('❌ [固件下载] 堆栈: $stackTrace');
              debugPrint('❌ [固件下载] directoryUrl=$directoryUrl, href=$href');
              // 如果解析失败，直接使用href
              dirUrl = '$_baseUrl$href';
              fullDirParam = dirParam;
            }
          } else {
            // 如果directoryUrl不是?dir=格式，直接使用href
            dirUrl = '$_baseUrl$href';
            fullDirParam = dirParam;
            debugPrint('🔍 [固件下载] directoryUrl不是?dir=格式，直接使用href: $dirUrl');
          }

          String rawText = link.text.trim();

          // 提取目录名
          // 优先从href中提取（最准确），如果失败则从link.text提取
          String dirName = '';

          // 方法1：从href中提取目录名（最可靠）
          try {
            // 解码dirParam获取目录名
            String decodedDirParam;
            try {
              decodedDirParam = Uri.decodeComponent(dirParam);
            } catch (e) {
              decodedDirParam = dirParam;
            }

            // 如果dirParam是相对路径，直接使用
            if (!dirParam.contains('/')) {
              dirName = decodedDirParam;
            } else {
              // 如果是完整路径，取最后一部分
              final parts = decodedDirParam.split('/');
              if (parts.isNotEmpty) {
                dirName = parts.last;
              }
            }

            // 如果从href提取成功，使用它
            if (dirName.isNotEmpty && dirName != '..' && dirName != '.') {
              debugPrint('✅ [固件下载] 从href提取目录名: "$dirName" (href=$href)');
            } else {
              dirName = ''; // 重置，尝试其他方法
            }
          } catch (e) {
            debugPrint('⚠️ [固件下载] 从href提取目录名失败: $e');
          }

          // 方法2：如果从href提取失败，从link.text提取
          if (dirName.isEmpty) {
            dirName = extractAetNameFromLinkText(rawText) ?? '';
            if (dirName.isNotEmpty) {
              debugPrint('✅ [固件下载] 从文本提取目录名: "$dirName"');
            }
          }

          if (dirName.isEmpty ||
              dirName == '..' ||
              dirName == '.' ||
              dirName == '-' ||
              dirName == '—') {
            continue;
          }

          // 从完整路径中提取并解码路径（用于显示）
          String? dirPath;
          if (fullDirParam.isNotEmpty) {
            try {
              // 解码完整路径，显示多级目录结构
              dirPath = Uri.decodeComponent(fullDirParam);
            } catch (e) {
              // 如果解码失败，直接使用（可能已经是未编码的）
              dirPath = fullDirParam;
            }
          }

          debugPrint(
              '📁 [固件下载] 目录信息: name="$dirName", path="$dirPath", url="$dirUrl"');

          // 提取大小和日期
          String? dirSize;
          String? dirDate;
          if (cells.length >= 2) {
            dirSize = cells[1].text.trim();
            if (dirSize.isEmpty || dirSize == '—' || dirSize == '-') {
              dirSize = null;
            }
          }
          if (cells.length >= 3) {
            dirDate = cells[2].text.trim();
            if (dirDate.isEmpty || dirDate == '—' || dirDate == '-') {
              dirDate = null;
            }
          }

          // 避免重复添加（同时检查名称和路径）
          final isDuplicate = subdirectories.any((d) =>
              d.name == dirName &&
              (d.path == dirPath || (d.path == null && dirPath == null)));

          if (!isDuplicate) {
            subdirectories.add(FirmwareDirectory(
              name: dirName,
              url: dirUrl,
              size: dirSize,
              date: dirDate,
              path: dirPath,
            ));
            debugPrint('✅ [固件下载] 添加目录: "$dirName" (path: $dirPath)');
          } else {
            debugPrint('⚠️ [固件下载] 跳过重复目录: "$dirName" (path: $dirPath)');
          }
        }
        // 处理文件链接（.bin 或 .hex）
        else {
          final lowerHref = href.toLowerCase();
          if (lowerHref.endsWith('.bin') || lowerHref.endsWith('.hex')) {
            // 构建完整URL
            String fileUrl;
            if (href.startsWith('http')) {
              fileUrl = href;
            } else if (href.startsWith('/')) {
              fileUrl = '$_baseUrl$href';
            } else if (href.startsWith('?dir=')) {
              // href已经是?dir=格式，直接使用
              fileUrl = '$_baseUrl$href';
            } else if (href.startsWith('?file=')) {
              // href已经是?file=格式，直接使用
              fileUrl = '$_baseUrl$href';
            } else {
              // 相对路径，需要根据directoryUrl构建
              if (directoryUrl.contains('?dir=')) {
                try {
                  // 从directoryUrl中提取原始的dir参数（保持原始编码）
                  final dirIndex = directoryUrl.indexOf('?dir=');
                  final originalDirParam = dirIndex >= 0
                      ? directoryUrl
                          .substring(dirIndex + 5)
                          .split('&')
                          .first
                          .split('#')
                          .first
                      : '';

                  // 检查href是否已经包含路径（包含/）
                  final hrefContainsPath = href.contains('/');

                  String filePath;
                  if (originalDirParam.isEmpty) {
                    // 当前目录是根目录
                    if (hrefContainsPath) {
                      // href已经包含完整路径，直接使用
                      filePath = href;
                    } else {
                      // href只是文件名，需要编码
                      filePath = Uri.encodeComponent(href);
                    }
                  } else {
                    if (hrefContainsPath) {
                      // href包含路径，需要检查是否已经包含当前路径
                      try {
                        // 解码以检查路径关系
                        final decodedDirParam =
                            Uri.decodeComponent(originalDirParam);
                        final decodedHref = Uri.decodeComponent(href);

                        if (decodedHref.startsWith('$decodedDirParam/') ||
                            decodedHref == decodedDirParam) {
                          // href已经包含当前路径（或等于当前路径），直接使用href
                          filePath = href;
                        } else if (decodedHref.startsWith(decodedDirParam)) {
                          // href以当前路径开头但没有分隔符，直接使用href
                          filePath = href;
                        } else {
                          // href包含其他路径，直接使用（这已经是完整路径）
                          filePath = href;
                        }
                      } catch (e) {
                        // 解码失败，直接使用href（假设已经是正确编码的完整路径）
                        filePath = href;
                      }
                    } else {
                      // href只是文件名，需要拼接当前路径和文件名
                      // 注意：originalDirParam已经编码，只需确保分隔符正确
                      final dirParamWithSlash = originalDirParam.endsWith('/')
                          ? originalDirParam
                          : '$originalDirParam/';
                      final encodedFileName = Uri.encodeComponent(href);
                      filePath = '$dirParamWithSlash$encodedFileName';
                      debugPrint(
                          '🔧 [固件下载] 构建文件路径: originalDirParam=$originalDirParam, href=$href, filePath=$filePath');
                    }
                  }

                  // 构建直接路径格式的URL（不使用?file=参数）
                  // 格式：https://download.example.com/路径/文件名
                  fileUrl = '$_baseUrl/$filePath';
                  debugPrint(
                      '🔧 [固件下载] 构建文件URL: directoryUrl=$directoryUrl, href=$href, fileUrl=$fileUrl');
                } catch (e) {
                  debugPrint('⚠️ [固件下载] 构建文件URL失败: $e, 使用备用方法');
                  // 备用方法：如果href包含路径，直接使用
                  if (href.contains('/')) {
                    fileUrl = '$_baseUrl/$href';
                  } else {
                    // 如果href只是文件名，尝试从directoryUrl构建
                    if (directoryUrl.contains('?dir=')) {
                      try {
                        final dirIndex = directoryUrl.indexOf('?dir=');
                        final dirParam = dirIndex >= 0
                            ? directoryUrl
                                .substring(dirIndex + 5)
                                .split('&')
                                .first
                                .split('#')
                                .first
                            : '';
                        if (dirParam.isNotEmpty) {
                          final dirWithSlash =
                              dirParam.endsWith('/') ? dirParam : '$dirParam/';
                          fileUrl =
                              '$_baseUrl/$dirWithSlash${Uri.encodeComponent(href)}';
                        } else {
                          fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                        }
                      } catch (e2) {
                        fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                      }
                    } else {
                      fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                    }
                  }
                }
              } else {
                // directoryUrl不是?dir=格式，如果href包含路径则直接使用，否则拼接
                if (href.contains('/')) {
                  fileUrl = '$_baseUrl/$href';
                } else {
                  fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                }
              }
            }

            // 获取文件名
            String fileName = href;
            if (fileName.contains('/')) {
              fileName = fileName.split('/').last;
            }
            fileName = Uri.decodeComponent(fileName);

            // 提取大小和日期
            String? fileSize;
            String? fileDate;
            if (cells.length >= 2) {
              fileSize = cells[1].text.trim();
              if (fileSize.isEmpty || fileSize == '—' || fileSize == '-') {
                fileSize = null;
              }
            }
            if (cells.length >= 3) {
              fileDate = cells[2].text.trim();
              if (fileDate.isEmpty || fileDate == '—' || fileDate == '-') {
                fileDate = null;
              }
            }

            files.add(FirmwareFile(
              name: fileName,
              url: fileUrl,
              size: fileSize,
              date: fileDate,
            ));
          }
        }
      }

      // 如果表格解析没有结果，尝试从链接中解析
      if (subdirectories.isEmpty && files.isEmpty) {
        final links = document.querySelectorAll('a');
        for (final link in links) {
          final href = link.attributes['href'];
          if (href == null || href.isEmpty) continue;

          // 处理目录
          if (href.startsWith('?dir=') &&
              href != '?dir=..' &&
              !href.contains('/../')) {
            // 构建完整的目录URL和路径
            String fullDirParam = '';
            String dirUrl = '';

            final dirParam = href.replaceFirst('?dir=', '');
            if (directoryUrl.contains('?dir=')) {
              try {
                final uri = Uri.parse(directoryUrl);
                final currentDirParam = uri.queryParameters['dir'] ?? '';

                // 构建完整路径：当前路径 + 子目录
                if (currentDirParam.isNotEmpty) {
                  // 解码dirParam以检查是否是完整路径
                  String decodedDirParam;
                  try {
                    decodedDirParam = Uri.decodeComponent(dirParam);
                  } catch (e) {
                    decodedDirParam = dirParam;
                  }

                  // 如果dirParam等于当前路径，说明是当前目录，应该跳过
                  if (decodedDirParam == currentDirParam) {
                    debugPrint(
                        '🔍 [固件下载] 备用路径-dirParam等于当前路径，跳过: $decodedDirParam');
                    continue; // 跳过当前目录
                  }

                  // 检查是否是父目录（当前路径的任何父级，包括根级父级）
                  final currentParts = currentDirParam.split('/');
                  // 检查所有可能的父级路径（从直接父级到根级）
                  bool isParentPath = false;
                  for (int i = currentParts.length - 1; i > 0; i--) {
                    final parentPath = currentParts.sublist(0, i).join('/');
                    if (decodedDirParam == parentPath) {
                      debugPrint(
                          '🔍 [固件下载] 备用路径-dirParam是父目录（层级${currentParts.length - i}），跳过: $decodedDirParam');
                      isParentPath = true;
                      break;
                    }
                  }
                  if (isParentPath) {
                    continue; // 跳过父目录
                  }

                  // 如果dirParam是完整路径（以当前路径开头），直接使用
                  if (decodedDirParam.startsWith('$currentDirParam/')) {
                    fullDirParam = dirParam; // 保持编码状态
                    debugPrint(
                        '🔍 [固件下载] 备用路径-dirParam是完整路径（以当前路径开头）: $decodedDirParam');
                  } else if (dirParam.contains('/')) {
                    // dirParam包含/，可能是完整路径
                    // 检查是否是当前路径的一部分（父级或同级）
                    final dirParts = decodedDirParam.split('/');
                    final currentParts2 = currentDirParam.split('/');

                    // 如果dirParam的路径长度小于等于当前路径，可能是父级或同级，应该跳过
                    if (dirParts.length <= currentParts2.length) {
                      // 检查是否是当前路径的前缀（父级）
                      bool isParent = true;
                      for (int i = 0; i < dirParts.length; i++) {
                        if (i >= currentParts2.length ||
                            dirParts[i] != currentParts2[i]) {
                          isParent = false;
                          break;
                        }
                      }
                      if (isParent) {
                        debugPrint(
                            '🔍 [固件下载] 备用路径-dirParam是父级路径，跳过: $decodedDirParam');
                        continue;
                      }
                    }

                    // 否则视为完整路径
                    try {
                      fullDirParam = Uri.decodeComponent(dirParam);
                    } catch (e) {
                      fullDirParam = dirParam;
                    }
                    debugPrint('🔍 [固件下载] 备用路径-dirParam包含/，视为完整路径: $dirParam');
                  } else {
                    // 相对路径，先解码dirParam（如果已编码）
                    String decodedSubDir;
                    try {
                      decodedSubDir = Uri.decodeComponent(dirParam);
                    } catch (e) {
                      decodedSubDir = dirParam;
                    }
                    // 拼接路径，然后分别编码每个部分
                    final currentParts = currentDirParam.split('/');
                    final allParts = [...currentParts, decodedSubDir];
                    final encodedParts = allParts
                        .map((part) => Uri.encodeComponent(part))
                        .toList();
                    fullDirParam = encodedParts.join('/');
                    debugPrint(
                        '🔍 [固件下载] 备用路径-拼接相对路径: $currentDirParam + $decodedSubDir -> $fullDirParam');
                  }
                } else {
                  // 当前路径为空
                  try {
                    final decoded = Uri.decodeComponent(dirParam);
                    fullDirParam = Uri.encodeComponent(decoded);
                  } catch (e) {
                    fullDirParam = Uri.encodeComponent(dirParam);
                  }
                }

                dirUrl = '$_baseUrl/?dir=$fullDirParam';
                debugPrint(
                    '✅ [固件下载] 备用路径-构建目录URL: directoryUrl=$directoryUrl, href=$href, fullDirParam=$fullDirParam, dirUrl=$dirUrl');
              } catch (e, stackTrace) {
                debugPrint('❌ [固件下载] 备用路径-URL构建失败: $e');
                debugPrint('❌ [固件下载] 堆栈: $stackTrace');
                dirUrl = '$_baseUrl$href';
                fullDirParam = dirParam;
              }
            } else {
              dirUrl = '$_baseUrl$href';
              fullDirParam = dirParam;
            }

            // 解码路径用于显示和提取目录名
            String decodedPath;
            try {
              decodedPath = Uri.decodeComponent(fullDirParam);
            } catch (e) {
              decodedPath = fullDirParam;
            }

            final dirParts = decodedPath.split('/');
            if (dirParts.isNotEmpty) {
              String dirName = dirParts.last;
              if (dirName.isNotEmpty && dirName != '..' && dirName != '.') {
                // 避免重复添加
                final isDuplicate = subdirectories
                    .any((d) => d.name == dirName && d.path == decodedPath);

                if (!isDuplicate) {
                  subdirectories.add(FirmwareDirectory(
                    name: dirName,
                    url: dirUrl,
                    path: decodedPath,
                  ));
                  debugPrint(
                      '✅ [固件下载] 备用路径-添加目录: "$dirName" (path: $decodedPath)');
                } else {
                  debugPrint(
                      '⚠️ [固件下载] 备用路径-跳过重复目录: "$dirName" (path: $decodedPath)');
                }
              }
            }
          }
          // 处理文件
          else {
            final lowerHref = href.toLowerCase();
            if (lowerHref.endsWith('.bin') || lowerHref.endsWith('.hex')) {
              String fileUrl;
              if (href.startsWith('http')) {
                fileUrl = href;
              } else if (href.startsWith('/')) {
                fileUrl = '$_baseUrl$href';
              } else {
                if (directoryUrl.contains('?dir=')) {
                  try {
                    // 从directoryUrl中提取原始的dir参数（保持原始编码）
                    final dirIndex = directoryUrl.indexOf('?dir=');
                    final originalDirParam = dirIndex >= 0
                        ? directoryUrl
                            .substring(dirIndex + 5)
                            .split('&')
                            .first
                            .split('#')
                            .first
                        : '';

                    // 检查href是否已经包含路径
                    final hrefContainsPath = href.contains('/');
                    String filePath;

                    if (originalDirParam.isEmpty) {
                      // 当前目录是根目录
                      filePath =
                          hrefContainsPath ? href : Uri.encodeComponent(href);
                    } else {
                      if (hrefContainsPath) {
                        // href包含路径，需要检查是否已经包含当前路径
                        try {
                          final decodedDirParam =
                              Uri.decodeComponent(originalDirParam);
                          final decodedHref = Uri.decodeComponent(href);

                          if (decodedHref.startsWith('$decodedDirParam/') ||
                              decodedHref == decodedDirParam) {
                            // href已经包含当前路径，直接使用
                            filePath = href;
                          } else {
                            // href包含其他路径，直接使用（这已经是完整路径）
                            filePath = href;
                          }
                        } catch (e) {
                          // 解码失败，直接使用href
                          filePath = href;
                        }
                      } else {
                        // href只是文件名，拼接当前路径和文件名
                        final dirParamWithSlash = originalDirParam.endsWith('/')
                            ? originalDirParam
                            : '$originalDirParam/';
                        final encodedFileName = Uri.encodeComponent(href);
                        filePath = '$dirParamWithSlash$encodedFileName';
                      }
                    }

                    // 构建直接路径格式的URL（不使用?file=参数）
                    fileUrl = '$_baseUrl/$filePath';
                    debugPrint(
                        '🔧 [固件下载] 备用路径-构建文件URL: directoryUrl=$directoryUrl, href=$href, fileUrl=$fileUrl');
                  } catch (e) {
                    debugPrint('⚠️ [固件下载] 备用路径-构建文件URL失败: $e');
                    // 备用方法：如果href包含路径则直接使用，否则编码文件名
                    if (href.contains('/')) {
                      fileUrl = '$_baseUrl/$href';
                    } else {
                      fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                    }
                  }
                } else {
                  // directoryUrl不是?dir=格式
                  if (href.contains('/')) {
                    fileUrl = '$_baseUrl/$href';
                  } else {
                    fileUrl = '$_baseUrl/${Uri.encodeComponent(href)}';
                  }
                }
              }

              String fileName = href;
              if (fileName.contains('/')) {
                fileName = fileName.split('/').last;
              }
              fileName = Uri.decodeComponent(fileName);

              files.add(FirmwareFile(
                name: fileName,
                url: fileUrl,
              ));
            }
          }
        }
      }

      debugPrint(
          '✅ [固件下载] 找到 ${subdirectories.length} 个子目录，${files.length} 个固件文件');
      return (subdirectories: subdirectories, files: files);
    } catch (e) {
      debugPrint('❌ [固件下载] 获取目录内容失败: $e');
      rethrow;
    }
  }

  /// 获取指定目录下的固件文件列表（保留向后兼容）
  /// [directoryUrl] 目录的完整URL
  /// 返回该目录下的所有 .bin 和 .hex 文件
  Future<List<FirmwareFile>> listFirmwareFiles(String directoryUrl) async {
    // 使用新的 listDirectoryContents 函数
    final contents = await listDirectoryContents(directoryUrl);
    return contents.files;
  }

  /// 下载固件文件
  /// [fileUrl] 固件文件的完整URL
  /// [onProgress] 进度回调 (0.0-100.0)
  /// 返回下载后的文件路径
  Future<String> downloadFirmware(
    String fileUrl,
    Function(double progress) onProgress,
  ) async {
    try {
      // 获取临时目录
      final tempDir = await getTemporaryDirectory();

      // 从URL中提取文件名
      String fileName;
      String actualDownloadUrl = fileUrl;

      // 检查URL格式：直接路径格式（推荐）还是参数格式（?dir= 或 ?file=）
      if (!fileUrl.contains('?dir=') && !fileUrl.contains('?file=')) {
        // 直接路径格式：https://download.example.com/路径/文件名.hex
        // 直接从URL中提取文件名
        try {
          // 移除baseUrl部分，获取路径部分
          String pathPart = fileUrl;
          if (fileUrl.startsWith(_baseUrl)) {
            pathPart = fileUrl.substring(_baseUrl.length);
            // 移除开头的/
            if (pathPart.startsWith('/')) {
              pathPart = pathPart.substring(1);
            }
          }

          // 提取文件名（最后一个路径段）
          if (pathPart.contains('/')) {
            final pathParts = pathPart.split('/');
            fileName = pathParts.last;
          } else {
            fileName = pathPart;
          }

          // 解码文件名
          try {
            fileName = Uri.decodeComponent(fileName);
          } catch (e) {
            // 解码失败，使用原始值
            debugPrint('⚠️ [固件下载] 文件名解码失败: $e');
          }

          // 确保文件名只包含文件名部分（不包含路径）
          if (fileName.contains('/')) {
            fileName = fileName.split('/').last;
          }

          debugPrint('📁 [固件下载] 直接路径格式URL，提取的文件名: $fileName');
          debugPrint('📥 [固件下载] 开始下载: $fileUrl');

          // 直接使用URL，不需要转换
          actualDownloadUrl = fileUrl;
        } catch (e) {
          debugPrint('⚠️ [固件下载] 处理直接路径URL时出错: $e，尝试使用原始URL');
          // 如果处理失败，尝试从URL末尾提取文件名
          final uri = Uri.parse(fileUrl);
          final pathSegments = uri.pathSegments;
          if (pathSegments.isNotEmpty) {
            fileName = pathSegments.last;
            try {
              fileName = Uri.decodeComponent(fileName);
            } catch (e2) {
              // 忽略解码错误
            }
          } else {
            // 备用：从URL中提取最后一部分
            final parts = fileUrl.split('/');
            fileName = parts.isNotEmpty ? parts.last : 'firmware';
          }
          actualDownloadUrl = fileUrl;
        }
      } else if (fileUrl.contains('?dir=')) {
        // 如果URL是?dir=格式，需要转换为实际的文件下载URL
        try {
          // 手动解析URL，避免Uri.parse对混合编码的URL失败
          String? dirParam;
          final dirIndex = fileUrl.indexOf('?dir=');
          if (dirIndex >= 0) {
            final dirValue = fileUrl.substring(dirIndex + 5);
            // 移除可能的#或&后面的内容
            final endIndex = dirValue.indexOf('#');
            final endIndex2 = dirValue.indexOf('&');
            final actualEnd = endIndex >= 0 && endIndex2 >= 0
                ? (endIndex < endIndex2 ? endIndex : endIndex2)
                : (endIndex >= 0
                    ? endIndex
                    : (endIndex2 >= 0 ? endIndex2 : dirValue.length));
            dirParam = dirValue.substring(0, actualEnd);
          }

          if (dirParam != null && dirParam.isNotEmpty) {
            // 先尝试解码，可能需要多次解码（处理双重编码）
            String decodedPath = dirParam;
            int decodeAttempts = 0;
            const maxDecodeAttempts = 3;

            while (decodeAttempts < maxDecodeAttempts) {
              try {
                final previous = decodedPath;
                decodedPath = Uri.decodeComponent(decodedPath);
                // 如果解码后没有变化，说明已经解码完成
                if (previous == decodedPath) {
                  break;
                }
                decodeAttempts++;
                debugPrint(
                    '🔍 [固件下载] 解码尝试 $decodeAttempts: 长度 ${previous.length} -> ${decodedPath.length}');
              } catch (e) {
                // 如果解码失败，说明已经解码完成或无法解码
                debugPrint('⚠️ [固件下载] URL解码失败（尝试 $decodeAttempts），使用当前值: $e');
                break;
              }
            }

            final pathParts =
                decodedPath.split('/').where((p) => p.isNotEmpty).toList();

            // 改进的重复路径段检测
            // 方法1：检测连续重复的模式（如 A/B/A/B）
            // 方法2：检测编码后的路径段是否与前面的路径重复
            final cleanedParts = <String>[];
            for (int i = 0; i < pathParts.length; i++) {
              final part = pathParts[i];

              // 尝试解码当前段，检查是否与前面的路径重复
              String decodedPart = part;
              try {
                // 尝试解码（可能已经被编码）
                decodedPart = Uri.decodeComponent(part);
              } catch (e) {
                // 解码失败，使用原始值
                decodedPart = part;
              }

              bool isDuplicate = false;

              // 检查1：是否与前一个或前两个段形成重复模式
              if (i >= 2) {
                final prevSegment1 = pathParts[i - 2];
                final prevSegment2 = pathParts[i - 1];
                final currentSegment1 = pathParts[i - 1];
                final currentSegment2 = part;

                // 检查前两个段是否与当前两个段重复
                if (prevSegment1 == currentSegment1 &&
                    prevSegment2 == currentSegment2) {
                  isDuplicate = true;
                  debugPrint(
                      '⚠️ [固件下载] 检测到重复路径段（模式1）: $prevSegment1/$prevSegment2');
                }
              }

              // 检查2：如果当前段是编码的，尝试解码后检查是否与已构建的路径重复
              if (!isDuplicate && decodedPart != part) {
                // 当前段是编码的，解码后检查
                final currentPath = cleanedParts.join('/');
                if (currentPath.contains(decodedPart)) {
                  // 检查解码后的段是否是当前路径的一部分
                  final decodedParts = decodedPart.split('/');
                  if (decodedParts.length > 1) {
                    // 这是一个编码的路径，检查是否与前面的路径重复
                    final lastCleanedIndex =
                        cleanedParts.length - decodedParts.length;
                    if (lastCleanedIndex >= 0) {
                      bool matches = true;
                      for (int j = 0;
                          j < decodedParts.length && j < cleanedParts.length;
                          j++) {
                        if (lastCleanedIndex + j >= 0 &&
                            lastCleanedIndex + j < cleanedParts.length &&
                            cleanedParts[lastCleanedIndex + j] !=
                                decodedParts[j]) {
                          matches = false;
                          break;
                        }
                      }
                      if (matches) {
                        isDuplicate = true;
                        debugPrint('⚠️ [固件下载] 检测到重复路径段（模式2-编码）: $decodedPart');
                      }
                    }
                  }
                }
              }

              // 检查3：如果当前段是编码的路径（包含%），尝试提取文件名部分
              if (!isDuplicate && part.contains('%')) {
                // 可能是编码的完整路径，尝试提取最后一部分
                try {
                  final decodedFull = Uri.decodeComponent(part);
                  if (decodedFull.contains('/')) {
                    // 这是一个编码的路径，提取文件名部分
                    final fileOnly = decodedFull.split('/').last;
                    // 检查这个文件名是否已经作为路径的一部分
                    if (cleanedParts.isNotEmpty &&
                        cleanedParts.last.contains(fileOnly)) {
                      isDuplicate = true;
                      debugPrint('⚠️ [固件下载] 检测到重复路径段（模式3-文件名）: $fileOnly');
                    } else {
                      // 替换为只包含文件名
                      cleanedParts.add(fileOnly);
                      continue;
                    }
                  }
                } catch (e) {
                  // 解码失败，继续正常处理
                }
              }

              if (!isDuplicate) {
                cleanedParts.add(part);
              }
            }

            // 使用清理后的路径重新构建
            final finalPathParts =
                cleanedParts.isNotEmpty ? cleanedParts : pathParts;
            final cleanedPath = finalPathParts.join('/');

            // 从路径中提取文件名（只取最后一部分，并尝试解码）
            fileName = finalPathParts.last;

            // 多次尝试解码文件名（处理双重/多重编码）
            int fileNameDecodeAttempts = 0;
            const maxFileNameDecodeAttempts = 5;
            while (fileNameDecodeAttempts < maxFileNameDecodeAttempts &&
                (fileName.contains('%') || fileName.contains('/'))) {
              try {
                final previous = fileName;
                fileName = Uri.decodeComponent(fileName);

                // 如果解码后没有变化，说明已经解码完成
                if (previous == fileName) {
                  break;
                }

                fileNameDecodeAttempts++;
                debugPrint(
                    '🔍 [固件下载] 文件名解码尝试 $fileNameDecodeAttempts: 长度 ${previous.length} -> ${fileName.length}');

                // 如果解码后包含路径分隔符，提取最后一部分
                if (fileName.contains('/')) {
                  fileName = fileName.split('/').last;
                  debugPrint('📁 [固件下载] 从路径中提取文件名: $fileName');
                }

                // 如果文件名仍然很长（可能包含路径），尝试再次提取
                if (fileName.length > 100 && fileName.contains('固件')) {
                  // 可能是路径而不是文件名，尝试从末尾提取
                  final parts = fileName.split('/');
                  if (parts.length > 1) {
                    fileName = parts.last;
                    debugPrint('📁 [固件下载] 从长路径中提取文件名: $fileName');
                  }
                }
              } catch (e) {
                // 解码失败，可能已经解码完成
                debugPrint('⚠️ [固件下载] 文件名解码失败（尝试 $fileNameDecodeAttempts）: $e');
                break;
              }
            }

            // 确保文件名不包含路径分隔符
            if (fileName.contains('/')) {
              fileName = fileName.split('/').last;
            }

            // 最终清理：如果文件名仍然包含编码字符，再次尝试解码
            if (fileName.contains('%')) {
              try {
                final decoded = Uri.decodeComponent(fileName);
                if (decoded != fileName) {
                  fileName = decoded;
                  // 如果解码后又包含路径，提取最后部分
                  if (fileName.contains('/')) {
                    fileName = fileName.split('/').last;
                  }
                }
              } catch (e) {
                // 如果解码失败，保留原始值
                debugPrint('⚠️ [固件下载] 最终文件名解码失败: $e');
              }
            }

            // 确保文件名是合理的（不包含整个路径）
            if (fileName.length > 200) {
              // 文件名太长，可能是路径，尝试提取最后一部分
              final parts = fileName.split('/');
              if (parts.length > 1) {
                fileName = parts.last;
                debugPrint('📁 [固件下载] 文件名太长，提取最后部分: $fileName');
              } else {
                // 如果仍然很长，尝试从末尾截取（保留扩展名）
                final extension = fileName.split('.').last;
                if (fileName.length > 200) {
                  fileName = '${fileName.substring(0, 150)}.$extension';
                  debugPrint('📁 [固件下载] 文件名截断: $fileName');
                }
              }
            }

            debugPrint(
                '📁 [固件下载] 清理后的文件名: ${finalPathParts.last} -> $fileName');

            // 重新编码路径（每个部分单独编码，避免双重编码）
            // finalPathParts 已经是解码后的路径部分
            // 注意：Uri.encodeComponent 不会编码括号 ()，但服务器可能需要编码
            // 使用 Uri.encodeQueryComponent 或手动确保括号被编码
            // 但是文件名部分应该使用已经清理和解码的 fileName，而不是 finalPathParts.last
            final pathPartsForEncoding = finalPathParts.length > 1
                ? finalPathParts.sublist(0, finalPathParts.length - 1)
                : <String>[];
            final encodedPathParts = pathPartsForEncoding.map((part) {
              // Uri.encodeComponent 不会编码括号，需要手动处理
              // 或者使用更严格的编码方式
              String encoded = Uri.encodeComponent(part);
              // 手动编码括号（如果 Uri.encodeComponent 没有编码）
              encoded = encoded.replaceAll('(', '%28').replaceAll(')', '%29');
              return encoded;
            }).toList();
            // 添加已经清理的文件名（单独编码，也要处理括号）
            String encodedFileName = Uri.encodeComponent(fileName);
            encodedFileName =
                encodedFileName.replaceAll('(', '%28').replaceAll(')', '%29');
            encodedPathParts.add(encodedFileName);

            final encodedPath = encodedPathParts.join('/');
            debugPrint('🔍 [固件下载] 编码后的路径: $encodedPath');

            // 构建直接路径格式URL（根据正确的URL格式）
            // 格式：https://download.example.com/路径/文件名.hex
            final directPathUrl = '$_baseUrl/$encodedPath';

            debugPrint('🔧 [固件下载] 路径已清理: ${decodedPath} -> $cleanedPath');
            debugPrint('📁 [固件下载] 提取的文件名: $fileName');
            debugPrint('📁 [固件下载] 构建的直接路径URL: $directPathUrl');

            // 直接使用直接路径格式URL（根据正确的URL格式）
            String? validUrl;
            final testUrls = [
              directPathUrl, // 直接路径格式（正确格式）
            ];

            int? expectedFileSize; // 存储服务器上的文件大小
            for (final testUrl in testUrls) {
              try {
                debugPrint('🔍 [固件下载] 测试URL: $testUrl');
                final testResponse = await _dio.head(
                  testUrl,
                  options: Options(
                    followRedirects: true,
                    validateStatus: (status) => status != null && status < 400,
                    receiveTimeout: const Duration(seconds: 5),
                  ),
                );

                if (testResponse.statusCode == 200) {
                  validUrl = testUrl;
                  // 获取服务器上的文件大小（Content-Length）
                  final contentLength =
                      testResponse.headers.value('content-length');
                  if (contentLength != null) {
                    expectedFileSize = int.tryParse(contentLength);
                    debugPrint(
                        '📊 [固件下载] 服务器文件大小: ${expectedFileSize ?? 0} 字节');
                  }
                  debugPrint('✅ [固件下载] URL有效: $testUrl');
                  break;
                }
              } catch (e) {
                debugPrint('❌ [固件下载] URLTest failed: $testUrl, 错误: $e');
                continue;
              }
            }

            if (validUrl != null) {
              actualDownloadUrl = validUrl;
            } else {
              // 如果所有测试都失败，默认使用直接路径方式
              actualDownloadUrl = directPathUrl;
              debugPrint(
                  '⚠️ [固件下载] 所有URLTest failed，使用默认方式: $actualDownloadUrl');
            }
          } else {
            throw Exception('URL中缺少dir参数');
          }
        } catch (e) {
          debugPrint('❌ [固件下载] 解析?dir=格式URL失败: $e');
          throw Exception('无法解析文件URL: $fileUrl');
        }
      } else if (fileUrl.contains('?file=')) {
        // 处理?file=格式的URL，也需要检查路径重复
        try {
          // 手动解析URL，避免Uri.parse对混合编码的URL失败
          String? fileParam;
          final fileIndex = fileUrl.indexOf('?file=');
          if (fileIndex >= 0) {
            final fileValue = fileUrl.substring(fileIndex + 6);
            // 移除可能的#或&后面的内容
            final endIndex = fileValue.indexOf('#');
            final endIndex2 = fileValue.indexOf('&');
            final actualEnd = endIndex >= 0 && endIndex2 >= 0
                ? (endIndex < endIndex2 ? endIndex : endIndex2)
                : (endIndex >= 0
                    ? endIndex
                    : (endIndex2 >= 0 ? endIndex2 : fileValue.length));
            fileParam = fileValue.substring(0, actualEnd);
          }

          if (fileParam != null && fileParam.isNotEmpty) {
            // 先尝试解码，可能需要多次解码（处理双重编码）
            String decodedPath = fileParam;
            int decodeAttempts = 0;
            const maxDecodeAttempts = 3;

            while (decodeAttempts < maxDecodeAttempts) {
              try {
                final previous = decodedPath;
                decodedPath = Uri.decodeComponent(decodedPath);
                // 如果解码后没有变化，说明已经解码完成
                if (previous == decodedPath) {
                  break;
                }
                decodeAttempts++;
                debugPrint(
                    '🔍 [固件下载] ?file=解码尝试 $decodeAttempts: 长度 ${previous.length} -> ${decodedPath.length}');
              } catch (e) {
                // 如果解码失败，说明已经解码完成或无法解码
                debugPrint(
                    '⚠️ [固件下载] ?file=URL解码失败（尝试 $decodeAttempts），使用当前值: $e');
                break;
              }
            }

            final pathParts =
                decodedPath.split('/').where((p) => p.isNotEmpty).toList();

            // 改进的重复路径段检测（与?dir=格式相同的逻辑）
            final cleanedParts = <String>[];
            for (int i = 0; i < pathParts.length; i++) {
              final part = pathParts[i];

              bool isDuplicate = false;

              // 检查1：是否与前一个或前两个段形成重复模式
              if (i >= 2) {
                final prevSegment1 = pathParts[i - 2];
                final prevSegment2 = pathParts[i - 1];
                final currentSegment1 = pathParts[i - 1];
                final currentSegment2 = part;

                if (prevSegment1 == currentSegment1 &&
                    prevSegment2 == currentSegment2) {
                  isDuplicate = true;
                  debugPrint(
                      '⚠️ [固件下载] ?file=检测到重复路径段（模式1）: $prevSegment1/$prevSegment2');
                }
              }

              // 检查2：如果当前段是编码的路径，尝试提取文件名部分
              if (!isDuplicate && part.contains('%')) {
                try {
                  final decodedFull = Uri.decodeComponent(part);
                  if (decodedFull.contains('/')) {
                    final fileOnly = decodedFull.split('/').last;
                    if (cleanedParts.isNotEmpty &&
                        cleanedParts.last.contains(fileOnly)) {
                      isDuplicate = true;
                      debugPrint(
                          '⚠️ [固件下载] ?file=检测到重复路径段（模式2-文件名）: $fileOnly');
                    } else {
                      cleanedParts.add(fileOnly);
                      continue;
                    }
                  }
                } catch (e) {
                  // 解码失败，继续正常处理
                }
              }

              if (!isDuplicate) {
                cleanedParts.add(part);
              }
            }

            // 使用清理后的路径重新构建
            final finalPathParts =
                cleanedParts.isNotEmpty ? cleanedParts : pathParts;
            final cleanedPath = finalPathParts.join('/');

            // 从路径中提取文件名（只取最后一部分，并尝试解码）
            fileName = finalPathParts.last;

            // 多次尝试解码文件名（处理双重/多重编码，与?dir=格式相同的逻辑）
            int fileNameDecodeAttempts = 0;
            const maxFileNameDecodeAttempts = 5;
            while (fileNameDecodeAttempts < maxFileNameDecodeAttempts &&
                (fileName.contains('%') || fileName.contains('/'))) {
              try {
                final previous = fileName;
                fileName = Uri.decodeComponent(fileName);

                // 如果解码后没有变化，说明已经解码完成
                if (previous == fileName) {
                  break;
                }

                fileNameDecodeAttempts++;
                debugPrint(
                    '🔍 [固件下载] ?file=文件名解码尝试 $fileNameDecodeAttempts: 长度 ${previous.length} -> ${fileName.length}');

                // 如果解码后包含路径分隔符，提取最后一部分
                if (fileName.contains('/')) {
                  fileName = fileName.split('/').last;
                  debugPrint('📁 [固件下载] ?file=从路径中提取文件名: $fileName');
                }

                // 如果文件名仍然很长（可能包含路径），尝试再次提取
                if (fileName.length > 100 && fileName.contains('固件')) {
                  // 可能是路径而不是文件名，尝试从末尾提取
                  final parts = fileName.split('/');
                  if (parts.length > 1) {
                    fileName = parts.last;
                    debugPrint('📁 [固件下载] ?file=从长路径中提取文件名: $fileName');
                  }
                }
              } catch (e) {
                // 解码失败，可能已经解码完成
                debugPrint(
                    '⚠️ [固件下载] ?file=文件名解码失败（尝试 $fileNameDecodeAttempts）: $e');
                break;
              }
            }

            // 确保文件名不包含路径分隔符
            if (fileName.contains('/')) {
              fileName = fileName.split('/').last;
            }

            // 最终清理：如果文件名仍然包含编码字符，再次尝试解码
            if (fileName.contains('%')) {
              try {
                final decoded = Uri.decodeComponent(fileName);
                if (decoded != fileName) {
                  fileName = decoded;
                  // 如果解码后又包含路径，提取最后部分
                  if (fileName.contains('/')) {
                    fileName = fileName.split('/').last;
                  }
                }
              } catch (e) {
                // 如果解码失败，保留原始值
                debugPrint('⚠️ [固件下载] ?file=最终文件名解码失败: $e');
              }
            }

            // 确保文件名是合理的（不包含整个路径）
            if (fileName.length > 200) {
              // 文件名太长，可能是路径，尝试提取最后一部分
              final parts = fileName.split('/');
              if (parts.length > 1) {
                fileName = parts.last;
                debugPrint('📁 [固件下载] ?file=文件名太长，提取最后部分: $fileName');
              } else {
                // 如果仍然很长，尝试从末尾截取（保留扩展名）
                final extension = fileName.split('.').last;
                if (fileName.length > 200) {
                  fileName = '${fileName.substring(0, 150)}.$extension';
                  debugPrint('📁 [固件下载] ?file=文件名截断: $fileName');
                }
              }
            }

            debugPrint(
                '📁 [固件下载] ?file=清理后的文件名: ${finalPathParts.last} -> $fileName');

            // 重新编码路径并构建URL（每个部分单独编码，避免双重编码）
            // finalPathParts 已经是解码后的路径部分
            // 注意：Uri.encodeComponent 不会编码括号 ()，但服务器可能需要编码
            // 使用 Uri.encodeQueryComponent 或手动确保括号被编码
            // 但是文件名部分应该使用已经清理和解码的 fileName，而不是 finalPathParts.last
            final pathPartsForEncoding = finalPathParts.length > 1
                ? finalPathParts.sublist(0, finalPathParts.length - 1)
                : <String>[];
            final encodedPathParts = pathPartsForEncoding.map((part) {
              // Uri.encodeComponent 不会编码括号，需要手动处理
              String encoded = Uri.encodeComponent(part);
              // 手动编码括号（如果 Uri.encodeComponent 没有编码）
              encoded = encoded.replaceAll('(', '%28').replaceAll(')', '%29');
              return encoded;
            }).toList();
            // 添加已经清理的文件名（单独编码，也要处理括号）
            String encodedFileName = Uri.encodeComponent(fileName);
            encodedFileName =
                encodedFileName.replaceAll('(', '%28').replaceAll(')', '%29');
            encodedPathParts.add(encodedFileName);

            final encodedPath = encodedPathParts.join('/');
            // 转换为直接路径格式（不使用?file=参数）
            actualDownloadUrl = '$_baseUrl/$encodedPath';
            debugPrint('🔍 [固件下载] ?file=编码后的路径: $encodedPath');
            debugPrint('🔧 [固件下载] ?file=转换为直接路径格式: $actualDownloadUrl');

            debugPrint('🔧 [固件下载] ?file=路径已清理: ${decodedPath} -> $cleanedPath');
            debugPrint('📁 [固件下载] 提取的文件名: $fileName');
          } else {
            throw Exception('URL中缺少file参数');
          }
        } catch (e) {
          debugPrint('❌ [固件下载] 解析?file=格式URL失败: $e');
          throw Exception('无法解析文件URL: $fileUrl');
        }
      } else {
        // 从URL中提取文件名
        if (fileUrl.contains('/')) {
          fileName = fileUrl.split('/').last.split('?').first;
        } else {
          fileName = fileUrl;
        }
        fileName = Uri.decodeComponent(fileName);
      }

      // 清理文件名，确保只包含文件名（不包含路径）
      String sanitizedFileName = fileName;
      // 移除路径分隔符（如果文件名中还有）
      if (sanitizedFileName.contains('/')) {
        sanitizedFileName = sanitizedFileName.split('/').last;
      }
      // 移除可能的前缀
      sanitizedFileName =
          sanitizedFileName.replaceAll(RegExp(r'^firmware_'), '');
      // 确保文件名不为空
      if (sanitizedFileName.isEmpty) {
        sanitizedFileName = 'firmware.hex';
      }
      final savePath = path.join(tempDir.path, 'firmware_$sanitizedFileName');

      debugPrint('📥 [固件下载] 开始下载: $actualDownloadUrl');
      debugPrint('📁 [固件下载] 文件名: $sanitizedFileName');
      debugPrint('📁 [固件下载] 保存路径: $savePath');

      // 下载文件
      await _dio.download(
        actualDownloadUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            final progress = (received / total * 100).clamp(0.0, 100.0);
            onProgress(progress);
          }
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 5), // 固件文件可能较大，设置较长的超时时间
          followRedirects: true,
          validateStatus: (status) => status != null && status < 500, // 允许重定向
        ),
      );

      // 验证文件是否存在
      final file = File(savePath);
      if (!await file.exists()) {
        throw Exception('下载failed: 文件不存在');
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        throw Exception('下载failed: 文件大小为0');
      }

      // 验证文件大小是否与服务器上的文件大小一致
      int? expectedFileSize;
      try {
        final headResponse = await _dio.head(
          actualDownloadUrl,
          options: Options(
            followRedirects: true,
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        final contentLength = headResponse.headers.value('content-length');
        if (contentLength != null) {
          expectedFileSize = int.tryParse(contentLength);
        }
      } catch (e) {
        debugPrint('⚠️ [固件下载] 无法获取服务器文件大小: $e');
      }

      if (expectedFileSize != null && fileSize != expectedFileSize) {
        debugPrint(
            '❌ [固件下载] 文件大小不匹配: 下载=${fileSize}字节, 服务器=${expectedFileSize}字节');
        await file.delete(); // 删除不完整的文件
        throw Exception(
            '下载failed: 文件大小不匹配（下载: ${(fileSize / 1024).toStringAsFixed(1)} KB, 服务器: ${(expectedFileSize / 1024).toStringAsFixed(1)} KB）。文件可能下载不完整，请重新下载。');
      }

      // 如果是HEX文件，进行基本的格式验证
      if (sanitizedFileName.toLowerCase().endsWith('.hex')) {
        try {
          // 只读取文件的前几行进行验证，避免读取整个大文件
          final randomAccessFile = await file.open();
          try {
            final buffer = await randomAccessFile.read(1024); // 读取前1KB
            final hexContent = String.fromCharCodes(buffer);

            // 检查文件是否以:开头（Intel HEX格式）
            final firstLine = hexContent.split('\n').first.trim();
            final firstLinePreview = firstLine.length > 100
                ? '${firstLine.substring(0, 100)}...'
                : firstLine;

            debugPrint('🔍 [固件下载] HEX文件验证 - 第一行内容: "$firstLinePreview"');
            debugPrint('🔍 [固件下载] HEX文件验证 - 第一行长度: ${firstLine.length}');
            debugPrint(
                '🔍 [固件下载] HEX文件验证 - 是否以:开头: ${firstLine.startsWith(':')}');

            // 检查是否是HTML响应（常见错误页面特征）
            //
            // 只认真正不会出现在 Intel HEX 里的特征：'<'(0x3C) 不可能是 HEX 行内容。
            // 之前还判断 '404' / 'error' / 'not found' 这几个子串，但 HEX 是纯十六进制文本，
            // 数据段里出现 "4040" 这类组合极其常见（实测 INAV 的 inav_9.1.0_AETH743AIR.hex
            // 前 1KB 就命中 ...4040...），会把正常固件误判成错误页。
            final lowerHex = hexContent.toLowerCase();
            final looksLikeHtml = lowerHex.contains('<!doctype') ||
                lowerHex.contains('<html');
            if (looksLikeHtml) {
              debugPrint('❌ [固件下载] HEX文件格式无效: 下载的内容似乎是HTML错误页面');
              debugPrint(
                  '❌ [固件下载] 文件前200字符: ${hexContent.substring(0, hexContent.length > 200 ? 200 : hexContent.length)}');
              await file.delete();
              throw Exception('下载failed: 服务器返回了错误页面而不是HEX文件。URL可能不正确，请检查文件路径。');
            }

            if (firstLine.isEmpty || !firstLine.startsWith(':')) {
              debugPrint('❌ [固件下载] HEX文件格式无效: 第一行不是有效的HEX记录');
              debugPrint(
                  '❌ [固件下载] 文件前500字符: ${hexContent.substring(0, hexContent.length > 500 ? 500 : hexContent.length)}');

              // 尝试检查是否是其他格式的文件
              if (firstLine.toLowerCase().startsWith('http')) {
                throw Exception('下载failed: 下载的内容似乎是重定向URL而不是文件内容。请检查下载URL。');
              } else if (firstLine.toLowerCase().contains('<!') ||
                  firstLine.toLowerCase().contains('html')) {
                throw Exception('下载failed: 下载的内容是HTML页面而不是HEX文件。URL可能不正确。');
              } else {
                throw Exception('下载failed: HEX文件格式无效。文件可能损坏，请重新下载。');
              }
            }
            debugPrint('✅ [固件下载] HEX文件格式验证通过（前1KB检查）');
          } finally {
            await randomAccessFile.close();
          }
        } catch (e) {
          if (e.toString().contains('下载失败')) {
            rethrow;
          }
          debugPrint('⚠️ [固件下载] HEX文件格式验证时出错: $e');
        }
      }

      debugPrint(
          '✅ [固件下载] 下载完成: $savePath (${(fileSize / 1024).toStringAsFixed(1)} KB)');

      return savePath;
    } catch (e) {
      debugPrint('❌ [固件下载] 下载失败: $e');
      rethrow;
    }
  }
}
