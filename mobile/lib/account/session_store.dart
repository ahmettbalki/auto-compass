import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  SessionStore(this._storage);
  final FlutterSecureStorage _storage;
  static const key = 'account_session_v1';
  static const _blocked = '${key}_logout';

  static const _reserve = '${key}_revocations';

  Future<Map<String, dynamic>> read() async {
    final pending = await _storage.read(key: _blocked);
    if (pending != null) return {'pending': jsonDecode(pending)};
    final value = await _storage.read(key: key);
    if (value != null) return jsonDecode(value) as Map<String, dynamic>;
    final reserve = await _storage.read(key: _reserve);
    return reserve == null ? {} : {'pending': jsonDecode(reserve)};
  }

  Future<void> write(Map<String, dynamic> state) async {
    final reserve = <String>{
      ...(state['pending'] as List).cast<String>(),
      if (state['revoke'] case final String token) token,
    };
    // Çıkış sırasında yazma engellense de yalnız iptal yetkisi geri alınabilir.
    if (reserve.isNotEmpty) {
      await _storage.write(key: _reserve, value: jsonEncode(reserve.toList()));
    }
    await _storage.write(key: key, value: jsonEncode(state));
    await _storage.delete(key: _blocked);
    if (reserve.isEmpty) await _storage.delete(key: _reserve);
  }

  Future<void> erase(List<String> pending) async {
    try {
      await _storage.write(key: _blocked, value: jsonEncode(pending));
    } finally {
      await _storage.delete(key: key);
    }
  }
}
