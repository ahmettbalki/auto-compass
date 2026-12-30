import 'dart:async';

import 'package:auto_compass/garage/garage_app.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'history_fakes.dart';

Future<void> tapHistory(WidgetTester t, String label) async {
  final target = find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> showHistory(WidgetTester t, HistoryFake api) async {
  final account = await signedInGarageAccount();
  addTearDown(account.dispose);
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
                historyApi: api,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await tapHistory(t, 'İşlem geçmişi');
}

void main() {
  testWidgets(
    'refresh warning survives successful and failed detail visits until refresh succeeds',
    (t) async {
      final api = HistoryFake();
      await showHistory(t, api);
      Future<void> tap(String label) => tapHistory(t, label);
      api.failure = 'network';
      await tap('Geçmişi yenile');
      final warning = find.textContaining('Bağlantınızı');
      expect(warning, findsOneWidget);
      for (final failure in [null, 'rate_limit']) {
        api.failure = failure;
        await tap('10.12.2026 • Bakım');
        expect(warning, findsNothing);
        if (failure == null) {
          expect(find.text('İşletme • Örnek Servis'), findsOneWidget);
        } else {
          expect(find.textContaining('Biraz bekleyip'), findsOneWidget);
        }
        await tap('Listeye dön');
        expect(find.textContaining('Biraz bekleyip'), findsNothing);
        expect(warning, findsOneWidget);
        expect(find.text('3.650,50 TL'), findsOneWidget);
        expect(find.text('16.12.2026 • Yakıt'), findsOneWidget);
      }
      api.failure = null;
      await tap('Yeniden dene');
      expect(warning, findsNothing);
      expect(find.text('3.650,50 TL'), findsOneWidget);
    },
  );

  testWidgets(
    'reapplying equivalent filters keeps the last successful list on failure',
    (t) async {
      final api = HistoryFake();
      await showHistory(t, api);
      Future<void> tap(String label) => tapHistory(t, label);
      api.failure = 'network';
      Future<void> applyAndCheck() async {
        await tap('Filtreleri uygula');
        expect(find.textContaining('Bağlantınızı'), findsOneWidget);
        expect(find.text('16.12.2026 • Yakıt'), findsOneWidget);
        expect(find.text('10.12.2026 • Bakım'), findsOneWidget);
        expect(find.text('3.650,50 TL'), findsOneWidget);
      }

      await applyAndCheck();
      await tap('Kategori');
      await tap('Bakım');
      expect(find.text('3.650,50 TL'), findsNothing);
      await tap('Kategori');
      await tap('Tümü');
      await applyAndCheck();
      await tap('Ay seçimi');
      await tap('Kasım 2026');
      await tap('Filtreleri uygula');
      expect(find.textContaining('Bağlantınızı'), findsOneWidget);
      expect(find.text('3.650,50 TL'), findsNothing);
      expect(find.text('16.12.2026 • Yakıt'), findsNothing);
      expect(find.text('10.12.2026 • Bakım'), findsNothing);
    },
  );

  testWidgets('loading, retry, both details and category lifetime totals', (
    t,
  ) async {
    final pending = Completer<void>();
    final api = HistoryFake()
      ..delay = pending
      ..failure = 'network';
    await showHistory(t, api);
    expect(find.text('İşlemler yükleniyor…'), findsOneWidget);
    pending.complete();
    await t.pumpAndSettle();
    expect(find.text('0,00 TL'), findsNothing);
    api.failure = null;
    Future<void> tap(String label) => tapHistory(t, label);
    await tap('Yeniden dene');
    expect(find.text('Aralık 2026'), findsOneWidget);
    expect(find.text('Tümü'), findsOneWidget);
    expect(find.text('3.650,50 TL'), findsOneWidget);
    expect(find.text('Alış bedeli'), findsNothing);
    await tap('16.12.2026 • Yakıt');
    for (final label in [
      'Litre • 25,000 L',
      'İstasyon • Merkez',
      'Kilometre • 48500',
      'Yakıt • Benzin',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tap('Listeye dön');
    await tap('Dönem');
    await tap('Alıştan bugüne');
    expect(find.text('3.650,50 TL'), findsNothing);
    await tap('Filtreleri uygula');
    expect(find.text('853.650,50 TL'), findsOneWidget);
    await tap('Kategori');
    await tap('Bakım');
    await tap('Filtreleri uygula');
    expect(find.text('Bakım ve alış bedeli'), findsOneWidget);
    expect(find.text('850.000,00 TL'), findsOneWidget);
    expect(find.text('16.12.2026 • Yakıt'), findsNothing);
    await tap('10.12.2026 • Bakım');
    expect(find.text('İşletme • Örnek Servis'), findsOneWidget);
    expect(find.text('Açıklama • Yağ değişimi'), findsOneWidget);
    await tap('Listeye dön');
    expect(find.text('Alıştan bugüne'), findsOneWidget);
    expect(find.text('Bakım'), findsOneWidget);
    api.failure = 'network';
    await tap('Geçmişi yenile');
    expect(find.textContaining('Bağlantınızı'), findsOneWidget);
    expect(find.text('852.400,00 TL'), findsOneWidget);
    api.failure = null;
    await tap('Dönem');
    await tap('Özel tarih aralığı');
    await tap('Filtreleri uygula');
    expect(find.text('Alış bedeli'), findsNothing);
    expect(find.text('2.400,00 TL'), findsNWidgets(2));
    await tap('Garaja dön');
    expect(find.text('Garajım'), findsOneWidget);
  });
  testWidgets('inclusive range, correction and distinct empty messages', (
    t,
  ) async {
    final api = HistoryFake()..rows.clear();
    await showHistory(t, api);
    expect(find.text('Bu araç için henüz işlem yok.'), findsOneWidget);
    expect(find.text('0,00 TL'), findsOneWidget);
    api.rows.addAll([
      const PaymentRow('end', '2026-12-30', 'fuel', 2),
      const PaymentRow('start', '2026-11-15', 'tax', 1),
    ]);
    Future<void> tap(String label) => tapHistory(t, label);
    await tap('Kategori');
    await tap('Vergi');
    await tap('Filtreleri uygula');
    expect(find.text('Bu filtrelere uygun işlem yok.'), findsOneWidget);
    await tap('Ay seçimi');
    await tap('Kasım 2026');
    await tap('Filtreleri uygula');
    expect(find.text('Vergi'), findsOneWidget);
    expect(find.text('15.11.2026 • Vergi'), findsOneWidget);
    await tap('Kategori');
    await tap('Tümü');
    await tap('Dönem');
    await tap('Özel tarih aralığı');
    await tap('Filtreleri uygula');
    expect(find.text('0,03 TL'), findsOneWidget);
    Future<void> change(int i, String v) async {
      await t.enterText(find.byType(TextFormField).at(i), v);
      await tap('Filtreleri uygula');
    }

    for (final v in ['', '31.11.2026', '14.11.2026']) {
      await change(0, v);
      expect(find.textContaining('geçerli bir tarih'), findsOneWidget);
      expect(find.text('0,03 TL'), findsNothing);
    }
    await change(0, '16.11.2026');
    await change(1, '31.12.2026');
    expect(find.textContaining('geçerli bir tarih'), findsOneWidget);
    await change(1, '15.11.2026');
    expect(find.textContaining('önce olamaz'), findsOneWidget);
    await change(0, '15.11.2026');
    expect(find.textContaining('önce olamaz'), findsNothing);
    expect(find.text('0,01 TL'), findsNWidgets(2));
    expect(find.text('30.12.2026 • Yakıt'), findsNothing);
  });
}
