import 'dart:async';

import 'package:flutter/foundation.dart';

import 'account_api.dart';
import 'session_store.dart';

class AccountController extends ChangeNotifier {
  AccountController(this.api, this.store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  final AccountApi api;
  final SessionStore store;
  String? accountId, error, _access, _refresh, _revoke;
  final _pending = <String>{};
  bool busy = false, _disposed = false, _loaded = false;
  int _epoch = 0;
  Future<bool>? _renewal;
  Future<void>? _drain;
  Future<void> _writes = Future.value();
  Timer? _expiry, _retry;

  void _update() {
    if (!_disposed) notifyListeners();
  }

  void reportCleanupFailure(String message) {
    if (_disposed || accountId != null) return;
    error = [?error, message].join(' ');
    _update();
  }

  Future<void> _save() {
    final snapshot = <String, dynamic>{
      if (_refresh != null) 'refresh': _refresh,
      if (_revoke != null) 'revoke': _revoke,
      'pending': _pending.toList(),
    };
    final next = _writes.then((_) => store.write(snapshot));
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<bool> _run(Future<void> Function(int) action) async {
    if (busy || _disposed) return false;
    final epoch = _epoch;
    busy = true;
    error = null;
    _update();
    try {
      await action(epoch);
      return epoch == _epoch;
    } catch (ex) {
      if (epoch != _epoch) return false;
      final code = ex is AccountFailure ? ex.code : 'network';
      error = switch (code) {
        'invalid_credentials' => 'E-posta veya parola hatalı.',
        'confirmation_invalid' => 'Bağlantı geçersiz, kullanılmış veya süresi dolmuş. Yeni bir ileti isteyin.',
        'session_inactive' =>
          '30 gün işlem yapılmadığı için oturumunuz sona erdi.',
        'session_invalid' =>
          'Oturumunuz sona erdi. Lütfen yeniden giriş yapın.',
        'rate_limit' =>
          'Çok fazla deneme yaptınız. Biraz bekleyip tekrar deneyin.',
        _ => 'Bağlantı kurulamadı. Lütfen tekrar deneyin.',
      };
      if (code == 'session_invalid' || code == 'session_inactive') {
        _clear();
        await _save();
      }
      return false;
    } finally {
      if (epoch == _epoch) {
        busy = false;
        _update();
      }
    }
  }

  Future<bool> submit(String action, Map<String, String> body) =>
      _run((epoch) async {
        final data = await api.post(action, body);
        if (action == 'login' && epoch == _epoch) await _accept(data, epoch);
      });

  Future<T> authorized<T>(Future<T> Function(String access) send) async {
    if (_disposed || _access == null) {
      throw const AccountFailure('session_invalid');
    }
    final previous = _access!;
    final epoch = _epoch;
    final owner = accountId;
    bool current() => !_disposed && epoch == _epoch && owner == accountId;
    try {
      return await send(previous);
    } on AccountFailure catch (error) {
      if (error.code != 'session_invalid' || !current()) rethrow;
      final limited = _access == previous && await _renew();
      if (!current() || _access == null) rethrow;
      if (limited) throw const AccountFailure('rate_limit');
      if (_access == previous) throw const AccountFailure('network');
      final retryToken = _access!;
      try {
        return await send(retryToken);
      } on AccountFailure catch (retryError) {
        if (retryError.code == 'session_invalid' &&
            current() &&
            _access == retryToken) {
          await logout();
        }
        rethrow;
      }
    }
  }

  Future<void> _accept(Map<String, dynamic> data, int epoch) async {
    final id = data['accountId'] as String;
    final access = data['accessToken'] as String;
    final until = DateTime.parse(data['inactiveAt'] as String);
    final refresh = data['refreshToken'] as String;
    final revoke = data['revocationToken'] as String;
    if (_revoke != null &&
        _refresh != null &&
        accountId == null &&
        _refresh != refresh &&
        !_restoring) {
      _pending.add(_revoke!);
    }
    _refresh = refresh;
    _revoke = revoke;
    await _save();
    if (epoch != _epoch) return;
    accountId = id;
    _access = access;
    _setExpiry(until);
    unawaited(flush());
  }

  void _setExpiry(DateTime until) {
    _expiry?.cancel();
    final remaining = until.difference(_now());
    if (remaining <= Duration.zero) {
      unawaited(logout(expired: true));
      return;
    }
    _expiry = Timer(remaining, () => logout(expired: true));
  }

  bool _restoring = false;
  Future<void> restore() async {
    await _renew();
  }

  Future<bool> _renew() =>
      _renewal ??= _restore().whenComplete(() => _renewal = null);

  Future<bool> _restore() async {
    var limited = false;
    await _run((epoch) async {
      if (!_loaded) {
        final data = await store.read();
        if (epoch != _epoch) return;
        _pending.addAll((data['pending'] as List? ?? []).cast<String>());
        _refresh = data['refresh'] as String?;
        _revoke = data['revoke'] as String?;
        _loaded = true;
      }
      unawaited(flush());
      if (_refresh == null) return;
      final Map<String, dynamic> data;
      try {
        data = await api.post('refresh', {'refreshToken': _refresh});
      } on AccountFailure catch (e) {
        limited = e.code == 'rate_limit';
        rethrow;
      }
      if (epoch != _epoch) return;
      _restoring = true;
      try {
        await _accept(data, epoch);
      } finally {
        _restoring = false;
      }
    });
    return limited;
  }

  void _clear() {
    _expiry?.cancel();
    _cooldown?.cancel();
    _trailing = _again = _needsRefresh = false;
    accountId = _access = _refresh = _revoke = null;
  }

  Future<void> logout({bool expired = false}) async {
    _epoch++;
    if (_revoke != null) _pending.add(_revoke!);
    _clear();
    busy = true;
    error = expired
        ? '30 gün işlem yapılmadığı için oturumunuz sona erdi.'
        : null;
    _update();
    try {
      await _save();
      if ((await store.read())['refresh'] != null) throw StateError('logout');
    } catch (_) {
      error = 'Çıkış kaydedilemedi. Güvenli depolamayı kontrol edin.';
      try {
        await store.erase(_pending.toList());
        if ((await store.read())['refresh'] != null) throw StateError('logout');
      } catch (_) {
        error = 'Çıkış doğrulanamadı. Cihazda oturum bilgisi kalmış olabilir.';
      }
    } finally {
      busy = false;
      _update();
    }
    await flush();
  }

  Future<void> flush() => _drain ??= _flush().whenComplete(() => _drain = null);
  Future<void> _flush() async {
    _retry?.cancel();
    while (_pending.isNotEmpty && !_disposed) {
      final value = _pending.first;
      try {
        await api.post('logout', {'revocationToken': value});
        _pending.remove(value);
        await _save();
      } catch (_) {
        if (!_disposed) _retry = Timer(const Duration(seconds: 15), flush);
        return;
      }
    }
  }

  Timer? _cooldown;
  bool _trailing = false;

  void interaction() {
    if (_disposed || _access == null) return;
    if (_cooldown?.isActive ?? false) {
      _trailing = true;
      return;
    }
    _schedule(const Duration(seconds: 5));
    unawaited(activity());
  }

  void _schedule(Duration delay) {
    _cooldown?.cancel();
    _cooldown = Timer(delay, () {
      if (!_trailing) return;
      _trailing = false;
      interaction();
    });
  }

  Future<void>? _recording;
  bool _again = false, _needsRefresh = false;

  Future<bool> _renewForActivity(int epoch) async {
    final previous = _access;
    final limited = await _renew();
    if (epoch != _epoch || _access == null) return false;
    _needsRefresh = limited;
    if (limited) throw const AccountFailure('rate_limit');
    return _access != previous;
  }

  Future<void> activity() {
    if (_access == null || _disposed) return Future.value();
    _again = true;
    return _recording ??= _record().whenComplete(() => _recording = null);
  }

  Future<void> _record() async {
    while (_again && !_disposed && _access != null) {
      _again = false;
      final epoch = _epoch;
      try {
        final pending = _renewal;
        if (pending != null) {
          final limited = await pending;
          if (epoch != _epoch || _access == null) continue;
          _needsRefresh = limited;
          if (limited) throw const AccountFailure('rate_limit');
        } else if (_needsRefresh && !await _renewForActivity(epoch)) {
          continue;
        }
        if (epoch != _epoch || _access == null) continue;
        Map<String, dynamic> receipt;
        try {
          receipt = await api.post('activity', {}, access: _access);
        } on AccountFailure catch (e) {
          if (epoch != _epoch || e.code != 'session_invalid') rethrow;
          if (!await _renewForActivity(epoch)) continue;
          receipt = await api.post('activity', {}, access: _access);
        }
        if (epoch != _epoch) continue;
        if (receipt['recordedAt'] == null) {
          // Eski sunucunun boş yanıtı için süreyi yenileme ile al.
          await restore();
          continue;
        }
        _setExpiry(DateTime.parse(receipt['inactiveAt'] as String));
      } on AccountFailure catch (e) {
        if (epoch == _epoch && e.code == 'rate_limit') {
          _again = false;
          _trailing = true;
          _schedule(const Duration(minutes: 1));
        }
      } catch (_) {
        // Çevrimdışı işlem hareketsizlik süresini uzatmaz.
      }
    }
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    _disposed = true;
    _epoch++;
    _expiry?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
