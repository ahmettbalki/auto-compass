import 'dart:async';

import 'package:auto_compass/expenses/expense_controller.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:auto_compass/refueling/refueling_controller.dart';
import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:auto_compass/transactions/payment_change_controller.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'expense_fakes.dart';
import 'garage_controller_test.dart';
import 'payment_change_fakes.dart';
import 'refueling_fakes.dart';

void main() {
  late ChangeFake fake;
  late PaymentChangeController c;
  setUp(() async {
    fake = ChangeFake();
    final account = await signedInGarageAccount();
    c = PaymentChangeController(account, fake, samplePayment());
    addTearDown(account.dispose);
    addTearDown(c.dispose);
  });

  test(
    'closed details ignore late success and access denial clears both lists',
    () async {
      final expenses = ExpenseFake()
        ..rows.add(ExpenseEntry('x', 'clio', sampleExpense(), version: 5));
      final fuel = FuelFake()
        ..rows.add(FuelEntry('y', 'clio', sampleFuel(), version: 7));
      final e = ExpenseController(c.account, expenses, 'clio');
      final f = RefuelingController(c.account, fuel, 'clio');
      addTearDown(e.dispose);
      addTearDown(f.dispose);
      await Future.wait([e.load(), f.load()]);
      final wait = Completer<void>();
      expenses.pending = fuel.pending = wait;
      final opening = Future.wait([e.open('x'), f.open('y')]);
      e.closeDetail();
      f.closeDetail();
      wait.complete();
      await opening;
      expect(e.detail, isNull);
      expect(f.detail, isNull);
      await Future.wait([e.open('x'), f.open('y')]);
      expect(e.detail!.version, 5);
      expect(f.detail!.version, 7);
      expenses.detailFailure = 'not_found';
      fuel.detailFailure = 'forbidden';
      await Future.wait([e.open('x'), f.open('y')]);
      expect(e.list, isNull);
      expect(f.list, isNull);
      expect(e.detail, isNull);
      expect(f.detail, isNull);
      expect(e.ended && f.ended, isTrue);
    },
  );

  for (final delete in [false, true]) {
    test(
      'lost reply and double tap preserve exact request, delete=$delete',
      () async {
        final values = {
          ...samplePayment(amount: 210000).input,
          'draftId': 'wrong',
        };
        if (!delete) await c.check(values);
        values['amountCents'] = 1;
        fake.wait = Completer<void>();
        fake.replies.addAll(['network', 'rate_limit']);
        Future<void> send() =>
            delete ? c.confirmDelete(reviewedVersion: 1) : c.confirmEdit();
        final first = send();
        await send();
        expect(c.busy, isTrue);
        fake.wait!.complete();
        await first;
        expect(c.uncertain, isTrue);
        expect(c.outcome, isNull);
        final body = fake.calls.last.$3;
        expect(body['requestId'], isNotEmpty);
        if (!delete) {
          expect(body['edit']['expense'], samplePayment(amount: 210000).input);
          expect(body['edit']['version'], 1);
        } else {
          expect(body['version'], 1);
          expect(body['confirmDelete'], isTrue);
        }
        await c.check(values);
        await send();
        c.revise();
        expect(fake.calls, hasLength(delete ? 1 : 2));
        await c.retry();
        expect(c.uncertain, isTrue);
        await c.retry();
        expect(fake.calls.last.$3, same(body));
        expect(fake.calls[fake.calls.length - 2].$3, same(body));
        expect(
          c.outcome,
          delete ? ChangeOutcome.deleted : ChangeOutcome.edited,
        );
        expect(c.payment, isNull);
        expect(c.values, isNull);
        await c.retry();
        expect(fake.calls, hasLength(delete ? 3 : 4));
      },
    );
  }

  test(
    'conflict needs new preview and fresh approval on newest version',
    () async {
      await c.check(samplePayment(amount: 220000).input);
      fake.replies.add(
        ChangeResult.conflict(samplePayment(version: 2, amount: 210000)),
      );
      await c.confirmEdit();
      final old = fake.calls.last.$3['requestId'];
      expect(c.current!.input['amountCents'], 210000);
      expect(c.values!['amountCents'], 220000);
      expect(c.preview, isNull);
      await c.confirmEdit();
      expect(fake.calls, hasLength(2));
      await c.recheckMine();
      expect(fake.calls.last.$3['version'], 2);
      expect(fake.calls.last.$2, ChangeAction.preview);
      await c.confirmEdit();
      expect(fake.calls.last.$3['requestId'], isNot(old));
      expect(fake.calls.last.$3['edit']['version'], 2);
      expect(c.outcome, ChangeOutcome.edited);
    },
  );

  test('old delete approval cannot delete accepted newer version', () async {
    fake.replies.add(ChangeResult.conflict(samplePayment(version: 2)));
    await c.confirmDelete(reviewedVersion: 1);
    c.acceptCurrent();
    await c.confirmDelete(reviewedVersion: 1);
    expect(fake.calls, hasLength(1));
    fake.replies.add('deleted');
    await c.confirmDelete(reviewedVersion: 2);
    expect(
      fake.calls.last.$3['requestId'],
      isNot(fake.calls.first.$3['requestId']),
    );
    expect(c.outcome, ChangeOutcome.alreadyDeleted);
    expect(c.payment, isNull);
  });

  test('new duplicate requires separate approval, definitive rejection unlocks form', () async {
    await c.check(samplePayment().input);
    fake.replies.add(
      ChangeResult.preview(
        ChangePreview(
          previous: samplePayment(id: 'other'),
          confirmationToken: 'bound',
        ),
      ),
    );
    await c.confirmEdit();
    await c.confirmEdit();
    expect(fake.calls, hasLength(2));
    fake.replies.add('invalid_odometer');
    await c.confirmEdit(separate: true);
    expect(fake.calls.last.$3['separateFrom'], 'other');
    expect(fake.calls.last.$3['confirmationToken'], 'bound');
    expect(
      fake.calls.last.$3['requestId'],
      isNot(fake.calls[1].$3['requestId']),
    );
    expect(c.uncertain, isFalse);
    expect(c.preview, isNull);
    expect(c.error, 'invalid_odometer');
    expect(c.values, isNotNull);
  });

  test('session renewal reuses the exact same body', () async {
    fake.replies.add('session_invalid');
    await c.confirmDelete(reviewedVersion: 1);
    expect(fake.calls, hasLength(2));
    expect(fake.calls.last.$1, isNot(fake.calls.first.$1));
    expect(fake.calls.last.$3, same(fake.calls.first.$3));
    expect(c.outcome, ChangeOutcome.deleted);
  });

  for (final code in ['not_found', 'forbidden']) {
    test('$code clears all values after an uncertain edit', () async {
      await c.check(samplePayment().input);
      fake.replies.addAll(['network', code]);
      await c.confirmEdit();
      await c.retry();
      expect(c.payment, isNull);
      expect(c.values, isNull);
      expect(c.preview, isNull);
      expect(c.current, isNull);
      expect(c.uncertain, isFalse);
      expect(c.outcome, ChangeOutcome.denied);
    });
  }

  test('logout and account replacement discard late success', () async {
    await c.check(samplePayment().input);
    fake.wait = Completer<void>();
    final pending = c.confirmEdit();
    await c.account.logout();
    expect(c.values, isNull);
    expect(c.payment, isNull);
    expect(c.preview, isNull);
    (c.account.api as GarageFakeAccountApi).owner = 'other';
    await c.account.submit('login', {});
    fake.wait!.complete();
    await pending;
    expect(c.outcome, ChangeOutcome.denied);
    expect(c.busy, isFalse);
    await c.retry();
    expect(fake.calls, hasLength(2));
  });
}
