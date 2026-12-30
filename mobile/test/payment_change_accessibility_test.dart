import 'package:auto_compass/transactions/payment_change_controller.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'payment_change_fakes.dart';
import 'payment_change_flow_test.dart' show ChangeHarness;

Future<void> activate(WidgetTester t, String label) async {
  final target = find.text(label);
  for (var i = 0; i < 16 && !Focus.of(t.element(target)).hasFocus; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
  }
  expect(Focus.of(t.element(target)).hasFocus, isTrue, reason: label);
  await t.sendKeyEvent(LogicalKeyboardKey.enter);
  await t.pumpAndSettle();
}

void expectOrder(WidgetTester t, List<String> labels) {
  final spoken = t.semantics
      .simulatedAccessibilityTraversal()
      .map((node) => node.label)
      .join(' ');
  var start = 0;
  for (final label in labels) {
    final at = spoken.indexOf(label, start);
    expect(
      at,
      greaterThanOrEqualTo(0),
      reason: 'Missing or misplaced $label in $spoken',
    );
    start = at + label.length;
  }
}

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets(
      'delete warning, long amount and keyboard cancellation at $size',
      (t) async {
        final semantics = t.ensureSemantics();
        try {
          final h = ChangeHarness();
          final p = samplePayment(amount: 999999999999999999);
          await h.show(t, p, size: size, deleting: true);
          const amount = 'Ödenen • 9.999.999.999.999.999,99 TL';
          expectOrder(t, [
            'Renault Clio • Ödemeyi sil',
            'Tarih • 10.12.2026',
            'Kategori • Bakım',
            amount,
            'Bu işlem geri alınamaz.',
            'Ödemeyi kalıcı olarak sil',
            'Vazgeç',
          ]);
          final text = find.text(amount);
          expect(
            t.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
          );
          expect(t.getRect(text).right, lessThanOrEqualTo(size.width - 24));
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await activate(t, 'Vazgeç');
          expect(h.api.calls, isEmpty);
          expect(h.exits.single, (null, p));
          expect(t.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'keyboard compares both versions and confirms a fresh review at $size',
      (t) async {
        final semantics = t.ensureSemantics();
        try {
          final h = ChangeHarness();
          await h.show(t, samplePayment(), size: size);
          h.api.replies.add(
            ChangeResult.conflict(samplePayment(version: 2, amount: 210000)),
          );
          await activate(t, 'Kontrol et');
          expectOrder(t, [
            'Renault Clio • Kayıtları karşılaştır',
            'Bu kayıt başka bir cihazda değiştirildi.',
            'Sizin değişikliğiniz',
            'Ödenen • 2.400,00 TL',
            'Güncel kayıt',
            'Ödenen • 2.100,00 TL',
            'Güncel kaydı kullan',
            'Değişikliğimi yeniden kontrol et',
          ]);
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await activate(t, 'Değişikliğimi yeniden kontrol et');
          expect(h.api.calls.last.$3['version'], 2);
          await activate(t, 'Değişiklikleri kaydet');
          expect(h.exits.single.$1, ChangeOutcome.edited);
          expect(t.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
