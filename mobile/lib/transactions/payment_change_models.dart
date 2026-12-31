import '../expenses/expense_models.dart';

typedef PaymentJson = Map<String, dynamic>;

class PaymentFormData {
  const PaymentFormData({
    required this.input,
    required this.purchase,
    required this.busy,
    required this.error,
    required this.dateError,
    required this.check,
    required this.edit,
    required this.cancel,
  });

  final PaymentJson? input;
  final String purchase;
  final bool busy;
  final String? error, dateError;
  final Future<void> Function(PaymentJson) check;
  final void Function() edit, cancel;
}

enum ChangeAction { preview, edit, delete }

class PaymentSnapshot {
  PaymentSnapshot(
    this.id,
    this.vehicle,
    this.version,
    this.fuel,
    PaymentJson values,
  ) : input = Map.unmodifiable(values) {
    final date = input['date'];
    final amount = input['amountCents'];
    final draft = input['draftId'];
    final km = input['odometer'];
    if (id.isEmpty ||
        vehicle.isEmpty ||
        version < 1 ||
        draft is! String ||
        draft.isEmpty ||
        date is! String ||
        isoDay(displayDay(date)) != date ||
        amount is! int ||
        amount <= 0 ||
        amount > 999999999999999999 ||
        (km != null && (km is! int || km < 0))) {
      throw const FormatException();
    }
    if (fuel) {
      final liters = input['milliliters'];
      final price = input['unitPriceTenThousandths'];
      if ((input.containsKey('missingBefore') &&
              input['missingBefore'] is! bool) ||
          input['fuelType'] is! String ||
          liters is! int ||
          liters <= 0 ||
          liters > 999999999999 ||
          (price != null &&
              (price is! int || price <= 0 || price > 999999999999)) ||
          !const {'full', 'partial', 'unknown'}.contains(input['tank']) ||
          (input['station'] != null && input['station'] is! String)) {
        throw const FormatException();
      }
    } else if (!categories.containsKey(input['category']) ||
        (input['business'] != null && input['business'] is! String) ||
        (input['description'] != null && input['description'] is! String)) {
      throw const FormatException();
    }
  }

  final String id, vehicle;
  final int version;
  final bool fuel;
  final PaymentJson input;

  PaymentSnapshot related(PaymentJson data, {required bool samePayment}) {
    final values = data[fuel ? 'refueling' : 'expense'];
    if (values is! PaymentJson ||
        data[fuel ? 'expense' : 'refueling'] != null ||
        (data['id'] == id) != samePayment ||
        (values['draftId'] == input['draftId']) != samePayment ||
        data['version'] is! int ||
        (samePayment && data['version'] <= version)) {
      throw const FormatException();
    }
    return PaymentSnapshot(data['id'], vehicle, data['version'], fuel, values);
  }
}

class ChangePreview {
  const ChangePreview({
    this.previous,
    this.confirmationToken,
    this.calculatedCents,
  });
  final PaymentSnapshot? previous;
  final String? confirmationToken;
  final BigInt? calculatedCents;
}

class ChangeResult {
  const ChangeResult.preview(ChangePreview value)
    : preview = value,
      current = null,
      applied = false;
  const ChangeResult.conflict(PaymentSnapshot value)
    : current = value,
      preview = null,
      applied = false;
  const ChangeResult.applied() : applied = true, preview = null, current = null;
  final ChangePreview? preview;
  final PaymentSnapshot? current;
  final bool applied;
}
