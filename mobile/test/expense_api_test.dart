import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/expenses/expense_api.dart';
import 'package:auto_compass/expenses/expense_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'expense_fakes.dart';
import 'expense_flow_test.dart' show fillExpense, fuelTap, showExpense;

import 'package:material_ui/material_ui.dart' show SizedBox;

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
  testWidgets('409 requires a new decision for the latest match', (t) async {
    ExpenseJson match(String id, String business, String description) => {
      'id': id,
      'vehicleId': 'clio',
      'input': {
        ...sampleExpense(),
        'draftId': 'draft-$id',
        'business': business,
        'description': description,
      },
    };
    final first = match('old', 'İlk Servis', 'Yağ değişimi');
    final latest = match('new', 'Son Servis', 'Filtre değişimi');
    final transport = _Transport();
    transport.replies.addAll([
      _Request()
        ..status = 200
        ..reply = {
          'today': '2026-12-23',
          'purchasedOn': '2026-12-01',
          'currentOdometer': 48000,
          'items': [first],
        },
      _Request()
        ..status = 200
        ..reply = {
          'preview': {'previous': first, 'confirmationToken': 'first-token'},
        },
      _Request()
        ..status = 409
        ..reply = {
          'code': 'duplicate_changed',
          'preview': {'previous': latest, 'confirmationToken': 'latest-token'},
        },
      _Request(),
    ]);
    final api = ExpenseApi(
      Uri.parse('https://example.invalid'),
      client: transport,
    );
    final account = await showExpense(t, api);
    await fuelTap(t, 'Gider ekle');
    await fillExpense(t);
    await fuelTap(t, 'Kontrol et');
    expect(find.text('İşletme • İlk Servis'), findsOneWidget);
    await fuelTap(t, 'Ayrı ödeme olarak kaydet');
    expect(find.text('İşletme • İlk Servis'), findsNothing);
    expect(find.text('İşletme • Son Servis'), findsOneWidget);
    expect(find.text('Açıklama • Filtre değişimi'), findsOneWidget);
    expect(find.text('Aynı kaydı yeniden dene'), findsNothing);
    expect(find.text('Gider kaydedildi.'), findsNothing);
    expect(transport.calls, hasLength(3));
    ExpenseJson body(int i) =>
        jsonDecode(utf8.decode(transport.calls[i].bytes));
    expect(body(2)['separateFrom'], 'old');
    expect(body(2)['confirmationToken'], 'first-token');
    await fuelTap(t, 'Ayrı ödeme olarak kaydet');
    expect(transport.calls, hasLength(4));
    expect(body(3), {
      'input': body(2)['input'],
      'separateFrom': 'new',
      'confirmationToken': 'latest-token',
    });
    expect(find.text('Gider kaydedildi.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });

  test('HTTPS confirmation preserves exact payment, draft and previous id without redirect', () async {
    final transport = _Transport();
    final http = transport.request;
    final api = ExpenseApi(
      Uri.parse('https://example.invalid'),
      client: transport,
    );
    final input = sampleExpense()..['draftId'] = 'draft';
    final preview = ExpenseResult.fromJson({
      'preview': {'confirmationToken': 'bound'},
    });
    final result = await api.save(
      'secret',
      'clio',
      input,
      'previous',
      preview.confirmationToken,
    );
    expect(http.uri.path, '/api/v1/transactions/vehicles/clio/expenses');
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
      ExpenseApi(
        Uri.parse('http://example.invalid'),
        client: transport,
      ).list('secret', 'clio'),
      throwsArgumentError,
    );
  });
}
