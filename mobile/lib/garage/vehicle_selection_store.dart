import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// Aynı cihazdaki yeni garaj da önceki oturumun temizliğini bekler.
class AccountSelection {
  AccountSelection(this._store, this._id);
  final VehicleSelectionStore _store;
  final String _id;
  static final _tails = <String, Future<void>>{};
  static final _pendingClear = <String>{};

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final previous = _tails[_id] ?? Future<void>.value();
    final result = previous.then((_) => operation());
    // Hatayı çağıran işler. Sonraki işlem önceki hata yüzünden atlanmaz.
    final tail = result.then<void>((_) {}, onError: (Object _) {});
    _tails[_id] = tail;
    tail.then((_) {
      if (identical(_tails[_id], tail)) _tails.remove(_id);
    });
    return result;
  }

  Future<void> _clear() async {
    _pendingClear.add(_id);
    try {
      await _store.clear(_id);
    } catch (_) {
      // Silme desteklenmiyorsa eski araç kimliğini geçersiz kıl.
      await _store.write(_id, '');
    }
    _pendingClear.remove(_id);
  }

  Future<void> clear() => _enqueue(_clear);

  Future<String?> read() => _enqueue(() async {
    if (_pendingClear.contains(_id)) await _clear();
    final value = await _store.read(_id);
    return value == '' ? null : value;
  });

  Future<void> write(String vehicleId) => _enqueue(() async {
    await _store.write(_id, vehicleId);
    _pendingClear.remove(_id);
  });
}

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
