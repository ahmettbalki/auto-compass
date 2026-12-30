import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/expenses/expense_api.dart';
import 'package:auto_compass/expenses/expense_models.dart';

ExpenseJson sampleExpense() => {
  'date': '2026-12-10',
  'category': 'maintenance',
  'amountCents': 240000,
};

class ExpenseFake implements ExpenseApi {
  String today = '2026-12-23';
  int current = 48000;
  @override
  Uri get baseUri => Uri.parse('https://example.invalid');
  final rows = <ExpenseEntry>[];
  bool fail = false, lose = false;
  Completer<void>? pending;
  final sent = <ExpenseJson>[];
  final saveErrors = <String>[];
  final confirmations = <String?>[];
  final tokens = <String?>[];
  @override
  Future<ExpenseList> list(String token, String vehicle) async {
    await pending?.future;
    if (fail) throw const AccountFailure('network');
    return ExpenseList(
      today,
      '2026-12-01',
      current,
      rows.where((e) => e.vehicle == vehicle).toList(),
    );
  }

  String? detailFailure;
  @override
  Future<ExpenseEntry> detail(String token, String vehicle, String id) async {
    await pending?.future;
    if (detailFailure != null) throw AccountFailure(detailFailure!);
    final row = rows.singleWhere((e) => e.vehicle == vehicle && e.id == id);
    return ExpenseEntry(id, vehicle, {
      'draftId': 'draft-$id',
      ...row.input,
    }, version: row.version ?? 1);
  }

  @override
  Future<ExpenseResult> preview(
    String token,
    String vehicle,
    ExpenseJson input,
  ) async {
    await pending?.future;
    if ((input['date'] as String).compareTo(today) > 0) {
      throw const AccountFailure('invalid_date');
    }
    return ExpenseResult(
      confirmationToken:
          rows.any(
            (e) =>
                e.vehicle == vehicle &&
                [
                  'date',
                  'category',
                  'amountCents',
                ].every((k) => e.input[k] == input[k]),
          )
          ? 'bound'
          : null,

      previous: rows
          .where(
            (e) =>
                e.vehicle == vehicle &&
                [
                  'date',
                  'category',
                  'amountCents',
                ].every((k) => e.input[k] == input[k]),
          )
          .firstOrNull,
    );
  }

  @override
  Future<ExpenseResult> save(
    String token,
    String vehicle,
    ExpenseJson input,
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
      row = ExpenseEntry('id-${rows.length}', vehicle, input, version: 1);
      rows.insert(0, row);
    }
    if (lose) {
      lose = false;
      throw const AccountFailure('network');
    }
    return ExpenseResult(saved: row);
  }
}
