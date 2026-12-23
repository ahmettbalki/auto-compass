import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class VehicleSelectionStore {
  VehicleSelectionStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  String _key(String accountId) => 'garage_selected_$accountId';

  Future<String?> read(String accountId) => _storage.read(key: _key(accountId));
  Future<void> write(String accountId, String vehicleId) =>
      _storage.write(key: _key(accountId), value: vehicleId);
  Future<void> clear(String accountId) => _storage.delete(key: _key(accountId));
}
