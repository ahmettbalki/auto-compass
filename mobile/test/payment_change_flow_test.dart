import 'dart:async';

import 'package:auto_compass/account/account_controller.dart';
import 'package:auto_compass/transactions/payment_change_controller.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:auto_compass/transactions/payment_change_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'payment_change_fakes.dart';
import 'refueling_flow_test.dart' show fuelTap;

class ChangeHarness {
  final api = ChangeFake();
  late final AccountController account;
  final exits = <(ChangeOutcome?, PaymentSnapshot?)>[];

  Future<void> show(
    WidgetTester t,
    PaymentSnapshot payment, {
    bool deleting = false,
    Size size = const Size(360, 800),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    account = await signedInGarageAccount();
    addTearDown(account.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorSchemeSeed: const Color(0xff075c56)),
        home: Scaffold(
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: PaymentChangeScreen(
                  account: account,
                  api: api,
                  payment: payment,
                  name: 'Renault Clio',
                  purchase: '2026-11-15',
                  deleting: deleting,
                  onExit: (result, detail) => exits.add((result, detail)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'fuel prefill, clear station, compare price and retry the paid amount',
    (t) async {
      final h = ChangeHarness();
      final fuel = samplePayment(fuel: true, amount: 125050);
      await h.show(
        t,
        PaymentSnapshot(fuel.id, fuel.vehicle, 4, true, {
          ...fuel.input,
          'station': 'Merkez',
        }),
      );
      for (final text in [
        '10.12.2026',
        'Benzin',
        '25,000',
        '1.250,50',
        'Merkez',
        '50,0000',
        'Tam',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await t.enterText(find.byKey(const ValueKey('station')), '');
      h.api.replies.add(
        ChangeResult.preview(
          ChangePreview(calculatedCents: BigInt.from(125000)),
        ),
      );
      await fuelTap(t, 'Kontrol et');
      expect(find.text('İstasyon • Girilmedi'), findsOneWidget);
      expect(
        find.textContaining('Hesaplanan 1.250,00 TL. Ödenen 1.250,50 TL.'),
        findsOneWidget,
      );
      expect(find.textContaining('fark 0,50 TL'), findsOneWidget);
      h.api.replies.add('network');
      await fuelTap(t, 'Değişiklikleri kaydet');
      expect(h.exits, isEmpty);
      expect(find.text('Vazgeç'), findsNothing);
      final sent = h.api.calls.last.$3;
      expect(sent['edit']['version'], 4);
      expect(sent['edit']['refueling']['station'], isNull);
      expect(sent['edit']['refueling']['amountCents'], 125050);
      await fuelTap(t, 'Aynı isteği yeniden dene');
      expect(h.api.calls.last.$3, same(sent));
      expect(h.exits.single.$1, ChangeOutcome.edited);
    },
  );

  testWidgets(
    'expense stays an expense, validates precision and moves to repair in November',
    (t) async {
      final h = ChangeHarness();
      final p = samplePayment();
      await h.show(
        t,
        PaymentSnapshot(p.id, p.vehicle, 1, false, {
          ...p.input,
          'business': 'Servis',
          'odometer': 48500,
          'description': 'Yağ',
        }),
      );
      expect(find.text('Servis'), findsOneWidget);
      expect(find.text('Yağ'), findsOneWidget);
      await fuelTap(t, 'Bakım');
      expect(find.text('Yakıt'), findsNothing);
      await t.tap(find.text('Onarım').last);
      await t.pumpAndSettle();
      Future<void> enter(String field, String value) =>
          t.enterText(find.byKey(ValueKey(field)), value);
      await enter('amountCents', '1,001');
      await enter('date', '14.11.2026');
      await fuelTap(t, 'Kontrol et');
      expect(find.textContaining('2 ondalık'), findsOneWidget);
      expect(find.textContaining('15.11.2026 veya sonrası'), findsOneWidget);
      expect(h.api.calls, isEmpty);
      await enter('amountCents', '2100');
      await enter('date', '15.11.2026');
      for (final key in ['business', 'odometer', 'description']) {
        await enter(key, '');
      }
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Kategori • Onarım'), findsOneWidget);
      expect(find.text('Ödenen • 2.100,00 TL'), findsOneWidget);
      await fuelTap(t, 'Bilgileri düzelt');
      expect(find.text('15.11.2026'), findsOneWidget);
      expect(find.text('2.100,00'), findsOneWidget);
      await fuelTap(t, 'Kontrol et');
      await fuelTap(t, 'Değişiklikleri kaydet');
      expect(h.api.calls.last.$3['edit']['expense'], {
        ...p.input,
        'date': '2026-11-15',
        'category': 'repair',
        'amountCents': 210000,
        'business': null,
        'odometer': null,
        'description': null,
      });
      expect(h.exits.single.$1, ChangeOutcome.edited);
    },
  );

  for (final approve in [false, true]) {
    testWidgets('separate payment approval $approve affects only this edit', (
      t,
    ) async {
      final h = ChangeHarness();
      final payment = samplePayment();
      await h.show(t, payment);
      h.api.replies.add(
        ChangeResult.preview(
          ChangePreview(
            previous: samplePayment(id: 'other'),
            confirmationToken: 'bound',
          ),
        ),
      );
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Benzer ödeme'), findsOneWidget);
      expect(find.text('Değişiklikleri kaydet'), findsNothing);
      await fuelTap(t, approve ? 'Ayrı ödeme olarak onayla' : 'Vazgeç');
      if (approve) {
        expect(h.api.calls.last.$2, ChangeAction.edit);
        expect(h.api.calls.last.$3['separateFrom'], 'other');
        expect(h.api.calls.last.$3['confirmationToken'], 'bound');
        expect(h.exits.single.$1, ChangeOutcome.edited);
      } else {
        expect(h.api.calls, hasLength(1));
        expect(h.exits.single, (null, payment));
      }
    });
  }

  testWidgets('newer versions invalidate each prior approval', (t) async {
    final h = ChangeHarness();
    await h.show(t, samplePayment());
    await t.enterText(find.byKey(const ValueKey('amountCents')), '2200');
    await fuelTap(t, 'Kontrol et');
    h.api.replies.add(
      ChangeResult.conflict(samplePayment(version: 2, amount: 210000)),
    );
    await fuelTap(t, 'Değişiklikleri kaydet');
    expect(find.text('Ödenen • 2.100,00 TL'), findsOneWidget);
    expect(find.text('Ödenen • 2.200,00 TL'), findsOneWidget);
    await fuelTap(t, 'Değişikliğimi yeniden kontrol et');
    expect(h.api.calls.last.$2, ChangeAction.preview);
    expect(h.api.calls.last.$3['version'], 2);
    final newest = samplePayment(version: 3, amount: 200000);
    h.api.replies.add(ChangeResult.conflict(newest));
    await fuelTap(t, 'Değişiklikleri kaydet');
    expect(find.text('Ödenen • 2.000,00 TL'), findsOneWidget);
    expect(find.text('Değişiklikleri kaydet'), findsNothing);
    await fuelTap(t, 'Güncel kaydı kullan');
    expect(h.exits.single, (null, newest));
    expect(h.api.calls, hasLength(4));
  });

  testWidgets(
    'stale delete needs fresh confirmation and cannot be double submitted',
    (t) async {
      final h = ChangeHarness();
      await h.show(t, samplePayment(), deleting: true);
      h.api.replies.add(
        ChangeResult.conflict(samplePayment(version: 2, amount: 210000)),
      );
      const delete = 'Ödemeyi kalıcı olarak sil';
      await fuelTap(t, delete);
      expect(find.text(delete), findsNothing);
      await fuelTap(t, 'Güncel kayıt için silmeyi incele');
      expect(h.api.calls, hasLength(1));
      expect(find.text('Ödenen • 2.100,00 TL'), findsOneWidget);
      expect(find.text('Ödenen • 2.400,00 TL'), findsNothing);
      h.api.wait = Completer<void>();
      await fuelTap(t, delete);
      expect(find.text('İşlem sürüyor…'), findsOneWidget);
      await fuelTap(t, delete);
      expect(h.api.calls, hasLength(2));
      expect(h.api.calls.last.$3['version'], 2);
      expect(
        h.api.calls.last.$3['requestId'],
        isNot(h.api.calls.first.$3['requestId']),
      );
      h.api.wait!.complete();
      await t.pumpAndSettle();
      expect(h.exits.single.$1, ChangeOutcome.deleted);
    },
  );

  testWidgets('back cancels deletion without a write', (t) async {
    final h = ChangeHarness();
    final p = samplePayment();
    await h.show(t, p, deleting: true);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.api.calls, isEmpty);
    expect(h.exits.single, (null, p));
  });

  testWidgets('logout hides the comparison and clears both amounts', (t) async {
    final h = ChangeHarness();
    await h.show(t, samplePayment());
    h.api.replies.add(
      ChangeResult.conflict(samplePayment(version: 2, amount: 210000)),
    );
    await fuelTap(t, 'Kontrol et');
    expect(find.text('Güncel kayıt'), findsOneWidget);
    await h.account.logout();
    await t.pumpAndSettle();
    expect(find.textContaining('TL'), findsNothing);
    expect(h.exits.single, (ChangeOutcome.denied, null));
  });
}
