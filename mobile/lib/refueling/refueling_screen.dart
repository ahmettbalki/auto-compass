import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_api.dart';
import '../account/account_controller.dart';
import 'refueling_api.dart';
import 'refueling_controller.dart';
import 'refueling_form.dart';
import 'refueling_models.dart';

class RefuelingScreen extends StatefulWidget {
  const RefuelingScreen({
    super.key,
    required this.account,
    required this.vehicle,
    required this.name,
    required this.onBack,
    this.api,
    this.startDraft = false,
  });
  final AccountController account;
  final String vehicle, name;
  final VoidCallback onBack;
  final bool startDraft;
  final RefuelingApi? api;

  @override
  State<RefuelingScreen> createState() => _RefuelingScreenState();
}

class _RefuelingScreenState extends State<RefuelingScreen> {
  late final c = RefuelingController(
    widget.account,
    widget.api ??
        RefuelingApi(
          widget.account.api.baseUri,
          client: AccountApi.clientFor(widget.account.api),
        ),
    widget.vehicle,
  );
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_load);
  }

  bool opened = false;
  Future<void> _load() async {
    if (!mounted) return;
    await c.load();
    if (mounted && widget.startDraft && !opened && c.list != null) {
      opened = true;
      c.begin();
    }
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
              '${widget.name} • Dolumlar',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 12),
          if (c.error case final error?)
            Semantics(liveRegion: true, child: Text(error)),
          if (c.success case final success?)
            Semantics(liveRegion: true, child: Text(success)),
          if (detail != null) ...[
            FuelSummary(detail.input),
            OutlinedButton(
              onPressed: c.closeDetail,
              child: Text(c.preview == null ? 'Listeye dön' : 'Uyarıya dön'),
            ),
          ] else if (c.preview != null)
            _Confirmation(c)
          else if (c.draftId != null)
            RefuelingForm(c)
          else ...[
            if (c.busy || (list == null && c.error == null))
              const Text('Dolumlar yükleniyor…'),
            if (list != null) ...[
              Text('Güncel kilometre ${list.current} km'),
              FilledButton(
                onPressed: c.busy ? null : c.begin,
                child: const Text('Dolum ekle'),
              ),
              if (list.rows.isEmpty)
                const Text('Bu araç için henüz dolum yok.'),
              for (final row in list.rows)
                ListTile(
                  title: Text(
                    '${displayDay(row.input['date'])} • ${row.input['fuelType']}',
                  ),
                  subtitle: Text(
                    '${decimalText(row.input['milliliters'], 3)} L • ${money(row.input['amountCents'])}',
                  ),
                  onTap: c.busy ? null : () => c.open(row.id),
                ),
            ],
            if (list != null || c.error != null)
              OutlinedButton(
                onPressed: c.busy ? null : _load,
                child: Text(
                  c.error == null ? 'Dolumları yenile' : 'Yeniden dene',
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
  final RefuelingController c;
  @override
  Widget build(BuildContext context) {
    final input = c.input!;
    final previous = c.preview!.previous;
    final total = c.preview!.cents;
    final paid = BigInt.from(input['amountCents'] as int);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FuelSummary(input),
        if (total != null && total != paid) ...[
          const Divider(),
          Wrap(
            spacing: 20,
            children: [
              Text('Hesaplanan ${money(total)}'),
              Text('Ödenen ${money(paid)}'),
            ],
          ),
          Text(
            'Litre ile birim fiyatın çarpımı ödemeden ${money((total - paid).abs())} ${total > paid ? "fazla" : "az"}. Ödediğiniz tutar kaydedilecek.',
          ),
        ],
        if (previous != null) ...[
          const Divider(),
          const Text('Bu dolum daha önce kaydedilmiş olabilir.'),
          FuelSummary(previous.input),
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
                : 'Ayrı alım olarak kaydet',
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
      ],
    );
  }
}
