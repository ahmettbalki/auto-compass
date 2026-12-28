import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'refueling_flow_test.dart' show showFuel;
import 'refueling_fakes.dart';

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('keyboard, labels, validation and duplicate at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final semantics = t.ensureSemantics();
      final api = FuelFake()..rows.add(FuelEntry('old', 'clio', sampleFuel()));
      final account = await showFuel(t, api);
      Future<void> key(LogicalKeyboardKey k) async {
        await t.sendKeyEvent(k);
        await t.pumpAndSettle();
      }

      Future<void> tab() => key(LogicalKeyboardKey.tab);
      Future<void> activate(String label) async {
        final target = find.text(label).first;
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(label))),
          findsWidgets,
        );
        for (var i = 0; i < 12 && !Focus.of(t.element(target)).hasFocus; i++) {
          await tab();
        }
        expect(Focus.of(t.element(target)).hasFocus, isTrue, reason: label);
        await key(LogicalKeyboardKey.enter);
      }

      expect(find.bySemanticsLabel(RegExp('Renault Clio')), findsWidgets);
      await activate('Dolum ekle');
      for (final label in [
        'Tarih (GG.AA.YYYY)',
        'Yakıt türü',
        'Litre',
        'Ödenen tutar (TL)',
        'İstasyon',
        'Kilometre',
        'Birim fiyat (TL/L)',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await activate('Kontrol et');
      expect(find.bySemanticsLabel(RegExp('Yakıt türü girin')), findsWidgets);
      expect(t.takeException(), isNull);
      await tab();
      await tab();
      for (final (i, v) in [
        '16.12.2026',
        'Benzin',
        '25',
        '1250',
        '',
        '',
        '',
      ].indexed) {
        final field = t.widget<EditableText>(find.byType(EditableText).at(i));
        expect(field.focusNode.hasPrimaryFocus, isTrue, reason: 'field $i');
        if (v.isNotEmpty) {
          t.testTextInput.enterText(v);
          await t.pumpAndSettle();
        }
        await tab();
      }
      await activate('Kontrol et');
      expect(find.bySemanticsLabel(RegExp('1.250,00 TL')), findsWidgets);
      await activate('Önceki kaydı incele');
      await activate('Uyarıya dön');
      await activate('Ayrı alım olarak kaydet');
      expect(api.confirmations.single, 'old');
      await activate('16.12.2026 • Benzin');
      expect(find.text('Ödenen • 1.250,00 TL'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      semantics.dispose();
      account.dispose();
    });
  }
}
