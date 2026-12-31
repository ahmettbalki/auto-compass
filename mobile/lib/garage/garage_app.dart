import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../account/account_api.dart';
import '../expenses/expense_api.dart';
import '../expenses/expense_screen.dart';
import '../refueling/refueling_api.dart';
import '../refueling/refueling_screen.dart';
import '../history/history_api.dart';
import '../reports/vehicle_report_api.dart';
import '../reports/vehicle_report_screen.dart';
import '../history/history_screen.dart';
import '../transactions/payment_change_api.dart';
import 'garage_api.dart';
import 'garage_controller.dart';
import 'vehicle_form.dart';
import 'vehicle_selection_store.dart';

class GarageHost extends StatefulWidget {
  const GarageHost({
    super.key,
    required this.account,
    this.api,
    this.selection,
    this.refuelingApi,
    this.expenseApi,
    this.historyApi,
    this.reportApi,
    this.changeApi,
  });
  final AccountController account;
  final GarageApi? api;
  final ExpenseApi? expenseApi;
  final HistoryApi? historyApi;
  final VehicleReportApi? reportApi;
  final PaymentChangeApi? changeApi;
  final RefuelingApi? refuelingApi;
  final VehicleSelectionStore? selection;

  @override
  State<GarageHost> createState() => _GarageHostState();
}

class _GarageHostState extends State<GarageHost> {
  late final changes =
      widget.changeApi ??
      PaymentChangeApi(
        widget.account.api.baseUri,
        client: AccountApi.clientFor(widget.account.api),
      );
  late final GarageController garage = GarageController(
    widget.account,
    widget.api ??
        GarageApi(
          widget.account.api.baseUri,
          client: AccountApi.clientFor(widget.account.api),
        ),
    widget.selection ?? VehicleSelectionStore(),
  );
  bool adding = false;
  bool refueling = false;
  bool expenses = false;
  bool history = false;
  bool report = false;
  bool startFuel = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(garage.load);
  }

  @override
  void dispose() {
    garage.dispose();
    super.dispose();
  }

  String _price(int cents) =>
      '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')} TL';

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: garage,
    builder: (context, _) {
      if (garage.loading) return const Text('Garaj yükleniyor…');
      final selected = garage.vehicles
          .where((item) => item['id'] == garage.selectedId)
          .firstOrNull;
      if (report && selected != null) {
        return VehicleReportScreen(
          key: ValueKey(garage.selectedId),
          account: widget.account,
          api: widget.reportApi,
          historyApi: widget.historyApi,
          changes: changes,
          vehicle: selected['id'] as String,
          name: "${selected['brand']} ${selected['model']}",
          onBack: () => setState(() => report = false),
        );
      }
      if (history && selected != null) {
        return HistoryScreen(
          key: ValueKey(garage.selectedId),
          account: widget.account,
          api: widget.historyApi,
          changes: changes,
          vehicle: selected['id'] as String,
          name: "${selected['brand']} ${selected['model']}",
          onBack: () => setState(() => history = false),
        );
      }
      if (expenses && selected != null) {
        return ExpenseScreen(
          key: ValueKey(garage.selectedId),
          account: widget.account,
          api: widget.expenseApi,
          changes: changes,
          vehicle: selected['id'] as String,
          name: "${selected['brand']} ${selected['model']}",
          onBack: () => setState(() => expenses = false),
          onFuel: () => setState(() {
            expenses = false;
            refueling = true;
            startFuel = true;
          }),
        );
      }
      if (refueling && selected != null) {
        return RefuelingScreen(
          key: ValueKey(garage.selectedId),
          account: widget.account,
          api: widget.refuelingApi,
          changes: changes,
          vehicle: selected['id'] as String,
          name: "${selected['brand']} ${selected['model']}",
          startDraft: startFuel,
          onBack: () => setState(() {
            refueling = false;
            startFuel = false;
          }),
        );
      }
      final loadError = garage.loadError;
      final retry = [
        if (loadError != null) ...[
          Semantics(liveRegion: true, child: Text(loadError)),
          OutlinedButton(
            onPressed: garage.load,
            child: const Text('Yeniden dene'),
          ),
        ],
      ];
      if (loadError != null && garage.vehicles.isEmpty && !adding) {
        return Column(children: retry);
      }
      if (garage.vehicles.isEmpty || adding) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (garage.vehicles.isEmpty)
              const Text('Garajınız boş. İlk aracınızı ekleyin.'),
            if (garage.error != null) Text(garage.error!),
            VehicleForm(
              saving: garage.saving,
              onSave: (data) async {
                final success = await garage.create(data);
                if (success && mounted) setState(() => adding = false);
                return success;
              },
            ),
            if (garage.vehicles.isNotEmpty)
              TextButton(
                onPressed: garage.saving
                    ? null
                    : () => setState(() => adding = false),
                child: const Text('Garaja dön'),
              ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Garajım',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ...retry,
          if (garage.failedSelection case final id?) ...[
            Semantics(
              liveRegion: true,
              child: const Text('Araç seçimi bu cihaza kaydedilemedi.'),
            ),
            OutlinedButton(
              onPressed: () => garage.select(id),
              child: const Text('Seçimi yeniden dene'),
            ),
          ],
          for (final vehicle in garage.vehicles)
            ListTile(
              title: Text('${vehicle['brand']} ${vehicle['model']}'),
              subtitle: Text(
                '${vehicle['modelYear']} • ${vehicle['fuelType']} • Alış: ${_price(vehicle['priceCents'] as int)}',
              ),
              selected: garage.selectedId == vehicle['id'],
              leading: Icon(
                garage.selectedId == vehicle['id']
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              onTap: garage.selecting
                  ? null
                  : () => unawaited(garage.select(vehicle['id'] as String)),
            ),
          OutlinedButton(
            onPressed: garage.selecting
                ? null
                : () => setState(() => adding = true),
            child: const Text('Araç ekle'),
          ),
          OutlinedButton(
            onPressed: garage.selecting
                ? null
                : () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    unawaited(garage.load());
                  },
            child: const Text('Garajı yenile'),
          ),
          if (selected != null)
            FilledButton(
              onPressed: garage.selecting
                  ? null
                  : () => setState(() => refueling = true),
              child: const Text('Dolumlar'),
            ),
          if (selected != null)
            OutlinedButton(
              onPressed: garage.selecting
                  ? null
                  : () => setState(() => expenses = true),
              child: const Text('Giderler'),
            ),
          if (selected != null)
            OutlinedButton(
              onPressed: garage.selecting
                  ? null
                  : () => setState(() => history = true),
              child: const Text('İşlem geçmişi'),
            ),
          if (selected != null)
            OutlinedButton(
              onPressed: garage.selecting
                  ? null
                  : () => setState(() => report = true),
              child: const Text('Araç karnesi'),
            ),
        ],
      );
    },
  );
}
