import 'dart:async';

import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/reports/vehicle_report_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vehicle_report_fakes.dart';
import 'garage_controller_test.dart';

void main() {
  test(
    'keep last report only for the same period and clear it on denial',
    () async {
      final api = ReportFake();
      final account = await signedInGarageAccount();
      addTearDown(account.dispose);
      final c = VehicleReportController(account, api, 'clio');
      addTearDown(c.dispose);
      await c.load();
      api.failure = 'network';
      await c.load(const HistoryFilter(month: '2026-12'));
      expect(c.result!.running, BigInt.from(565000));
      expect(c.error, contains('yenilenemedi'));
      await c.load(const HistoryFilter(period: 'lifetime'));
      expect(c.result, isNull);
      api.failure = null;
      await c.load();
      expect(c.result!.total, BigInt.from(85565000));
      api.failure = 'not_found';
      await c.load();
      expect(c.ended, isTrue);
      expect(c.result, isNull);
      expect(c.purchase, isNull);
    },
  );
  test('ignore delayed reads after logout and account change', () async {
    final account = await signedInGarageAccount();
    addTearDown(account.dispose);
    final api = ReportFake();
    final c = VehicleReportController(account, api, 'clio');
    addTearDown(c.dispose);
    await c.load();
    api.delay = Completer<void>();
    final pending = c.load();
    await account.logout();
    expect(c.result, isNull);
    (account.api as GarageFakeAccountApi).owner = 'other';
    await account.submit('login', {
      'email': 'test@example.com',
      'password': 'test',
    });
    api.delay!.complete();
    await pending;
    expect(c.result, isNull);
    expect(c.ended, isTrue);
  });
  test('a late period cannot replace a newer result', () async {
    final account = await signedInGarageAccount();
    addTearDown(account.dispose);
    final wait = Completer<void>();
    final api = ReportFake()..delay = wait;
    final c = VehicleReportController(account, api, 'clio');
    addTearDown(c.dispose);
    final pending = c.load();
    await Future<void>.delayed(Duration.zero);
    api.delay = null;
    await c.load(const HistoryFilter(period: 'lifetime'));
    wait.complete();
    await pending;
    expect(c.result!.filter.period, 'lifetime');
  });
}
