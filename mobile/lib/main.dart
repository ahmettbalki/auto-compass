import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'account/account_api.dart';
import 'account/account_app.dart';
import 'account/account_controller.dart';
import 'account/session_store.dart';
import 'connection_check.dart';
import 'connection_screen.dart';

Widget accountApp({AccountApi? api, Uri? link}) {
  const base = String.fromEnvironment('API_BASE_URL');
  if (api == null &&
      (Uri.tryParse(base)?.scheme != 'https' ||
          Uri.tryParse(base)?.host.isEmpty != false)) {
    return const MaterialApp(
      home: Scaffold(body: Center(child: Text('Hizmet yapılandırması eksik.'))),
    );
  }
  const storage = FlutterSecureStorage();
  final controller = AccountController(
    api ?? AccountApi(Uri.parse(base)),
    SessionStore(storage),
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    initialRoute: '/',
    theme: ThemeData(colorSchemeSeed: const Color(0xff075c56)),
    home: AccountApp(controller: controller, initialLink: link),
  );
}

Widget developmentApp() {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Builder(
      builder: (context) => Material(
        child: Column(
          children: [
            Expanded(
              child: ConnectionScreen(
                check: () {
                  const url = String.fromEnvironment(
                    'PROBE_URL',
                    defaultValue: 'https://localhost:7241/api/v1/readiness',
                  );
                  const pem = String.fromEnvironment('PROBE_CERT_BASE64');
                  final trust = pem.isEmpty
                      ? null
                      : (SecurityContext(withTrustedRoots: false)
                          ..setTrustedCertificatesBytes(base64Decode(pem)));
                  return checkConnection(Uri.parse(url), trust: trust);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => accountApp())),
              child: const Text('Hesap ekranına geç'),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final link = Uri.tryParse(binding.platformDispatcher.defaultRouteName);
  runApp(
    kDebugMode && link?.path != '/account/confirm'
        ? developmentApp()
        : accountApp(link: link),
  );
}
