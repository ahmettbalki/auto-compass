import 'package:auto_compass/transactions/payment_change_controller.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'payment_change_fakes.dart';
import 'payment_change_flow_test.dart'
    show ChangeHarness, changeEntries, showChanges;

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

Future<void> typeAmount(WidgetTester t, String value) async {
  final amount = find.descendant(
    of: find.byKey(const ValueKey('amountCents')),
    matching: find.byType(EditableText),
  );
  final field = t.widget<EditableText>(amount);
  for (var i = 0; i < 16 && !field.focusNode.hasPrimaryFocus; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
  }
  expect(field.focusNode.hasPrimaryFocus, isTrue);
  t.testTextInput.enterText(value);
  await t.pumpAndSettle();
}

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    for (final entry in changeEntries.entries) {
      testWidgets(
        'keyboard edit, validation, comparison and delete from ${entry.key} at $size',
        (t) async {
          final semantics = t.ensureSemantics();
          try {
            final h = await showChanges(t, entry.key, size: size);
            Future<void> key(String label) => activate(t, label);
            await key(entry.value);
            expectOrder(t, [
              'Renault Clio',
              'Tarih •',
              'Ödenen •',
              'Düzenle',
              'Sil',
              'Listeye dön',
            ]);
            await expectLater(t, meetsGuideline(textContrastGuideline));
            await key('Düzenle');
            final fuel = entry.key == 'Dolumlar';
            final beforeAmount = fuel
                ? [
                    'Renault Clio • Dolumu düzenle',
                    'Tarih (GG.AA.YYYY)',
                    'Yakıt türü',
                    'Litre',
                  ]
                : [
                    'Renault Clio • Gideri düzenle',
                    'Kategori',
                    'Ödeme tarihi (GG.AA.YYYY)',
                  ];
            final afterAmount = fuel
                ? ['İstasyon', 'Kilometre', 'Birim fiyat (TL/L)', 'Depo durumu']
                : ['Kilometre', 'İşletme adı', 'Açıklama'];
            void checkFormOrder({required bool invalid}) {
              expectOrder(t, [
                ...beforeAmount,
                'Ödenen tutar (TL)',
                if (invalid) '2 ondalık',
                ...afterAmount,
                'Kontrol et',
                'Vazgeç',
              ]);
            }

            checkFormOrder(invalid: false);
            await typeAmount(t, '1,001');
            await key('Kontrol et');
            expect(find.textContaining('2 ondalık'), findsOneWidget);
            await t.ensureVisible(find.textContaining('2 ondalık'));
            await t.pumpAndSettle();
            checkFormOrder(invalid: true);
            await expectLater(t, meetsGuideline(textContrastGuideline));
            expect(h.calls, isEmpty);
            await typeAmount(t, '2200');
            expect(find.textContaining('2 ondalık'), findsNothing);
            final current = samplePayment(
              id: fuel ? 'fuel1' : 'service',
              fuel: fuel,
              version: 2,
              amount: 210000,
            );
            h.replies.add(ChangeResult.conflict(current));
            await key('Kontrol et');
            expectOrder(t, [
              'Sizin değişikliğiniz',
              'Ödenen • 2.200,00 TL',
              'Güncel kayıt',
              'Ödenen • 2.100,00 TL',
            ]);
            await key('Değişikliğimi yeniden kontrol et');
            await key('Değişiklikleri kaydet');
            expect(h.calls.last.$3['edit']['version'], 2);
            expect(find.text('Değişiklikler kaydedildi.'), findsOneWidget);
            await key(entry.value);
            await key('Sil');
            await key('Vazgeç');
            expect(find.text('Düzenle'), findsOneWidget);
            expect(h.calls.where((r) => r.$2 == ChangeAction.delete), isEmpty);
            await key('Sil');
            await key('Ödemeyi kalıcı olarak sil');
            expect(h.calls.last.$3['version'], 3);
            expect(
              h.calls.where((r) => r.$2 == ChangeAction.delete),
              hasLength(1),
            );
            expect(find.text('Ödeme silindi.'), findsOneWidget);
            expect(find.text(entry.value), findsNothing);
            expect(find.text('Renault Clio • ${entry.key}'), findsOneWidget);
            expect(t.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        },
      );
    }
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
