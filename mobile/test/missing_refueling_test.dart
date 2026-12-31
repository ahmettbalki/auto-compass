import 'package:auto_compass/transactions/payment_change_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'payment_change_fakes.dart';
import 'payment_change_flow_test.dart' show ChangeHarness;
import 'refueling_fakes.dart';
import 'refueling_flow_test.dart' show showFuel, fillFuel, fuelTap;

void main() {
  const label = 'Önceki kayıttan beri kaydetmediğim dolum var';
  testWidgets(
    'missing fill declaration survives confirmation and opens in detail',
    (t) async {
      final api = FuelFake();
      final account = await showFuel(t, api);
      addTearDown(account.dispose);
      await fuelTap(t, 'Dolum ekle');
      await fillFuel(t);
      await fuelTap(t, label);
      await fuelTap(t, 'Kontrol et');
      expect(find.text('Eksik dolum bildirildi'), findsOneWidget);
      await fuelTap(t, 'Onayla ve kaydet');
      expect(api.rows.single.input['missingBefore'], isTrue);
      await fuelTap(t, '16.12.2026 • Benzin');
      expect(find.text('Eksik dolum bildirildi'), findsOneWidget);
    },
  );

  testWidgets('clearing a saved gap is explicit and retained on retry', (
    t,
  ) async {
    final h = ChangeHarness();
    final fuel = samplePayment(fuel: true, amount: 125050);
    await h.show(
      t,
      PaymentSnapshot(fuel.id, fuel.vehicle, 4, true, {
        ...fuel.input,
        'missingBefore': true,
      }),
    );
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await fuelTap(t, label);
    h.api.replies.add(
      ChangeResult.preview(ChangePreview(calculatedCents: BigInt.from(125000))),
    );
    await fuelTap(t, 'Kontrol et');
    expect(find.text('Eksik dolum bildirilmedi'), findsOneWidget);
    h.api.replies.add('network');
    await fuelTap(t, 'Değişiklikleri kaydet');
    final body = h.api.calls.last.$3;
    expect(body['edit']['refueling']['missingBefore'], isFalse);
    await fuelTap(t, 'Aynı isteği yeniden dene');
    expect(h.api.calls.last.$3, equals(body));
    expect(h.exits, hasLength(1));
  });

  testWidgets('cancel never sends a missing fill change', (t) async {
    final h = ChangeHarness();
    await h.show(t, samplePayment(fuel: true));
    await fuelTap(t, label);
    await fuelTap(t, 'Vazgeç');
    expect(h.api.calls, isEmpty);
  });
}
