import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../expenses/expense_models.dart';
import '../transactions/payment_change_api.dart';
import '../transactions/payment_change_screen.dart';
import 'history_api.dart';
import 'history_controller.dart';
import 'history_filters.dart';
import 'history_models.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.vehicle,
    required this.name,
    required this.account,
    required this.onBack,
    required this.changes,
    this.api,
    this.initial,
    this.onDenied,
    this.onPaymentsChanged,
  });
  final String vehicle, name;
  final AccountController account;
  final VoidCallback onBack;
  final HistoryApi? api;
  final HistoryFilter? initial;
  final VoidCallback? onDenied, onPaymentsChanged;
  final PaymentChangeApi changes;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final c = HistoryController(
    widget.account,
    widget.api ??
        HistoryApi(
          widget.account.api.baseUri,
          client: AccountApi.clientFor(widget.account.api),
        ),
    widget.vehicle,
    onPaymentsChanged: widget.onPaymentsChanged,
  );
  bool editing = false;
  @override
  void initState() {
    super.initState();
    unawaited(c.load(widget.initial));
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
      final row = c.opened;
      final result = c.result;
      if (c.payment case final payment?) {
        return PaymentDetail(
          key: ValueKey(payment.id),
          account: widget.account,
          api: widget.changes,
          payment: payment,
          name: widget.name,
          purchase: c.purchase!,
          onChanged: c.afterChange,
          onBack: c.close,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${widget.name} • İşlem geçmişi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (c.notice case final notice?)
            Semantics(liveRegion: true, child: Text(notice)),
          if (!c.ended && row == null && c.today != null)
            HistoryFilters(
              initial: c.filter,
              today: c.today!,
              purchase: c.purchase!,
              onEdit: () {
                if (!editing) setState(() => editing = true);
              },
              onApply: (next) {
                setState(() => editing = false);
                unawaited(c.load(next));
              },
            ),
          if (!editing || c.ended) ...[
            if (c.busy)
              Semantics(
                liveRegion: true,
                child: const Text('İşlemler yükleniyor…'),
              ),
            if (c.error != null) ...[
              Semantics(liveRegion: true, child: Text(c.error!)),
              if (!c.ended)
                OutlinedButton(
                  onPressed: c.busy
                      ? null
                      : () => row == null ? c.load() : c.open(row),
                  child: const Text('Yeniden dene'),
                ),
            ],
            if (row != null) ...[
              OutlinedButton(
                onPressed: c.close,
                child: const Text('Listeye dön'),
              ),
            ] else if (result != null) ...[
              _Totals(result),
              if (result.rows.isEmpty)
                Text(
                  result.hasPayments
                      ? 'Bu filtrelere uygun işlem yok.'
                      : 'Bu araç için henüz işlem yok.',
                )
              else
                SizedBox(
                  height: (result.rows.length * 88.0).clamp(88.0, 360.0),
                  child: ListView.builder(
                    key: ObjectKey(result),
                    primary: false,
                    itemCount: result.rows.length,
                    itemBuilder: (context, i) {
                      final item = result.rows[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${displayDay(item.date)} • ${historyCategories[item.category]}',
                        ),
                        subtitle: Text(money(item.cents)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: c.busy ? null : () => c.open(item),
                      );
                    },
                  ),
                ),
              if (c.error == null)
                OutlinedButton(
                  onPressed: c.busy ? null : () => c.load(),
                  child: const Text('Geçmişi yenile'),
                ),
            ],
          ],
          if (row == null)
            TextButton(
              onPressed: c.ended
                  ? widget.onDenied ?? widget.onBack
                  : widget.onBack,
              child: Text(
                widget.initial == null ? 'Garaja dön' : 'Karneye dön',
              ),
            ),
        ],
      );
    },
  );
}

class _Totals extends StatelessWidget {
  const _Totals(this.data);
  final HistoryResult data;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = data.filter.category;
    final label = category == 'all'
        ? 'Genel toplam'
        : '${historyCategories[category]} ve alış bedeli';
    Widget amount(String title, BigInt value) => Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          Text(
            money(value),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          amount('Kullanım gideri', data.running),
          if (data.price != null) ...[
            const Divider(),
            amount('Alış bedeli', data.price!),
            const SizedBox(height: 12),
            amount(label, data.total!),
          ],
        ],
      ),
    );
  }
}
