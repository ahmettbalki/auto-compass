import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'vehicle_report_fakes.dart';
import 'vehicle_report_flow_test.dart' show showReport;

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('keyboard, reading order and contrast on $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final semantics = t.ensureSemantics();
      try {
        final api = ReportFake()
          ..transform = (data) {
            data['consumption']['excluded'] = ['missing'];
          };
        await showReport(t, api, open: false);
        Future<void> key(LogicalKeyboardKey k) async {
          await t.sendKeyEvent(k);
          await t.pumpAndSettle();
        }

        Future<void> activate(String label) async {
          final target = find.text(label).first;
          for (
            var i = 0;
            i < 24 && !Focus.of(t.element(target)).hasFocus;
            i++
          ) {
            await key(LogicalKeyboardKey.tab);
          }
          expect(Focus.of(t.element(target)).hasFocus, isTrue, reason: label);
          await key(LogicalKeyboardKey.enter);
        }

        await activate('Araç karnesi');
        await t.ensureVisible(find.text('Kullanım gideri'));
        await t.pumpAndSettle();
        final spoken = t.semantics
            .simulatedAccessibilityTraversal()
            .map((n) => n.label)
            .join(' ');
        var cursor = 0;
        for (final label in [
          'Renault Clio',
          'Dönem',
          'Kullanım gideri',
          '5.650,00 TL',
          '65,000 L',
          '7,0 L/100 km',
          '35,000 L',
          '500 km',
          'Eksik dolum bildirildi.',
        ]) {
          final index = spoken.indexOf(label, cursor);
          expect(index, greaterThanOrEqualTo(0), reason: spoken);
          cursor = index + label.length;
        }
        await expectLater(t, meetsGuideline(textContrastGuideline));
        await activate('Dönem');
        await key(LogicalKeyboardKey.arrowDown);
        await key(LogicalKeyboardKey.arrowDown);
        await key(LogicalKeyboardKey.enter);
        await activate('Filtreleri uygula');
        expect(find.text('Genel toplam • 855.650,00 TL'), findsOneWidget);
        await activate('Yakıt');
        expect(find.text('Yakıt ve alış bedeli'), findsOneWidget);
        await activate('Karneye dön');
        expect(find.text('Genel toplam • 855.650,00 TL'), findsOneWidget);
        await expectLater(t, meetsGuideline(textContrastGuideline));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      } finally {
        semantics.dispose();
      }
    });
    testWidgets('large amount fits $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await showReport(
        t,
        ReportFake()
          ..transform = (data) {
            data['runningCents'] = '9999999999999999990';
            data['categories']['fuel'] = '9999999999999759990';
          },
      );
      const label = '99.999.999.999.999.999,90 TL';
      final total = find.text(label);
      await t.ensureVisible(total);
      await t.pumpAndSettle();
      final p = t.renderObject<RenderParagraph>(total);
      expect(p.didExceedMaxLines, isFalse);
      final boxes = p.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: label.length),
      );
      expect(boxes, isNotEmpty);
      for (final box in boxes) {
        final r = box.toRect().shift(t.getTopLeft(total));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(size.width));
      }
      expect(t.takeException(), isNull);
    });
  }
}
