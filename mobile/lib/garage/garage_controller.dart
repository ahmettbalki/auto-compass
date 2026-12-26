import 'dart:async';

import 'package:flutter/foundation.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import 'garage_api.dart';
import 'vehicle_selection_store.dart';

class GarageController extends ChangeNotifier {
  GarageController(this.account, this.api, this.selection)
    : accountId = account.accountId! {
    account.addListener(_accountChanged);
  }
  final AccountController account;
  final GarageApi api;
  final VehicleSelectionStore selection;
  final String accountId;
  List<Map<String, dynamic>> vehicles = [];
  String? selectedId, error;
  String? loadError;
  String? failedSelection;
  bool selecting = false;
  bool loading = true, saving = false;
  bool _disposed = false;
  int _epoch = 0;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _accountChanged() {
    if (account.accountId == accountId) return;
    _epoch++;
    vehicles = [];
    failedSelection = null;
    loadError = null;
    selectedId = null;
    error = null;
    _notify();
    unawaited(selection.clear(accountId));
  }

  Future<void> load() async {
    if (selecting || saving || account.accountId != accountId) return;
    failedSelection = null;
    final epoch = ++_epoch;
    loading = true;
    loadError = null;
    error = null;
    _notify();
    try {
      final loaded = await account.authorized(api.list);
      final local = await selection.read(accountId);
      if (epoch != _epoch || _disposed) return;
      vehicles = loaded;
      selectedId = loaded.any((item) => item['id'] == local) ? local : null;
      if (selectedId == null && loaded.isNotEmpty) {
        await select(loaded.first['id'] as String);
      }
    } on AccountFailure catch (failure) {
      if (epoch != _epoch || _disposed) return;
      loadError = failure.code == 'session_invalid'
          ? 'Oturumunuz sona erdi. Lütfen yeniden giriş yapın.'
          : 'Garaj yüklenemedi. Bağlantıyı kontrol edip yeniden deneyin.';
    } catch (_) {
      if (epoch != _epoch || _disposed) return;
      loadError = 'Garaj yüklenemedi. Bağlantıyı kontrol edip yeniden deneyin.';
    } finally {
      if (epoch == _epoch && !_disposed) {
        loading = false;
        _notify();
      }
    }
  }

  Future<bool> create(Map<String, Object?> data) async {
    if (saving || account.accountId != accountId) return false;
    final epoch = _epoch;
    saving = true;
    error = null;
    _notify();
    try {
      final vehicle = await account.authorized(
        (access) => api.create(access, data),
      );
      if (epoch != _epoch || _disposed) return false;
      vehicles = [
        ...vehicles.where((item) => item['id'] != vehicle['id']),
        vehicle,
      ];
      await select(vehicle['id'] as String);
      return epoch == _epoch && !_disposed;
    } on AccountFailure catch (failure) {
      if (epoch != _epoch || _disposed) return false;
      error = switch (failure.code) {
        'invalid_vehicle' => 'Araç bilgilerini kontrol edin.',
        'request_conflict' => 'Bu kayıt denemesi farklı bilgilerle kullanıldı.',
        'session_invalid' =>
          'Oturumunuz sona erdi. Lütfen yeniden giriş yapın.',
        _ => 'Kayıt tamamlanamadı. Bilgileriniz korundu; yeniden deneyin.',
      };
      _notify();
      return false;
    } catch (_) {
      if (epoch != _epoch || _disposed) return false;
      error = 'Kayıt tamamlanamadı. Bilgileriniz korundu; yeniden deneyin.';
      _notify();
      return false;
    } finally {
      if (epoch == _epoch && !_disposed) {
        saving = false;
        _notify();
      }
    }
  }

  Future<void> select(String vehicleId) async {
    if (_disposed || selecting || account.accountId != accountId) return;
    if (!vehicles.any((vehicle) => vehicle['id'] == vehicleId)) return;
    final epoch = _epoch;
    selecting = true;
    failedSelection = null;
    _notify();
    try {
      await selection.write(accountId, vehicleId);
      if (!_disposed && epoch == _epoch) selectedId = vehicleId;
    } catch (_) {
      if (!_disposed && epoch == _epoch) failedSelection = vehicleId;
    } finally {
      selecting = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    account.removeListener(_accountChanged);
    super.dispose();
  }
}
