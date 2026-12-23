import 'dart:convert';
import 'dart:io';

import '../account/account_api.dart';

class GarageApi {
  GarageApi(this.baseUri, {HttpClient? client})
    : _client = client ?? HttpClient();
  final Uri baseUri;
  final HttpClient _client;

  Future<List<Map<String, dynamic>>> list(String access) async {
    final value = await _send('GET', 'vehicles', null, access);
    return (value as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> create(
    String access,
    Map<String, Object?> body,
  ) async =>
      (await _send('POST', 'vehicles', body, access)) as Map<String, dynamic>;

  Future<Object> _send(
    String method,
    String path,
    Map<String, Object?>? body,
    String access,
  ) async {
    if (baseUri.scheme != 'https') throw ArgumentError('HTTPS adresi gerekli.');
    final uri = baseUri.replace(
      pathSegments: ['api', 'v1', 'garage', path],
      query: '',
      fragment: '',
    );
    final request = await _client
        .openUrl(method, uri)
        .timeout(const Duration(seconds: 15));
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $access');
    if (body != null) request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close().timeout(const Duration(seconds: 15));
    final content = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    final decoded = content.isEmpty ? <String, dynamic>{} : jsonDecode(content);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode >= 500) throw const AccountFailure('network');
      final code = decoded is Map ? decoded['code'] as String? : null;
      throw AccountFailure(
        code ?? (response.statusCode == 401 ? 'session_invalid' : 'network'),
      );
    }
    return decoded as Object;
  }
}
