import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../account/account_api.dart';
import '../expenses/expense_api.dart';
import '../refueling/refueling_api.dart';
import '../transactions/payment_change_models.dart';
import 'history_models.dart';

class HistoryApi {
  HistoryApi(this.base, {HttpClient? client})
    : _client = client ?? HttpClient();
  final Uri base;
  final HttpClient _client;
  Future<HistoryResult> list(
    String token,
    String vehicle,
    HistoryFilter filter,
  ) async {
    if (base.scheme != 'https') throw ArgumentError('HTTPS adresi gerekli.');
    final uri = base.replace(
      pathSegments: [
        'api',
        'v1',
        'transactions',
        'vehicles',
        vehicle,
        'history',
      ],
      queryParameters: filter.query,
      fragment: '',
    );
    const timeout = Duration(seconds: 15);
    final request = await _client.openUrl('GET', uri).timeout(timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(timeout);
    final status = response.statusCode;
    if (status != 200) {
      unawaited(
        response.drain<void>().timeout(timeout).catchError((Object _) {}),
      );
      throw AccountFailure(switch (status) {
        401 => 'session_invalid',
        403 || 404 => 'not_found',
        400 => 'invalid_filter',
        429 => 'rate_limit',
        _ => 'network',
      });
    }
    final payload = await response
        .transform(utf8.decoder)
        .join()
        .timeout(timeout);
    return HistoryResult.parse(jsonDecode(payload), vehicle, filter);
  }

  Future<PaymentSnapshot> detail(
    String token,
    String vehicle,
    PaymentRow row,
  ) async {
    if (row.category == 'fuel') {
      final entry = await RefuelingApi(
        base,
        client: _client,
      ).detail(token, vehicle, row.id);
      return PaymentSnapshot(
        entry.id,
        vehicle,
        entry.version!,
        true,
        entry.input,
      );
    } else {
      final entry = await ExpenseApi(
        base,
        client: _client,
      ).detail(token, vehicle, row.id);
      if (entry.input['category'] == row.category) {
        return PaymentSnapshot(
          entry.id,
          vehicle,
          entry.version!,
          false,
          entry.input,
        );
      }
    }
    throw const AccountFailure('payment_changed');
  }
}
