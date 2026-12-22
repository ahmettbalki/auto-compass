import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  SessionStore(this._storage);
  final FlutterSecureStorage _storage;
  static const key = 'account_session_v1';
  static const _blocked = '${key}_logout';

  Future<Map<String, dynamic>> read() async {
    final pending = await _storage.read(key: _blocked);
    if (pending != null) return {'pending': jsonDecode(pending)};
    final value = await _storage.read(key: key);
    return value == null ? {} : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> write(Map<String, dynamic> state) async {
    await _storage.write(key: key, value: jsonEncode(state));
    await _storage.delete(key: _blocked);
  }

  Future<void> erase(List<String> pending) async {
    try {
      await _storage.write(key: _blocked, value: jsonEncode(pending));
    } finally {
      await _storage.delete(key: key);
    }
  }
}
