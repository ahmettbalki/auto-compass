import '../expenses/expense_models.dart';
import '../history/history_models.dart';

const exclusionLabels = {
  'missing': 'Eksik dolum bildirildi.',
  'tank': 'Depo durumu bilinmiyor.',
  'odometer': 'Tam depo kilometresi eksik.',
  'fuel': 'Yakıt türleri farklı.',
  'distance': 'Kilometre artmadı.',
};

class VehicleReport {
  VehicleReport._(
    this.vehicle,
    this.purchase,
    this.today,
    this.filter,
    this.categories,
    this.running,
    this.price,
    this.total,
    this.purchased,
    this.used,
    this.distance,
    this.tenths,
    this.excluded,
  );
  final String vehicle, purchase, today;
  final HistoryFilter filter;
  final Map<String, BigInt> categories;
  final BigInt running, purchased, used, distance;
  final BigInt? price, total, tenths;
  final List<String> excluded;

  factory VehicleReport.parse(
    Map<String, dynamic> data,
    String vehicle,
    HistoryFilter requested,
  ) {
    BigInt number(Object? value) {
      if (value is! String || !RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(value)) {
        throw const FormatException();
      }
      return BigInt.parse(value);
    }

    final String today = data['today'], purchase = data['purchasedOn'];
    if (data['vehicleId'] != vehicle ||
        isoDay(displayDay(today)) != today ||
        isoDay(displayDay(purchase)) != purchase ||
        purchase.compareTo(today) > 0 ||
        requested.category != 'all') {
      throw const FormatException();
    }
    final filter = requested.period == 'month' && requested.month == null
        ? HistoryFilter(month: today.substring(0, 7))
        : requested;
    final selected = data['selection'] as Map<String, dynamic>;
    for (final key in ['period', 'category', 'month', 'from', 'to']) {
      if (selected[key] != filter.query[key]) throw const FormatException();
    }
    final sums = <String, BigInt>{};
    for (final entry in (data['categories'] as Map<String, dynamic>).entries) {
      final cents = number(entry.value);
      if (!historyCategories.containsKey(entry.key) ||
          entry.key == 'all' ||
          cents == BigInt.zero) {
        throw const FormatException();
      }
      sums[entry.key] = cents;
    }
    final running = number(data['runningCents']);
    final purchased = number(data['purchasedMilliliters']);
    final lifetime = filter.period == 'lifetime';
    final price = lifetime ? number(data['purchaseCents']) : null;
    final total = lifetime ? number(data['totalCents']) : null;
    if (sums.values.fold(BigInt.zero, (a, b) => a + b) != running ||
        sums.containsKey('fuel') != (purchased > BigInt.zero) ||
        (lifetime
            ? total != running + price!
            : data['purchaseCents'] != null || data['totalCents'] != null)) {
      throw const FormatException();
    }
    final c = data['consumption'] as Map<String, dynamic>;
    final used = number(c['milliliters']), distance = number(c['kilometers']);
    final tenths = c['tenths'] == null ? null : number(c['tenths']);
    final reasons = List<String>.from(c['excluded'] as List);
    if (reasons.any((key) => !exclusionLabels.containsKey(key)) ||
        (distance == BigInt.zero
            ? used != BigInt.zero || tenths != null
            : purchased == BigInt.zero ||
                  used == BigInt.zero ||
                  tenths != (used + distance ~/ BigInt.two) ~/ distance)) {
      throw const FormatException();
    }
    return VehicleReport._(
      vehicle,
      purchase,
      today,
      filter,
      Map.unmodifiable(sums),
      running,
      price,
      total,
      purchased,
      used,
      distance,
      tenths,
      List.unmodifiable(reasons),
    );
  }
}
