import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pera_rutas/main.dart';

void main() {
  testWidgets('Cambiar sentido carga el nuevo recorrido y recupera un fallo', (
    tester,
  ) async {
    var fail = true;
    Future<Journey> load(
      String origin,
      String destination,
      int? efficiency,
      int? price,
    ) async {
      final d = origin == 'cartagena' ? 'ida' : 'vuelta';
      if (efficiency != null) {
        expect(efficiency, 12500);
        expect(price, 400000);
      }
      if (d == 'vuelta' && fail) {
        fail = false;
        throw StateError('sin conexión');
      }
      return Journey({
        'origin': d == 'ida' ? 'cartagena' : 'barranquilla',
        'destination': d == 'ida' ? 'barranquilla' : 'cartagena',
        'review_date': '2026-11-27',
        'category': 'I',
        'metrics': {
          'duration_s': 4800,
          'model_kmh': 83.33,
          if (efficiency != null) ...{
            'fuel_cent': 3582144,
            'total_cent': 6172144,
            'litres': 8.95536,
          },
        },

        'distance_m': d == 'ida' ? 111942 : 112116,
        'toll_total_cent': 2590000,
        'coordinates': [
          [-75.4, 10.4],
          [-74.8, 10.9],
        ],
        'tolls': [],
      });
    }

    await tester.pumpWidget(PeraApp(load: load));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Cartagena → Área de Barranquilla'),
      findsOneWidget,
    );
    await tester.tap(find.text('Calcular gasto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('hasta 3 decimales'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '12,5');
    await tester.enterText(find.byType(TextFormField).last, '4000');
    await tester.tap(find.text('Calcular gasto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('61.721,44'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Área de Barranquilla').last);
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('111,94 km'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Reintentar'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Área de Barranquilla → Cartagena'),
      findsOneWidget,
    );
  });
}
