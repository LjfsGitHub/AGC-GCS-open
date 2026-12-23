import 'dart:collection';
import 'dart:typed_data';

/// Small byte-budgeted LRU used for encoded map tile payloads.
class MapTileMemoryCache {
  MapTileMemoryCache({required int maxEntries, required int maxBytes})
      : _maxEntries = maxEntries,
        _maxBytes = maxBytes;

  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _maxEntries;
  int _maxBytes;
  int _totalBytes = 0;

  int get length => _entries.length;
  int get totalBytes => _totalBytes;

  Uint8List? get(String key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value;
    return value;
  }

  void put(String key, Uint8List data) {
    final previous = _entries.remove(key);
    if (previous != null) {
      _totalBytes -= previous.length;
    }

    if (data.isEmpty || _maxEntries <= 0 || _maxBytes <= 0 ||
        data.length > _maxBytes) {
      return;
    }

    while (_entries.isNotEmpty &&
        (_entries.length >= _maxEntries ||
            _totalBytes + data.length > _maxBytes)) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey)!;
      _totalBytes -= oldest.length;
    }

    _entries[key] = data;
    _totalBytes += data.length;
  }

  Uint8List? remove(String key) {
    final value = _entries.remove(key);
    if (value != null) {
      _totalBytes -= value.length;
    }
    return value;
  }

  void clear() {
    _entries.clear();
    _totalBytes = 0;
  }

  void trimToLimits({required int maxEntries, required int maxBytes}) {
    _maxEntries = maxEntries;
    _maxBytes = maxBytes;

    while (_entries.isNotEmpty &&
        (_entries.length > _maxEntries || _totalBytes > _maxBytes)) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey)!;
      _totalBytes -= oldest.length;
    }

    if (_maxEntries <= 0 || _maxBytes <= 0) {
      clear();
    }
  }
}
