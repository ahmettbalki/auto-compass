import 'dart:async';

import 'package:auto_compass/account/account_controller.dart';
import 'package:flutter/services.dart';
import 'package:auto_compass/garage/garage_app.dart';
import 'package:auto_compass/expenses/expense_api.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'expense_fakes.dart';
import 'refueling_fakes.dart' show FuelFake;

Future<void> fuelTap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<AccountController> showExpense(
  WidgetTester t,
  ExpenseApi expenses,
) async {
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
                  expenseApi: expenses,
                  refuelingApi: FuelFake(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await fuelTap(t, 'Giderler');
  return account;
}

Future<void> fillExpense(
  WidgetTester t, {
  List<String> values = const ['10.12.2026', '2.400,00'],
  String category = 'Bakım',
}) async {
  await fuelTap(t, 'Kategori');
  await fuelTap(t, category);
  for (final (i, v) in values.indexed) {
    await t.enterText(find.byType(TextFormField).at(i), v);
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets('all eight categories can be selected, saved and reopened', (
    t,
  ) async {
    const expected = {
      'Bakım': 'maintenance',
      'Onarım': 'repair',
      'Lastik': 'tires',
      'Sigorta': 'insurance',
      'Vergi': 'tax',
      'Muayene': 'inspection',
      'Otopark': 'parking',
      'Geçiş': 'toll',
    };
    final api = ExpenseFake();
    final account = await showExpense(t, api);
    for (final entry in expected.entries) {
      await fuelTap(t, 'Gider ekle');
      await fillExpense(t, category: entry.key);
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Kategori • ${entry.key}'), findsOneWidget);
      await fuelTap(t, 'Onayla ve kaydet');
      expect(api.sent.last['category'], entry.value);
    }
    expect(api.rows, hasLength(8));
    await fuelTap(t, 'Garaja dön');
    await fuelTap(t, 'Giderler');
    for (final label in expected.keys) {
      await fuelTap(t, '10.12.2026 • $label');
      expect(find.text('Kategori • $label'), findsOneWidget);
      await fuelTap(t, 'Listeye dön');
    }
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });

  testWidgets('fuel goes directly to the selected vehicle draft', (t) async {
    final api = ExpenseFake();
    final account = await showExpense(t, api);
    await fuelTap(t, 'Gider ekle');
    await fuelTap(t, 'Kategori');
    await fuelTap(t, 'Yakıt');
    expect(find.text('Renault Clio • Dolumlar'), findsOneWidget);
    expect(find.text('Litre'), findsOneWidget);
    expect(api.sent, isEmpty);
    await fuelTap(t, 'Vazgeç');
    await fuelTap(t, 'Dolumları yenile');
    expect(find.text('Dolum ekle'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
  testWidgets('review, cancel and retry an uncertain separate payment', (
    t,
  ) async {
    final api = ExpenseFake()
      ..rows.add(
        ExpenseEntry('old', 'clio', {
          ...sampleExpense(),
          'business': 'Eski Servis',
        }),
      );
    final account = await showExpense(t, api);
    for (final cancel in [true, false]) {
      await fuelTap(t, 'Gider ekle');
      await fillExpense(
        t,
        values: ['10.12.2026', '2400', '48500', 'Örnek Servis', 'Yağ değişimi'],
      );
      await fuelTap(t, 'Kontrol et');
      expect(find.text('İşletme • Eski Servis'), findsOneWidget);
      await fuelTap(t, 'Önceki kaydı incele');
      await fuelTap(t, 'Uyarıya dön');
      expect(api.sent, isEmpty);
      if (cancel) {
        await fuelTap(t, 'Vazgeç');
        expect(api.rows, hasLength(1));
      }
    }
    api.lose = true;
    api.pending = Completer();
    await fuelTap(t, 'Ayrı ödeme olarak kaydet');
    expect(find.text('İşlem sürüyor…'), findsOneWidget);
    api.pending!.complete();
    await t.pumpAndSettle();
    for (final text in [
      'İşletme • Örnek Servis',
      'Açıklama • Yağ değişimi',
      'Kilometre • 48500',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    await fuelTap(t, 'Aynı kaydı yeniden dene');
    expect(find.text('Listeye dön'), findsOneWidget);
    expect(api.confirmations, ['old', 'old']);
    expect(api.tokens, ['bound', 'bound']);
    expect(api.rows, hasLength(2));
    await account.logout();
    await t.pumpAndSettle();
    expect(find.textContaining('Yağ değişimi'), findsNothing);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('selected vehicle, load, retry, detail and return at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = ExpenseFake()
        ..pending = Completer()
        ..fail = true;
      final account = await showExpense(t, api);
      expect(find.text('Renault Clio • Giderler'), findsOneWidget);
      expect(find.text('Giderler yükleniyor…'), findsOneWidget);
      api.pending!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('henüz gider'), findsNothing);
      expect(find.textContaining('Bağlantıyı'), findsOneWidget);
      api.fail = false;
      await fuelTap(t, 'Yeniden dene');
      expect(find.textContaining('henüz gider'), findsOneWidget);
      api.rows.add(ExpenseEntry('old', 'clio', sampleExpense()));
      await fuelTap(t, 'Giderleri yenile');
      api.fail = true;
      await fuelTap(t, 'Giderleri yenile');
      expect(find.textContaining('Bağlantıyı'), findsOneWidget);
      await fuelTap(t, '10.12.2026 • Bakım');
      expect(find.text('Ödenen • 2.400,00 TL'), findsOneWidget);
      expect(find.text('İşletme • Girilmedi'), findsOneWidget);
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
