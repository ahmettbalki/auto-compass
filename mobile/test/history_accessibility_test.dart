import 'package:auto_compass/history/history_models.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'history_flow_test.dart' show showHistory, tapHistory;
import 'history_fakes.dart';

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('spoken errors and untruncated large total at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final semantics = t.ensureSemantics();
      try {
        final api = HistoryFake()..failure = 'network';
        api.rows.clear();
        for (var i = 0; i < 10; i++) {
          api.rows.add(
            PaymentRow(
              'row$i',
              '2026-12-10',
              'maintenance',
              999999999999999999,
            ),
          );
        }
        await showHistory(t, api);
        final spoken = t.semantics
            .simulatedAccessibilityTraversal()
            .map((node) => node.label)
            .join(' ');
        expect(spoken, contains('İşlemler alınamadı.'));
        expect(
          spoken.indexOf('Yeniden dene'),
          greaterThan(spoken.indexOf('İşlemler alınamadı.')),
        );
        api.failure = null;
        await tapHistory(t, 'Yeniden dene');
        const label = '99.999.999.999.999.999,90 TL';
        final total = find.text(label);
        await t.ensureVisible(total);
        await t.pumpAndSettle();
        final paragraph = t.renderObject<RenderParagraph>(total);
        expect(paragraph.didExceedMaxLines, isFalse);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        expect(boxes, isNotEmpty);
        for (final box in boxes) {
          final rect = box.toRect().shift(t.getTopLeft(total));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      } finally {
        semantics.dispose();
      }
    });
    testWidgets(
      'keyboard navigation and spoken vehicle, filters and totals at $size',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final semantics = t.ensureSemantics();
        try {
          await showHistory(t, HistoryFake());
          Future<void> key(LogicalKeyboardKey k) async {
            await t.sendKeyEvent(k);
            await t.pumpAndSettle();
          }

          Future<void> activate(String label) async {
            final target = find.text(label).first;
            for (
              var i = 0;
              i < 14 && !Focus.of(t.element(target)).hasFocus;
              i++
            ) {
              await key(LogicalKeyboardKey.tab);
            }
            expect(Focus.of(t.element(target)).hasFocus, isTrue, reason: label);
            await key(LogicalKeyboardKey.enter);
          }

          final spoken = t.semantics
              .simulatedAccessibilityTraversal()
              .map((n) => n.label)
              .join(' ');
          var cursor = 0;
          for (final label in [
            'Renault Clio',
            'Dönem',
            'Ay seçimi',
            'Kategori',
            'Filtreleri uygula',
            'Kullanım gideri',
            '3.650,50 TL',
          ]) {
            final at = spoken.indexOf(label, cursor);
            expect(at, greaterThanOrEqualTo(0), reason: spoken);
            cursor = at + label.length;
          }
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await activate('Dönem');
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.enter);
          expect(find.text('Alıştan bugüne'), findsOneWidget);
          await activate('Kategori');
          await key(LogicalKeyboardKey.arrowDown);
          await key(LogicalKeyboardKey.enter);
          await activate('Filtreleri uygula');
          expect(find.text('Yakıt ve alış bedeli'), findsOneWidget);
          expect(find.text('851.250,50 TL'), findsOneWidget);
          await activate('16.12.2026 • Yakıt');
          expect(find.text('İstasyon • Merkez'), findsOneWidget);
          await activate('Listeye dön');
          expect(find.text('851.250,50 TL'), findsOneWidget);
          await expectLater(t, meetsGuideline(textContrastGuideline));
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
