import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'refueling_flow_test.dart' show showFuel, fuelTap, fillFuel;
import 'refueling_fakes.dart';

void main() {
  testWidgets('open draft uses the current server day after midnight', (
    t,
  ) async {
    final api = FuelFake();
    final account = await showFuel(t, api);
    await fuelTap(t, 'Dolum ekle');
    await fillFuel(t);
    api.today = '2026-12-24';
    final date = find.byType(TextFormField).first;
    await t.enterText(date, '25.12.2026');
    await fuelTap(t, 'Kontrol et');
    expect(
      find.descendant(
        of: date,
        matching: find.textContaining('Türkiye’de bugün'),
      ),
      findsOneWidget,
    );
    expect(find.text('Onayla ve kaydet'), findsNothing);
    await t.enterText(date, '24.12.2026');
    await t.pumpAndSettle();
    expect(find.textContaining('Türkiye’de bugün'), findsNothing);
    await fuelTap(t, 'Kontrol et');
    expect(find.text('Tarih • 24.12.2026'), findsOneWidget);
    await fuelTap(t, 'Onayla ve kaydet');
    expect(api.rows.single.input['date'], api.today);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
  testWidgets('cancel, confirm once and inspect optional defaults', (t) async {
    final api = FuelFake();
    final account = await showFuel(t, api);
    await fuelTap(t, 'Dolum ekle');
    await fillFuel(t);
    await fuelTap(t, 'Kontrol et');
    for (final label in [
      'Renault Clio • Dolumlar',
      'Tarih • 16.12.2026',
      'Yakıt • Benzin',
      'Litre • 25,000 L',
      'Ödenen • 1.250,00 TL',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await fuelTap(t, 'Vazgeç');
    expect(api.sent, isEmpty);
    await fuelTap(t, 'Dolum ekle');
    await fillFuel(t);
    await fuelTap(t, 'Kontrol et');
    await fuelTap(t, 'Onayla ve kaydet');
    expect(api.sent, hasLength(1));
    await fuelTap(t, '16.12.2026 • Benzin');
    expect(find.text('Kilometre • Girilmedi'), findsOneWidget);
    expect(find.text('Depo • Bilinmiyor'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
  testWidgets('validate each field and clear corrected errors', (t) async {
    final api = FuelFake();
    final account = await showFuel(t, api);
    await fuelTap(t, 'Dolum ekle');
    await fuelTap(t, 'Kontrol et');
    expect(find.textContaining('geçerli bir tarih'), findsOneWidget);
    expect(find.text('Yakıt türü girin.'), findsOneWidget);
    expect(find.textContaining('Sıfırdan büyük'), findsNWidgets(2));
    await fillFuel(t);
    for (final (index, bad, good, message) in [
      (
        0,
        ['30.11.2026', '24.12.2026', '31.11.2026'],
        '01.12.2026',
        'geçerli bir tarih',
      ),
      (1, ['   '], 'Benzin', 'Yakıt türü girin'),
      (2, ['0', '-1', '0,0001'], '0,001', '3 ondalık'),
      (3, ['0', '-1', '0,001'], '0,01', '2 ondalık'),
      (5, ['-1', '1,5'], '0', 'pozitif tam sayı'),
      (6, ['0', '-1', '0,00001'], '50,0050', '4 ondalık'),
    ]) {
      final target = find.byType(TextFormField).at(index);
      for (final v in bad) {
        await t.enterText(target, v);
        await fuelTap(t, 'Kontrol et');
        expect(find.textContaining(message), findsOneWidget, reason: v);
      }
      await t.enterText(target, good);
      await t.pumpAndSettle();
      expect(find.textContaining(message), findsNothing);
    }
    await fuelTap(t, 'Kontrol et');
    expect(find.text('Onayla ve kaydet'), findsOneWidget);
    expect(api.sent, isEmpty);
    await fuelTap(t, 'Düzenle');
    await t.enterText(find.byType(TextFormField).first, '23.12.2026');
    await fuelTap(t, 'Kontrol et');
    expect(find.text('Tarih • 23.12.2026'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
}
