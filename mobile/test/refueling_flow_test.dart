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
      home: Scaffold(
        body: SingleChildScrollView(
          child: GarageHost(
            account: account,
            api: garage,
            selection: GarageMemorySelection(),
            refuelingApi: fuel,
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await fuelTap(t, 'Dolumlar');
  return account;
}

void main() {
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
