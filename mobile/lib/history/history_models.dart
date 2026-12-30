import '../expenses/expense_models.dart';

const historyCategories = {'all': 'Tümü', 'fuel': 'Yakıt', ...categories};

class HistoryFilter {
  const HistoryFilter({
    this.period = 'month',
    this.category = 'all',
    this.month,
    this.from,
    this.to,
  });
  final String period, category;
  final String? month, from, to;
  Map<String, String> get query => {
    'period': period,
    'category': category,
    'month': ?month,
    'from': ?from,
    'to': ?to,
  };
  HistoryFilter withCategory(String value) => HistoryFilter(
    period: period,
    category: value,
    month: month,
    from: from,
    to: to,
  );
}

class PaymentRow {
  const PaymentRow(this.id, this.date, this.category, this.cents);
  final String id, date, category;
  final int cents;
}

class HistoryResult {
  const HistoryResult(
    this.vehicle,
    this.purchase,
    this.today,
    this.filter,
    this.hasPayments,
    this.rows,
    this.running,
    this.price,
    this.total,
  );
  final String vehicle, purchase, today;
  final HistoryFilter filter;
  final bool hasPayments;
  final List<PaymentRow> rows;
  final BigInt running;
  final BigInt? price, total;

  factory HistoryResult.parse(
    Map<String, dynamic> data,
    String vehicle,
    HistoryFilter requested,
  ) {
    String day(String value) {
      if (isoDay(displayDay(value)) != value) throw const FormatException();
      return value;
    }

    final purchase = day(data['purchasedOn']), today = day(data['today']);
    final selected = data['selection'] as Map<String, dynamic>;
    final month = requested.period == 'month'
        ? requested.month ?? today.substring(0, 7)
        : null;
    final filter = HistoryFilter(
      period: requested.period,
      month: month,
      category: requested.category,
      from: requested.from,
      to: requested.to,
    );
    if (data['vehicleId'] != vehicle ||
        purchase.compareTo(today) > 0 ||
        filter.query.entries.any((e) => selected[e.key] != e.value)) {
      throw const FormatException();
    }
    final ids = <String>{};
    final rows = <PaymentRow>[];
    var sum = BigInt.zero;
    for (final item in data['items'] as List) {
      final row = PaymentRow(
        item['id'],
        day(item['date']),
        item['category'],
        item['amountCents'],
      );
      if (row.id.isEmpty ||
          !ids.add(row.id) ||
          row.cents <= 0 ||
          row.category == 'all' ||
          !historyCategories.containsKey(row.category) ||
          (filter.category != 'all' && row.category != filter.category) ||
          (month != null && !row.date.startsWith('$month-')) ||
          row.date.compareTo(filter.from ?? purchase) < 0 ||
          row.date.compareTo(filter.to ?? today) > 0 ||
          (rows.isNotEmpty && rows.last.date.compareTo(row.date) < 0)) {
        throw const FormatException();
      }
      sum += BigInt.from(row.cents);
      rows.add(row);
    }
    final bool any = data['hasPayments'];
    if ((!any && rows.isNotEmpty) || data['runningCents'] != sum.toString()) {
      throw const FormatException();
    }
    final lifetime = filter.period == 'lifetime';
    final price = lifetime ? BigInt.parse(data['purchaseCents']) : null;
    final total = price == null ? null : price + sum;
    if ((price != null && price <= BigInt.zero) ||
        data['totalCents'] != total?.toString() ||
        (!lifetime && data['purchaseCents'] != null)) {
      throw const FormatException();
    }
    return HistoryResult(
      vehicle,
      purchase,
      today,
      filter,
      any,
      rows,
      sum,
      price,
      total,
    );
  }
}
