import 'package:flutter/foundation.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../refueling/refueling_models.dart' show newDraftId;
import 'payment_change_api.dart';
import 'payment_change_models.dart';

enum ChangeOutcome {
  edited('Değişiklikler kaydedildi.'),
  deleted('Ödeme silindi.'),
  alreadyDeleted('Bu ödeme başka bir cihazda silinmiş.'),
  updatedElsewhere('Bu ödeme başka bir cihazda güncellendi.'),
  denied('Bu aracın kayıtlarına erişilemiyor.');

  const ChangeOutcome(this.message);
  final String message;
}

class PaymentChangeController extends ChangeNotifier {
  PaymentChangeController(this.account, this.api, PaymentSnapshot payment)
    : owner = account.accountId!,
      _payment = payment {
    account.addListener(_accountChanged);
  }
  final AccountController account;
  final PaymentChangeApi api;
  final String owner;
  PaymentSnapshot? _payment;
  PaymentSnapshot? get payment => _payment;
  PaymentJson? _values;
  PaymentJson? get values => _values;
  ChangePreview? _preview;
  ChangePreview? get preview => _preview;
  PaymentSnapshot? _current;
  PaymentSnapshot? get current => _current;
  (ChangeAction, PaymentJson)? _pending;
  bool _busy = false;
  bool get busy => _busy;
  bool get uncertain => !busy && _pending != null;
  bool get ended => _payment == null;
  bool get _locked => ended || busy || uncertain || _current != null;
  ChangeOutcome? outcome;
  String? error;

  void _accountChanged() {
    if (!ended && account.accountId != owner) {
      _busy = false;
      _finish(ChangeOutcome.denied);
      notifyListeners();
    }
  }

  void _finish(ChangeOutcome? result) {
    account.removeListener(_accountChanged);
    _payment = _current = null;
    _values = null;
    _preview = null;
    _pending = null;
    error = null;
    outcome = result;
  }

  @override
  void dispose() {
    _busy = false;
    _finish(null);
    super.dispose();
  }

  PaymentJson get _edit => Map<String, dynamic>.unmodifiable({
    'version': _payment!.version,
    (_payment!.fuel ? 'refueling' : 'expense'): _values,
  });

  Future<void> check(PaymentJson input) async {
    if (_locked) return;
    _values = Map<String, dynamic>.unmodifiable({
      ...input,
      'draftId': _payment!.input['draftId'],
    });
    _preview = null;
    await _run(ChangeAction.preview, _edit);
  }

  void revise() {
    if (_locked) return;
    _preview = null;
    error = null;
    notifyListeners();
  }

  Future<void> confirmEdit({bool separate = false}) async {
    final review = _preview;
    if (_locked || review == null || (review.previous != null) != separate) {
      return;
    }
    await _run(
      ChangeAction.edit,
      Map.unmodifiable({
        'requestId': newDraftId(),
        'edit': _edit,
        'separateFrom': ?review.previous?.id,
        'confirmationToken': ?review.confirmationToken,
      }),
    );
  }

  Future<void> confirmDelete({required int reviewedVersion}) async {
    if (_locked || _payment!.version != reviewedVersion || _values != null) {
      return;
    }
    await _run(
      ChangeAction.delete,
      Map.unmodifiable({
        'requestId': newDraftId(),
        'version': reviewedVersion,
        'confirmDelete': true,
      }),
    );
  }

  Future<void> retry() async {
    final pending = _pending;
    if (!uncertain || pending == null) return;
    await _run(pending.$1, pending.$2);
  }

  void acceptCurrent() {
    if (busy || _current == null) return;
    _payment = _current;
    _current = null;
    _values = null;
    error = null;
    notifyListeners();
  }

  Future<void> recheckMine() async {
    final mine = _values;
    if (busy || _current == null || mine == null) return;
    _payment = _current;
    _current = null;
    await check(mine);
  }

  Future<void> _run(ChangeAction action, PaymentJson body) async {
    final target = _payment!;
    final writing = action != ChangeAction.preview;
    final retrying = _pending != null;
    _busy = true;
    error = null;
    notifyListeners();
    try {
      final result = await account.authorized((token) {
        if (ended || account.accountId != owner) {
          throw const AccountFailure('session_invalid');
        }
        return api.send(token, target, action, body);
      });
      if (ended) return;
      _pending = null;
      if (result.applied && writing) {
        _finish(
          action == ChangeAction.delete
              ? ChangeOutcome.deleted
              : ChangeOutcome.edited,
        );
      } else if (result.current != null) {
        _preview = null;
        _current = result.current;
      } else if (result.preview != null && action != ChangeAction.delete) {
        _preview = result.preview;
      } else {
        throw const FormatException();
      }
    } catch (e) {
      if (ended) return;
      final code = e is AccountFailure ? e.code : 'network';
      if (const {
        'not_found',
        'forbidden',
        'session_invalid',
        'session_inactive',
      }.contains(code)) {
        _finish(ChangeOutcome.denied);
      } else if (code == 'deleted') {
        _finish(ChangeOutcome.alreadyDeleted);
      } else {
        error = code;
        if (writing &&
            (code == 'network' || (retrying && code == 'rate_limit'))) {
          _pending = (action, body);
        } else {
          _pending = null;
          _preview = null;
        }
      }
    } finally {
      if (_busy) {
        _busy = false;
        notifyListeners();
      }
    }
  }
}
