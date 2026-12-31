import 'dart:async';

import 'package:auto_compass/garage/garage_app.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';
import 'history_fakes.dart';
import 'history_flow_test.dart' show tapHistory;
import 'payment_change_fakes.dart';
import 'vehicle_report_fakes.dart';

Future<void> showReport(
  WidgetTester t,
  ReportFake api, {
  bool open = true,
  HistoryFake? history,
  GarageChanges? changes,
}) async {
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
                reportApi: api,
                changeApi: changes,
                historyApi:
                    history ??
                    (HistoryFake()
                      ..rows.replaceRange(0, 1, [
                        const PaymentRow('fuel1', '2026-12-16', 'fuel', 125000),
                        const PaymentRow('fuel2', '2026-12-08', 'fuel', 50000),
                        const PaymentRow('fuel3', '2026-12-02', 'fuel', 150000),
                      ])
                      ..rows.sort((a, b) => b.date.compareTo(a.date))),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (open) await tapHistory(t, 'Araç karnesi');
}

void main() {
  testWidgets(
    'deletion invalidates report before pending and failed return refresh',
    (t) async {
      final api = ReportFake();
      final changes = GarageChanges();
      await showReport(t, api, history: changes.history, changes: changes);
      Future<void> tap(String text) => tapHistory(t, text);
      expect(find.text('5.650,00 TL'), findsOneWidget);
      await tap('Yakıt');
      await tap('16.12.2026 • Yakıt');
      await tap('Sil');
      await tap('Ödemeyi kalıcı olarak sil');
      expect(find.text('Ödeme silindi.'), findsOneWidget);
      api.delay = Completer<void>();
      api.failure = 'network';
      await tap('Karneye dön');
      void noStaleValues() {
        expect(find.text('5.650,00 TL'), findsNothing);
        expect(find.textContaining('65,000 L'), findsNothing);
        expect(find.textContaining('7,0 L/100 km'), findsNothing);
      }

      expect(find.text('Karne yükleniyor…'), findsOneWidget);
      noStaleValues();
      api.delay!.complete();
      await t.pumpAndSettle();
      expect(find.text('Karne alınamadı.'), findsOneWidget);
      noStaleValues();
      api.failure = null;
      api.empty = true;
      await tap('Yeniden dene');
      expect(find.text('0,00 TL'), findsOneWidget);
      expect(changes.calls, hasLength(1));
      expect(api.calls.last.month, '2026-12');
    },
  );

  testWidgets('report to filtered history and back preserves selected period', (
    t,
  ) async {
    final api = ReportFake();
    await showReport(t, api);
    Future<void> tap(String label) => tapHistory(t, label);
    for (final label in [
      '5.650,00 TL',
      'Alınan yakıt • 65,000 L',
      'Ortalama tüketim • 7,0 L/100 km',
      'Hesaba giren yakıt • 35,000 L',
      'Mesafe • 500 km',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tap('Dönem');
    await tap('Alıştan bugüne');
    await tap('Filtreleri uygula');
    expect(find.text('Genel toplam • 855.650,00 TL'), findsOneWidget);
    await tap('Yakıt');
    expect(find.text('Yakıt ve alış bedeli'), findsOneWidget);
    expect(find.textContaining('• Yakıt'), findsNWidgets(3));
    expect(find.text('10.12.2026 • Bakım'), findsNothing);
    await tap('Karneye dön');
    expect(api.calls.last.period, 'lifetime');
    await tap('Bakım');
    expect(find.text('10.12.2026 • Bakım'), findsOneWidget);
    expect(find.textContaining('• Yakıt'), findsNothing);
    api.transform = (data) {
      data['purchasedMilliliters'] = '70000';
      data['consumption']['milliliters'] = '40000';
      data['consumption']['tenths'] = '80';
    };
    await tap('Karneye dön');
    expect(find.textContaining('8,0 L/100 km'), findsOneWidget);
    await tap('Garaja dön');
    await tap('İşlem geçmişi');
    expect(find.text('16.12.2026 • Yakıt'), findsOneWidget);
    expect(find.text('10.12.2026 • Bakım'), findsOneWidget);
  });
  testWidgets('initial failure, retry, empty and invalid range', (t) async {
    final api = ReportFake()
      ..delay = Completer<void>()
      ..failure = 'network';
    await showReport(t, api);
    expect(find.text('Karne yükleniyor…'), findsOneWidget);
    api.delay!.complete();
    await t.pumpAndSettle();
    expect(find.text('Karne alınamadı.'), findsOneWidget);
    expect(find.text('Bu dönemde ödeme yok.'), findsNothing);
    api.failure = null;
    api.empty = true;
    Future<void> tap(String label) => tapHistory(t, label);
    await tap('Yeniden dene');
    for (final text in [
      'Bu dönemde ödeme yok.',
      '0,00 TL',
      'Alınan yakıt • 0,000 L',
      'Sonraki tam depoda hesaplanacak',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    await tap('Dönem');
    await tap('Özel tarih aralığı');
    for (final v in ['', '14.11.2026', '31.12.2026']) {
      await t.enterText(find.byType(TextFormField).first, v);
      await tap('Filtreleri uygula');
      expect(find.textContaining('geçerli bir tarih'), findsOneWidget);
      expect(find.text('0,00 TL'), findsNothing);
    }
    await t.enterText(find.byType(TextFormField).first, '16.11.2026');
    await t.enterText(find.byType(TextFormField).last, '15.11.2026');
    await tap('Filtreleri uygula');
    expect(find.textContaining('önce olamaz'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '15.11.2026');
    await tap('Filtreleri uygula');
    expect(api.calls.last.from, api.calls.last.to);
    expect(find.text('0,00 TL'), findsOneWidget);
    api.failure = 'network';
    await tap('Karneyi yenile');
    expect(find.textContaining('yenilenemedi'), findsOneWidget);
    expect(find.text('0,00 TL'), findsOneWidget);
  });
  testWidgets('denial inside history removes the cached report', (t) async {
    await showReport(
      t,
      ReportFake(),
      history: HistoryFake()..failure = 'not_found',
    );
    await tapHistory(t, 'Yakıt');
    await tapHistory(t, 'Karneye dön');
    expect(find.textContaining('erişilemiyor'), findsOneWidget);
    expect(find.text('5.650,00 TL'), findsNothing);
  });
}
