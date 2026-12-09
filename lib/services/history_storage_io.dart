import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'history_storage.dart';

/// Penyimpanan permanen native untuk Android (via MethodChannel ke SharedPreferences)
/// dengan fallback file JSON untuk Desktop (Windows/Linux/macOS).
class _IoHistoryStorage implements HistoryStorage {
  static const MethodChannel _channel = MethodChannel('riding_time/storage');

  bool _channelUnavailable = false;

  File? _desktopFile() {
    try {
      if (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.environment.containsKey('FLUTTER_TEST')) {
        return null;
      }
      final baseDir = Platform.isWindows
          ? (Platform.environment['LOCALAPPDATA'] ??
                Platform.environment['APPDATA'])
          : Platform.environment['HOME'];
      if (baseDir == null || baseDir.isEmpty) return null;
      final sep = Platform.pathSeparator;
      final folder = Directory('$baseDir$sep.riding_time_data');
      if (!folder.existsSync()) {
        folder.createSync(recursive: true);
      }
      return File('${folder.path}${sep}history_store.json');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> _readDesktopMap() async {
    final file = _desktopFile();
    if (file == null || !await file.exists()) return <String, String>{};
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        );
      }
    } catch (_) {
      return <String, String>{};
    }
    return <String, String>{};
  }

  Future<void> _writeDesktopMap(Map<String, String> map) async {
    final file = _desktopFile();
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(map));
    } catch (_) {
      // Abaikan error izin filesystem.
    }
  }

  @override
  Future<String?> read(String key) async {
    if (!_channelUnavailable) {
      try {
        return await _channel.invokeMethod<String>('read', {'key': key});
      } on MissingPluginException {
        if (!Platform.isAndroid && !Platform.isIOS) {
          _channelUnavailable = true;
        }
      } catch (_) {
        // Jangan menonaktifkan channel permanen pada Android/iOS jika terjadi error sementara.
      }
    }
    final map = await _readDesktopMap();
    return map[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (!_channelUnavailable) {
      try {
        await _channel.invokeMethod<bool>('write', {
          'key': key,
          'value': value,
        });
        return;
      } on MissingPluginException {
        if (!Platform.isAndroid && !Platform.isIOS) {
          _channelUnavailable = true;
        }
      } catch (_) {
        // Pertahankan channel aktif agar penyimpanan berikutnya tetap berjalan.
      }
    }
    final map = await _readDesktopMap();
    map[key] = value;
    await _writeDesktopMap(map);
  }

  @override
  Future<void> delete(String key) async {
    if (!_channelUnavailable) {
      try {
        await _channel.invokeMethod<bool>('delete', {'key': key});
        return;
      } on MissingPluginException {
        if (!Platform.isAndroid && !Platform.isIOS) {
          _channelUnavailable = true;
        }
      } catch (_) {
        // Pertahankan channel aktif agar penghapusan berikutnya tetap berjalan.
      }
    }
    final map = await _readDesktopMap();
    map.remove(key);
    await _writeDesktopMap(map);
  }
}

HistoryStorage createPlatformHistoryStorage() => _IoHistoryStorage();
