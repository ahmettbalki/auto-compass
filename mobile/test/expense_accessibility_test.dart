import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'expense_flow_test.dart' show showExpense, fillExpense, fuelTap;
import 'expense_fakes.dart';

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('full description is readable in summary and detail at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final account = await showExpense(t, ExpenseFake());
      final description =
          '${('Yağ değişimi ve filtre kontrolü. ' * 16).substring(0, 496)} SON';
      expect(description.characters.length, 500);
      final label = 'Açıklama • $description';

      Future<void> readToEnd() async {
        final text = find.text(label);
        expect(text, findsOneWidget);
        await Scrollable.ensureVisible(t.element(text), alignment: 1);
        await t.pumpAndSettle();
        final paragraph = t.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, isFalse);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: label.length - 3,
            extentOffset: label.length,
          ),
        );
        expect(boxes, isNotEmpty);
        final end = boxes.last.toRect().shift(t.getTopLeft(text));
        expect(end.left, greaterThanOrEqualTo(24));
        expect(end.right, lessThanOrEqualTo(size.width - 24));
        expect(end.top, greaterThanOrEqualTo(0));
        expect(end.bottom, lessThanOrEqualTo(size.height));
        expect(t.takeException(), isNull);
      }

      await fuelTap(t, 'Gider ekle');
      await fillExpense(t, values: ['10.12.2026', '2400', '', '', description]);
      await fuelTap(t, 'Kontrol et');
      await readToEnd();
      await fuelTap(t, 'Onayla ve kaydet');
      await fuelTap(t, '10.12.2026 • Bakım');
      await readToEnd();
      await t.pumpWidget(const SizedBox());
      account.dispose();
    });

    testWidgets('keyboard, labels, validation and duplicate at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final semantics = t.ensureSemantics();
      final api = ExpenseFake()
        ..rows.add(ExpenseEntry('old', 'clio', sampleExpense()));
      final account = await showExpense(t, api);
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
      await activate('Gider ekle');
      expectReadingOrder([
        'Renault Clio • Giderler',
        'Kategori',
        'Ödeme tarihi (GG.AA.YYYY)',
        'Ödenen tutar (TL)',
        'Kilometre',
        'İşletme adı',
        'Açıklama',
        'Kontrol et',
        'Vazgeç',
      ]);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await activate('Kontrol et');
      await expectReadable('Kategori seçin.');
      await expectReadable('geçerli bir tarih');
      await expectReadable('2 ondalık');
      expectReadingOrder(['Kategori seçin.', 'geçerli bir tarih', '2 ondalık']);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      final dropdown = find.byType(DropdownButton<String>);
      for (
        var i = 0;
        i < 12 && !Focus.of(t.element(find.text('Kategori'))).hasFocus;
        i++
      ) {
        await tab();
      }
      expect(dropdown, findsOneWidget);
      await key(LogicalKeyboardKey.enter);
      await key(LogicalKeyboardKey.enter);
      expect(find.text('Bakım'), findsOneWidget);
      for (final (i, v) in [
        '10.12.2026',
        '2400',
        '',
        'Örnek Servis',
        'Yağ değişimi',
      ].indexed) {
        await tab();
        final field = t.widget<EditableText>(find.byType(EditableText).at(i));
        expect(field.focusNode.hasPrimaryFocus, isTrue, reason: 'field $i');
        if (v.isNotEmpty) {
          t.testTextInput.enterText(v);
          await t.pumpAndSettle();
        }
      }
      await activate('Kontrol et');
      expect(find.bySemanticsLabel(RegExp('2.400,00 TL')), findsWidgets);
      await expectReadable('Bu gider daha önce kaydedilmiş olabilir.');
      expectReadingOrder([
        'Renault Clio • Giderler',
        'Ödenen • 2.400,00 TL',
        'Bu gider daha önce kaydedilmiş olabilir.',
        'Ödenen • 2.400,00 TL',
        'Önceki kaydı incele',
        'Ayrı ödeme olarak kaydet',
        'Düzenle',
        'Vazgeç',
      ]);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await activate('Önceki kaydı incele');
      await activate('Uyarıya dön');
      await activate('Ayrı ödeme olarak kaydet');
      expect(api.confirmations.single, 'old');
      await activate('10.12.2026 • Bakım');
      expect(find.text('Ödenen • 2.400,00 TL'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      semantics.dispose();
      account.dispose();
    });
  }
}
