import 'history_storage_stub.dart'
    if (dart.library.js_interop) 'history_storage_web.dart'
    if (dart.library.io) 'history_storage_io.dart';

/// Antarmuka penyimpanan lokal lintas platform (Android SharedPreferences native,
/// Web localStorage, Desktop JSON, dan Memory untuk pengujian).
abstract class HistoryStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Membuat penyimpanan permanen bawaan sesuai platform yang sedang berjalan.
  static HistoryStorage platform() => createPlatformHistoryStorage();

  /// Penyimpanan di memori untuk pengujian terisolasi.
  static HistoryStorage memory([Map<String, String>? initial]) =>
      MemoryHistoryStorage(initial);
}

/// Implementasi penyimpanan berbasis memori untuk pengujian unit & widget.
class MemoryHistoryStorage implements HistoryStorage {
  MemoryHistoryStorage([Map<String, String>? initial])
    : _store = Map<String, String>.from(initial ?? const {});

  final Map<String, String> _store;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _store.remove(key);
  }
}
