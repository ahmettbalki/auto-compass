import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/history/history_models.dart';
import 'package:auto_compass/reports/vehicle_report_api.dart';
import 'package:auto_compass/reports/vehicle_report_models.dart';

Map<String, dynamic> reportJson(
  HistoryFilter f, {
  String vehicle = 'clio',
  bool empty = false,
}) => {
  'vehicleId': vehicle,
  'purchasedOn': '2026-11-15',
  'today': '2026-12-30',
  'selection': {
    ...f.query,
    if (f.period == 'month') 'month': f.month ?? '2026-12',
  },
  'categories': <String, dynamic>{
    if (!empty) ...{'fuel': '325000', 'maintenance': '240000'},
  },
  'runningCents': empty ? '0' : '565000',
  'purchasedMilliliters': empty ? '0' : '65000',
  if (f.period == 'lifetime') ...{
    'purchaseCents': '85000000',
    'totalCents': empty ? '85000000' : '85565000',
  },
  'consumption': <String, dynamic>{
    'milliliters': empty ? '0' : '35000',
    'kilometers': empty ? '0' : '500',
    'tenths': empty ? null : '70',
    'excluded': <String>[],
  },
};

class ReportFake implements VehicleReportApi {
  @override
  Uri get base => Uri.parse('https://example.test');
  Completer<void>? delay;
  String? failure;
  bool empty = false;
  final calls = <HistoryFilter>[];
  void Function(Map<String, dynamic>)? transform;
  @override
  Future<VehicleReport> list(
    String token,
    String vehicle,
    HistoryFilter filter,
  ) async {
    calls.add(filter);
    final data = reportJson(filter, vehicle: vehicle, empty: empty);
    transform?.call(data);
    await delay?.future;
    if (failure != null) throw AccountFailure(failure!);
    return VehicleReport.parse(data, vehicle, filter);
  }
}
