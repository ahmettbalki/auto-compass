import 'package:auto_compass/garage/garage_app.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';

void main() {
  for (final size in [const Size(360, 800), const Size(900, 1100)]) {
    testWidgets('garage form fits and labels controls at $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final account = await signedInGarageAccount();
      final api = GarageFakeApi();
      final selection = GarageMemorySelection();
      final semantics = t.ensureSemantics();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GarageHost(
                account: account,
                api: api,
                selection: selection,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.bySemanticsLabel('Marka'), findsOneWidget);
      expect(find.bySemanticsLabel('Model'), findsOneWidget);
      expect(find.text('Alış bilgilerine geç'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final first = t.widget<EditableText>(find.byType(EditableText).first);
      expect(first.focusNode.hasPrimaryFocus, isTrue);
      Future<void> key(LogicalKeyboardKey key) async {
        await t.sendKeyEvent(key);
        await t.pumpAndSettle();
      }

      Future<void> tab() => key(LogicalKeyboardKey.tab);
      Future<void> activate(String label) async {
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(label))),
          findsWidgets,
        );
        expect(
          Focus.of(t.element(find.text(label))).hasFocus,
          isTrue,
          reason: label,
        );
        await key(LogicalKeyboardKey.enter);
      }

      Future<void> fill(List<String> values) async {
        for (final (i, value) in values.indexed) {
          final field = t.widget<EditableText>(find.byType(EditableText).at(i));
          expect(field.focusNode.hasPrimaryFocus, isTrue, reason: 'field $i');
          if (value.isNotEmpty) {
            t.testTextInput.enterText(value);
            await t.pumpAndSettle();
          }
          await tab();
        }
      }

      for (var i = 0; i < 7; i++) {
        await tab();
      }
      await activate('Alış bilgilerine geç');
      expect(find.bySemanticsLabel(RegExp('Marka girin')), findsWidgets);
      await tab();
      await fill(['Toyota', 'Corolla', '2020', 'Benzin', '', '', '']);
      await activate('Alış bilgilerine geç');
      await expectLater(t, meetsGuideline(textContrastGuideline));
      for (final label in [
        'Alış tarihi (YYYY-AA-GG)',
        'Alış bedeli (TL)',
        'Alış kilometresi',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      await tab();
      await fill(['2020-06-15', '850000,50', '0']);
      expect(
        Focus.of(t.element(find.text('Araç bilgilerine dön'))).hasFocus,
        isTrue,
      );
      await tab();
      await activate('Aracı kaydet');
      expect(selection.values['owner'], 'vehicle-1');
      api.vehicles.add({
        ...api.vehicles.single,
        'id': 'other',
        'brand': 'Honda',
        'model': 'Civic',
      });
      await tab();
      await tab();
      await tab();
      await activate('Garajı yenile');
      await tab();
      await tab();
      await activate('Honda Civic');
      expect(selection.values['owner'], 'other');
      expect(t.widget<ListTile>(find.byType(ListTile).last).selected, isTrue);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      semantics.dispose();
      account.dispose();
    });
  }
}
