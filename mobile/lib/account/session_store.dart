import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  SessionStore(this._storage);
  final FlutterSecureStorage _storage;
  static const key = 'account_session_v1';

  Future<Map<String, dynamic>> read() async {
    final value = await _storage.read(key: key);
    return value == null ? {} : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> write(Map<String, dynamic> state) =>
      _storage.write(key: key, value: jsonEncode(state));
}
