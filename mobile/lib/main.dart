import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'connection_check.dart';
import 'connection_screen.dart';

void main() {
  if (!kDebugMode) {
    runApp(const SizedBox.shrink());
    return;
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ConnectionScreen(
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
  );
}
