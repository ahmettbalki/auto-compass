import 'dart:async';

import 'package:auto_compass/account/account_controller.dart';
import 'package:flutter/services.dart';
import 'package:auto_compass/garage/garage_app.dart';
import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'refueling_fakes.dart';

Future<void> fuelTap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<AccountController> showFuel(WidgetTester t, FuelFake fuel) async {
  final account = await signedInGarageAccount();
  final garage = GarageFakeApi()
    ..vehicles.add({
      'id': 'clio',
      'brand': 'Renault',
      'model': 'Clio',
      'modelYear': 2020,
      'fuelType': 'Benzin',
      'priceCents': 85000050,
    });
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xff075c56)),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: GarageHost(
                  account: account,
                  api: garage,
                  selection: GarageMemorySelection(),
                  refuelingApi: fuel,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await fuelTap(t, 'Dolumlar');
  return account;
}

Future<void> fillFuel(
  WidgetTester t, {
  List<String> values = const ['16.12.2026', 'Benzin', '25', '1.250,00'],
}) async {
  for (final (i, v) in values.indexed) {
    await t.enterText(find.byType(TextFormField).at(i), v);
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'compare without replacing payment, inspect duplicate and retry once',
    (t) async {
      final api = FuelFake();
      final account = await showFuel(t, api);
      await fuelTap(t, 'Dolum ekle');
      await fillFuel(
        t,
        values: [
          '16.12.2026',
          'Benzin',
          '1',
          '50,01',
          'İNCİ PETROL',
          '48200',
          '50,0050',
        ],
      );
      await fuelTap(t, 'Bilinmiyor');
      await fuelTap(t, 'Tam');
      await fuelTap(t, 'Kontrol et');
      expect(find.textContaining('Hesaplanan'), findsNothing);
      await fuelTap(t, 'Düzenle');
      await t.enterText(find.byType(TextFormField).at(3), '50,00');
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Hesaplanan 50,01 TL'), findsOneWidget);
      expect(find.text('Ödenen 50,00 TL'), findsOneWidget);
      api.pending = Completer();
      api.lose = true;
      await fuelTap(t, 'Onayla ve kaydet');
      expect(find.text('İşlem sürüyor…'), findsOneWidget);
      await fuelTap(t, 'Onayla ve kaydet');
      expect(api.sent, hasLength(1));
      api.pending!.complete();
      await t.pumpAndSettle();
      expect(find.text('Düzenle'), findsNothing);
      await fuelTap(t, 'Aynı kaydı yeniden dene');
      expect(api.rows.single.input['amountCents'], 5000);
      expect(api.sent.first, equals(api.sent.last));
      await fuelTap(t, '16.12.2026 • Benzin');
      for (final label in [
        'Depo • Tam',
        'Kilometre • 48200',
        'İstasyon • İNCİ PETROL',
        'Birim fiyat • 50,0050 TL/L',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await fuelTap(t, 'Listeye dön');
      for (final cancel in [true, false]) {
        await fuelTap(t, 'Dolum ekle');
        await fillFuel(
          t,
          values: ['16.12.2026', 'Benzin', '1', '50,00', 'inci petrol'],
        );
        await fuelTap(t, 'Kontrol et');
        expect(find.text('Onayla ve kaydet'), findsNothing);
        await fuelTap(t, 'Önceki kaydı incele');
        expect(find.text('Depo • Tam'), findsOneWidget);
        await fuelTap(t, 'Uyarıya dön');
        expect(api.rows, hasLength(1));
        await fuelTap(t, cancel ? 'Vazgeç' : 'Ayrı alım olarak kaydet');
      }
      expect(api.confirmations.last, 'id-0');
      expect(api.tokens.last, 'bound');
      expect(api.rows, hasLength(2));
      expect(find.text('16.12.2026 • Benzin'), findsNWidgets(2));
      await t.pumpWidget(const SizedBox());
      account.dispose();
    },
  );
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('selected vehicle, load, retry, detail and return at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = FuelFake()
        ..pending = Completer()
        ..fail = true;
      final account = await showFuel(t, api);
      expect(find.text('Renault Clio • Dolumlar'), findsOneWidget);
      expect(find.text('Dolumlar yükleniyor…'), findsOneWidget);
      api.pending!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('henüz dolum'), findsNothing);
      expect(find.textContaining('Bağlantıyı'), findsOneWidget);
      api.fail = false;
      await fuelTap(t, 'Yeniden dene');
      expect(find.textContaining('henüz dolum'), findsOneWidget);
      api.rows.add(FuelEntry('old', 'clio', sampleFuel()));
      await fuelTap(t, 'Dolumları yenile');
      api.fail = true;
      await fuelTap(t, 'Dolumları yenile');
      expect(find.textContaining('Bağlantıyı'), findsOneWidget);
      await fuelTap(t, '16.12.2026 • Benzin');
      expect(find.text('Ödenen • 1.250,00 TL'), findsOneWidget);
      expect(find.text('Depo • Bilinmiyor'), findsOneWidget);
      expect(find.text('Kilometre • Girilmedi'), findsOneWidget);
      await fuelTap(t, 'Listeye dön');
      await fuelTap(t, 'Garaja dön');
      expect(find.text('Garajım'), findsOneWidget);
      await fuelTap(t, 'Garajı yenile');
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      expect(Focus.of(t.element(find.text('Renault Clio'))).hasFocus, isTrue);
      // Refresh by keyboard must also restart traversal at the first vehicle.
      for (var i = 0; i < 2; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
      }
      expect(Focus.of(t.element(find.text('Garajı yenile'))).hasFocus, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      expect(Focus.of(t.element(find.text('Renault Clio'))).hasFocus, isTrue);
      await t.pumpWidget(const SizedBox());
      account.dispose();
    });
  }
}
