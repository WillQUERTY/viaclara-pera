import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pera_probe/main.dart';

void main() {
  testWidgets('mapa y gráfico se construyen sin teselas ni API', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MainApp()));
    await tester.pump();
    expect(find.text('Datos sintéticos de prueba'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.byType(TileLayer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('cliente HTTP admite respuesta controlada sin red', () async {
    final client = MockClient((request) async => http.Response('{"revision_id":"synthetic"}', 200));
    addTearDown(client.close);
    final result = await client.get(Uri.parse('https://example.invalid/api/v1/datasets/current'));
    expect(result.statusCode, 200);
    expect(result.body, contains('synthetic'));
  });
}
