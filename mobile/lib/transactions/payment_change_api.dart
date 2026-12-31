import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../account/account_api.dart';
import '../refueling/refueling_models.dart' show calculated;
import 'payment_change_models.dart';

class PaymentChangeApi {
  PaymentChangeApi(this.base, {HttpClient? client})
    : _client = client ?? HttpClient() {
    if (base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty) {
      throw ArgumentError('HTTPS adresi gerekli.');
    }
  }

  final Uri base;
  final HttpClient _client;

  Future<ChangeResult> send(
    String token,
    PaymentSnapshot target,
    ChangeAction action,
    PaymentJson body,
  ) async {
    final uri = base.replace(
      pathSegments: [
        'api',
        'v1',
        'transactions',
        'vehicles',
        target.vehicle,
        'payments',
        target.id,
        action.name,
      ],
      query: '',
      fragment: '',
    );
    const timeout = Duration(seconds: 15);
    final request = await _client.openUrl('POST', uri).timeout(timeout);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close().timeout(timeout);
    final status = response.statusCode;
    if (!const {200, 400, 409, 410}.contains(status)) {
      unawaited(
        response.drain<void>().timeout(timeout).catchError((Object _) {}),
      );
      throw AccountFailure(switch (status) {
        401 => 'session_invalid',
        403 || 404 => 'not_found',
        429 => 'rate_limit',
        _ => 'network',
      });
    }
    final text = await response.transform(utf8.decoder).join().timeout(timeout);
    final data = jsonDecode(text) as PaymentJson;
    final code = data['code'];
    if (status == 410 && code == 'deleted') {
      throw const AccountFailure('deleted');
    }
    if (status == 400 && code is String && code.startsWith('invalid_')) {
      throw AccountFailure(code);
    }
    if (status == 409) {
      if (code == 'request_conflict') {
        throw const AccountFailure('request_conflict');
      }
      if (code == 'version_conflict') {
        return ChangeResult.conflict(
          target.related(data['current'], samePayment: true),
        );
      }
      if (code != 'duplicate_changed' || action != ChangeAction.edit) {
        throw const FormatException();
      }
    } else if (status != 200 ||
        code != null ||
        data['error'] != null ||
        data['current'] != null) {
      throw const FormatException();
    } else if (action != ChangeAction.preview) {
      if (data['applied'] != true ||
          data['preview'] != null ||
          data['replayed'] is! bool) {
        throw const FormatException();
      }
      return const ChangeResult.applied();
    } else if (data['applied'] != false || data['replayed'] != false) {
      throw const FormatException();
    }
    final preview = data['preview'] as PaymentJson;
    final previous = preview['previous'];
    final confirmation = preview['confirmationToken'] as String?;
    final cents = preview['calculatedCents'] as String?;
    final PaymentJson edit = action == ChangeAction.preview
        ? body
        : body['edit'];
    final expected = target.fuel ? calculated(edit['refueling']) : null;
    if (cents != expected?.toString() ||
        (previous == null) != (confirmation == null) ||
        (confirmation != null &&
            (confirmation.isEmpty || confirmation.length > 2048))) {
      throw const FormatException();
    }
    return ChangeResult.preview(
      ChangePreview(
        previous: previous == null
            ? null
            : target.related(previous, samePayment: false),
        confirmationToken: confirmation,
        calculatedCents: expected,
      ),
    );
  }
}
