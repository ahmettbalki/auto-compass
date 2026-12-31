import 'package:material_ui/material_ui.dart';

import '../transactions/payment_change_models.dart';
import 'refueling_controller.dart';
import 'refueling_models.dart';

class RefuelingForm extends StatefulWidget {
  RefuelingForm(RefuelingController c, {super.key})
    : controller = PaymentFormData(
        input: c.input,
        purchase: c.list!.purchase,
        busy: c.busy,
        error: c.error,
        dateError: c.dateError,
        check: c.check,
        edit: c.edit,
        cancel: c.cancel,
      );
  const RefuelingForm.change(this.controller, {super.key});
  final PaymentFormData controller;
  @override
  State<RefuelingForm> createState() => _RefuelingFormState();
}

class _RefuelingFormState extends State<RefuelingForm> {
  final form = GlobalKey<FormState>();
  final values = <String, String>{};
  late String tank = widget.controller.input?['tank'] ?? 'unknown';
  late bool missingBefore = widget.controller.input?['missingBefore'] == true;
  static const numbers = {
    'milliliters': 3,
    'amountCents': 2,
    'unitPriceTenThousandths': 4,
  };
  String initial(String key) {
    final v = widget.controller.input?[key];
    if (v == null) return '';
    if (key == 'date') return displayDay(v);
    if (numbers.containsKey(key)) return decimalText(v, numbers[key]!);
    return v.toString();
  }

  int? number(String key, String s) => scaled(
    s,
    numbers[key]!,
    key == 'amountCents' ? 999999999999999999 : 999999999999,
  );
  String? validate(String key, String s) {
    if (key == 'date') {
      final d = isoDay(s);
      final purchase = widget.controller.purchase;
      // The server checks today's upper bound when the form crosses midnight.
      if (d == null || d.compareTo(purchase) < 0) {
        return '${displayDay(purchase)} veya sonrası için geçerli bir tarih girin.';
      }
    } else if (key == 'fuelType' || key == 'station') {
      final max = key == 'fuelType' ? 40 : 120;
      if (key == 'fuelType' && s.isEmpty) return 'Yakıt türü girin.';
      if (s.length > max || RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(s)) {
        return 'En fazla $max karakter girin. Kontrol karakterlerini kaldırın.';
      }
    } else if (key == 'odometer') {
      if (s.isNotEmpty &&
          (!RegExp(r'^\d+$').hasMatch(s) || int.tryParse(s) == null)) {
        return 'Kilometre için sıfır veya pozitif tam sayı girin.';
      }
    } else if ((key != 'unitPriceTenThousandths' || s.isNotEmpty) &&
        number(key, s) == null) {
      return 'Sıfırdan büyük, en fazla ${numbers[key]} ondalık basamaklı bir değer girin.';
    }
    return null;
  }

  Widget field(String key, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      key: ValueKey(key),
      initialValue: initial(key),
      enabled: !widget.controller.busy,
      keyboardType: numbers.containsKey(key)
          ? const TextInputType.numberWithOptions(decimal: true)
          : key == 'odometer'
          ? TextInputType.number
          : TextInputType.text,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        errorText: key == 'date' ? widget.controller.dateError : null,
        errorMaxLines: 8,
        border: const OutlineInputBorder(),
      ),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (v) => validate(key, v!.trim()),
      onSaved: (v) => values[key] = v!.trim(),
      onChanged: (_) {
        if (widget.controller.error != null ||
            (key == 'date' && widget.controller.dateError != null)) {
          widget.controller.edit();
        }
      },
    ),
  );
  Future<void> check() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    FocusScope.of(context).unfocus();
    await widget.controller.check({
      'date': isoDay(values['date']!),
      'fuelType': values['fuelType'],
      for (final key in numbers.keys) key: number(key, values[key]!),
      'station': values['station']!.isEmpty ? null : values['station'],
      'odometer': int.tryParse(values['odometer']!),
      'tank': tank,
      'missingBefore': missingBefore,
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field('date', 'Tarih (GG.AA.YYYY)'),
          field('fuelType', 'Yakıt türü'),
          field('milliliters', 'Litre'),
          field('amountCents', 'Ödenen tutar (TL)'),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('İsteğe bağlı bilgiler'),
          ),
          field('station', 'İstasyon'),
          field('odometer', 'Kilometre'),
          field('unitPriceTenThousandths', 'Birim fiyat (TL/L)'),
          DropdownButtonFormField<String>(
            initialValue: tank,
            decoration: const InputDecoration(labelText: 'Depo durumu'),
            items: const [
              DropdownMenuItem(value: 'unknown', child: Text('Bilinmiyor')),
              DropdownMenuItem(value: 'full', child: Text('Tam')),
              DropdownMenuItem(value: 'partial', child: Text('Kısmi')),
            ],
            onChanged: c.busy ? null : (v) => tank = v!,
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Önceki kayıttan beri kaydetmediğim dolum var'),
            value: missingBefore,
            onChanged: c.busy
                ? null
                : (v) => setState(() => missingBefore = v!),
          ),
          FilledButton(
            onPressed: c.busy ? null : check,
            child: Text(c.busy ? 'Kontrol ediliyor…' : 'Kontrol et'),
          ),
          TextButton(
            onPressed: c.busy ? null : c.cancel,
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
  }
}

class FuelSummary extends StatelessWidget {
  const FuelSummary(this.input, {super.key});
  final FuelJson input;
  @override
  Widget build(BuildContext context) {
    final tank = switch (input['tank']) {
      'full' => 'Tam',
      'partial' => 'Kısmi',
      _ => 'Bilinmiyor',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tarih • ${displayDay(input['date'])}'),
        Text('Yakıt • ${input['fuelType']}'),
        Text('Litre • ${decimalText(input['milliliters'], 3)} L'),
        Text('Ödenen • ${money(input['amountCents'])}'),
        Text('İstasyon • ${input['station'] ?? 'Girilmedi'}'),
        Text('Kilometre • ${input['odometer'] ?? 'Girilmedi'}'),
        if (input['unitPriceTenThousandths'] case final price?)
          Text('Birim fiyat • ${decimalText(price, 4)} TL/L'),
        Text('Depo • $tank'),
        Text(
          input['missingBefore'] == true
              ? 'Eksik dolum bildirildi'
              : 'Eksik dolum bildirilmedi',
        ),
      ],
    );
  }
}
