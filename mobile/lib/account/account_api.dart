import 'dart:convert';
import 'dart:io';

class AccountFailure implements Exception {
  const AccountFailure(this.code);
  final String code;
}

class AccountApi {
  AccountApi(this.baseUri, {HttpClient? client})
    : _client = client ?? HttpClient() {
    if (baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty) {
      throw ArgumentError('HTTPS adresi gerekli.');
    }
    _clients[this] = _client;
  }
  static final Expando<HttpClient> _clients = Expando<HttpClient>();
  static HttpClient? clientFor(AccountApi api) => _clients[api];
  final Uri baseUri;
  final HttpClient _client;

  Future<Map<String, dynamic>> post(
    String action,
    Map<String, Object?> body, {
    String? access,
  }) => _send(action, body, access).timeout(const Duration(seconds: 15));

  Future<Map<String, dynamic>> _send(
    String action,
    Map<String, Object?> body,
    String? access,
  ) async {
    final request = await _client.postUrl(
      baseUri.replace(
        pathSegments: ['api', 'v1', 'accounts', action],
        query: '',
        fragment: '',
      ),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    if (access != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $access');
    }
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode == 429) throw const AccountFailure('rate_limit');
    if (response.statusCode >= 500) throw const AccountFailure('network');
    final data = text.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(text) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AccountFailure(
        data['code'] as String? ??
            (response.statusCode == 401 ? 'session_invalid' : 'network'),
      );
    }
    return data;
  }
}
