import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/refueling/refueling_api.dart';
import 'package:auto_compass/refueling/refueling_models.dart';

FuelJson sampleFuel() => {
  'date': '2026-12-16',
  'fuelType': 'Benzin',
  'milliliters': 25000,
  'amountCents': 125000,
  'tank': 'unknown',
};

class FuelFake implements RefuelingApi {
  String today = '2026-12-23';
  int current = 48000;
  @override
  Uri get baseUri => Uri.parse('https://example.invalid');
  final rows = <FuelEntry>[];
  bool fail = false, lose = false;
  Completer<void>? pending;
  final sent = <FuelJson>[];
  final saveErrors = <String>[];
  final confirmations = <String?>[];
  final tokens = <String?>[];
  @override
  Future<FuelList> list(String token, String vehicle) async {
    await pending?.future;
    if (fail) throw const AccountFailure('network');
    return FuelList(
      today,
      '2026-12-01',
      current,
      rows.where((e) => e.vehicle == vehicle).toList(),
    );
  }

  String? detailFailure;
  @override
  Future<FuelEntry> detail(String token, String vehicle, String id) async {
    await pending?.future;
    if (detailFailure != null) throw AccountFailure(detailFailure!);
    final row = rows.singleWhere((e) => e.vehicle == vehicle && e.id == id);
    return FuelEntry(id, vehicle, {
      'draftId': 'draft-$id',
      ...row.input,
    }, version: row.version ?? 1);
  }

  @override
  Future<FuelResult> preview(
    String token,
    String vehicle,
    FuelJson input,
  ) async {
    await pending?.future;
    if ((input['date'] as String).compareTo(today) > 0) {
      throw const AccountFailure('invalid_date');
    }
    return FuelResult(
      confirmationToken:
          rows.any(
            (e) =>
                e.vehicle == vehicle &&
                e.input['amountCents'] == input['amountCents'],
          )
          ? 'bound'
          : null,
      cents: calculated(input),
      previous: rows
          .where(
            (e) =>
                e.vehicle == vehicle &&
                e.input['amountCents'] == input['amountCents'],
          )
          .firstOrNull,
    );
  }

  @override
  Future<FuelResult> save(
    String token,
    String vehicle,
    FuelJson input,
    String? separate,
    String? confirmationToken,
  ) async {
    sent.add(input);
    confirmations.add(separate);
    tokens.add(confirmationToken);
    await pending?.future;
    if (saveErrors.isNotEmpty) throw AccountFailure(saveErrors.removeAt(0));
    var row = rows
        .where((e) => e.input['draftId'] == input['draftId'])
        .firstOrNull;
    if (row == null) {
      row = FuelEntry('id-${rows.length}', vehicle, input, version: 1);
      rows.insert(0, row);
    }
    if (lose) {
      lose = false;
      throw const AccountFailure('network');
    }
    return FuelResult(saved: row);
  }
}
