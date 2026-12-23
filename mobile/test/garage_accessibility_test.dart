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
      final semantics = t.ensureSemantics();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GarageHost(
                account: account,
                api: GarageFakeApi(),
                selection: GarageMemorySelection(),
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
      await t.pumpWidget(const SizedBox());
      semantics.dispose();
      account.dispose();
    });
  }
}
