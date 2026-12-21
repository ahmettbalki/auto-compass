import 'dart:convert';
import 'dart:io';

bool acceptsResponse(int status, String body) {
  if (status != 200) return false;
  try {
    // Duplicate keys are already collapsed in the decoded map.
    var readyFields = 0;
    final value = jsonDecode(
      body,
      reviver: (key, value) {
        if (key == 'ready') readyFields++;
        return value;
      },
    );
    return readyFields == 1 &&
        value is Map &&
        value.length == 1 &&
        value['ready'] == true;
  } on FormatException {
    return false;
  }
}

Future<bool> checkConnection(Uri endpoint, {SecurityContext? trust}) async {
  if (endpoint.scheme != 'https' || endpoint.host.isEmpty) return false;
  final client = HttpClient(context: trust);
  Future<bool> read() async {
    final request = await client.getUrl(endpoint);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close();
    if (response.statusCode != 200 ||
        response.headers.contentType?.mimeType != 'application/json') {
      return false;
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 1024) return false;
      bytes.addAll(chunk);
    }
    return acceptsResponse(response.statusCode, utf8.decode(bytes));
  }

  try {
    return await read().timeout(const Duration(seconds: 10));
  } finally {
    client.close(force: true);
  }
}
