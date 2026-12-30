import 'dart:math';

typedef FuelJson = Map<String, dynamic>;

String newDraftId() {
  final random = Random.secure();
  final timestamp = DateTime.now().millisecondsSinceEpoch
      .toRadixString(16)
      .padLeft(12, '0');
  String digits(int n) =>
      List.generate(n, (_) => random.nextInt(16).toRadixString(16)).join();
  return '${timestamp.substring(0, 8)}-${timestamp.substring(8)}-7${digits(3)}-${(8 + random.nextInt(4)).toRadixString(16)}${digits(3)}-${digits(12)}';
}

int? scaled(String raw, int scale, int max) {
  var text = raw.trim();
  if (text.contains(',') &&
      RegExp(r'^\d{1,3}(?:\.\d{3})+,\d+$').hasMatch(text)) {
    text = text.replaceAll('.', '');
  }
  if (!RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(text)) return null;
  final parts = text.split(RegExp('[.,]'));
  final fraction = parts.length == 2 ? parts.last : '';
  if (fraction.length > scale) return null;
  final value = int.tryParse(parts.first + fraction.padRight(scale, '0'));
  return value != null && value > 0 && value <= max ? value : null;
}

String decimalText(Object value, int scale) {
  final s = value.toString().padLeft(scale + 1, '0');
  final split = s.length - scale;
  final whole = s
      .substring(0, split)
      .replaceAllMapped(RegExp(r'\d(?=(\d{3})+$)'), (m) => '${m[0]}.');
  return '$whole,${s.substring(split)}';
}

String money(Object cents) => '${decimalText(cents, 2)} TL';
String displayDay(String iso) => iso.split('-').reversed.join('.');

String? isoDay(String text) {
  final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(text.trim());
  if (m == null) return null;
  final iso = '${m[3]}-${m[2]}-${m[1]}';
  final date = DateTime.tryParse('${iso}T00:00:00Z');
  return date != null && date.toIso8601String().startsWith(iso) ? iso : null;
}

BigInt? calculated(FuelJson input) {
  final price = input['unitPriceTenThousandths'] as int?;
  if (price == null) return null;
  return (BigInt.from(input['milliliters'] as int) * BigInt.from(price) +
          BigInt.from(50000)) ~/
      BigInt.from(100000);
}

class FuelEntry {
  FuelEntry(this.id, this.vehicle, this.input, {this.version});
  final int? version;
  final String id, vehicle;
  final FuelJson input;
  factory FuelEntry.fromJson(FuelJson data) => FuelEntry(
    data['id'],
    data['vehicleId'],
    Map.unmodifiable(data['input']),
    version: data['version'] as int?,
  );
}

class FuelList {
  FuelList(this.today, this.purchase, this.current, this.rows);
  final String today, purchase;
  final int current;
  final List<FuelEntry> rows;
  factory FuelList.fromJson(FuelJson data) => FuelList(
    data['today'],
    data['purchasedOn'],
    data['currentOdometer'],
    (data['items'] as List).map((e) => FuelEntry.fromJson(e)).toList(),
  );
}

class FuelResult {
  FuelResult({
    this.saved,
    this.previous,
    this.cents,
    this.confirmationToken,
    this.matchRemoved = false,
  });
  final bool matchRemoved;
  final String? confirmationToken;
  final FuelEntry? saved, previous;
  final BigInt? cents;
  factory FuelResult.fromJson(FuelJson data) {
    final preview = data['preview'] as FuelJson?;
    final previous = preview?['previous'];
    final cents = preview?['calculatedCents'];
    return FuelResult(
      matchRemoved:
          data['code'] == 'duplicate_changed' &&
          preview != null &&
          preview.containsKey('previous') &&
          previous == null &&
          preview['confirmationToken'] == null,
      confirmationToken: preview?['confirmationToken'] as String?,
      saved: data['saved'] == null ? null : FuelEntry.fromJson(data['saved']),
      previous: previous == null ? null : FuelEntry.fromJson(previous),
      cents: cents == null ? null : BigInt.parse(cents),
    );
  }
}
