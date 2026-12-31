import 'package:flutter/foundation.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../history/history_models.dart';
import 'vehicle_report_api.dart';
import 'vehicle_report_models.dart';

class VehicleReportController extends ChangeNotifier {
  VehicleReportController(this.account, this.api, this.vehicle)
    : owner = account.accountId {
    account.addListener(_changed);
  }
  final AccountController account;
  final VehicleReportApi api;
  final String vehicle;
  final String? owner;
  VehicleReport? result;
  HistoryFilter filter = const HistoryFilter();
  String? error, purchase, today;
  bool busy = false, ended = false;
  int _serial = 0;

  void _changed() {
    if (!ended && account.accountId != owner) deny();
  }

  void _clear() {
    ended = true;
    account.removeListener(_changed);
    _serial++;
    busy = false;
    result = null;
    purchase = today = null;
    filter = const HistoryFilter();
  }

  void invalidatePayments() {
    if (ended) return;
    _serial++;
    busy = false;
    result = null;
    error = null;
    notifyListeners();
  }

  void deny() {
    if (ended) return;
    _clear();
    error = 'Bu aracın karnesine erişilemiyor.';
    notifyListeners();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  Future<void> load([HistoryFilter? next]) async {
    if (ended) return;
    if (next != null) {
      if (!mapEquals(next.query, filter.query)) result = null;
      filter = next;
    }
    final request = filter, serial = ++_serial;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final data = await account.authorized(
        (token) => api.list(token, vehicle, request),
      );
      if (serial != _serial) return;
      if (data.vehicle != vehicle) throw const AccountFailure('not_found');
      result = data;
      purchase = data.purchase;
      today = data.today;
      filter = data.filter;
    } catch (e) {
      if (ended) return;
      final code = e is AccountFailure ? e.code : 'network';
      if (const {'session_invalid', 'forbidden', 'not_found'}.contains(code)) {
        deny();
        return;
      }
      if (serial != _serial) return;
      error = switch (code) {
        'invalid_filter' => 'Tarih seçimini kontrol edin.',
        'rate_limit' => 'Biraz bekleyip yeniden deneyin.',
        _ =>
          result == null
              ? 'Karne alınamadı.'
              : 'Karne yenilenemedi. Son başarılı sonuç gösteriliyor.',
      };
    } finally {
      if (serial == _serial) {
        busy = false;
        notifyListeners();
      }
    }
  }
}
