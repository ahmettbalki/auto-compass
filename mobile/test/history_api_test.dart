import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:auto_compass/history/history_api.dart';
import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'history_fakes.dart';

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
  final replies = <_Request>[];
  final calls = <_Request>[];
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final next = replies.isEmpty ? request : replies.removeAt(0);
    calls.add(next);
    next.method = method;
    next.uri = url;
    return next;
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
  ExpenseJson? reply;
  @override
  bool followRedirects = true;
  @override
  final _Headers headers = _Headers();
  @override
  void add(List<int> data) => bytes.addAll(data);
  @override
  Future<HttpClientResponse> close() async => _Response(status, bytes, reply);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.bytes, this.reply);
  final ExpenseJson? reply;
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
    final response =
        reply ??
        (statusCode == 201
            ? {
                'saved': {
                  'id': 'row',
                  'vehicleId': 'clio',
                  'input': jsonDecode(utf8.decode(bytes))['input'],
                },
              }
            : {'code': 'session_invalid'});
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
  test('authorized HTTPS filter and access denial', () async {
    final client = _Transport();
    final api = HistoryApi(Uri.parse('https://example.test'), client: client);
    const f = HistoryFilter(
      period: 'range',
      from: '2026-11-15',
      to: '2026-12-30',
      category: 'fuel',
    );
    client.request
      ..status = 200
      ..reply = historyJson(f, []);
    final result = await api.list('example', 'clio', f);
    expect(result.rows, isEmpty);
    expect(
      client.request.uri.path,
      '/api/v1/transactions/vehicles/clio/history',
    );
    expect(client.request.uri.queryParameters, f.query);
    expect(client.request.headers.auth, 'Bearer example');
    expect(client.request.followRedirects, isFalse);
    client.request.status = 404;
    await expectLater(
      api.list('example', 'clio', f),
      throwsA(isA<AccountFailure>().having((e) => e.code, 'code', 'not_found')),
    );
  });
  test('exact large totals and mismatched reports', () {
    const filter = HistoryFilter(period: 'lifetime');
    final rows = [
      for (var i = 0; i < 10; i++)
        PaymentRow('id$i', '2026-12-10', 'tax', 999999999999999999),
      const PaymentRow('last', '2026-12-10', 'tax', 1),
    ];
    final json = historyJson(filter, rows);
    HistoryResult read() => HistoryResult.parse(json, 'clio', filter);
    expect(money(read().running), '99.999.999.999.999.999,91 TL');
    expect(read().total, BigInt.parse('10000000000084999991'));
    json['vehicleId'] = 'egea';
    expect(read, throwsFormatException);
    json['vehicleId'] = 'clio';
    json['runningCents'] = '0';
    expect(read, throwsFormatException);
  });
}
