import 'dart:async';

import 'package:auto_compass/refueling/refueling_controller.dart';
import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'garage_controller_test.dart';
import 'refueling_fakes.dart';

void main() {
  test(
    'definitive rejection unlocks the same draft after a lost request',
    () async {
      final api = FuelFake()
        ..saveErrors.addAll(['network', 'invalid_odometer']);
      final c = RefuelingController(await signedInGarageAccount(), api, 'clio');
      await c.load();
      c.begin();
      final draft = c.draftId;
      await c.check({...sampleFuel(), 'odometer': 48100});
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
      final api = FuelFake()..fail = true;
      final phone = RefuelingController(
        await signedInGarageAccount(),
        api,
        'clio',
      );
      final tablet = RefuelingController(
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
      await phone.check(sampleFuel());
      await tablet.load();
      expect(tablet.list!.rows, isEmpty);
      await phone.confirm();
      await tablet.load();
      expect(tablet.vehicle, 'egea');
      expect(tablet.list!.rows, isEmpty);
      final clio = RefuelingController(tablet.account, api, 'clio');
      await clio.load();
      expect(clio.list!.rows.single.input['amountCents'], 125000);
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
      final api = FuelFake();
      final c = RefuelingController(await signedInGarageAccount(), api, 'clio');
      await c.load();
      c.begin();
      await c.check(sampleFuel());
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
    },
  );
  for (final owner in ['owner', 'other']) {
    test('late save hidden after logout and login as $owner', () async {
      final account = await signedInGarageAccount();
      final api = FuelFake();
      final c = RefuelingController(account, api, 'clio');
      await c.load();
      c.begin();
      await c.check(sampleFuel());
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
  test(
    'currency uses exact scaled integers including overflow-sized products',
    () {
      expect(
        calculated({
          'milliliters': 999999999999,
          'unitPriceTenThousandths': 999999999999,
        }),
        BigInt.parse('9999999999980000000'),
      );
      expect(scaled('1.250,00', 2, 999999999999999999), 125000);
      expect(scaled('99999999999999999,99', 2, 999999999999999999), isNull);
      expect(scaled('0,001', 3, 999999999999), 1);
    },
  );
}
