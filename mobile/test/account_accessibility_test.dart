import 'package:auto_compass/account/account_app.dart';
import 'package:auto_compass/account/account_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'account_flow_test.dart' show Memory, FakeApi;

void main() {
  for (final width in [360.0, 1024.0]) {
    testWidgets('keyboard, labels and contrast at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final api = FakeApi();
      final controller = AccountController(api, Memory());
      await t.pumpWidget(
        MaterialApp(
          home: AccountApp(
            controller: controller,
            initialLink: Uri.parse(
              'https://example.invalid/account/confirm#email=owner%40example.com&token=test',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(api.calls, isEmpty);
      expect(find.bySemanticsLabel('E-postayı doğrula'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(api.calls, ['confirm-email']);
      expect(find.bySemanticsLabel(RegExp('E-posta')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Parola')), findsWidgets);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.enterText(find.byType(TextFormField).first, 'owner@example.com');
      await t.enterText(
        find.byType(TextFormField).last,
        'a long test password',
      );
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Hoş geldiniz'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.tap(find.text('Çıkış yap'));
      await t.pumpAndSettle();
      expect(find.text('Hoş geldiniz'), findsNothing);
      expect(find.text('owner@example.com'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
