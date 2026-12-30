import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/transactions/payment_change_api.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';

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
