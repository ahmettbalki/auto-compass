import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../account/account_api.dart';
import 'refueling_models.dart';

class RefuelingApi {
  RefuelingApi(this.baseUri, {HttpClient? client})
    : _client = client ?? HttpClient();
  final Uri baseUri;
  final HttpClient _client;

  Future<FuelList> list(String token, String vehicle) async =>
      FuelList.fromJson(await _send(token, vehicle));
  Future<FuelEntry> detail(String token, String vehicle, String id) async {
    final entry = FuelEntry.fromJson(await _send(token, vehicle, path: id));
    if (entry.vehicle != vehicle || entry.id != id) {
      throw const AccountFailure('not_found');
    }
    if ((entry.version ?? 0) < 1) throw const FormatException();
    return entry;
  }

  Future<FuelResult> preview(
    String token,
    String vehicle,
    FuelJson input,
  ) async => FuelResult.fromJson(
    await _send(token, vehicle, path: 'preview', body: input),
  );
  Future<FuelResult> save(
    String token,
    String vehicle,
    FuelJson input,
    String? separate,
    String? confirmationToken,
  ) async => FuelResult.fromJson(
    await _send(
      token,
      vehicle,
      body: {
        'input': input,
        'separateFrom': separate,
        'confirmationToken': ?confirmationToken,
      },
    ),
  );

  Future<FuelJson> _send(
    String token,
    String vehicle, {
    String? path,
    FuelJson? body,
  }) async {
    if (baseUri.scheme != 'https') throw ArgumentError('HTTPS adresi gerekli.');
    final uri = baseUri.replace(
      pathSegments: [
        'api',
        'v1',
        'transactions',
        'vehicles',
        vehicle,
        'refuelings',
        ?path,
      ],
      query: '',
      fragment: '',
    );
    const timeout = Duration(seconds: 15);
    final request = await _client
        .openUrl(body == null ? 'GET' : 'POST', uri)
        .timeout(timeout);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (body != null) request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close().timeout(timeout);
    if (response.statusCode == 401 ||
        response.statusCode == 403 ||
        response.statusCode == 404) {
      unawaited(
        response.drain<void>().timeout(timeout).catchError((Object _) {}),
      );
      throw AccountFailure(
        response.statusCode == 401 ? 'session_invalid' : 'not_found',
      );
    }
    final text = await response.transform(utf8.decoder).join().timeout(timeout);
    if (response.statusCode >= 500) throw const AccountFailure('network');
    final data = jsonDecode(text) as FuelJson;
    if (data['code'] == 'duplicate_changed') {
      if (response.statusCode != 409 ||
          data['saved'] != null ||
          data['preview'] is! FuelJson) {
        throw const FormatException();
      }
      return data;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AccountFailure(data['code'] ?? 'network');
    }
    return data;
  }
}
