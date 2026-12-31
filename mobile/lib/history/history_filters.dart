import 'package:material_ui/material_ui.dart';

import '../expenses/expense_models.dart';
import 'history_models.dart';

const periods = {
  'month': 'Ay',
  'range': 'Özel tarih aralığı',
  'lifetime': 'Alıştan bugüne',
};
const months = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];
String monthName(String value) =>
    '${months[int.parse(value.substring(5)) - 1]} ${value.substring(0, 4)}';

class HistoryFilters extends StatefulWidget {
  const HistoryFilters({
    super.key,
    required this.initial,
    this.showCategory = true,
    required this.today,
    required this.purchase,
    required this.onEdit,
    required this.onApply,
  });
  final HistoryFilter initial;
  final bool showCategory;
  final String today, purchase;
  final VoidCallback onEdit;
  final ValueChanged<HistoryFilter> onApply;
  @override
  State<HistoryFilters> createState() => _HistoryFiltersState();
}

class _HistoryFiltersState extends State<HistoryFilters> {
  final form = GlobalKey<FormState>();
  late String period = widget.initial.period,
      category = widget.initial.category,
      month = widget.initial.month ?? widget.today.substring(0, 7);
  late String from = displayDay(widget.initial.from ?? widget.purchase),
      to = displayDay(widget.initial.to ?? widget.today);
  Map<String, String> get options {
    final start = DateTime.parse(widget.purchase),
        end = DateTime.parse(widget.today);
    final choices = <String, String>{};
    for (
      var i = end.year * 12 + end.month - 1;
      i >= start.year * 12 + start.month - 1;
      i--
    ) {
      final key =
          '${(i ~/ 12).toString().padLeft(4, '0')}-${(i % 12 + 1).toString().padLeft(2, '0')}';
      choices[key] = monthName(key);
    }
    return choices;
  }

  Widget pick(
    String label,
    String value,
    Map<String, String> items,
    ValueChanged<String> change,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final entry in items.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (v) {
        if (v != null && v != value) {
          setState(() => change(v));
          widget.onEdit();
        }
      },
    ),
  );
  Widget date(bool first) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      initialValue: first ? from : to,
      decoration: InputDecoration(
        labelText: first ? 'Başlangıç (GG.AA.YYYY)' : 'Bitiş (GG.AA.YYYY)',
        border: const OutlineInputBorder(),
        errorMaxLines: 4,
      ),
      onChanged: (v) {
        if (first) {
          from = v;
        } else {
          to = v;
        }
        widget.onEdit();
      },
      validator: (v) {
        final d = isoDay(v ?? '');
        if (d == null ||
            d.compareTo(widget.purchase) < 0 ||
            d.compareTo(widget.today) > 0) {
          return '${displayDay(widget.purchase)} ile ${displayDay(widget.today)} arasında geçerli bir tarih girin.';
        }
        final start = isoDay(from);
        if (!first && start != null && d.compareTo(start) < 0) {
          return 'Bitiş başlangıçtan önce olamaz.';
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pick('Dönem', period, periods, (v) => period = v),
        if (period == 'month')
          pick('Ay seçimi', month, options, (v) => month = v),
        if (period == 'range') ...[date(true), date(false)],
        if (widget.showCategory)
          pick('Kategori', category, historyCategories, (v) => category = v),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            FocusScope.of(context).unfocus();
            widget.onApply(
              HistoryFilter(
                period: period,
                category: category,
                month: period == 'month' ? month : null,
                from: period == 'range' ? isoDay(from) : null,
                to: period == 'range' ? isoDay(to) : null,
              ),
            );
          },
          child: const Text('Filtreleri uygula'),
        ),
      ],
    ),
  );
}
