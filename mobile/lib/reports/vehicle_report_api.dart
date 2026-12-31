import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../account/account_api.dart';
import '../history/history_models.dart';
import 'vehicle_report_models.dart';

class VehicleReportApi {
  VehicleReportApi(this.base, {HttpClient? client})
    : _client = client ?? HttpClient();
  final Uri base;
  final HttpClient _client;
  Future<VehicleReport> list(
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
        'report',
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
    return VehicleReport.parse(jsonDecode(payload), vehicle, filter);
  }
}
