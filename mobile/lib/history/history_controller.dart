import 'package:flutter/foundation.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../transactions/payment_change_controller.dart';
import '../transactions/payment_change_models.dart';
import 'history_api.dart';
import 'history_models.dart';

class HistoryController extends ChangeNotifier {
  HistoryController(
    this.account,
    this.api,
    this.vehicle, {
    this.onPaymentsChanged,
  }) : owner = account.accountId! {
    account.addListener(_changed);
  }
  final AccountController account;
  final HistoryApi api;
  final VoidCallback? onPaymentsChanged;
  final String vehicle, owner;
  HistoryResult? result;
  HistoryFilter filter = const HistoryFilter();
  String? today, purchase, _listError, _detailError;
  String? notice;
  String? get error => opened == null ? _listError : _detailError;
  bool busy = false, ended = false;
  int _serial = 0;
  PaymentRow? opened;
  PaymentSnapshot? payment;
  Map<String, dynamic>? get detail => payment?.input;

  void _changed() {
    if (ended || account.accountId == owner) return;
    _clear();
    notifyListeners();
  }

  void _clear() {
    ended = true;
    _serial++;
    account.removeListener(_changed);
    result = null;
    notice = null;
    opened = null;
    payment = null;
    today = purchase = _listError = _detailError = null;
    filter = const HistoryFilter();
    busy = false;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  Future<void> afterChange(ChangeOutcome outcome) async {
    if (ended) return;
    if (outcome == ChangeOutcome.denied) {
      _clear();
      _listError = outcome.message;
      notifyListeners();
      return;
    }
    onPaymentsChanged?.call();
    result = null;
    _listError = null;
    notice = outcome.message;
    await load();
  }

  Future<void> load([HistoryFilter? next]) async {
    if (ended) return;
    if (result != null || next != null) notice = null;
    if (next != null) {
      if (!mapEquals(filter.query, next.query)) {
        result = null;
        _listError = null;
      }
      filter = next;
    }
    opened = null;
    payment = null;
    final request = filter;
    await _run(() async {
      final data = await account.authorized(
        (token) => api.list(token, vehicle, request),
      );
      return () {
        if (data.vehicle != vehicle) throw const AccountFailure('not_found');
        _listError = null;
        result = data;
        filter = data.filter;
        today = data.today;
        purchase = data.purchase;
      };
    });
  }

  Future<void> open(PaymentRow row) async {
    if (ended || busy || result?.rows.contains(row) != true) return;
    opened = row;
    notice = null;
    await _run(() async {
      final snapshot = await account.authorized(
        (token) => api.detail(token, vehicle, row),
      );
      return () {
        if (snapshot.vehicle != vehicle || snapshot.id != row.id) {
          throw const AccountFailure('not_found');
        }
        final input = snapshot.input;
        if (input['date'] != row.date || input['amountCents'] != row.cents) {
          throw const AccountFailure('payment_changed');
        }
        payment = snapshot;
      };
    });
  }

  void close() {
    if (ended) return;
    _serial++;
    busy = false;
    opened = null;
    payment = null;
    _detailError = null;
    notifyListeners();
  }

  Future<void> _run(Future<VoidCallback> Function() read) async {
    final serial = ++_serial;
    busy = true;
    _detailError = null;
    notifyListeners();
    try {
      final apply = await read();
      if (serial == _serial) apply();
    } catch (e) {
      // Closing a detail supersedes its content, but cannot restore access.
      if (ended) return;
      final code = e is AccountFailure ? e.code : 'network';
      if (const {'session_invalid', 'forbidden', 'not_found'}.contains(code)) {
        _clear();
        _listError = 'Bu aracın işlem geçmişine erişilemiyor.';
        notifyListeners();
        return;
      }
      if (serial != _serial) return;
      if (opened != null && (code == 'deleted' || code == 'payment_changed')) {
        await afterChange(
          code == 'deleted'
              ? ChangeOutcome.alreadyDeleted
              : ChangeOutcome.updatedElsewhere,
        );
        return;
      }
      final message = switch (code) {
        'invalid_filter' => 'Tarih ve kategori seçimini kontrol edin.',
        'rate_limit' => 'Biraz bekleyip yeniden deneyin.',
        _ => 'İşlemler alınamadı. Bağlantınızı kontrol edin.',
      };
      if (opened == null) {
        _listError = notice == null
            ? message
            : 'Geçmiş yenilenemedi. Bağlantınızı kontrol edip yeniden deneyin.';
      } else {
        _detailError = message;
      }
    } finally {
      if (serial == _serial) {
        busy = false;
        notifyListeners();
      }
    }
  }
}
