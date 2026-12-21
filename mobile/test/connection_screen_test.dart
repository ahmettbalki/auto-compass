import 'dart:async';
import 'dart:io';

import 'package:auto_compass/connection_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const pending = 'Bağlantı kontrol ediliyor…';
const error = 'Bağlantı doğrulanamadı';
const success = 'Bağlantı hazır';
const retry = 'Tekrar dene';

Widget app(Future<bool> Function() check) =>
    MaterialApp(home: ConnectionScreen(check: check));

void main() {
  testWidgets('opensWithOnePendingCheck', (t) async {
    final request = Completer<bool>();
    var calls = 0;
    await t.pumpWidget(
      app(() {
        calls++;
        return request.future;
      }),
    );
    expect(calls, 1);
    expect(find.text(pending), findsOneWidget);
    expect(find.text(retry), findsNothing);
    request.complete(true);
    await t.pumpAndSettle();
    expect(find.text(success), findsOneWidget);
  });

  testWidgets('showsRetryOnFailure', (t) async {
    await t.pumpWidget(
      app(() async => throw const SocketException('private-host')),
    );
    await t.pumpAndSettle();
    expect(find.text(error), findsOneWidget);
    expect(find.text(retry), findsOneWidget);
    expect(find.textContaining('private-host'), findsNothing);
  });

  testWidgets('timesOutAtTenSecondsAndIgnoresLateResult', (t) async {
    final request = Completer<bool>();
    await t.pumpWidget(app(() => request.future));
    await t.pump(const Duration(milliseconds: 9999));
    expect(find.text(pending), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1));
    expect(find.text(error), findsOneWidget);
    request.complete(true);
    await t.pumpAndSettle();
    expect(find.text(error), findsOneWidget);
    expect(find.text(success), findsNothing);
  });

  testWidgets('retriesOnceAndClearsError', (t) async {
    var count = 0;
    final request = Completer<bool>();
    await t.pumpWidget(
      app(() => ++count == 1 ? Future.value(false) : request.future),
    );
    await t.pumpAndSettle();
    await t.tap(find.text(retry));
    await t.tap(find.text(retry));
    await t.pump();
    expect(count, 2);
    expect(find.text(pending), findsOneWidget);
    request.complete(true);
    await t.pumpAndSettle();
    expect(find.text(success), findsOneWidget);
    expect(find.text(error), findsNothing);
    expect(find.text(retry), findsNothing);
  });

  for (final width in [320.0, 1024.0]) {
    testWidgets('accessibleStatesOnPhoneAndTablet $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final first = Completer<bool>();
      var calls = 0;
      await t.pumpWidget(
        app(() => ++calls == 1 ? first.future : Future.value(true)),
      );
      for (final label in [pending, error, success]) {
        expect(find.text(label), findsOneWidget);
        expect(
          t.getSemantics(find.text(label)).flagsCollection.isLiveRegion,
          isTrue,
        );
        await expectLater(t, meetsGuideline(textContrastGuideline));
        expect(t.takeException(), isNull);
        if (label == pending) {
          first.complete(false);
        } else if (label == error) {
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.pumpAndSettle();
          expect(Focus.of(t.element(find.text(retry))).hasFocus, isTrue);
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
        }
        await t.pumpAndSettle();
      }
      expect(calls, 2);
    });
  }
}
