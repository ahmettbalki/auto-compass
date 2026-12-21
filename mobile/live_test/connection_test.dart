import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_compass/connection_check.dart';
import 'package:auto_compass/connection_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The normal widget binding deliberately rejects network traffic.
class _NetworkBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _NetworkBinding();
  testWidgets('liveConnection', (tester) async {
    final env = Platform.environment;
    final url = Uri.parse(env['PROBE_URL']!);
    final trust = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(base64Decode(env['PROBE_CERT']!));
    final expected = env['EXPECT_READY']! == 'yes';
    final response = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(home: ConnectionScreen(check: () => response.future)),
    );
    expect(find.text('Bağlantı kontrol ediliyor…'), findsOneWidget);
    final result = await tester.runAsync(
      () => checkConnection(url, trust: trust),
    );
    expect(result, expected);
    response.complete(result!);
    await tester.pumpAndSettle();
    expect(
      find.text(expected ? 'Bağlantı hazır' : 'Bağlantı doğrulanamadı'),
      findsOneWidget,
    );
    expect(find.text('Tekrar dene'), expected ? findsNothing : findsOneWidget);
  });
}
