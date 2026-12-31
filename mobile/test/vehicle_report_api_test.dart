import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:auto_compass/reports/vehicle_report_api.dart';
import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vehicle_report_fakes.dart';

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
    final response = reply ?? {'code': 'not_found'};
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
  test('HTTPS report scopes selection and rejects denied access', () async {
    final http = _Transport();
    final api = VehicleReportApi(
      Uri.parse('https://example.test'),
      client: http,
    );
    const f = HistoryFilter(period: 'lifetime');
    http.request
      ..status = 200
      ..reply = reportJson(f);
    final data = await api.list('token', 'clio', f);
    expect(data.total, BigInt.from(85565000));
    expect(http.request.followRedirects, isFalse);
    expect(http.request.headers.auth, 'Bearer token');
    expect(http.request.uri.path, '/api/v1/transactions/vehicles/clio/report');
    expect(http.request.uri.queryParameters, f.query);
    for (final status in [401, 403, 404]) {
      http.request.status = status;
      await expectLater(
        api.list('token', 'clio', f),
        throwsA(
          isA<AccountFailure>().having(
            (e) => e.code,
            'code',
            status == 401 ? 'session_invalid' : 'not_found',
          ),
        ),
      );
    }
  });
  test(
    'reject stale selections, mismatched totals and rounded consumption',
    () async {
      final http = _Transport();
      final api = VehicleReportApi(
        Uri.parse('https://example.test'),
        client: http,
      );
      const f = HistoryFilter();
      for (final override in [
        {'vehicleId': 'other'},
        {
          'selection': {'category': 'all', 'period': 'lifetime'},
        },
        {'runningCents': '565001'},
        {'purchaseCents': '1'},
        {
          'consumption': {
            'milliliters': '35000',
            'kilometers': '500',
            'tenths': '71',
            'excluded': [],
          },
        },
      ]) {
        http.request
          ..status = 200
          ..reply = {...reportJson(f), ...override};
        await expectLater(api.list('token', 'clio', f), throwsFormatException);
      }
    },
  );
}
