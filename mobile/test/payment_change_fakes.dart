import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:auto_compass/transactions/payment_change_api.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';

import 'expense_fakes.dart';
import 'history_fakes.dart';
import 'refueling_fakes.dart';

PaymentSnapshot samplePayment({
  int version = 1,
  int amount = 240000,
  bool fuel = false,
  String id = 'payment',
}) => PaymentSnapshot(id, 'clio', version, fuel, {
  'draftId': 'draft-$id',
  'date': '2026-12-10',
  'amountCents': amount,
  if (fuel) ...{
    'fuelType': 'Benzin',
    'milliliters': 25000,
    'unitPriceTenThousandths': 500000,
    'tank': 'full',
  } else
    'category': 'maintenance',
});

class GarageChanges extends ChangeFake {
  final expenses = ExpenseFake()
    ..rows.add(ExpenseEntry('service', 'clio', sampleExpense(), version: 1));
  final fuel = FuelFake()
    ..rows.add(
      FuelEntry('fuel1', 'clio', {
        ...sampleFuel(),
        'amountCents': 125050,
      }, version: 1),
    );
  final history = HistoryFake();

  void remove(String id) {
    history.updated.remove(id);
    history.rows.removeWhere((r) => r.id == id);
    expenses.rows.removeWhere((r) => r.id == id);
    fuel.rows.removeWhere((r) => r.id == id);
  }

  @override
  Future<ChangeResult> send(
    String token,
    PaymentSnapshot target,
    ChangeAction action,
    PaymentJson body,
  ) async {
    final result = await super.send(token, target, action, body);
    if (!result.applied) return result;
    if (action == ChangeAction.delete) {
      remove(target.id);
      return result;
    }
    final PaymentJson input =
        body['edit'][target.fuel ? 'refueling' : 'expense'];
    final index = history.rows.indexWhere((r) => r.id == target.id);
    history.updated[target.id] = PaymentSnapshot(
      target.id,
      target.vehicle,
      target.version + 1,
      target.fuel,
      input,
    );
    history.rows[index] = PaymentRow(
      target.id,
      input['date'],
      target.fuel ? 'fuel' : input['category'],
      input['amountCents'],
    );
    if (target.fuel) {
      fuel.rows[0] = FuelEntry(
        target.id,
        target.vehicle,
        input,
        version: target.version + 1,
      );
    } else {
      expenses.rows[0] = ExpenseEntry(
        target.id,
        target.vehicle,
        input,
        version: target.version + 1,
      );
    }
    return result;
  }
}

class ChangeFake implements PaymentChangeApi {
  @override
  Uri get base => Uri.parse('https://example.test');
  final calls = <(String, ChangeAction, PaymentJson)>[];
  Completer<void>? wait;
  final replies = <Object>[];

  @override
  Future<ChangeResult> send(
    String token,
    PaymentSnapshot target,
    ChangeAction action,
    PaymentJson body,
  ) async {
    calls.add((token, action, body));
    await wait?.future;
    if (replies.isEmpty) {
      return action == ChangeAction.preview
          ? const ChangeResult.preview(ChangePreview())
          : const ChangeResult.applied();
    }
    final reply = replies.removeAt(0);
    if (reply is String) throw AccountFailure(reply);
    return reply as ChangeResult;
  }
}
