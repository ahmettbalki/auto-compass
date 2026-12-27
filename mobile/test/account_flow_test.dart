import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/account/account_app.dart';
import 'package:auto_compass/account/account_controller.dart';
import 'package:auto_compass/account/session_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FaultStorage implements FlutterSecureStorage {
  final values = <String, String>{};
  bool fail = false;
  int failures = 0;
  @override
  dynamic noSuchMethod(Invocation call) {
    final key = call.namedArguments[#key] as String;
    if (call.memberName == #read) return Future<String?>.value(values[key]);
    if (call.memberName == #delete) {
      values.remove(key);
      return Future<void>.value();
    }
    if (call.memberName == #write) {
      if (fail) {
        failures++;
        return Future<void>.error(StateError('write'));
      }
      values[key] = call.namedArguments[#value] as String;
      return Future<void>.value();
    }
    return super.noSuchMethod(call);
  }
}

class Memory implements SessionStore {
  bool failWrite = false;
  @override
  Future<void> erase(List<String> pending) async {
    data = {'pending': pending};
  }

  Map<String, dynamic> data = {};
  @override
  Future<Map<String, dynamic>> read() async => data;
  @override
  Future<void> write(Map<String, dynamic> state) async {
    if (failWrite) throw StateError('storage');
    data = state;
  }
}

class FakeApi implements AccountApi {
  bool offline = false;
  bool expired = false, refreshLimited = false;
  bool receipts = false;
  DateTime? recordedAt;
  String? failure;
  final used = <String?>[];
  final calls = <String>[];
  Completer<void>? wait;
  @override
  Uri get baseUri => Uri.parse('https://example.invalid');
  @override
  Future<Map<String, dynamic>> post(
    String action,
    Map<String, Object?> body, {
    String? access,
  }) async {
    calls.add(action);
    if (failure != null) throw AccountFailure(failure!);
    if (action == 'activity') {
      used.add(access);
      if (expired) throw const AccountFailure('session_invalid');
      if (receipts) {
        final recorded = recordedAt ?? DateTime.now().toUtc();
        return {
          'recordedAt': recorded.toIso8601String(),
          'inactiveAt': recorded
              .add(const Duration(days: 30))
              .toIso8601String(),
        };
      }
    }
    if (action == 'refresh') {
      if (refreshLimited) throw const AccountFailure('rate_limit');
      expired = false;
    }
    if (offline) throw const AccountFailure('network');
    if (action == 'logout') expect(body, {'revocationToken': 'cancel'});
    final second = body['email'] == 'second@example.com';
    await wait?.future;
    return {
      'accountId': second ? 'second' : 'owner',
      'accessToken': action == 'refresh' ? 'renewed' : 'access',
      'refreshToken': second ? 'second-refresh' : 'refresh',
      'revocationToken': 'cancel',
      'inactiveAt': DateTime.now()
          .toUtc()
          .add(const Duration(days: 30))
          .toIso8601String(),
    };
  }
}

void main() {
  testWidgets('UTF-8 limits apply only to registration', (t) async {
    final domain = '${'d' * 63}.${'b' * 63}.${'c' * 61}';
    for (final local in ['a' * 64, 'ü' * 32]) {
      final api = FakeApi()..offline = true;
      await t.pumpWidget(
        AccountApp(controller: AccountController(api, Memory())),
      );
      await t.pumpAndSettle();
      final fields = find.byType(TextFormField);
      Future<void> submit(String address) async {
        await t.enterText(fields.first, address);
        await t.enterText(fields.last, 'a-long-passphrase-value');
        await t.tap(find.byType(FilledButton));
        await t.pumpAndSettle();
      }

      await submit('${local}a@example.com');
      expect(api.calls, ['login']);
      await t.tap(find.widgetWithText(TextButton, 'Hesap oluştur'));
      await t.pumpAndSettle();
      for (final invalid in ['${local}a@example.com', '$local@${domain}a']) {
        await submit(invalid);
        expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
        expect(api.calls, ['login']);
      }
      await submit(' $local@$domain ');
      expect(api.calls, ['login', 'register']);
      await t.pumpWidget(const SizedBox());
    }
  });

  for (final overdue in [false, true]) {
    testWidgets(
      'server deadline closes welcome after delayed receipt, overdue=$overdue',
      (t) async {
        final recorded = DateTime.utc(2025, 1, 1);
        final deadline = recorded.add(const Duration(days: 30));
        var now = recorded;
        final api = FakeApi()
          ..receipts = true
          ..recordedAt = recorded;
        final c = AccountController(api, Memory(), now: () => now);
        await t.pumpWidget(AccountApp(controller: c));
        await t.pumpAndSettle();
        await c.submit('login', {});
        await t.pumpAndSettle();
        expect(find.text('Hoş geldiniz'), findsOneWidget);
        now = overdue
            ? deadline.add(const Duration(seconds: 1))
            : recorded.add(const Duration(seconds: 10));
        await c.activity();
        if (!overdue) {
          final remaining = deadline.difference(now);
          now = deadline.subtract(const Duration(milliseconds: 1));
          await t.pump(remaining - const Duration(milliseconds: 1));
          expect(find.text('Hoş geldiniz'), findsOneWidget);
          expect(c.accountId, 'owner');
          now = deadline;
          await t.pump(const Duration(milliseconds: 1));
        }
        expect(c.accountId, isNull);
        await t.pumpAndSettle();
        expect(find.text('Hoş geldiniz'), findsNothing);
        expect(find.textContaining('30 gün işlem yapılmadığı'), findsOneWidget);
        expect(api.calls.last, 'logout');
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  for (final signOut in [false, true]) {
    testWidgets('401 then refresh 429 without further input, logout=$signOut', (
      t,
    ) async {
      final api = FakeApi()
        ..expired = true
        ..receipts = true
        ..refreshLimited = true;
      final c = AccountController(api, Memory());
      await c.submit('login', {});
      c.interaction();
      await t.pump();
      expect(api.calls, ['login', 'activity', 'refresh']);
      api.refreshLimited = false;
      if (signOut) await c.logout();
      await t.pump(const Duration(seconds: 59));
      expect(api.calls.where((v) => v == 'refresh'), hasLength(1));
      await t.pump(const Duration(seconds: 1));
      if (signOut) {
        expect(api.calls, ['login', 'activity', 'refresh', 'logout']);
        expect(c.accountId, isNull);
      } else {
        expect(api.calls, [
          'login',
          'activity',
          'refresh',
          'refresh',
          'activity',
        ]);
        expect(api.used, ['access', 'renewed']);
        expect(c.error, isNull);
      }
      c.dispose();
    });
  }
  testWidgets(
    'burst keeps trailing activity and retries 429 without rotation',
    (t) async {
      final api = FakeApi()..receipts = true;
      final c = AccountController(api, Memory());
      await c.submit('login', {});
      for (var n = 0; n < 80; n++) {
        c.interaction();
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(api.calls, ['login', 'activity']);
      api.failure = 'rate_limit';
      await t.pump(const Duration(seconds: 2));
      expect(api.calls, ['login', 'activity', 'activity']);
      api.failure = null;
      c.interaction();
      await t.pump(const Duration(minutes: 1));
      expect(api.calls, ['login', 'activity', 'activity', 'activity']);
      expect(api.used, hasLength(2));
      await c.logout();
      await t.pump(const Duration(minutes: 2));
      expect(api.calls.last, 'logout');
      c.dispose();
    },
  );
  test(
    'two failed writes preserve revocation across offline restart',
    () async {
      final storage = FaultStorage();
      final api = FakeApi();
      final c = AccountController(api, SessionStore(storage));
      expect(await c.submit('login', {}), isTrue);
      storage.fail = true;
      api.offline = true;
      await c.logout();
      c.dispose();
      expect(storage.failures, 2);
      expect(storage.values.containsKey(SessionStore.key), isFalse);
      expect(storage.values.values.single, '["cancel"]');
      storage.fail = false;
      api.offline = false;
      final reopened = AccountController(api, SessionStore(storage));
      await reopened.restore();
      await reopened.flush();
      expect(api.calls, ['login', 'logout', 'logout']);
      expect(reopened.accountId, isNull);
      expect(await SessionStore(storage).read(), {'pending': []});
      reopened.dispose();
    },
  );
  testWidgets('late owner refresh and back cannot replace second account', (
    t,
  ) async {
    final api = FakeApi();
    final memory = Memory();
    final c = AccountController(api, memory);
    await t.pumpWidget(AccountApp(controller: c));
    await t.pumpAndSettle();
    await c.submit('login', {'email': 'owner@example.com'});
    await t.pumpAndSettle();
    expect(c.accountId, 'owner');
    final delayed = Completer<void>();
    api.wait = delayed;
    final renewal = c.restore();
    expect(api.calls.last, 'refresh');
    api.wait = null;
    await t.tap(find.text('Çıkış yap'));
    await t.pumpAndSettle();
    expect(c.accountId, isNull);
    await t.enterText(find.byType(TextFormField).first, 'second@example.com');
    await t.enterText(find.byType(TextFormField).last, 'another test phrase');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(c.accountId, 'second');
    delayed.complete();
    await renewal;
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(c.accountId, 'second');
    expect(memory.data['refresh'], 'second-refresh');
    expect(find.text('owner@example.com'), findsNothing);
    expect(find.text('Hoş geldiniz'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  for (final reason in ['session_inactive', 'session_invalid']) {
    test('restore reports $reason and clears local access', () async {
      final api = FakeApi()..failure = reason;
      final memory = Memory()..data = {'refresh': 'old', 'revoke': 'cancel'};
      final c = AccountController(api, memory);
      await c.restore();
      expect(c.error!.contains('30 gün'), reason == 'session_inactive');
      expect(c.accountId, isNull);
      expect(memory.data, {'pending': []});
      c.dispose();
    });
  }
  test(
    'expired access retries once and retains the last interaction',
    () async {
      final api = FakeApi();
      final c = AccountController(api, Memory());
      await c.submit('login', {});
      api.expired = true;
      api.wait = Completer<void>();
      final first = c.activity();
      await Future<void>.delayed(Duration.zero);
      expect(api.calls.last, 'refresh');
      final last = c.activity();
      api.wait!.complete();
      await Future.wait([first, last]);
      expect(api.used, ['access', 'renewed', 'renewed']);
      expect(api.calls.last, 'refresh');
      c.dispose();
    },
  );
  for (final offline in [true, false]) {
    test(
      'logout survives failed write and restart, offline=$offline',
      () async {
        final api = FakeApi();
        final memory = Memory();
        final c = AccountController(api, memory);
        await c.submit('login', {});
        memory.failWrite = true;
        api.offline = offline;
        await c.logout();
        expect(c.error, contains('Çıkış'));
        expect(api.calls.last, 'logout');
        expect(memory.data, {
          'pending': ['cancel'],
        });
        c.dispose();
        memory.failWrite = false;
        api.offline = false;
        final reopened = AccountController(api, memory);
        await reopened.restore();
        await reopened.flush();
        expect(reopened.accountId, isNull);
        expect(api.calls, isNot(contains('refresh')));
        expect(memory.data, {'pending': []});
        reopened.dispose();
      },
    );
  }
  test(
    'offline logout persists only revocation and cancels late renewal',
    () async {
      final api = FakeApi();
      final memory = Memory();
      final c = AccountController(api, memory);
      await c.restore();
      await c.submit('login', {});
      expect(memory.data.values, isNot(contains('access')));
      api.wait = Completer<void>();
      final renewal = c.restore();
      final duplicate = c.restore();
      api.offline = true;
      await c.logout();
      expect(memory.data, {
        'pending': ['cancel'],
      });
      api.wait!.complete();
      await Future.wait([renewal, duplicate]);
      expect(api.calls.where((v) => v == 'refresh'), hasLength(1));
      expect(c.accountId, isNull);
      c.dispose();
      api.offline = false;
      final reopened = AccountController(api, memory);
      await reopened.restore();
      await reopened.flush();
      expect(reopened.accountId, isNull);
      expect(memory.data, {'pending': []});
      reopened.dispose();
    },
  );

  for (final size in [const Size(360, 700), const Size(900, 1100)]) {
    testWidgets('warm link, send errors and duplicate taps on ${size.width}', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final api = FakeApi();
      final c = AccountController(api, Memory());
      await t.pumpWidget(AccountApp(controller: c));
      await t.pumpAndSettle();

      Future<void> retry(String label, String action) async {
        final button = find.text(label).last;
        api.offline = true;
        await t.tap(button);
        await t.pumpAndSettle();
        expect(find.textContaining('Bağlantı kurulamadı'), findsOneWidget);
        api.offline = false;
        final count = api.calls.length;
        api.wait = Completer<void>();
        await t.tap(button);
        await t.pump();
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        await t.tap(button);
        expect(api.calls.skip(count), [action]);
        api.wait!.complete();
        await t.pumpAndSettle();
        expect(find.textContaining('Bağlantı kurulamadı'), findsNothing);
      }

      Future<void> link() async {
        await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.navigation.name,
          SystemChannels.navigation.codec.encodeMethodCall(
            const MethodCall('pushRouteInformation', {
              'location': 'https://example.invalid/account/confirm#email=owner%40example.com&token=test',
            }),
          ),
          (_) {},
        );
        await t.pumpAndSettle();
        expect(find.text('E-postayı doğrula'), findsOneWidget);
      }

      await link();
      expect(api.calls, isEmpty);
      api.failure = 'confirmation_invalid';
      await t.tap(find.text('E-postayı doğrula'));
      await t.pumpAndSettle();
      expect(find.textContaining('Bağlantı geçersiz'), findsOneWidget);
      api.failure = null;
      await retry('Yeniden gönder', 'resend-confirmation');
      await link();
      await retry('E-postayı doğrula', 'confirm-email');
      await t.enterText(find.byType(TextFormField).first, 'owner@example.com');
      await t.enterText(
        find.byType(TextFormField).last,
        'a long test password',
      );
      await retry('Giriş yap', 'login');
      expect(find.text('Hoş geldiniz'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('registration, errors and retry on ${size.width}', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final api = FakeApi();
      final c = AccountController(api, Memory());
      await t.pumpWidget(AccountApp(controller: c));
      await t.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      await t.tap(find.byType(FilledButton));
      await t.pumpAndSettle();
      expect(find.text('Parolanızı girin.'), findsOneWidget);
      expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, 'Hesap oluştur'));
      await t.pumpAndSettle();
      await t.enterText(fields.last, 'a-long-passphrase-value');
      for (final address in [
        'owner@example.com/path',
        'owner@exam/ple.com',
        'owner@example,com.test',
        'owner@-example.com',
        'owner@example-.com',
        'owner..test@example.com',
        '.owner@example.com',
        'owner.@example.com',
        'owner@exam_ple.com',
        'owner@exam ple.com',
        'a@b@example.com',
        'owner@example.com:443',
        'owner@aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.com',
        'owner@example..com',
        'owner@.example.com',
        'owner@example.com.',
      ]) {
        await t.enterText(fields.first, address);
        await t.tap(find.byType(FilledButton));
        await t.pumpAndSettle();
        expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
        expect(find.text('E-postanızı doğrulayın'), findsNothing);
        expect(api.calls, isEmpty);
      }
      for (final address in [
        'first.last+tag@my-domain.example.com',
        'özgür@örnek.com',
      ]) {
        await t.enterText(fields.first, address);
        await t.enterText(fields.last, 'short');
        await t.tap(find.byType(FilledButton));
        await t.pumpAndSettle();
        expect(find.text('Geçerli bir e-posta adresi girin.'), findsNothing);
        expect(find.text('Parola 15–128 karakter olmalı.'), findsOneWidget);
        expect(api.calls, isEmpty);
      }
      await t.enterText(fields.first, 'first.last@mail.example.com');
      for (final n in [14, 129]) {
        await t.enterText(fields.last, '🚗' * n);
        await t.tap(find.byType(FilledButton));
        await t.pumpAndSettle();
        expect(find.text('Parola 15–128 karakter olmalı.'), findsOneWidget);
        expect(api.calls, isEmpty);
      }
      api.offline = true;
      await t.enterText(fields.last, '🚗' * 128);
      await t.tap(find.byType(FilledButton));
      await t.pumpAndSettle();
      expect(find.textContaining('Bağlantı kurulamadı'), findsOneWidget);
      api.offline = false;
      api.wait = Completer<void>();
      await t.enterText(fields.last, '🚗' * 15);
      await t.tap(find.byType(FilledButton));
      await t.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await t.tap(find.byType(FilledButton));
      expect(api.calls, ['register', 'register']);
      api.wait!.complete();
      await t.pumpAndSettle();
      expect(find.text('Yeniden gönder'), findsOneWidget);
      await t.tap(find.text('Yeniden gönder'));
      await t.pumpAndSettle();
      expect(api.calls.last, 'resend-confirmation');
      await t.tap(find.text('Girişe dön'));
      await t.pumpAndSettle();
      expect(
        t.widget<EditableText>(find.byType(EditableText).last).controller.text,
        isEmpty,
      );
      expect(t.takeException(), isNull);
    });
  }
}
