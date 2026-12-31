import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/history/history_api.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';

Map<String, dynamic> historyJson(
  HistoryFilter f,
  List<PaymentRow> rows, {
  String vehicle = 'clio',
  bool any = true,
}) {
  final sum = rows.fold(BigInt.zero, (n, r) => n + BigInt.from(r.cents));
  return {
    'vehicleId': vehicle,
    'today': '2026-12-30',
    'purchasedOn': '2026-11-15',
    'hasPayments': any,
    'selection': {
      ...f.query,
      if (f.period == 'month') 'month': f.month ?? '2026-12',
    },
    'items': [
      for (final r in rows)
        {
          'id': r.id,
          'date': r.date,
          'category': r.category,
          'amountCents': r.cents,
        },
    ],
    'runningCents': sum.toString(),
    if (f.period == 'lifetime') ...{
      'purchaseCents': '85000000',
      'totalCents': (sum + BigInt.from(85000000)).toString(),
    },
  };
}

class HistoryFake extends HistoryApi {
  HistoryFake() : super(Uri.parse('https://example.test'));
  String? failure;
  final updated = <String, PaymentSnapshot>{};
  Completer<void>? delay;
  final rows = <PaymentRow>[
    const PaymentRow('fuel1', '2026-12-16', 'fuel', 125050),
    const PaymentRow('service', '2026-12-10', 'maintenance', 240000),
  ];
  @override
  Future<HistoryResult> list(
    String token,
    String vehicle,
    HistoryFilter filter,
  ) async {
    final pending = delay;
    delay = null;
    await pending?.future;
    if (failure != null) throw AccountFailure(failure!);
    final matches = rows
        .where(
          (r) =>
              (filter.category == 'all' || r.category == filter.category) &&
              (filter.period != 'month' ||
                  r.date.startsWith(filter.month ?? '2026-12')) &&
              (filter.from == null ||
                  r.date.compareTo(filter.from!) >= 0 &&
                      r.date.compareTo(filter.to!) <= 0),
        )
        .toList();
    return HistoryResult.parse(
      historyJson(filter, matches, vehicle: vehicle, any: rows.isNotEmpty),
      vehicle,
      filter,
    );
  }

  @override
  Future<PaymentSnapshot> detail(
    String token,
    String vehicle,
    PaymentRow row,
  ) async {
    await delay?.future;
    if (failure != null) throw AccountFailure(failure!);
    if (updated[row.id] case final saved?) return saved;
    return PaymentSnapshot(row.id, vehicle, 1, row.category == 'fuel', {
      'draftId': 'draft-${row.id}',
      'date': row.date,
      'amountCents': row.cents,
      'odometer': 48500,
      if (row.category == 'fuel') ...{
        'fuelType': 'Benzin',
        'milliliters': 25000,
        'station': 'Merkez',
        'tank': 'full',
      } else ...{
        'category': row.category,
        'business': 'Örnek Servis',
        'description': 'Yağ değişimi',
      },
    });
  }
}
