/// 生成符合腾讯元气文档的 id：`^[a-zA-Z0-9_-]{2,64}$`（类 UUID v4 形态）。
/// 供 StorageService 与 YuanqiApiService 共用，避免循环依赖。
String generateYuanqiStyleId() {
  const hex = '0123456789abcdef';
  final now = DateTime.now().millisecondsSinceEpoch;
  final r = (now * 31 + now.hashCode) & 0xFFFFFFFF;
  String part(int i, int len) {
    final sb = StringBuffer();
    for (var j = 0; j < len; j++) {
      sb.write(hex[(r + i + j * 17) % 16]);
    }
    return sb.toString();
  }

  return '${part(0, 8)}-${part(8, 4)}-4${part(12, 3)}-${hex[8 + (r % 4)]}${part(16, 3)}-${part(20, 12)}';
}
