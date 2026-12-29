import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

class _JourneyApi extends AccountApi {
  _JourneyApi(super.baseUri, {required super.client});

  @override
  Future<Map<String, dynamic>> post(
    String action,
    Map<String, Object?> body, {
    String? access,
  }) async {
    if (action != 'register') return super.post(action, body, access: access);
    debugPrint('AC_REG sent');
    try {
      final result = await super.post(action, body, access: access);
      debugPrint('AC_REG accepted');
      return result;
    } catch (error) {
      final outcome = switch (error) {
        TimeoutException() => 'timeout',
        HandshakeException() => 'tls',
        SocketException() => 'socket',
        AccountFailure() => 'rejected',
        _ => 'unexpected',
      };
      debugPrint('AC_REG $outcome');
      rethrow;
    }
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('accountJourney', (t) async {
    t.testTextInput.register();
    addTearDown(t.testTextInput.unregister);
    await t.pumpWidget(const SizedBox.shrink());
    final file = File('/data/data/com.example.auto_compass/ac.config');
    final deadline = DateTime.now().add(const Duration(seconds: 60));
    while (!await file.exists()) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('Configuration transfer failed');
      }
      await t.pump(const Duration(milliseconds: 100));
    }
    final encoded = await file.readAsString();
    await file.delete();
    final config = jsonDecode(
      utf8.decode(base64Decode(encoded.trim())),
    ) as Map<String, dynamic>;
    final port = config['port'] as int;
    final address = Uri.parse('https://127.0.0.1:$port');
    final trust = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(
        base64Decode(config['certificate'] as String),
      );
    final client = HttpClient(context: trust);
    addTearDown(() => client.close(force: true));
    final api = _JourneyApi(address, client: client);
    const email = 'journey@example.com';
    final credentials = {'email': email, 'password': 'device test phrase 42'};
    Future<void> waitFor(Finder target) async {
      final deadline = DateTime.now().add(const Duration(seconds: 45));
      while (target.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(target, findsWidgets);
      await t.pumpAndSettle();
    }

    Future<void> start({Uri? link}) async {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(app.accountApp(api: api, link: link));
    }

    Future<void> submit() async {
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, email);
      await t.enterText(fields.last, credentials['password']!);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
    }

    debugPrint('AC_STEP launch');
    await start();
    await waitFor(find.text('Hesap oluştur'));
    debugPrint('AC_STEP register');
    await t.tap(find.text('Hesap oluştur'));
    await t.pumpAndSettle();
    await submit();
    try {
      await waitFor(find.text('Yeniden gönder'));
    } catch (_) {
      if (find.text('Giriş yap').evaluate().isNotEmpty) {
        debugPrint('AC_REG login');
      } else if (find.byType(LinearProgressIndicator).evaluate().isNotEmpty) {
        debugPrint('AC_REG busy');
      } else if (find.byType(TextFormField).evaluate().isNotEmpty) {
        debugPrint('AC_REG form');
      } else {
        debugPrint('AC_REG other');
      }
      rethrow;
    }
    debugPrint('AC_STEP mail');
    final request = await client.getUrl(address.resolve('/test/mail'));
    final response = await request.close();
    expect(response.statusCode, 200);
    final token = await response.transform(utf8.decoder).join();
    debugPrint('AC_STEP verify');
    await start(
      link: Uri(
        path: '/account/confirm',
        fragment: 'email=$email&token=$token',
      ),
    );
    await waitFor(find.text('E-postayı doğrula'));
    debugPrint('AC_STEP confirm');
    await t.tap(find.text('E-postayı doğrula'));
    await waitFor(find.text('Hesap oluştur'));
    await submit();
    await waitFor(find.text('Hoş geldiniz'));
    debugPrint('AC_STEP garage');
    await waitFor(find.text('Garajınız boş. İlk aracınızı ekleyin.'));
    await t.enterText(find.widgetWithText(TextFormField, 'Marka'), 'Toyota');
    await t.enterText(find.widgetWithText(TextFormField, 'Model'), 'Corolla');
    await t.enterText(find.widgetWithText(TextFormField, 'Model yılı'), '2020');
    await t.enterText(
      find.widgetWithText(TextFormField, 'Yakıt türü'),
      'Benzin',
    );
    await t.ensureVisible(find.text('Alış bilgilerine geç'));
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış tarihi (YYYY-AA-GG)'),
      '2020-06-15',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış bedeli (TL)'),
      '850000,50',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış kilometresi'),
      '50000',
    );
    await t.ensureVisible(find.text('Aracı kaydet'));
    await t.tap(find.text('Aracı kaydet'));
    await waitFor(find.text('Toyota Corolla'));
    debugPrint('AC_STEP second');
    final other = await api.post('login', credentials);
    await start();
    await waitFor(find.text('Hoş geldiniz'));
    await waitFor(find.text('Toyota Corolla'));
    debugPrint('AC_STEP logout');
    await t.tap(find.text('Çıkış yap'));
    await waitFor(find.text('Hesap oluştur'));
    final rotated = await api.post('refresh', {
      'refreshToken': other['refreshToken'],
    });
    expect(rotated['accountId'] == other['accountId'], isTrue);
    await api.post('logout', {'revocationToken': rotated['revocationToken']});
    await start();
    await waitFor(find.text('Hesap oluştur'));
    expect(find.text('Hoş geldiniz'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    binding.reportData = {'accountJourney': true};
  });
}
