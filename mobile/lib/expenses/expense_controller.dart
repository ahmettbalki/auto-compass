import 'package:flutter/foundation.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../transactions/payment_change_controller.dart';
import '../transactions/payment_change_models.dart';
import 'expense_api.dart';
import 'expense_models.dart';

class ExpenseController extends ChangeNotifier {
  ExpenseController(this.account, this.api, this.vehicle)
    : owner = account.accountId! {
    account.addListener(_changed);
  }
  final AccountController account;
  final ExpenseApi api;
  final String owner, vehicle;
  bool ended = false, busy = false, uncertain = false;
  ExpenseList? list;
  ExpenseEntry? detail;
  PaymentSnapshot? payment;
  String? error, draftId, success;
  String? dateError;
  ExpenseJson? input;
  ExpenseResult? preview;

  void _changed() {
    if (account.accountId == owner || ended) return;
    _clear();
    notifyListeners();
  }

  void _clear() {
    ended = true;
    busy = false;
    list = null;
    detail = null;
    _reset();
    account.removeListener(_changed);
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _reset() {
    payment = null;
    dateError = null;
    error = null;
    success = null;
    input = null;
    preview = null;
    draftId = null;
    uncertain = false;
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool saving = false,
  }) async {
    if (ended || busy) return;
    busy = true;
    dateError = null;
    error = null;
    if (list != null) success = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      if (ended) return;
      final code = e is AccountFailure ? e.code : 'network';
      if (const {
        'session_invalid',
        'session_inactive',
        'not_found',
        'forbidden',
      }.contains(code)) {
        _clear();
        error = 'Bu aracın kayıtlarına erişilemiyor.';
        notifyListeners();
        return;
      }
      if (list == null && success != null) {
        error =
            'Liste yenilenemedi. Bağlantınızı kontrol edip yeniden deneyin.';
        return;
      }
      if (!saving &&
          draftId != null &&
          preview == null &&
          code == 'invalid_date') {
        dateError =
            'Alış günü ile Türkiye’de bugün arasında geçerli bir tarih girin.';
        return;
      }
      if (saving) {
        uncertain = !const {
          'invalid_odometer',
          'invalid_date',
          'invalid_request',
          'invalid_business',
          'invalid_description',
          'invalid_amount',
          'invalid_category',
          'draft_conflict',
          'not_found',
        }.contains(code);
      }
      error = switch (code) {
        'invalid_odometer' => 'Kilometre alıştan ve önceki sayaçtan düşük, sonraki sayaçtan yüksek olamaz.',
        'invalid_business' => 'İşletme adını kontrol edin.',
        'invalid_description' => 'Açıklamayı kontrol edin.',
        'invalid_date' => 'Tarihi kontrol edin.',
        'draft_conflict' =>
          'Bu taslak farklı bilgilerle kaydedilmiş. Listeyi yenileyin.',
        'rate_limit' => 'Çok sık denediniz. Biraz bekleyip yeniden deneyin.',
        _ =>
          uncertain
              ? 'Kayıt sonucu alınamadı. Aynı kaydı yeniden deneyin.'
              : 'İşlem tamamlanamadı. Bağlantıyı kontrol edip yeniden deneyin.',
      };
    } finally {
      if (!ended) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> afterChange(ChangeOutcome outcome) async {
    if (ended) return;
    if (outcome == ChangeOutcome.denied) {
      _clear();
      error = outcome.message;
      notifyListeners();
      return;
    }
    _invalidate(outcome);
    await load();
  }

  void _invalidate(ChangeOutcome outcome) {
    _detailRequest++;
    detail = null;
    payment = null;
    list = null;
    success = outcome.message;
  }

  Future<void> load() async {
    if (draftId != null) return;
    await _run(_readList);
  }

  Future<void> _readList() async {
    final data = await account.authorized((t) => api.list(t, vehicle));
    if (data.rows.any((row) => row.vehicle != vehicle)) {
      throw const AccountFailure('not_found');
    }
    if (!ended) list = data;
  }

  int _detailRequest = 0;
  Future<void> open(String id) => _run(() async {
    final request = ++_detailRequest;
    late final ExpenseEntry row;
    try {
      row = await account.authorized((t) => api.detail(t, vehicle, id));
    } on AccountFailure catch (failure) {
      if (failure.code != 'deleted') rethrow;
      if (ended || request != _detailRequest) return;
      if (draftId != null) {
        preview = null;
        error = 'Benzer ödeme silinmiş. Bilgileri yeniden kontrol edin.';
        return;
      }
      _invalidate(ChangeOutcome.alreadyDeleted);
      notifyListeners();
      await _readList();
      return;
    }
    if (row.vehicle != vehicle || row.id != id) {
      throw const AccountFailure('not_found');
    }
    if (ended || request != _detailRequest) return;
    if (draftId == null) {
      payment = PaymentSnapshot(id, vehicle, row.version!, false, row.input);
    }
    detail = row;
  });
  void closeDetail() {
    _detailRequest++;
    payment = null;
    detail = null;
    error = null;
    notifyListeners();
  }

  void begin() {
    if (ended || busy || draftId != null || list == null) return;
    _reset();
    draftId = newDraftId();
    notifyListeners();
  }

  void cancel() {
    if (ended || busy || uncertain) return;
    _reset();
    notifyListeners();
  }

  void edit() {
    if (ended || busy || uncertain) return;
    dateError = null;
    preview = null;
    error = null;
    notifyListeners();
  }

  Future<void> check(ExpenseJson values) async {
    if (ended || busy || draftId == null || uncertain || preview != null) {
      return;
    }
    final data = Map<String, dynamic>.unmodifiable({
      ...values,
      'draftId': draftId,
    });
    input = data;
    await _run(() async {
      final result = await account.authorized(
        (t) => api.preview(t, vehicle, data),
      );
      if (!ended) _accept(result, data);
    });
  }

  Future<void> confirm() async {
    final data = input;
    if (data == null || preview == null || detail != null) return;
    final checked = preview!;
    await _run(() async {
      final result = await account.authorized(
        (t) => api.save(
          t,
          vehicle,
          data,
          checked.previous?.id,
          checked.confirmationToken,
        ),
      );
      if (ended) return;
      if (result.saved == null &&
          result.previous == null &&
          (!result.matchRemoved || checked.previous == null)) {
        throw const FormatException();
      }
      _accept(result, data);
      if (result.matchRemoved) {
        error = 'Benzer ödeme artık eşleşmiyor. Bilgileri kontrol edip yeniden onaylayın.';
      }
    }, saving: true);
  }

  void _accept(ExpenseResult result, ExpenseJson data) {
    final row = result.saved;
    if (row == null) {
      if ((result.previous != null && result.confirmationToken == null) ||
          (result.previous != null && result.previous!.vehicle != vehicle)) {
        throw const FormatException();
      }
      preview = result;
      uncertain = false;
      return;
    }
    if (row.vehicle != vehicle ||
        row.input['draftId'] != draftId ||
        data.keys.any((key) => row.input[key] != data[key])) {
      throw const FormatException();
    }
    final current = list!;
    final rows = [...current.rows.where((e) => e.id != row.id)];
    final index = rows.indexWhere(
      (e) => e.input['date'].compareTo(row.input['date']) <= 0,
    );
    rows.insert(index < 0 ? rows.length : index, row);
    final km = row.input['odometer'] as int?;
    list = ExpenseList(
      current.today,
      current.purchase,
      km != null && km > current.current ? km : current.current,
      rows,
    );
    final retried = uncertain;
    _reset();
    if (retried) {
      detail = row;
      if (row.version case final version?) {
        payment = PaymentSnapshot(row.id, vehicle, version, false, row.input);
      }
    }
    success = 'Gider kaydedildi.';
  }
}
