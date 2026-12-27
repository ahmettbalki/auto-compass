import 'dart:math';

import 'package:material_ui/material_ui.dart';

class VehicleForm extends StatefulWidget {
  const VehicleForm({super.key, required this.saving, required this.onSave});
  final bool saving;
  final Future<bool> Function(Map<String, Object?>) onSave;

  @override
  State<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<VehicleForm> {
  final _form = GlobalKey<FormState>();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _fuel = TextEditingController();
  final _plate = TextEditingController();
  final _engine = TextEditingController();
  final _transmission = TextEditingController();
  final _date = TextEditingController();
  final _price = TextEditingController();
  final _odometer = TextEditingController();
  late final String requestId = _newId();
  bool purchaseStep = false;

  static String _newId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  String? _required(String? value, String label, int max) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return '$label girin.';
    if (text.length > max) return '$label en fazla $max karakter olmalı.';
    return null;
  }

  String? _optional(String? value, String label, int max) =>
      (value ?? '').trim().length > max
      ? '$label en fazla $max karakter olmalı.'
      : null;

  int? _cents(String text) {
    final value = text.trim();
    if (!RegExp(r'^\d+(?:[,.]\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.replaceAll(',', '.').split('.');
    final whole = int.tryParse(parts[0]);
    final fraction = parts.length == 1
        ? 0
        : int.parse(parts[1].padRight(2, '0'));
    if (whole == null || whole > 9999999999999999) return null;
    final cents = whole * 100 + fraction;
    return cents > 0 && cents <= 999999999999999999 ? cents : null;
  }

  Widget _field(
    String label,
    TextEditingController controller,
    String? Function(String?) validate, {
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      enabled: !widget.saving,
      keyboardType: keyboard,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        errorMaxLines: 6,
        border: const OutlineInputBorder(),
      ),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: validate,
    ),
  );

  Future<void> _nextOrSave() async {
    if (widget.saving || !_form.currentState!.validate()) return;
    if (!purchaseStep) {
      setState(() => purchaseStep = true);
      return;
    }
    final data = <String, Object?>{
      'requestId': requestId,
      'brand': _brand.text.trim(),
      'model': _model.text.trim(),
      'modelYear': int.parse(_year.text.trim()),
      'fuelType': _fuel.text.trim(),
      'plate': _plate.text.trim(),
      'engine': _engine.text.trim(),
      'transmission': _transmission.text.trim(),
      'purchasedOn': _date.text.trim(),
      'priceCents': _cents(_price.text)!,
      'odometer': int.parse(_odometer.text.trim()),
    };
    await widget.onSave(data);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            purchaseStep ? 'Alış bilgileri' : 'Araç bilgileri',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 16),
        if (!purchaseStep) ...[
          _field('Marka', _brand, (v) => _required(v, 'Marka', 100)),
          _field('Model', _model, (v) => _required(v, 'Model', 100)),
          _field('Model yılı', _year, (v) {
            final year = int.tryParse((v ?? '').trim());
            if (year == null || year < 1886 || year > DateTime.now().year + 1) {
              return '1886 ile gelecek yıl arasında model yılı girin.';
            }
            return null;
          }, keyboard: TextInputType.number),
          _field('Yakıt türü', _fuel, (v) => _required(v, 'Yakıt türü', 40)),
          _field(
            'Plaka (isteğe bağlı)',
            _plate,
            (v) => _optional(v, 'Plaka', 20),
          ),
          _field(
            'Motor (isteğe bağlı)',
            _engine,
            (v) => _optional(v, 'Motor', 100),
          ),
          _field(
            'Vites (isteğe bağlı)',
            _transmission,
            (v) => _optional(v, 'Vites', 50),
          ),
        ] else ...[
          _field('Alış tarihi (YYYY-AA-GG)', _date, (v) {
            final value = (v ?? '').trim();
            final date = DateTime.tryParse(value);
            if (date == null ||
                !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
                date.year < 1 ||
                date.toIso8601String().substring(0, 10) != value ||
                date.isAfter(DateTime.now())) {
              return 'Bugün veya öncesine ait geçerli bir alış tarihi girin.';
            }
            return null;
          }, keyboard: TextInputType.datetime),
          _field(
            'Alış bedeli (TL)',
            _price,
            (v) => _cents(v ?? '') == null
                ? 'Sıfırdan büyük bir TL tutarı girin (en fazla iki kuruş basamağı).'
                : null,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
          _field('Alış kilometresi', _odometer, (v) {
            final km = int.tryParse((v ?? '').trim());
            return km == null || km < 0
                ? 'Sıfır veya daha büyük tam kilometre girin.'
                : null;
          }, keyboard: TextInputType.number),
        ],
        if (purchaseStep)
          TextButton(
            onPressed: widget.saving
                ? null
                : () => setState(() => purchaseStep = false),
            child: const Text('Araç bilgilerine dön'),
          ),
        FilledButton(
          onPressed: widget.saving ? null : _nextOrSave,
          child: Text(
            widget.saving
                ? 'Kaydediliyor…'
                : purchaseStep
                ? 'Aracı kaydet'
                : 'Alış bilgilerine geç',
          ),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    for (final controller in [
      _brand,
      _model,
      _year,
      _fuel,
      _plate,
      _engine,
      _transmission,
      _date,
      _price,
      _odometer,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }
}
