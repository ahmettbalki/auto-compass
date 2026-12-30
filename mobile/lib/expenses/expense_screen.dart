import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import 'expense_api.dart';
import 'expense_controller.dart';
import 'expense_form.dart';
import 'expense_models.dart';

class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({
    super.key,
    required this.account,
    required this.vehicle,
    required this.name,
    required this.onBack,
    required this.onFuel,
    this.api,
  });
  final AccountController account;
  final String vehicle, name;
  final VoidCallback onBack, onFuel;
  final ExpenseApi? api;

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  late final c = ExpenseController(
    widget.account,
    widget.api ??
        ExpenseApi(
          widget.account.api.baseUri,
          client: AccountApi.clientFor(widget.account.api),
        ),
    widget.vehicle,
  );
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(c.load);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      if (c.ended) {
        if (c.error == null) return const SizedBox.shrink();
        return Column(
          children: [
            Semantics(liveRegion: true, child: Text(c.error!)),
            TextButton(
              onPressed: widget.onBack,
              child: const Text('Garaja dön'),
            ),
          ],
        );
      }
      final list = c.list;
      final detail = c.detail;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${widget.name} • Giderler',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 12),
          if (c.error case final error?)
            Semantics(liveRegion: true, child: Text(error)),
          if (c.success case final success?)
            Semantics(liveRegion: true, child: Text(success)),
          if (detail != null) ...[
            ExpenseSummary(detail.input),
            OutlinedButton(
              onPressed: c.closeDetail,
              child: Text(c.preview == null ? 'Listeye dön' : 'Uyarıya dön'),
            ),
          ] else if (c.preview != null)
            _Confirmation(c)
          else if (c.draftId != null)
            ExpenseForm(c, widget.onFuel)
          else ...[
            if (c.busy || (list == null && c.error == null))
              const Text('Giderler yükleniyor…'),
            if (list != null) ...[
              Text('Güncel kilometre ${list.current} km'),
              FilledButton(
                onPressed: c.busy ? null : c.begin,
                child: const Text('Gider ekle'),
              ),
              if (list.rows.isEmpty)
                const Text('Bu araç için henüz gider yok.'),
              for (final row in list.rows)
                ListTile(
                  title: Text(
                    '${displayDay(row.input['date'])} • ${categories[row.input['category']]}',
                  ),
                  subtitle: Text(money(row.input['amountCents'])),
                  onTap: c.busy ? null : () => c.open(row.id),
                ),
            ],
            if (list != null || c.error != null)
              OutlinedButton(
                onPressed: c.busy ? null : c.load,
                child: Text(
                  c.error == null ? 'Giderleri yenile' : 'Yeniden dene',
                ),
              ),
            TextButton(
              onPressed: widget.onBack,
              child: const Text('Garaja dön'),
            ),
          ],
        ],
      );
    },
  );
}

class _Confirmation extends StatelessWidget {
  const _Confirmation(this.c);
  final ExpenseController c;
  @override
  Widget build(BuildContext context) {
    final input = c.input!;
    final previous = c.preview!.previous;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpenseSummary(input),
        if (previous != null) ...[
          const Divider(),
          const Text('Bu gider daha önce kaydedilmiş olabilir.'),
          ExpenseSummary(previous.input),
          if (!c.uncertain)
            OutlinedButton(
              onPressed: c.busy ? null : () => c.open(previous.id),
              child: const Text('Önceki kaydı incele'),
            ),
        ],
        if (c.busy)
          Semantics(liveRegion: true, child: const Text('İşlem sürüyor…')),
        FilledButton(
          onPressed: c.busy ? null : c.confirm,
          child: Text(
            c.uncertain
                ? 'Aynı kaydı yeniden dene'
                : previous == null
                ? 'Onayla ve kaydet'
                : 'Ayrı ödeme olarak kaydet',
          ),
        ),
        if (!c.uncertain) ...[
          OutlinedButton(
            onPressed: c.busy ? null : c.edit,
            child: const Text('Düzenle'),
          ),
          TextButton(
            onPressed: c.busy ? null : c.cancel,
            child: const Text('Vazgeç'),
          ),
        ],
      ],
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
