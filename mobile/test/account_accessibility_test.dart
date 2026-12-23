import 'package:auto_compass/account/account_app.dart';
import 'package:auto_compass/account/account_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'account_flow_test.dart' show Memory, FakeApi;

void main() {
  for (final width in [360.0, 1024.0]) {
    testWidgets('keyboard only account journey at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final api = FakeApi();
      final c = AccountController(api, Memory());
      await t.pumpWidget(AccountApp(controller: c));
      await t.pumpAndSettle();

      Future<void> key(LogicalKeyboardKey key) async {
        await t.sendKeyEvent(key);
        await t.pumpAndSettle();
      }

      Future<void> tab() => key(LogicalKeyboardKey.tab);
      Future<void> enter() => key(LogicalKeyboardKey.enter);
      void focused(String label) {
        expect(find.bySemanticsLabel(label), findsWidgets);
        final text = find.text(label).last;
        expect(Focus.of(t.element(text)).hasFocus, isTrue, reason: label);
      }

      void field(int index) {
        final input = t.widget<EditableText>(
          find.byType(EditableText).at(index),
        );
        expect(input.focusNode.hasPrimaryFocus, isTrue, reason: 'field $index');
      }

      Future<void> fill() async {
        await tab();
        field(0);
        t.testTextInput.enterText('owner@example.com');
        await t.pumpAndSettle();
        await tab();
        field(1);
        await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tab();
        await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        field(0);
        await tab();
        field(1);
        t.testTextInput.enterText('a long test password');
        await t.pumpAndSettle();
        await tab();
      }

      await tab();
      field(0);
      await tab();
      field(1);
      await tab();
      focused('Giriş yap');
      await tab();
      focused('Hesap oluştur');
      await enter();
      await fill();
      focused('Hesap oluştur');
      await enter();
      expect(api.calls, ['register']);
      await tab();
      focused('Yeniden gönder');
      await tab();
      focused('Girişe dön');
      await enter();
      await fill();
      focused('Giriş yap');
      await enter();
      expect(c.accountId, 'owner');
      await tab();
      focused('Çıkış yap');
      await enter();
      expect(c.accountId, isNull);
      expect(api.calls.last, 'logout');
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('registration errors and resend by keyboard at $width', (
      t,
    ) async {
      await t.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final api = FakeApi();
      final c = AccountController(api, Memory());
      await t.pumpWidget(AccountApp(controller: c));
      await t.pumpAndSettle();
      await t.tap(find.text('Hesap oluştur'));
      await t.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, 'owner@example.com');
      await t.enterText(fields.last, 'short');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Parola 15–128 karakter olmalı.'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.enterText(fields.last, 'a long test password');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel('Yeniden gönder'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(api.calls, ['register', 'resend-confirmation']);
      expect(find.textContaining('Yeni ileti istendi'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('keyboard, labels and contrast at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final api = FakeApi();
      final controller = AccountController(api, Memory());
      await t.pumpWidget(
        AccountApp(
          controller: controller,
          initialLink: Uri.parse(
            'https://example.invalid/account/confirm#email=owner%40example.com&token=test',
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
