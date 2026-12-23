import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

/// 全文件扫描结果（不保留每条 [DataFlashEntry]，节省内存）
class DataFlashScanSummary {
  const DataFlashScanSummary({
    required this.fileSizeBytes,
    required this.totalMessages,
    required this.messageTypeCounts,
    this.firstRateMessageIndex1Based,
  });

  final int fileSizeBytes;
  final int totalMessages;
  final Map<String, int> messageTypeCounts;

  /// 成功解析的第几条消息为 RATE（从 1 计）；无 RATE 则为 null
  final int? firstRateMessageIndex1Based;
}

/// ArduPilot DataFlash格式解析器
/// 参考Mission Planner的BinaryLog.cs实现
class DataFlashParser {
  /// 安全地将字节序列转换为UTF-8字符串
  /// 处理无效的UTF-8序列，避免抛出异常
  static String _safeStringFromCharCodes(List<int> bytes, {int? end}) {
    try {
      final codes = end != null ? bytes.sublist(0, end) : bytes;
      // 过滤掉无效的UTF-8字节（0x80-0xFF中无效的序列）
      final validCodes = <int>[];
      for (int i = 0; i < codes.length; i++) {
        final byte = codes[i];
        // ASCII字符 (0x00-0x7F) 总是有效的
        if (byte <= 0x7F) {
          validCodes.add(byte);
        } else {
          // 对于非ASCII字符，检查是否是有效的UTF-8序列
          // 简化处理：只接受可打印的ASCII扩展字符，其他替换为'?'
          if (byte >= 0x80 && byte <= 0xFF) {
            // 对于二进制日志中的非文本数据，使用替换字符
            validCodes.add(0x3F); // '?'
          } else {
            validCodes.add(byte);
          }
        }
      }
      return String.fromCharCodes(validCodes).trim();
    } catch (e) {
      // 如果仍然失败，返回替换字符
      return '?';
    }
  }

  // 二进制日志文件头
  static const int HEAD_BYTE1 = 0xA3; // 163
  static const int HEAD_BYTE2 = 0x95; // 149

  // FMT消息类型
  static const int FMT_MESSAGE_TYPE = 0x80; // 128

  // FMT消息格式定义缓存（按消息类型ID索引）
  static final Map<int, _FmtDefinition> _fmtDefinitions = {};

  // 消息类型名称缓存（按消息类型ID索引）
  static final Map<int, String> _messageTypeNames = {};

  /// 解析.bin文件
  /// 返回解析后的数据条目列表
  static Future<List<DataFlashEntry>> parseFile(File file) async {
    final bytes = await file.readAsBytes();
    return parseBytes(bytes);
  }

  /// 全文件扫描：统计各消息类型条数，不保留 [DataFlashEntry] 列表（适合大 .bin）。
  static Future<DataFlashScanSummary> scanFileMessageTypeSummary(
      File file) async {
    final counts = <String, int>{};
    int totalMessages = 0;
    int? firstRateMessageIndex1Based;
    final stat = await file.stat();
    final totalBytes = stat.size;

    await forEachParsedEntry(
      file,
      onParsed: (entry) {
        totalMessages++;
        counts[entry.messageType] = (counts[entry.messageType] ?? 0) + 1;
        if (firstRateMessageIndex1Based == null &&
            entry.messageType == 'RATE') {
          firstRateMessageIndex1Based = totalMessages;
        }
      },
    );

    return DataFlashScanSummary(
      fileSizeBytes: totalBytes,
      totalMessages: totalMessages,
      messageTypeCounts: counts,
      firstRateMessageIndex1Based: firstRateMessageIndex1Based,
    );
  }

  /// 流式解析.bin文件（边解析边回调）
  /// [onProgress] 进度回调，参数为 (已解析字节数, 总字节数, 已解析条目数)
  /// [onEntry] 每解析一个条目时回调
  static Future<List<DataFlashEntry>> parseFileStream(
    File file, {
    void Function(int bytesParsed, int totalBytes, int entriesCount)?
        onProgress,
    void Function(DataFlashEntry entry)? onEntry,
  }) async {
    final entries = <DataFlashEntry>[];
    await forEachParsedEntry(
      file,
      onParsed: (entry) {
        entries.add(entry);
        onEntry?.call(entry);
      },
      onProgress: (bytesParsed, totalBytes, messageCount) {
        onProgress?.call(bytesParsed, totalBytes, messageCount);
      },
    );
    final stat = await file.stat();
    debugPrint(
        '📊 [DataFlashParser] 流式解析完成: ${entries.length} 条消息，文件大小: ${stat.size} 字节');
    return entries;
  }

  /// 分块读取并逐条解析；[onProgress] 的第三参为已成功解析的消息条数（从 1 递增）。
  /// 不累积全量 [DataFlashEntry] 列表，适合大日志上只做统计或按需抽取（如 PID 用 PARM/RATE）。
  static Future<void> forEachParsedEntry(
    File file, {
    required void Function(DataFlashEntry entry) onParsed,
    void Function(int bytesParsed, int totalBytes, int messageCount)?
        onProgress,
  }) async {
    final stat = await file.stat();
    final totalBytes = stat.size;

    _fmtDefinitions.clear();
    _messageTypeNames.clear();

    final randomAccessFile = await file.open();
    final buffer = <int>[];
    int bytesParsed = 0;
    int parseOffset = 0;
    int messageCount = 0;

    try {
      const chunkSize = 64 * 1024;

      while (bytesParsed < totalBytes) {
        final remaining = totalBytes - bytesParsed;
        final readSize = remaining > chunkSize ? chunkSize : remaining;
        final chunk = await randomAccessFile.read(readSize);

        if (chunk.isEmpty) break;

        buffer.addAll(chunk);
        bytesParsed += chunk.length;

        final bytesList = Uint8List.fromList(buffer);

        while (parseOffset < buffer.length) {
          final expectedLength = _expectedBinaryMessageLength(
            bytesList,
            parseOffset,
          );
          if (expectedLength == null) {
            // A valid header is present but the full record has not arrived in
            // this chunk yet. Keep the bytes and continue after the next read.
            break;
          }
          if (expectedLength == 0) {
            parseOffset++;
            continue;
          }
          if (parseOffset + expectedLength > bytesList.length) {
            break;
          }

          final entry = _parseBinaryMessage(bytesList, parseOffset);
          if (entry != null) {
            messageCount++;
            onParsed(entry);
            parseOffset = entry.nextOffset;
            onProgress?.call(bytesParsed, totalBytes, messageCount);
          } else {
            parseOffset++;
            if (parseOffset >= buffer.length) break;
          }
        }

        if (parseOffset > 0) {
          buffer.removeRange(0, parseOffset);
          parseOffset = 0;
        }

        onProgress?.call(bytesParsed, totalBytes, messageCount);
      }

      if (buffer.isNotEmpty) {
        final bytesList = Uint8List.fromList(buffer);

        while (parseOffset < buffer.length) {
          final expectedLength = _expectedBinaryMessageLength(
            bytesList,
            parseOffset,
          );
          if (expectedLength == null) {
            break;
          }
          if (expectedLength == 0) {
            parseOffset++;
            continue;
          }
          if (parseOffset + expectedLength > bytesList.length) {
            break;
          }

          final entry = _parseBinaryMessage(bytesList, parseOffset);
          if (entry != null) {
            messageCount++;
            onParsed(entry);
            parseOffset = entry.nextOffset;
            onProgress?.call(bytesParsed, totalBytes, messageCount);
          } else {
            parseOffset++;
            if (parseOffset >= buffer.length) break;
          }
        }
      }
    } finally {
      await randomAccessFile.close();
    }
  }

  /// Returns the full binary record length including the two sync bytes and
  /// message type. `null` means the current chunk ends in the middle of an
  /// otherwise recognizable record; `0` means the byte at [offset] is not a
  /// parseable record start and can be skipped.
  static int? _expectedBinaryMessageLength(Uint8List bytes, int offset) {
    if (offset + 2 > bytes.length) return null;
    if (bytes[offset] != HEAD_BYTE1 || bytes[offset + 1] != HEAD_BYTE2) {
      return 0;
    }
    if (offset + 3 > bytes.length) return null;

    final messageTypeId = bytes[offset + 2];
    if (messageTypeId == FMT_MESSAGE_TYPE) {
      return 89;
    }

    final fmt = _fmtDefinitions[messageTypeId];
    if (fmt == null) {
      return 0;
    }
    return fmt.length;
  }

  /// 解析字节数据
  static List<DataFlashEntry> parseBytes(Uint8List bytes) {
    _fmtDefinitions.clear();
    _messageTypeNames.clear();
    return _parseBytesInternal(bytes);
  }

  /// 解析字节数据（内部实现，支持流式回调）
  static List<DataFlashEntry> _parseBytesInternal(
    Uint8List bytes, {
    void Function(DataFlashEntry entry)? onEntry,
  }) {
    final entries = <DataFlashEntry>[];
    int offset = 0;

    // 统计消息类型
    final messageTypeCounts = <String, int>{};

    // 检测是否为二进制格式（检查文件头 0xA3 0x95，ArduPilot DataFlash）
    if (bytes.length >= 4) {
      debugPrint(
          '📄 [DataFlashParser] 文件前 4 字节: 0x${bytes[0].toRadixString(16)} 0x${bytes[1].toRadixString(16)} 0x${bytes[2].toRadixString(16)} 0x${bytes[3].toRadixString(16)}');
    }
    bool isBinary = false;
    if (bytes.length >= 2) {
      isBinary = (bytes[0] == HEAD_BYTE1 && bytes[1] == HEAD_BYTE2);
    }

    if (!isBinary) {
      debugPrint(
          '⚠️ [DataFlashParser] 未检测到 ArduPilot DataFlash 文件头（期望 0xA3 0x95），可能为 INAV Blackbox 或其他格式');
      return entries;
    }

    debugPrint('✅ [DataFlashParser] 检测到二进制格式（文件头: 0xA3 0x95）');

    int consecutiveFailures = 0;
    const maxConsecutiveFailures = 100;

    while (offset < bytes.length) {
      // 查找消息头（0xA3 0x95）
      final entry = _parseBinaryMessage(bytes, offset);
      if (entry != null) {
        entries.add(entry);
        messageTypeCounts[entry.messageType] =
            (messageTypeCounts[entry.messageType] ?? 0) + 1;
        offset = entry.nextOffset;
        consecutiveFailures = 0;
        // 流式回调
        onEntry?.call(entry);
      } else {
        // 无法解析，跳过1字节继续
        offset++;
        consecutiveFailures++;

        if (consecutiveFailures > maxConsecutiveFailures && entries.isEmpty) {
          debugPrint('⚠️ [DataFlashParser] 连续解析失败，可能不是有效的DataFlash格式');
          break;
        }
      }

      if (offset >= bytes.length) {
        break;
      }
    }

    debugPrint(
        '📊 [DataFlashParser] 解析完成: ${entries.length} 条消息，文件大小: ${bytes.length} 字节');
    // 输出前10个最常见的消息类型
    final sortedTypes = messageTypeCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    debugPrint('📊 [DataFlashParser] 消息类型统计（前10）:');
    for (int i = 0; i < sortedTypes.length && i < 10; i++) {
      final entry = sortedTypes[i];
      debugPrint('   ${entry.key}: ${entry.value}');
    }

    return entries;
  }

  /// 解析二进制格式消息
  /// 格式：0xA3 0x95 [消息类型byte] [消息体]
  static DataFlashEntry? _parseBinaryMessage(Uint8List bytes, int offset) {
    if (offset + 3 > bytes.length) return null;

    // 检查文件头
    if (bytes[offset] != HEAD_BYTE1 || bytes[offset + 1] != HEAD_BYTE2) {
      return null;
    }

    // 读取消息类型（第3字节）
    final messageTypeId = bytes[offset + 2];

    // 获取消息类型名称
    String messageTypeName;
    if (_messageTypeNames.containsKey(messageTypeId)) {
      messageTypeName = _messageTypeNames[messageTypeId]!;
    } else {
      // 未知消息类型，使用ID作为名称
      messageTypeName = 'UNKNOWN_$messageTypeId';
    }

    // 获取FMT定义
    final fmt = _fmtDefinitions[messageTypeId];

    if (fmt == null && messageTypeId != FMT_MESSAGE_TYPE) {
      // 没有FMT定义，无法解析（FMT消息本身除外）
      // 跳过这个消息（读取长度字段来跳过）
      if (offset + 3 < bytes.length) {
        // 尝试读取长度字段（FMT定义中的length字段）
        // 如果没有FMT，我们无法知道长度，只能跳过
        return null;
      }
      return null;
    }

    // 确定消息体长度
    int messageBodyLength;
    if (messageTypeId == FMT_MESSAGE_TYPE) {
      // FMT消息：固定长度（不包括头部3字节）
      // FMT结构：type(1) + length(1) + name(4) + format(16) + labels(64) = 86字节
      messageBodyLength = 86;
    } else if (fmt != null) {
      // 使用FMT定义的长度（不包括头部3字节）
      messageBodyLength = fmt.length - 3;
    } else {
      return null; // 无法确定长度
    }

    // 检查是否有足够的数据
    if (offset + 3 + messageBodyLength > bytes.length) {
      return null; // 数据不完整
    }

    // 读取消息体
    final messageBody =
        bytes.sublist(offset + 3, offset + 3 + messageBodyLength);

    // 解析消息体
    final data =
        _parseMessageBody(messageTypeId, messageTypeName, messageBody, fmt);

    // 提取时间戳
    int timestamp = 0;
    if (data.containsKey('TimeMS')) {
      final timeMs = data['TimeMS'] as int;
      if (timeMs > 0 && timeMs < 4294967295) {
        timestamp = timeMs * 1000; // 转换为微秒
      }
    } else if (data.containsKey('TimeUS')) {
      final timeUs = data['TimeUS'] as int;
      if (timeUs > 0 && timeUs < 4294967295000) {
        timestamp = timeUs;
      }
    } else if (data.containsKey('Time')) {
      final time = data['Time'] as int;
      if (time > 0 && time < 4294967295000) {
        timestamp = time;
      }
    }

    return DataFlashEntry(
      messageType: messageTypeName,
      timestamp: timestamp,
      data: data,
      nextOffset: offset + 3 + messageBodyLength,
    );
  }

  /// 解析消息体
  static Map<String, dynamic> _parseMessageBody(
    int messageTypeId,
    String messageTypeName,
    Uint8List body,
    _FmtDefinition? fmt,
  ) {
    final data = <String, dynamic>{};

    if (messageTypeId == FMT_MESSAGE_TYPE) {
      // 解析FMT消息
      return _parseFMT(body, data);
    }

    if (fmt == null) {
      // 没有FMT定义，无法解析
      return data;
    }

    // 使用FMT定义解析消息
    return _parseWithFMT(body, fmt, data);
  }

  /// 解析FMT消息（格式定义消息）
  static Map<String, dynamic> _parseFMT(
      Uint8List body, Map<String, dynamic> data) {
    if (body.length < 86) return data;

    // FMT消息格式（参考Mission Planner的log_Format结构）：
    // type (uint8_t, 1字节)
    // length (uint8_t, 1字节)
    // name (char[4], 4字节)
    // format (char[16], 16字节)
    // labels (char[64], 64字节)

    int offset = 0;
    final type = _readUint8(body, offset);
    offset += 1;
    final length = _readUint8(body, offset);
    offset += 1;

    // 读取消息名称（4字节，以null结尾）
    final nameBytes = body.sublist(offset, offset + 4);
    final nameEnd = nameBytes.indexOf(0);
    final name = nameEnd >= 0
        ? _safeStringFromCharCodes(nameBytes.sublist(0, nameEnd))
        : _safeStringFromCharCodes(nameBytes);
    offset += 4;

    // 读取格式字符串（16字节）
    final formatBytes = body.sublist(offset, offset + 16);
    final formatEnd = formatBytes.indexOf(0);
    final format = formatEnd >= 0
        ? _safeStringFromCharCodes(formatBytes.sublist(0, formatEnd))
        : _safeStringFromCharCodes(formatBytes);
    offset += 16;

    // 读取字段标签（64字节）
    final labelsBytes = body.sublist(offset, offset + 64);
    final labelsEnd = labelsBytes.indexOf(0);
    final labels = labelsEnd >= 0
        ? _safeStringFromCharCodes(labelsBytes.sublist(0, labelsEnd))
        : _safeStringFromCharCodes(labelsBytes);
    offset += 64;

    // 缓存FMT定义
    // 注意：labels可能包含空格，需要trim
    final fieldNames = labels
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    _fmtDefinitions[type] = _FmtDefinition(
      type: type,
      length: length,
      name: name,
      format: format,
      labels: fieldNames,
    );

    // 调试：GPS消息的labels
    if (name == 'GPS') {
      final expectedBytes = _calculateExpectedBytes(format);
      debugPrint(
          '🔍 [DataFlashParser] GPS labels解析: ${fieldNames.length} 个字段: ${fieldNames.join(", ")}');
      debugPrint(
          '🔍 [DataFlashParser] GPS format: "$format" (${format.length} 个字符)');
      debugPrint(
          '🔍 [DataFlashParser] GPS length: $length 字节（包括3字节头部），消息体预期=${expectedBytes}字节');

      // 验证 format 字符数与 labels 数量是否匹配
      final formatCharCount =
          format.replaceAll(' ', '').replaceAll('\0', '').length;
      if (formatCharCount != fieldNames.length) {
        debugPrint(
            '⚠️ [DataFlashParser] GPS format字符数($formatCharCount)与labels数量(${fieldNames.length})不匹配！');
      }
    }

    // 缓存消息类型名称
    _messageTypeNames[type] = name;

    debugPrint(
        '✅ [DataFlashParser] 解析FMT消息: $name (Type: $type, Length: $length, Format: $format)');

    data['Type'] = type;
    data['Length'] = length;
    data['Name'] = name;
    data['Format'] = format;
    data['Labels'] = labels;

    return data;
  }

  /// 计算格式字符串所需的字节数
  static int _calculateExpectedBytes(String format) {
    int totalBytes = 0;
    for (int i = 0; i < format.length; i++) {
      final char = format[i];
      if (char == ' ' || char == '\0') continue;

      switch (char) {
        case 'Q':
          totalBytes += 8;
          break; // uint64_t
        case 'q':
          totalBytes += 8;
          break; // int64_t
        case 'g':
          totalBytes += 2;
          break; // float16
        case 'I':
        case 'i':
        case 'L':
          totalBytes += 4;
          break; // uint32_t/int32_t
        case 'H':
        case 'h':
          totalBytes += 2;
          break; // uint16_t/int16_t
        case 'C':
          totalBytes += 2;
          break; // uint16_t * 100
        case 'c':
          totalBytes += 2;
          break; // int16_t * 100 (MP源码：2字节)
        case 'f':
          totalBytes += 4;
          break; // float
        case 'E':
          totalBytes += 4;
          break; // uint32_t * 100 (MP源码：4字节)
        case 'd':
          totalBytes += 8;
          break; // double
        case 'e':
          totalBytes += 4;
          break; // int32_t * 100 (MP源码：4字节)
        case 'b':
        case 'B':
        case 'M':
          totalBytes += 1;
          break; // int8_t/uint8_t
        case 'n':
          totalBytes += 4;
          break; // char[4]
        case 'N':
          totalBytes += 16;
          break; // char[16]
        case 'Z':
          totalBytes += 64;
          break; // char[64]
        case 'a':
          totalBytes += 64;
          break; // int16_t[32]
        default:
          // 未知格式字符，记录警告但继续
          break;
      }
    }
    return totalBytes;
  }

  /// 获取格式字符对应的字节数
  static int _getFormatCharSize(String formatChar) {
    switch (formatChar) {
      case 'Q':
        return 8; // uint64_t
      case 'q':
        return 8; // int64_t
      case 'g':
        return 2; // float16
      case 'I':
      case 'i':
      case 'L':
        return 4; // uint32_t/int32_t
      case 'H':
      case 'h':
        return 2; // uint16_t/int16_t
      case 'C':
        return 2; // uint16_t * 100
      case 'c':
        return 2; // int16_t * 100 (MP源码：2字节)
      case 'f':
        return 4; // float
      case 'E':
        return 4; // uint32_t * 100 (MP源码：4字节)
      case 'd':
        return 8; // double
      case 'e':
        return 4; // int32_t * 100 (MP源码：4字节)
      case 'b':
      case 'B':
      case 'M':
        return 1; // int8_t/uint8_t
      case 'n':
        return 4; // char[4]
      case 'N':
        return 16; // char[16]
      case 'Z':
        return 64; // char[64]
      case 'a':
        return 64; // int16_t[32]
      default:
        return 0;
    }
  }

  /// 使用FMT定义解析消息
  static Map<String, dynamic> _parseWithFMT(
    Uint8List body,
    _FmtDefinition fmt,
    Map<String, dynamic> data,
  ) {
    int offset = 0;
    final format = fmt.format;
    final labels = fmt.labels;

    // 注意：按照MP源码逻辑，直接使用FMT定义的length字段，不进行基于format字符串的验证
    // MP源码：byte[] data = new byte[size - 3]; (size是FMT中的length)
    // 消息体大小已经在_parseBinaryMessage中根据fmt.length - 3确定，这里直接解析即可

    // 解析格式字符串（如 "QBBIHBcLLeffffB"）
    // 按照MP源码（BinaryLog.cs）的GetObjectFromMessage方法解析
    // Q = uint64_t, I = uint32_t, i = int32_t, H = uint16_t, h = int16_t
    // f = float, d = double, c = int16_t * 100, C = uint16_t * 100
    // e = int32_t * 100, E = uint32_t * 100, L = int32_t / 1e7 (lat/lon)
    // b = int8_t, B = uint8_t

    int labelIndex = 0;
    // 注意：labels的第一个字段通常是TimeUS，但格式字符串的第一个字符也是Q (TimeUS)
    // 所以labelIndex和format索引应该同步

    // 调试：GPS消息的特殊处理
    bool isGPS = fmt.name == 'GPS';
    int gpsDebugCount = 0;

    // 解析格式字符串，直到数据用完
    // 注意：如果实际消息体长度小于预期长度，只解析实际存在的字段
    for (int i = 0; i < format.length; i++) {
      // 检查是否还有数据
      if (offset >= body.length) {
        // 数据已用完，停止解析
        if (isGPS && gpsDebugCount < 2) {
          debugPrint(
              '🔍 [DataFlashParser] GPS消息数据已用完: offset=$offset, body.length=${body.length}, formatIndex=$i');
          gpsDebugCount++;
        }
        break;
      }

      final formatChar = format[i];

      // 跳过空格和空字符
      if (formatChar == ' ' || formatChar == '\0') {
        continue;
      }

      String? fieldName;

      // 获取对应的字段名
      if (labelIndex < labels.length) {
        fieldName = labels[labelIndex].trim();
        // 如果字段名为空，跳过并尝试下一个
        while (fieldName != null &&
            fieldName.isEmpty &&
            labelIndex < labels.length - 1) {
          labelIndex++;
          fieldName = labels[labelIndex].trim();
        }
      }

      dynamic value;
      int bytesRead = 0;

      switch (formatChar) {
        case 'Q': // uint64_t
          if (offset + 8 <= body.length) {
            value = _readUint64(body, offset);
            bytesRead = 8;
          }
          break;
        case 'q': // int64_t
          if (offset + 8 <= body.length) {
            value = _readInt64(body, offset);
            bytesRead = 8;
          }
          break;
        case 'g': // float16
          if (offset + 2 <= body.length) {
            value = _readFloat16(body, offset);
            bytesRead = 2;
          }
          break;
        case 'I': // uint32_t
          if (offset + 4 <= body.length) {
            value = _readUint32(body, offset);
            bytesRead = 4;
          }
          break;
        case 'i': // int32_t
          if (offset + 4 <= body.length) {
            value = _readInt32(body, offset);
            bytesRead = 4;
          }
          break;
        case 'H': // uint16_t
          if (offset + 2 <= body.length) {
            value = _readUint16(body, offset);
            bytesRead = 2;
          }
          break;
        case 'h': // int16_t
          if (offset + 2 <= body.length) {
            value = _readInt16(body, offset);
            bytesRead = 2;
          }
          break;
        case 'f': // float
          if (offset + 4 <= body.length) {
            value = _readFloat(body, offset);
            bytesRead = 4;
          }
          break;
        case 'd': // double
          if (offset + 8 <= body.length) {
            value = _readDouble(body, offset);
            bytesRead = 8;
          }
          break;
        case 'e': // int32_t * 100 (MP源码：BitConverter.ToInt32 / 100.0)
          if (offset + 4 <= body.length) {
            value = _readInt32(body, offset) / 100.0;
            bytesRead = 4;
          }
          break;
        case 'E': // uint32_t * 100 (MP源码：BitConverter.ToUInt32 / 100.0)
          if (offset + 4 <= body.length) {
            value = _readUint32(body, offset) / 100.0;
            bytesRead = 4;
          }
          break;
        case 'c': // int16_t * 100 (MP源码：BitConverter.ToInt16 / 100.0)
          if (offset + 2 <= body.length) {
            value = _readInt16(body, offset) / 100.0;
            bytesRead = 2;
          }
          break;
        case 'C': // uint16_t * 100 (需要除以100.0)
          if (offset + 2 <= body.length) {
            value = _readUint16(body, offset) / 100.0;
            bytesRead = 2;
          }
          break;
        case 'b': // int8_t
          if (offset + 1 <= body.length) {
            value = _readInt8(body, offset);
            bytesRead = 1;
          }
          break;
        case 'B': // uint8_t
          if (offset + 1 <= body.length) {
            value = _readUint8(body, offset);
            bytesRead = 1;
          }
          break;
        case 'L': // int32_t (latitude/longitude, 需要除以1e7)
          if (offset + 4 <= body.length) {
            final rawValue = _readInt32(body, offset);
            value = rawValue / 1e7;
            bytesRead = 4;
          }
          break;
        case 'M': // uint8_t (mode)
          if (offset + 1 <= body.length) {
            value = _readUint8(body, offset);
            bytesRead = 1;
          }
          break;
        case 'n': // char[4] (消息名称)
          if (offset + 4 <= body.length) {
            final nameBytes = body.sublist(offset, offset + 4);
            final nameEnd = nameBytes.indexOf(0);
            value = nameEnd >= 0
                ? _safeStringFromCharCodes(nameBytes.sublist(0, nameEnd))
                : _safeStringFromCharCodes(nameBytes);
            bytesRead = 4;
          }
          break;
        case 'N': // char[16] (消息名称)
          if (offset + 16 <= body.length) {
            final nameBytes = body.sublist(offset, offset + 16);
            final nameEnd = nameBytes.indexOf(0);
            value = nameEnd >= 0
                ? _safeStringFromCharCodes(nameBytes.sublist(0, nameEnd))
                : _safeStringFromCharCodes(nameBytes);
            bytesRead = 16;
          }
          break;
        case 'Z': // char[64] (字符串)
          if (offset + 64 <= body.length) {
            final strBytes = body.sublist(offset, offset + 64);
            final strEnd = strBytes.indexOf(0);
            value = strEnd >= 0
                ? _safeStringFromCharCodes(strBytes.sublist(0, strEnd))
                : _safeStringFromCharCodes(strBytes);
            bytesRead = 64;
          }
          break;
        case 'a': // int16_t[32]
          if (offset + 64 <= body.length) {
            value = List<int>.generate(
              32,
              (index) => _readInt16(body, offset + index * 2),
              growable: false,
            );
            bytesRead = 64;
          }
          break;
        default:
          // 未知格式字符，记录警告但不跳过（保持字段对应关系）
          if (isGPS && gpsDebugCount < 5) {
            debugPrint(
                '⚠️ [DataFlashParser] GPS消息未知格式字符: "$formatChar" (ASCII: ${formatChar.codeUnitAt(0)}, offset=$offset, labelIndex=$labelIndex, format=$format)');
            gpsDebugCount++;
          }
          // 对于未知格式字符，仍然增加labelIndex以保持对应关系
          if (labelIndex < labels.length) {
            labelIndex++;
          }
          continue; // 跳过这个格式字符，不读取字节
      }

      if (bytesRead > 0) {
        if (fieldName != null && fieldName.isNotEmpty) {
          // 存储字段值
          data[fieldName] = value;

          // 调试：GPS消息的关键字段
          if (isGPS && gpsDebugCount < 10) {
            if (fieldName == 'Lat' ||
                fieldName == 'Lng' ||
                fieldName == 'Alt' ||
                fieldName == 'RAlt' ||
                fieldName == 'Spd' ||
                fieldName == 'Status' ||
                fieldName == 'NSats' ||
                fieldName == 'HDop' ||
                fieldName == 'GCrs') {
              // 验证字段值的合理性
              if (fieldName == 'Lat' && (value is double)) {
                if (value < -90 || value > 90) {
                  debugPrint(
                      '⚠️ [DataFlashParser] GPS纬度值超出有效范围(-90~90): $value');
                }
              } else if (fieldName == 'Lng' && (value is double)) {
                if (value < -180 || value > 180) {
                  debugPrint(
                      '⚠️ [DataFlashParser] GPS经度值超出有效范围(-180~180): $value');
                }
              } else if (fieldName == 'Alt' && (value is double)) {
                if (value.abs() > 100000) {
                  debugPrint(
                      '⚠️ [DataFlashParser] GPS高度值异常(绝对值>100km): $value');
                }
              }
              if (fieldName == 'Status' ||
                  fieldName == 'NSats' ||
                  fieldName == 'Alt') {
                gpsDebugCount++;
              }
            }
          }
        } else if (isGPS && gpsDebugCount < 3) {
          // GPS消息缺少字段名
          debugPrint(
              '⚠️ [DataFlashParser] GPS消息缺少字段名 (format=$formatChar, labelIndex=$labelIndex, labels.length=${labels.length}, offset=$offset)');
          gpsDebugCount++;
        }
        // 成功读取后，增加索引和偏移
        labelIndex++;
        offset += bytesRead;

        // 检查是否已到达消息体末尾
        if (offset >= body.length) {
          if (isGPS && gpsDebugCount < 2) {
            debugPrint(
                '🔍 [DataFlashParser] GPS消息解析完成: 已解析到offset=$offset, body.length=${body.length}');
            gpsDebugCount++;
          }
          break; // 数据已用完，停止解析
        }
      } else {
        // 无法读取数据（可能是数据不完整，或已到达消息体末尾）
        // 检查是否已到达消息体末尾
        if (offset >= body.length) {
          // 已到达末尾，正常结束
          if (isGPS && gpsDebugCount < 2) {
            debugPrint(
                '🔍 [DataFlashParser] GPS消息已到达末尾: offset=$offset, body.length=${body.length}');
            gpsDebugCount++;
          }
          break;
        }
        // 数据不完整（无法读取但未到末尾）
        if (isGPS && gpsDebugCount < 3) {
          debugPrint(
              '⚠️ [DataFlashParser] GPS消息数据不完整: format=$formatChar, offset=$offset, body.length=${body.length}, 需要${_getFormatCharSize(formatChar)}字节');
          gpsDebugCount++;
        }
        // 即使无法读取，也要增加labelIndex以保持对应关系
        if (labelIndex < labels.length) {
          labelIndex++;
        }
        break; // 数据不完整，停止解析
      }

      // 检查是否已到达消息体末尾
      if (offset >= body.length) {
        break;
      }
    }

    return data;
  }

  // 辅助方法：读取各种数据类型
  static int _readUint8(Uint8List bytes, int offset) {
    if (offset >= bytes.length) return 0;
    return bytes[offset];
  }

  static int _readUint16(Uint8List bytes, int offset) {
    if (offset + 2 > bytes.length) return 0;
    return (bytes[offset] | (bytes[offset + 1] << 8)) & 0xFFFF;
  }

  static int _readUint32(Uint8List bytes, int offset) {
    if (offset + 4 > bytes.length) return 0;
    return bytes[offset] |
        (bytes[offset + 1] << 8) |
        (bytes[offset + 2] << 16) |
        (bytes[offset + 3] << 24);
  }

  static int _readUint64(Uint8List bytes, int offset) {
    if (offset + 8 > bytes.length) return 0;
    final low = _readUint32(bytes, offset);
    final high = _readUint32(bytes, offset + 4);
    // Dart的int是64位，可以安全处理
    return (high << 32) | low;
  }

  static int _readInt64(Uint8List bytes, int offset) {
    if (offset + 8 > bytes.length) return 0;
    final byteData = ByteData.sublistView(bytes, offset, offset + 8);
    return byteData.getInt64(0, Endian.little);
  }

  static int _readInt8(Uint8List bytes, int offset) {
    final value = _readUint8(bytes, offset);
    return value > 127 ? value - 256 : value;
  }

  static int _readInt16(Uint8List bytes, int offset) {
    final uint16 = _readUint16(bytes, offset);
    return uint16 > 32767 ? uint16 - 65536 : uint16;
  }

  static int _readInt32(Uint8List bytes, int offset) {
    final uint32 = _readUint32(bytes, offset);
    if (uint32 & 0x80000000 != 0) {
      return uint32 - 0x100000000;
    }
    return uint32;
  }

  static double _readFloat(Uint8List bytes, int offset) {
    if (offset + 4 > bytes.length) return 0.0;
    final byteData = ByteData.sublistView(bytes, offset, offset + 4);
    return byteData.getFloat32(0, Endian.little);
  }

  static double _readDouble(Uint8List bytes, int offset) {
    if (offset + 8 > bytes.length) return 0.0;
    final byteData = ByteData.sublistView(bytes, offset, offset + 8);
    return byteData.getFloat64(0, Endian.little);
  }

  static double _readFloat16(Uint8List bytes, int offset) {
    if (offset + 2 > bytes.length) return 0.0;
    final bits = _readUint16(bytes, offset);
    final sign = (bits & 0x8000) != 0 ? -1.0 : 1.0;
    final exponent = (bits >> 10) & 0x1F;
    final fraction = bits & 0x03FF;

    if (exponent == 0) {
      if (fraction == 0) return sign * 0.0;
      return sign * math.pow(2, -14) * (fraction / 1024.0);
    }
    if (exponent == 0x1F) {
      return fraction == 0 ? sign * double.infinity : double.nan;
    }
    return sign * math.pow(2, exponent - 15) * (1.0 + fraction / 1024.0);
  }
}

/// FMT定义（格式定义）
class _FmtDefinition {
  final int type;
  final int length;
  final String name;
  final String format;
  final List<String> labels;

  _FmtDefinition({
    required this.type,
    required this.length,
    required this.name,
    required this.format,
    required this.labels,
  });
}

/// DataFlash数据条目
class DataFlashEntry {
  final String messageType; // GPS, ATT, IMU, BAT, MODE等
  final int timestamp; // 时间戳（微秒）
  final Map<String, dynamic> data; // 消息数据
  final int nextOffset; // 下一个消息的偏移量

  DataFlashEntry({
    required this.messageType,
    required this.timestamp,
    required this.data,
    required this.nextOffset,
  });
}
