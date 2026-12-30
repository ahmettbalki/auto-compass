import 'dart:async';

import 'package:auto_compass/account/account_controller.dart';
import 'package:auto_compass/garage/garage_app.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/transactions/payment_change_controller.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:auto_compass/transactions/payment_change_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'history_flow_test.dart' show tapHistory;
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

Future<GarageChanges> showChanges(
  WidgetTester t,
  String entry, {
  Size size = const Size(360, 800),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final account = await signedInGarageAccount();
  addTearDown(account.dispose);
  final api = GarageChanges();
  final garage = GarageFakeApi()
    ..vehicles.add({
      'id': 'clio',
      'brand': 'Renault',
      'model': 'Clio',
      'modelYear': 2020,
      'fuelType': 'Benzin',
      'priceCents': 85000000,
    });
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xff075c56)),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 416),
              child: GarageHost(
                account: account,
                api: garage,
                selection: GarageMemorySelection(),
                changeApi: api,
                historyApi: api.history,
                expenseApi: api.expenses,
                refuelingApi: api.fuel,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await tapHistory(t, entry);
  return api;
}

const changeEntries = {
  'İşlem geçmişi': '10.12.2026 • Bakım',
  'Dolumlar': '16.12.2026 • Benzin',
  'Giderler': '10.12.2026 • Bakım',
};

void garageChangeTests() {
  for (final entry in changeEntries.entries) {
    testWidgets(
      '${entry.key} clears stale data on failed refresh and retries only the read',
      (t) async {
        final api = await showChanges(t, entry.key);
        Future<void> tap(String label) => tapHistory(t, label);
        await tap(entry.value);
        await tap('Düzenle');
        await t.enterText(find.byKey(const ValueKey('amountCents')), '2100');
        await t.enterText(find.byKey(const ValueKey('odometer')), '48900');
        await tap('Kontrol et');
        api.history.failure = 'network';
        api.expenses.fail = api.fuel.fail = true;
        await tap('Değişiklikleri kaydet');
        expect(find.text('Değişiklikler kaydedildi.'), findsOneWidget);
        expect(find.textContaining('yenilenemedi'), findsOneWidget);
        expect(find.text(entry.value), findsNothing);
        expect(find.text('3.650,50 TL'), findsNothing);
        expect(find.textContaining('Güncel kilometre'), findsNothing);
        expect(find.text('Değişiklikleri kaydet'), findsNothing);
        api.history.failure = null;
        api.expenses.fail = api.fuel.fail = false;
        api.expenses.current = api.fuel.current = 48900;
        await tap('Yeniden dene');
        expect(find.textContaining('yenilenemedi'), findsNothing);
        expect(find.text(entry.value), findsOneWidget);
        expect(find.textContaining('2.100,00 TL'), findsOneWidget);
        if (entry.key == 'İşlem geçmişi') {
          expect(find.text('3.350,50 TL'), findsOneWidget);
        } else {
          expect(find.text('Güncel kilometre 48900 km'), findsOneWidget);
        }
        expect(api.calls.map((r) => r.$2), [
          ChangeAction.preview,
          ChangeAction.edit,
        ]);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '${entry.key} remote deletion closes the form and removes the old row',
      (t) async {
        final api = await showChanges(t, entry.key);
        await tapHistory(t, entry.value);
        await tapHistory(t, 'Düzenle');
        api.remove(entry.key == 'Dolumlar' ? 'fuel1' : 'service');
        api.replies.add('deleted');
        await tapHistory(t, 'Kontrol et');
        expect(
          find.text('Bu ödeme başka bir cihazda silinmiş.'),
          findsOneWidget,
        );
        expect(find.text(entry.value), findsNothing);
        expect(find.byType(TextFormField), findsNothing);
        expect(api.calls.single.$2, ChangeAction.preview);
        expect(find.text('Renault Clio • ${entry.key}'), findsOneWidget);
        expect(find.text('Garaja dön'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'moving a payment preserves the month and category and refreshes the expense list',
    (t) async {
      final api = await showChanges(t, 'İşlem geçmişi');
      Future<void> tap(String label) => tapHistory(t, label);
      await tap('Kategori');
      await tap('Bakım');
      await tap('Filtreleri uygula');
      await tap('10.12.2026 • Bakım');
      await tap('Düzenle');
      await tap('Bakım');
      await tap('Onarım');
      await t.enterText(find.byKey(const ValueKey('date')), '20.11.2026');
      await tap('Kontrol et');
      await tap('Değişiklikleri kaydet');
      expect(find.text('Aralık 2026'), findsOneWidget);
      expect(find.text('Bakım'), findsOneWidget);
      expect(find.text('Bu filtrelere uygun işlem yok.'), findsOneWidget);
      expect(find.text('0,00 TL'), findsOneWidget);
      await tap('Ay seçimi');
      await tap('Kasım 2026');
      await tap('Kategori');
      await tap('Onarım');
      await tap('Filtreleri uygula');
      expect(find.text('20.11.2026 • Onarım'), findsOneWidget);
      expect(find.text('2.400,00 TL'), findsNWidgets(2));
      await tap('Garaja dön');
      await tap('Giderler');
      expect(find.text('20.11.2026 • Onarım'), findsOneWidget);
      expect(find.text('10.12.2026 • Bakım'), findsNothing);
      expect(api.expenses.rows.single.version, 2);
    },
  );

  testWidgets(
    'last payment leaves only purchase total and retry cannot repeat delete',
    (t) async {
      final api = await showChanges(t, 'İşlem geçmişi');
      Future<void> tap(String label) => tapHistory(t, label);
      api.remove('fuel1');
      await tap('Dönem');
      await tap('Alıştan bugüne');
      await tap('Filtreleri uygula');
      await tap('10.12.2026 • Bakım');
      await tap('Sil');
      api.history.failure = 'network';
      await tap('Ödemeyi kalıcı olarak sil');
      expect(find.text('Ödeme silindi.'), findsOneWidget);
      expect(find.text('852.400,00 TL'), findsNothing);
      expect(find.text('2.400,00 TL'), findsNothing);
      api.history.failure = null;
      await tap('Yeniden dene');
      expect(api.calls.single.$2, ChangeAction.delete);
      expect(find.text('Bu araç için henüz işlem yok.'), findsOneWidget);
      expect(find.text('0,00 TL'), findsOneWidget);
      expect(find.text('850.000,00 TL'), findsNWidgets(2));
      expect(find.text('Alıştan bugüne'), findsOneWidget);
    },
  );

  testWidgets(
    'a pending history read hides stale totals after accepting a newer version',
    (t) async {
      final api = await showChanges(t, 'İşlem geçmişi');
      Future<void> tap(String label) => tapHistory(t, label);
      await tap('Dönem');
      await tap('Alıştan bugüne');
      await tap('Filtreleri uygula');
      await tap('10.12.2026 • Bakım');
      await tap('Düzenle');
      final other = samplePayment(id: 'service', version: 2, amount: 210000);
      api.replies.add(ChangeResult.conflict(other));
      await tap('Kontrol et');
      final pending = Completer<void>();
      api.history.delay = pending;
      api.history.rows[1] = const PaymentRow(
        'service',
        '2026-12-10',
        'maintenance',
        210000,
      );
      await tap('Güncel kaydı kullan');
      expect(find.text('İşlemler yükleniyor…'), findsOneWidget);
      expect(find.text('853.650,50 TL'), findsNothing);
      expect(find.text('3.650,50 TL'), findsNothing);
      expect(find.text('10.12.2026 • Bakım'), findsNothing);
      pending.complete();
      await t.pumpAndSettle();
      expect(find.text('3.350,50 TL'), findsOneWidget);
      expect(find.text('853.350,50 TL'), findsOneWidget);
      expect(api.calls.single.$2, ChangeAction.preview);
    },
  );

  testWidgets(
    'detail read after remote deletion invalidates the expense list',
    (t) async {
      final api = await showChanges(t, 'Giderler');
      api.remove('service');
      api.expenses.detailFailure = 'deleted';
      await tapHistory(t, '10.12.2026 • Bakım');
      expect(find.text('Bu ödeme başka bir cihazda silinmiş.'), findsOneWidget);
      expect(find.text('Bu araç için henüz gider yok.'), findsOneWidget);
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'denial while editing hides detail, previous amounts and filters',
    (t) async {
      final api = await showChanges(t, 'İşlem geçmişi');
      await tapHistory(t, '10.12.2026 • Bakım');
      await tapHistory(t, 'Düzenle');
      api.replies.add('not_found');
      await tapHistory(t, 'Kontrol et');
      expect(find.textContaining('erişilemiyor'), findsOneWidget);
      expect(find.textContaining('TL'), findsNothing);
      expect(find.text('Aralık 2026'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Garaja dön'), findsOneWidget);
    },
  );
}

void main() {
  garageChangeTests();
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
