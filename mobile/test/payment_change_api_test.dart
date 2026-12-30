import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/expenses/expense_api.dart';
import 'package:auto_compass/expenses/expense_controller.dart';
import 'package:auto_compass/history/history_api.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/refueling/refueling_api.dart';
import 'package:auto_compass/refueling/refueling_controller.dart';
import 'package:auto_compass/transactions/payment_change_api.dart';
import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'garage_controller_test.dart' show signedInGarageAccount;
import 'payment_change_fakes.dart';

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
  int status = 200;
  PaymentJson? reply;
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
  final PaymentJson? reply;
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
    final response = reply!;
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
  final base = Uri.parse('https://example.test/ignored?old=1#private');
  late _Transport transport;
  late PaymentChangeApi api;
  final payment = samplePayment();
  setUp(() {
    transport = _Transport();
    api = PaymentChangeApi(base, client: transport);
  });

  for (final fuel in [false, true]) {
    test(
      'new payment replaces a vanished duplicate only after fresh approval, fuel=$fuel',
      () async {
        final account = await signedInGarageAccount();
        addTearDown(account.dispose);
        final expense = ExpenseController(
          account,
          ExpenseApi(base, client: transport),
          'clio',
        );
        final fill = RefuelingController(
          account,
          RefuelingApi(base, client: transport),
          'clio',
        );
        addTearDown(expense.dispose);
        addTearDown(fill.dispose);
        final values = samplePayment(fuel: fuel).input;
        final previous = {
          'id': 'old',
          'vehicleId': 'clio',
          'input': values,
          'version': 1,
        };
        final preview = {if (fuel) 'calculatedCents': '125000'};
        void reply(int status, PaymentJson json) => transport.replies.add(
          _Request()
            ..status = status
            ..reply = json,
        );
        PaymentJson body(int i) =>
            jsonDecode(utf8.decode(transport.calls[i].bytes));
        reply(200, {
          'today': '2026-12-30',
          'purchasedOn': '2026-11-15',
          'currentOdometer': 48000,
          'items': [],
        });
        reply(200, {
          'preview': {
            ...preview,
            'previous': previous,
            'confirmationToken': 'old-token',
          },
        });
        if (fuel) {
          await fill.load();
          fill.begin();
          await fill.check(values);
        } else {
          await expense.load();
          expense.begin();
          await expense.check(values);
        }
        final confirm = fuel ? fill.confirm : expense.confirm;
        reply(409, {'code': 'duplicate_changed', 'preview': {}});
        await confirm();
        expect(fuel ? fill.uncertain : expense.uncertain, isTrue);
        reply(409, {
          'code': 'duplicate_changed',
          'preview': {...preview, 'previous': null, 'confirmationToken': null},
        });
        await confirm();
        expect(body(3), body(2));
        expect(body(3)['separateFrom'], 'old');
        expect(body(3)['confirmationToken'], 'old-token');
        expect(fuel ? fill.uncertain : expense.uncertain, isFalse);
        expect(fuel ? fill.preview : expense.preview, isNotNull);
        expect(
          fuel ? fill.preview!.previous : expense.preview!.previous,
          isNull,
        );
        expect(fuel ? fill.success : expense.success, isNull);
        expect(transport.calls, hasLength(4));
        reply(201, {
          'saved': {
            'id': 'new',
            'vehicleId': 'clio',
            'input': body(2)['input'],
            'version': 1,
          },
        });
        await confirm();
        expect(body(4), {'input': body(2)['input'], 'separateFrom': null});
        expect(
          fuel ? fill.list!.rows.single.id : expense.list!.rows.single.id,
          'new',
        );
      },
    );
  }

  test('version required on details for all three entry points', () async {
    for (final fuel in [false, true]) {
      final data = samplePayment(fuel: fuel);
      final json = {
        'id': data.id,
        'vehicleId': data.vehicle,
        'input': data.input,
        'version': 7,
      };
      transport.request.reply = json;
      final history = HistoryApi(base, client: transport);
      final row = PaymentRow(
        data.id,
        '2026-12-10',
        fuel ? 'fuel' : 'maintenance',
        240000,
      );
      final current = await history.detail('token', 'clio', row);
      expect(current.version, 7);
      expect(current.input, data.input);
      expect(current.fuel, fuel);
      json.remove('version');
      await expectLater(
        history.detail('token', 'clio', row),
        throwsFormatException,
      );
      json['version'] = 0;
      await expectLater(
        fuel
            ? RefuelingApi(
                base,
                client: transport,
              ).detail('token', 'clio', data.id)
            : ExpenseApi(
                base,
                client: transport,
              ).detail('token', 'clio', data.id),
        throwsFormatException,
      );
    }
  });

  test(
    'HTTPS only, exact cents and version, no redirects or query carryover',
    () async {
      for (final address in [
        'http://example.test',
        'https://user@example.test',
      ]) {
        expect(
          () => PaymentChangeApi(Uri.parse(address), client: transport),
          throwsArgumentError,
        );
      }
      final body = {
        'requestId': 'request',
        'edit': {
          'version': 1,
          'expense': {...payment.input, 'amountCents': 999999999999999999},
        },
      };
      transport.request.reply = {'applied': true, 'replayed': true};
      expect(
        (await api.send('access', payment, ChangeAction.edit, body)).applied,
        isTrue,
      );
      final req = transport.request;
      expect(
        req.uri.path,
        '/api/v1/transactions/vehicles/clio/payments/payment/edit',
      );
      expect(req.uri.query, isEmpty);
      expect(req.uri.fragment, isEmpty);
      expect(req.followRedirects, isFalse);
      expect(req.headers.auth, 'Bearer access');
      expect(req.method, 'POST');
      expect(jsonDecode(utf8.decode(req.bytes)), body);
    },
  );

  test(
    'price difference and duplicate review match the submitted fuel',
    () async {
      final fuel = samplePayment(fuel: true, amount: 125050);
      final other = samplePayment(fuel: true, id: 'other', amount: 125050);
      final preview = {
        'calculatedCents': '125000',
        'previous': {'id': other.id, 'version': 3, 'refueling': other.input},
        'confirmationToken': 'bound',
      };
      transport.request.reply = {
        'applied': false,
        'replayed': false,
        'preview': preview,
      };
      final body = {'version': 1, 'refueling': fuel.input};
      final review = (await api.send(
        'access',
        fuel,
        ChangeAction.preview,
        body,
      )).preview!;
      expect(review.calculatedCents, BigInt.from(125000));
      expect(review.previous!.version, 3);
      expect(review.confirmationToken, 'bound');
      transport.request
        ..status = 409
        ..reply = {'code': 'duplicate_changed', 'preview': preview};
      expect(
        (await api.send('access', fuel, ChangeAction.edit, {
          'edit': body,
        })).preview!.previous!.id,
        'other',
      );
      preview['calculatedCents'] = '125050';
      await expectLater(
        api.send('access', fuel, ChangeAction.edit, {'edit': body}),
        throwsFormatException,
      );
    },
  );

  test('only a newer snapshot of the same payment can be compared', () async {
    final current = <String, dynamic>{
      'id': payment.id,
      'version': 2,
      'expense': samplePayment(amount: 210000).input,
    };
    transport.request
      ..status = 409
      ..reply = {'code': 'version_conflict', 'current': current};
    Future<ChangeResult> send() => api.send(
      'access',
      payment,
      ChangeAction.delete,
      {'version': 1, 'requestId': 'id', 'confirmDelete': true},
    );
    expect((await send()).current!.input['amountCents'], 210000);
    for (final invalid in [
      {'version': 1},
      {'id': 'foreign'},
      {'expense': samplePayment(id: 'another').input},
      {'refueling': samplePayment(fuel: true).input},
    ]) {
      transport.request.reply!['current'] = {...current, ...invalid};
      await expectLater(send(), throwsFormatException);
    }
  });

  test('denial, deletion and unknown write outcomes are distinct', () async {
    for (final (status, code) in [
      (401, 'session_invalid'),
      (403, 'not_found'),
      (404, 'not_found'),
      (410, 'deleted'),
      (429, 'rate_limit'),
      (503, 'network'),
      (307, 'network'),
    ]) {
      transport.request
        ..status = status
        ..reply = {'code': 'deleted'};
      await expectLater(
        api.send('token', payment, ChangeAction.delete, {}),
        throwsA(isA<AccountFailure>().having((e) => e.code, 'code', code)),
      );
    }
    transport.request
      ..status = 200
      ..reply = {'applied': false, 'replayed': false};
    await expectLater(
      api.send('token', payment, ChangeAction.delete, {}),
      throwsFormatException,
    );
  });
}
