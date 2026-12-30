import 'package:material_ui/material_ui.dart';

import '../transactions/payment_change_models.dart';
import 'expense_controller.dart';
import 'expense_models.dart';

class ExpenseForm extends StatefulWidget {
  ExpenseForm(ExpenseController c, this.onFuel, {super.key})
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
  const ExpenseForm.change(this.controller, {super.key}) : onFuel = null;
  final VoidCallback? onFuel;
  final PaymentFormData controller;
  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final form = GlobalKey<FormState>();
  final values = <String, String>{};
  late String? category = widget.controller.input?['category'];
  static const numbers = {'amountCents': 2};
  String initial(String key) {
    final v = widget.controller.input?[key];
    if (v == null) return '';
    if (key == 'date') return displayDay(v);
    if (numbers.containsKey(key)) return decimalText(v, numbers[key]!);
    return v.toString();
  }

  int? number(String s) => scaled(s, 2, 999999999999999999);
  String? validate(String key, String s) {
    if (key == 'date') {
      final d = isoDay(s);
      final purchase = widget.controller.purchase;
      // The server checks today's upper bound when the form crosses midnight.
      if (d == null || d.compareTo(purchase) < 0) {
        return '${displayDay(purchase)} veya sonrası için geçerli bir tarih girin.';
      }
    } else if (key == 'business' || key == 'description') {
      final max = key == 'business' ? 120 : 500;
      if (s.characters.length > max ||
          RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(s)) {
        return 'En fazla $max karakter girin. Kontrol karakterlerini kaldırın.';
      }
    } else if (key == 'odometer') {
      if (s.isNotEmpty &&
          (!RegExp(r'^\d+$').hasMatch(s) || int.tryParse(s) == null)) {
        return 'Kilometre için sıfır veya pozitif tam sayı girin.';
      }
    } else if (number(s) == null) {
      return 'Sıfırdan büyük, en fazla ${numbers[key]} ondalık basamaklı bir tutar girin. '
          'En yüksek tutar 9.999.999.999.999.999,99 TL.';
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
      maxLines: key == 'description' ? null : 1,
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
      'category': category,
      'amountCents': number(values['amountCents']!),
      for (final key in ['business', 'description'])
        key: values[key]!.isEmpty ? null : values[key],
      'odometer': int.tryParse(values['odometer']!),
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
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final e in categories.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
                if (widget.onFuel != null)
                  const DropdownMenuItem(value: 'fuel', child: Text('Yakıt')),
              ],
              validator: (v) =>
                  categories.containsKey(v) ? null : 'Kategori seçin.',
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              onChanged: c.busy
                  ? null
                  : (v) {
                      if (v == 'fuel') {
                        widget.onFuel!();
                        return;
                      }
                      category = v;
                    },
            ),
          ),
          field('date', 'Ödeme tarihi (GG.AA.YYYY)'),
          field('amountCents', 'Ödenen tutar (TL)'),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('İsteğe bağlı bilgiler'),
          ),
          field('odometer', 'Kilometre'),
          field('business', 'İşletme adı'),
          field('description', 'Açıklama'),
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

class ExpenseSummary extends StatelessWidget {
  const ExpenseSummary(this.input, {super.key});
  final ExpenseJson input;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tarih • ${displayDay(input['date'])}'),
        Text('Kategori • ${categories[input['category']]}'),
        Text('Ödenen • ${money(input['amountCents'])}'),
        Text('İşletme • ${input['business'] ?? 'Girilmedi'}'),
        Text('Kilometre • ${input['odometer'] ?? 'Girilmedi'}'),
        Text('Açıklama • ${input['description'] ?? 'Girilmedi'}'),
      ],
    );
  }
}
