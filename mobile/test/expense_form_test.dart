import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'expense_flow_test.dart' show showExpense, fuelTap, fillExpense;
import 'expense_fakes.dart';

void main() {
  testWidgets('cancel and confirm maintenance without optional values', (
    t,
  ) async {
    final api = ExpenseFake();
    final account = await showExpense(t, api);
    for (final action in ['Vazgeç', 'Onayla ve kaydet']) {
      await fuelTap(t, 'Gider ekle');
      await fillExpense(t);
      await fuelTap(t, 'Kontrol et');
      for (final label in [
        'Renault Clio • Giderler',
        'Kategori • Bakım',
        'Tarih • 10.12.2026',
        'Ödenen • 2.400,00 TL',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(api.sent, isEmpty);
      await fuelTap(t, action);
    }
    expect(api.rows.single.input['amountCents'], 240000);
    expect(find.text('Gider kaydedildi.'), findsOneWidget);
    await fuelTap(t, '10.12.2026 • Bakım');
    for (final field in ['İşletme', 'Kilometre', 'Açıklama']) {
      expect(find.text('$field • Girilmedi'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
  testWidgets(
    'field errors, date rollover, visible text limits and exact cents',
    (t) async {
      final api = ExpenseFake();
      final account = await showExpense(t, api);
      await fuelTap(t, 'Gider ekle');
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Kategori seçin.'), findsOneWidget);
      await fillExpense(t, values: ['01.12.2026', '0,01']);
      Future<void> change(int i, String value) async {
        await t.enterText(find.byType(TextFormField).at(i), value);
        await t.pumpAndSettle();
      }

      for (final (i, invalid, valid, fragment) in [
        (
          0,
          ['', '30.11.2026', '31.11.2026'],
          '01.12.2026',
          'geçerli bir tarih',
        ),
        (
          1,
          ['', '-1', '0', '0,001', '10.000.000.000.000.000,00'],
          '0,01',
          '2 ondalık',
        ),
        (2, ['-1', '1,5'], '48000', 'tam sayı'),
        (3, ['ş' * 121], 'ş' * 120, '120 karakter'),
        (4, ['🚙' * 501], '🚙' * 500, '500 karakter'),
      ]) {
        for (final value in invalid) {
          await change(i, value);
          await fuelTap(t, 'Kontrol et');
          expect(find.textContaining(fragment), findsOneWidget);
          if (value == '10.000.000.000.000.000,00') {
            expect(
              find.descendant(
                of: find.byType(TextFormField).at(1),
                matching: find.textContaining('9.999.999.999.999.999,99 TL'),
              ),
              findsOneWidget,
            );
          }
          expect(find.text('Onayla ve kaydet'), findsNothing);
        }
        await change(i, valid);
        expect(find.textContaining(fragment), findsNothing);
      }
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Ödenen • 0,01 TL'), findsOneWidget);
      await fuelTap(t, 'Düzenle');
      await change(0, '24.12.2026');
      await fuelTap(t, 'Kontrol et');
      expect(find.textContaining('Türkiye’de bugün'), findsOneWidget);
      api.today = '2026-12-24';
      await change(1, '1.250,50');
      await fuelTap(t, 'Kontrol et');
      await fuelTap(t, 'Onayla ve kaydet');
      expect(api.rows.single.input['description'], '🚙' * 500);
      expect(api.rows.single.input['business'], 'ş' * 120);
      expect(api.rows.single.input['amountCents'], 125050);
      await t.pumpWidget(const SizedBox());
      account.dispose();
    },
  );
}
