import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
      void expectReadingOrder(List<String> labels) {
        final spoken = t.semantics
            .simulatedAccessibilityTraversal()
            .map((node) => node.label)
            .join('\n');
        var offset = 0;
        for (final label in labels) {
          final at = spoken.indexOf(label, offset);
          expect(
            at,
            greaterThanOrEqualTo(0),
            reason: 'Missing or misplaced $label in $spoken',
          );
          offset = at + label.length;
        }
      }

      Future<void> expectReadable(String fragment) async {
        final text = find.textContaining(fragment);
        await t.ensureVisible(text);
        await t.pumpAndSettle();
        final paragraph = t.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, isFalse, reason: fragment);
        final bounds = t.getRect(text);
        expect(bounds.left, greaterThanOrEqualTo(24));
        expect(bounds.right, lessThanOrEqualTo(size.width - 24));
        expect(bounds.top, greaterThanOrEqualTo(0));
        expect(bounds.bottom, lessThanOrEqualTo(size.height));
      }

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
      expect(
        t.getSize(find.byType(TextFormField).first).width,
        size.width == 360 ? 312 : 416,
      );
      expectReadingOrder([
        'Renault Clio • Dolumlar',
        'Tarih (GG.AA.YYYY)',
        'Yakıt türü',
        'Litre',
        'Ödenen tutar (TL)',
        'İstasyon',
        'Kilometre',
        'Birim fiyat (TL/L)',
        'Depo durumu',
        'Kontrol et',
        'Vazgeç',
      ]);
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
      await expectReadable('geçerli bir tarih');
      await expectReadable('Yakıt türü girin');
      await expectReadable('3 ondalık');
      await expectReadable('2 ondalık');
      expectReadingOrder([
        'geçerli bir tarih',
        'Yakıt türü girin',
        '3 ondalık',
        '2 ondalık',
      ]);
      await expectLater(t, meetsGuideline(textContrastGuideline));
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
      await expectReadable('Bu dolum daha önce kaydedilmiş olabilir.');
      expectReadingOrder([
        'Renault Clio • Dolumlar',
        'Ödenen • 1.250,00 TL',
        'Bu dolum daha önce kaydedilmiş olabilir.',
        'Ödenen • 1.250,00 TL',
        'Önceki kaydı incele',
        'Ayrı alım olarak kaydet',
        'Düzenle',
        'Vazgeç',
      ]);
      await expectLater(t, meetsGuideline(textContrastGuideline));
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
