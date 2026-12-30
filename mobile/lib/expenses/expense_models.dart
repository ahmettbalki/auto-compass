export '../refueling/refueling_models.dart'
    show newDraftId, scaled, decimalText, money, displayDay, isoDay;

typedef ExpenseJson = Map<String, dynamic>;
const categories = {
  'maintenance': 'Bakım',
  'repair': 'Onarım',
  'tires': 'Lastik',
  'insurance': 'Sigorta',
  'tax': 'Vergi',
  'inspection': 'Muayene',
  'parking': 'Otopark',
  'toll': 'Geçiş',
};

class ExpenseEntry {
  ExpenseEntry(this.id, this.vehicle, this.input, {this.version});
  final int? version;
  final String id, vehicle;
  final ExpenseJson input;
  factory ExpenseEntry.fromJson(ExpenseJson data) {
    final input = data['input'] as ExpenseJson;
    if (!categories.containsKey(input['category']) ||
        input['amountCents'] is! int ||
        input['date'] is! String ||
        input['draftId'] is! String) {
      throw const FormatException();
    }
    return ExpenseEntry(
      data['id'],
      data['vehicleId'],
      Map.unmodifiable(input),
      version: data['version'] as int?,
    );
  }
}

class ExpenseList {
  ExpenseList(this.today, this.purchase, this.current, this.rows);
  final String today, purchase;
  final int current;
  final List<ExpenseEntry> rows;
  factory ExpenseList.fromJson(ExpenseJson data) => ExpenseList(
    data['today'],
    data['purchasedOn'],
    data['currentOdometer'],
    (data['items'] as List).map((e) => ExpenseEntry.fromJson(e)).toList(),
  );
}

class ExpenseResult {
  ExpenseResult({
    this.saved,
    this.previous,
    this.confirmationToken,
    this.matchRemoved = false,
  });
  final bool matchRemoved;
  final String? confirmationToken;
  final ExpenseEntry? saved, previous;
  factory ExpenseResult.fromJson(ExpenseJson data) {
    final preview = data['preview'] as ExpenseJson?;
    if (preview == null && data['saved'] == null) throw const FormatException();
    final previous = preview?['previous'];
    return ExpenseResult(
      matchRemoved:
          data['code'] == 'duplicate_changed' &&
          preview != null &&
          preview.containsKey('previous') &&
          previous == null &&
          preview['confirmationToken'] == null,
      confirmationToken: preview?['confirmationToken'] as String?,
      saved: data['saved'] == null
          ? null
          : ExpenseEntry.fromJson(data['saved']),
      previous: previous == null ? null : ExpenseEntry.fromJson(previous),
    );
  }
}
