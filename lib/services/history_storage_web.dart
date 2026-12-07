import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'history_storage.dart';

class _WebLocalHistoryStorage implements HistoryStorage {
  JSObject? get _storage {
    try {
      final raw = globalContext.getProperty<JSAny?>('localStorage'.toJS);
      if (raw != null && raw.isA<JSObject>()) {
        return raw as JSObject;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<String?> read(String key) async {
    try {
      final storage = _storage;
      if (storage == null) return null;
      final res = storage.callMethod<JSAny?>('getItem'.toJS, key.toJS);
      if (res != null && res.isA<JSString>()) {
        return (res as JSString).toDart;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      _storage?.callMethod<JSAny?>('setItem'.toJS, key.toJS, value.toJS);
    } catch (_) {
      // Abaikan bila mode privasi browser membatasi localStorage.
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      _storage?.callMethod<JSAny?>('removeItem'.toJS, key.toJS);
    } catch (_) {
      // Abaikan bila localStorage tidak tersedia.
    }
  }
}

HistoryStorage createPlatformHistoryStorage() => _WebLocalHistoryStorage();
