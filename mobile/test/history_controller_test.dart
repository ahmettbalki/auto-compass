import 'dart:async';

import 'package:auto_compass/history/history_controller.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'garage_controller_test.dart';
import 'history_fakes.dart';

void main() {
  for (final code in ['forbidden', 'not_found']) {
    test('late $code after returning from detail clears the vehicle', () async {
      final api = HistoryFake();
      final c = HistoryController(await signedInGarageAccount(), api, 'clio');
      await c.load();
      api.delay = Completer<void>();
      final opening = c.open(c.result!.rows.first);
      c.close();
      expect(c.result!.running, BigInt.from(365050));
      api.failure = code;
      api.delay!.complete();
      await opening;
      expect(c.result, isNull);
      expect(c.opened, isNull);
      expect(c.detail, isNull);
      expect(c.purchase, isNull);
      expect(c.error, contains('erişilemiyor'));
      c.dispose();
    });
  }

  test('late successful detail cannot reopen a closed payment', () async {
    final api = HistoryFake();
    final c = HistoryController(await signedInGarageAccount(), api, 'clio');
    await c.load();
    api.delay = Completer<void>();
    final opening = c.open(c.result!.rows.first);
    c.close();
    api.delay!.complete();
    await opening;
    expect(c.result!.running, BigInt.from(365050));
    expect(c.opened, isNull);
    expect(c.detail, isNull);
    expect(c.error, isNull);
    c.dispose();
  });

  test('late denial after disposal does not notify a closed screen', () async {
    final api = HistoryFake();
    final c = HistoryController(await signedInGarageAccount(), api, 'clio');
    await c.load();
    api.delay = Completer<void>();
    final opening = c.open(c.result!.rows.first);
    c.dispose();
    api.failure = 'forbidden';
    api.delay!.complete();
    await opening;
    expect(c.error, isNull);
    expect(c.result, isNull);
  });

  test('refresh is atomic and stale filter results are ignored', () async {
    final api = HistoryFake()..failure = 'network';
    final c = HistoryController(await signedInGarageAccount(), api, 'clio');
    await c.load();
    expect(c.error, isNotNull);
    expect(c.result, isNull);
    api.failure = null;
    await c.load();
    expect(c.result!.running, BigInt.from(365050));
    api.failure = 'network';
    await c.load();
    expect(c.error, isNotNull);
    expect(c.result!.rows, hasLength(2));
    expect(c.result!.running, BigInt.from(365050));
    api.failure = null;
    api.rows.add(const PaymentRow('park', '2026-12-09', 'parking', 7500));
    await c.load();
    expect(c.result!.running, BigInt.from(372550));
    expect(c.result!.rows, hasLength(3));
    final pending = Completer<void>();
    api.delay = pending;
    final stale = c.load(const HistoryFilter(category: 'fuel'));
    expect(c.result, isNull);
    await c.load(const HistoryFilter(category: 'maintenance'));
    pending.complete();
    await stale;
    expect(c.result!.rows.single.id, 'service');
    expect(c.result!.running, BigInt.from(240000));
    c.dispose();
  });
  test('denied refresh clears every previous payment', () async {
    final api = HistoryFake();
    final c = HistoryController(await signedInGarageAccount(), api, 'clio');
    await c.load();
    api.failure = 'not_found';
    await c.load();
    expect(c.result, isNull);
    expect(c.error, contains('erişilemiyor'));
    expect(c.today, isNull);
    c.dispose();
  });
  test(
    'new account cannot receive late details of another vehicle owner',
    () async {
      final account = await signedInGarageAccount();
      final api = HistoryFake();
      final c = HistoryController(account, api, 'clio');
      final other = HistoryController(
        await signedInGarageAccount(),
        api,
        'egea',
      );
      await c.load();
      await other.load();
      expect(c.result!.vehicle, 'clio');
      expect(other.result!.vehicle, 'egea');
      api.delay = Completer<void>();
      final opening = c.open(c.result!.rows.first);
      await account.logout();
      expect(c.result, isNull);
      (account.api as GarageFakeAccountApi).owner = 'other';
      await account.submit('login', {
        'email': 'test@example.com',
        'password': 'test',
      });
      api.delay!.complete();
      await opening;
      expect(c.opened, isNull);
      expect(c.detail, isNull);
      expect(c.result, isNull);
      c.dispose();
      other.dispose();
    },
  );
}
