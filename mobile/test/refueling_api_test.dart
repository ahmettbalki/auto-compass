import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/refueling/refueling_api.dart';
import 'package:auto_compass/refueling/refueling_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'refueling_fakes.dart';

class _Headers implements HttpHeaders {
  String? auth;
  @override
  set contentType(ContentType? value) {}
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    if (name == HttpHeaders.authorizationHeader) auth = value.toString();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transport implements HttpClient {
  final request = _Request();
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    request.method = method;
    request.uri = url;
    return request;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  @override
  late Uri uri;
  @override
  late String method;
  final bytes = <int>[];
  int status = 201;
  @override
  bool followRedirects = true;
  @override
  final _Headers headers = _Headers();
  @override
  void add(List<int> data) => bytes.addAll(data);
  @override
  Future<HttpClientResponse> close() async => _Response(status, bytes);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.bytes);
  @override
  final int statusCode;
  final List<int> bytes;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final response = statusCode == 201
        ? {
            'saved': {
              'id': 'row',
              'vehicleId': 'clio',
              'input': jsonDecode(utf8.decode(bytes))['input'],
            },
          }
        : {'code': 'session_invalid'};
    return Stream.value(utf8.encode(jsonEncode(response))).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('HTTPS confirmation preserves exact payment, draft and previous id without redirect', () async {
    final transport = _Transport();
    final http = transport.request;
    final api = RefuelingApi(
      Uri.parse('https://example.invalid'),
      client: transport,
    );
    final input = sampleFuel()..['draftId'] = 'draft';
    final preview = FuelResult.fromJson({
      'preview': {'confirmationToken': 'bound'},
    });
    final result = await api.save(
      'secret',
      'clio',
      input,
      'previous',
      preview.confirmationToken,
    );
    expect(http.uri.path, '/api/v1/transactions/vehicles/clio/refuelings');
    expect(http.method, 'POST');
    expect(http.headers.auth, 'Bearer secret');
    expect(http.followRedirects, isFalse);
    expect(jsonDecode(utf8.decode(http.bytes)), {
      'input': input,
      'separateFrom': 'previous',
      'confirmationToken': 'bound',
    });
    expect(result.saved!.input, input);
    http.status = 401;
    await expectLater(
      api.list('secret', 'clio'),
      throwsA(
        isA<AccountFailure>().having((e) => e.code, 'code', 'session_invalid'),
      ),
    );
    await expectLater(
      RefuelingApi(
        Uri.parse('http://example.invalid'),
        client: transport,
      ).list('secret', 'clio'),
      throwsArgumentError,
    );
  });
}
