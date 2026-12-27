import 'package:auto_compass/garage/vehicle_form.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('required fields and boundaries reject invalid vehicle', (
    t,
  ) async {
    var saved = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VehicleForm(
              saving: false,
              onSave: (data) async {
                saved++;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pump();
    expect(find.text('Marka girin.'), findsOneWidget);
    expect(find.text('Model girin.'), findsOneWidget);
    expect(find.text('Yakıt türü girin.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Marka'), 'Toyota');
    await t.enterText(find.widgetWithText(TextFormField, 'Model'), 'Corolla');
    await t.enterText(find.widgetWithText(TextFormField, 'Model yılı'), '1885');
    await t.enterText(
      find.widgetWithText(TextFormField, 'Yakıt türü'),
      'Benzin',
    );
    await t.ensureVisible(find.text('Alış bilgilerine geç'));
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pump();
    expect(find.textContaining('1886 ile'), findsOneWidget);
    expect(find.text('Araç bilgileri'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Model yılı'), '2020');
    await t.pumpAndSettle();
    expect(find.textContaining('1886 ile'), findsNothing);
    await t.ensureVisible(find.text('Alış bilgilerine geç'));
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pump();
    expect(find.text('Alış bilgileri'), findsOneWidget);
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpAndSettle();
    await t.tap(find.text('Aracı kaydet'));
    await t.pumpAndSettle();
    expect(find.textContaining('alış tarihi girin'), findsOneWidget);
    expect(find.textContaining('TL tutarı girin'), findsOneWidget);
    expect(find.textContaining('tam kilometre girin'), findsOneWidget);
    for (final message in ['alış tarihi girin', 'TL tutarı girin']) {
      final paragraph = t.renderObject<RenderParagraph>(
        find.textContaining(message),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: message);
    }
    expect(saved, 0);
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış tarihi (YYYY-AA-GG)'),
      '2020-02-31',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış bedeli (TL)'),
      '1,00',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış kilometresi'),
      '0',
    );
    await t.ensureVisible(find.text('Aracı kaydet'));
    await t.tap(find.text('Aracı kaydet'));
    await t.pump();
    expect(find.textContaining('geçerli bir alış tarihi'), findsOneWidget);
    expect(find.textContaining('TL tutarı girin'), findsNothing);
    expect(find.textContaining('tam kilometre girin'), findsNothing);
    await t.enterText(
      find.widgetWithText(TextFormField, 'Alış tarihi (YYYY-AA-GG)'),
      '2020-02-29',
    );
    await t.pumpAndSettle();
    expect(find.textContaining('alış tarihi girin'), findsNothing);
    expect(saved, 0);
  });

  testWidgets('valid optional empties and exact cents submit once', (t) async {
    Map<String, Object?>? captured;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VehicleForm(
              saving: false,
              onSave: (data) async {
                captured = data;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await t.enterText(find.widgetWithText(TextFormField, 'Marka'), 'Toyota');
    await t.enterText(find.widgetWithText(TextFormField, 'Model'), 'Corolla');
    await t.enterText(find.widgetWithText(TextFormField, 'Model yılı'), '2020');
    await t.enterText(
      find.widgetWithText(TextFormField, 'Yakıt türü'),
      'Benzin',
    );
    await t.ensureVisible(find.text('Alış bilgilerine geç'));
    await t.tap(find.text('Alış bilgilerine geç'));
    await t.pump();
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
      '0',
    );
    await t.ensureVisible(find.text('Aracı kaydet'));
    await t.tap(find.text('Aracı kaydet'));
    await t.pump();
    expect(captured?['priceCents'], 85000050);
    expect(captured?['odometer'], 0);
    expect(captured?['plate'], '');
    expect(captured?['requestId'], isNotEmpty);
  });
}
