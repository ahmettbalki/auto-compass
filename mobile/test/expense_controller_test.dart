import 'dart:async';

import 'package:auto_compass/expenses/expense_controller.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'garage_controller_test.dart';
import 'expense_fakes.dart';

void main() {
  test(
    'definitive rejection unlocks the same draft after a lost request',
    () async {
      final api = ExpenseFake()
        ..saveErrors.addAll(['network', 'invalid_odometer']);
      final c = ExpenseController(await signedInGarageAccount(), api, 'clio');
      await c.load();
      c.begin();
      final draft = c.draftId;
      await c.check({...sampleExpense(), 'odometer': 48100});
      await c.confirm();
      expect(c.uncertain, isTrue);
      await c.confirm();
      expect(c.uncertain, isFalse);
      expect(c.error, contains('Kilometre'));
      expect(api.sent.last, same(api.sent.first));
      expect(api.rows, isEmpty);
      c.edit();
      expect(c.preview, isNull);
      expect(c.input!['odometer'], 48100);
      await c.check({...c.input!, 'odometer': 48200});
      await c.confirm();
      expect(api.rows.single.input['draftId'], draft);
      expect(api.rows.single.input['odometer'], 48200);
    },
  );
  test(
    'refresh preserves rows and a second device cannot redirect a draft',
    () async {
      final api = ExpenseFake()..fail = true;
      final phone = ExpenseController(
        await signedInGarageAccount(),
        api,
        'clio',
      );
      final tablet = ExpenseController(
        await signedInGarageAccount(),
        api,
        'egea',
      );
      await phone.load();
      expect(phone.list, isNull);
      expect(phone.error, isNotNull);
      api.fail = false;
      await phone.load();
      phone.begin();
      await phone.check({
        ...sampleExpense(),
        'business': 'Örnek Servis',
        'odometer': 48500,
        'description': 'Yağ değişimi',
      });
      await tablet.load();
      expect(tablet.error, isNull);
      expect(tablet.list!.rows, isEmpty);
      const parking = {
        'date': '2026-12-09',
        'category': 'parking',
        'amountCents': 7500,
        'draftId': 'egea-parking',
        'business': 'Merkez Otopark',
      };
      api.rows.add(ExpenseEntry('parking-1', 'egea', parking));
      Future<void> refreshEgea() async {
        await tablet.load();
        expect(tablet.error, isNull);
        expect(tablet.vehicle, 'egea');
        expect(tablet.list!.today, api.today);
        final row = tablet.list!.rows.single;
        expect(row.id, 'parking-1');
        expect(row.vehicle, 'egea');
        expect(row.input, parking);
      }

      await refreshEgea();
      await phone.confirm();
      expect(tablet.list!.rows.where((e) => e.vehicle == 'clio'), isEmpty);
      api.today = '2026-12-24';
      await refreshEgea();
      final clio = ExpenseController(tablet.account, api, 'clio');
      await clio.load();
      expect(clio.list!.rows.single.input['amountCents'], 240000);
      expect(clio.list!.rows.single.input, api.sent.single);
      api.fail = true;
      await clio.load();
      expect(clio.error, isNotNull);
      expect(clio.list!.rows.single.vehicle, 'clio');
      expect(phone.vehicle, 'clio');
    },
  );
  test(
    'double tap and lost response preserve the exact confirmed request',
    () async {
      final api = ExpenseFake();
      final c = ExpenseController(await signedInGarageAccount(), api, 'clio');
      await c.load();
      c.begin();
      await c.check(sampleExpense());
      api.pending = Completer();
      api.lose = true;
      final first = c.confirm();
      await c.confirm();
      expect(c.busy, isTrue);
      expect(api.sent, hasLength(1));
      api.pending!.complete();
      await first;
      expect(c.uncertain, isTrue);
      c.edit();
      c.cancel();
      c.begin();
      expect(c.input, api.sent.single);
      await c.confirm();
      expect(api.sent.first, same(api.sent.last));
      expect(api.rows, hasLength(1));
      expect(c.list!.rows.single.id, api.rows.single.id);
      expect(c.detail!.id, api.rows.single.id);
    },
  );
  for (final owner in ['owner', 'other']) {
    test('late save hidden after logout and login as $owner', () async {
      final account = await signedInGarageAccount();
      final api = ExpenseFake();
      final c = ExpenseController(account, api, 'clio');
      await c.load();
      c.begin();
      await c.check(sampleExpense());
      api.pending = Completer();
      final saving = c.confirm();
      await account.logout();
      (account.api as GarageFakeAccountApi).owner = owner;
      await account.submit('login', {
        'email': 'test@example.com',
        'password': 'test',
      });
      api.pending!.complete();
      await saving;
      expect(c.ended, isTrue);
      expect(c.input, isNull);
      expect(c.preview, isNull);
      expect(c.list, isNull);
      expect(c.detail, isNull);
      expect(c.success, isNull);
    });
  }
  test('exact lira and visible boundaries', () {
    expect(scaled('1.250,50', 2, 999999999999999999), 125050);
    expect(
      scaled('9.999.999.999.999.999,99', 2, 999999999999999999),
      999999999999999999,
    );
    expect(scaled('10.000.000.000.000.000,00', 2, 999999999999999999), isNull);
  });
}
