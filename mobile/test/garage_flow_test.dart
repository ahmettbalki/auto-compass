import 'package:auto_compass/garage/garage_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garage_controller_test.dart';

void main() {
  testWidgets('garage distinguishes loading error empty and saved vehicle', (
    t,
  ) async {
    final account = await signedInGarageAccount();
    final api = GarageFakeApi()..failure = 'network';
    final selection = GarageMemorySelection();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GarageHost(account: account, api: api, selection: selection),
          ),
        ),
      ),
    );
    expect(find.text('Garaj yükleniyor…'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.textContaining('Garaj yüklenemedi'), findsOneWidget);
    expect(find.textContaining('Garajınız boş'), findsNothing);
    api.failure = null;
    await t.tap(find.text('Yeniden dene'));
    await t.pumpAndSettle();
    expect(find.textContaining('Garajınız boş'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Marka'), 'Toyota');
    await t.enterText(find.widgetWithText(TextFormField, 'Model'), 'Corolla');
    await t.enterText(find.widgetWithText(TextFormField, 'Model yılı'), '2020');
    await t.enterText(
      find.widgetWithText(TextFormField, 'Yakıt türü'),
      'Benzin',
    );
    await t.ensureVisible(find.text('Alış bilgilerine geç'));
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış tarihi (YYYY-AA-GG)'),
      '2020-06-15',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış bedeli (TL)'),
      '850000,50',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış kilometresi'),
      '50000',
    );
    await t.ensureVisible(find.text('Aracı kaydet'));
    await t.tap(find.text('Aracı kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Garajım'), findsOneWidget);
    expect(find.text('Toyota Corolla'), findsOneWidget);
    expect(selection.values['owner'], 'vehicle-1');
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
}
