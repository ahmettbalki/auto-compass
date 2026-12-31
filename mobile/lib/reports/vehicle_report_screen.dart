import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import '../expenses/expense_models.dart';
import '../history/history_api.dart';
import '../history/history_filters.dart';
import '../history/history_models.dart';
import '../history/history_screen.dart';
import '../transactions/payment_change_api.dart';
import 'vehicle_report_api.dart';
import 'vehicle_report_controller.dart';
import 'vehicle_report_models.dart';

class VehicleReportScreen extends StatefulWidget {
  const VehicleReportScreen({
    super.key,
    required this.account,
    required this.vehicle,
    required this.name,
    required this.changes,
    required this.onBack,
    this.api,
    this.historyApi,
  });
  final AccountController account;
  final String vehicle, name;
  final PaymentChangeApi changes;
  final VoidCallback onBack;
  final VehicleReportApi? api;
  final HistoryApi? historyApi;
  @override
  State<VehicleReportScreen> createState() => _VehicleReportScreenState();
}

class _VehicleReportScreenState extends State<VehicleReportScreen> {
  late final c = VehicleReportController(
    widget.account,
    widget.api ??
        VehicleReportApi(
          widget.account.api.baseUri,
          client: AccountApi.clientFor(widget.account.api),
        ),
    widget.vehicle,
  );
  bool editing = false;
  HistoryFilter? history;
  @override
  void initState() {
    super.initState();
    unawaited(c.load());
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
      if (history != null && !c.ended) {
        return HistoryScreen(
          vehicle: widget.vehicle,
          name: widget.name,
          account: widget.account,
          changes: widget.changes,
          api: widget.historyApi,
          initial: history,
          onDenied: c.deny,
          onPaymentsChanged: c.invalidatePayments,
          onBack: () {
            setState(() => history = null);
            unawaited(c.load());
          },
        );
      }
      final result = c.result;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              c.ended ? 'Araç karnesi' : '${widget.name} • Araç karnesi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (c.today != null)
            HistoryFilters(
              initial: c.filter,
              today: c.today!,
              purchase: c.purchase!,
              showCategory: false,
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
                child: const Text('Karne yükleniyor…'),
              ),
            if (c.error case final error?)
              Semantics(liveRegion: true, child: Text(error)),
            if (result != null)
              _Summary(
                result,
                onCategory: c.busy
                    ? null
                    : (key) => setState(
                        () => history = result.filter.withCategory(key),
                      ),
              ),
            if (!c.ended && !c.busy)
              OutlinedButton(
                onPressed: () => c.load(),
                child: Text(
                  c.error == null ? 'Karneyi yenile' : 'Yeniden dene',
                ),
              ),
          ],
          TextButton(onPressed: widget.onBack, child: const Text('Garaja dön')),
        ],
      );
    },
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.data, {required this.onCategory});
  final VehicleReport data;
  final ValueChanged<String>? onCategory;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const Text('Kullanım gideri'),
        Text(money(data.running), style: theme.headlineSmall),
        if (data.price case final price?) ...[
          Text('Alış bedeli • ${money(price)}'),
          Text('Genel toplam • ${money(data.total!)}'),
        ],
        if (data.categories.isEmpty) const Text('Bu dönemde ödeme yok.'),
        const Divider(),
        Text('Alınan yakıt • ${decimalText(data.purchased, 3)} L'),
        if (data.tenths case final tenths?) ...[
          Text(
            'Ortalama tüketim • ${decimalText(tenths, 1)} L/100 km',
            style: theme.titleMedium,
          ),
          Text('Hesaba giren yakıt • ${decimalText(data.used, 3)} L'),
          Text('Mesafe • ${data.distance} km'),
        ] else
          const Text('Sonraki tam depoda hesaplanacak'),
        if (data.excluded.isNotEmpty) ...[
          const Text('Hesap dışında kalan aralıklar'),
          for (final reason in data.excluded) Text(exclusionLabels[reason]!),
          if (data.tenths != null)
            const Text('Yalnızca geçerli aralıklar hesaba katıldı.'),
        ],
        if (data.categories.isNotEmpty) ...[
          const Divider(),
          Semantics(
            header: true,
            child: Text('Gider dağılımı', style: theme.titleMedium),
          ),
          for (final entry in data.categories.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(historyCategories[entry.key]!),
              subtitle: Text(money(entry.value)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onCategory == null ? null : () => onCategory!(entry.key),
            ),
        ],
      ],
    );
  }
}
