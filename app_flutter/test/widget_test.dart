import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pera_rutas/app.dart';
import 'package:pera_rutas/data/api/pera_api.dart';
import 'package:pera_rutas/data/models/models.dart';
import 'package:pera_rutas/state/pera_controller.dart';

class FakePeraApi implements PeraApi {
  bool emptyMode;
  FakePeraApi({this.emptyMode = false});

  final _nodes = const [
    CityNode(
      id: 'valledupar',
      name: 'Valledupar',
      department: 'Cesar',
      divipolaCode: '20001',
      kind: 'city',
      lon: -73.2594,
      lat: 10.4605,
      isCapital: true,
      active: true,
      roadConnected: true,
    ),
    CityNode(
      id: 'barranquilla',
      name: 'Barranquilla',
      department: 'Atlántico',
      divipolaCode: '08001',
      kind: 'city',
      lon: -74.8155,
      lat: 10.9780,
      isCapital: true,
      active: true,
      roadConnected: true,
    ),
    CityNode(
      id: 'leticia',
      name: 'Leticia',
      department: 'Amazonas',
      divipolaCode: '91001',
      kind: 'city',
      lon: -69.9417,
      lat: -4.1989,
      isCapital: true,
      active: true,
      roadConnected: false,
    ),
  ];

  @override
  Future<HealthInfo> getHealth() async => HealthInfo(
    status: 'ok',
    engineVersion: 'pera-engine/2',
    sessionMode: emptyMode ? 'empty' : 'national_default',
    datasetId: emptyMode ? 'pera_empty_session' : 'pera_colombia_capitales_v1',
    revisionNumber: 1,
    revisionId: 'rev-1',
    synchronized: true,
    activeNodes: emptyMode ? 0 : _nodes.length,
    activeCapitals: emptyMode ? 0 : _nodes.length,
    roadConnectedCapitals: emptyMode ? 0 : 2,
    activeEdges: emptyMode ? 0 : 2,
    uniqueTollStations: emptyMode ? 0 : 2,
  );

  @override
  Future<List<CityNode>> getNodes({bool onlyCapitals = false}) async =>
      emptyMode ? const [] : _nodes;

  @override
  Future<List<RoadEdge>> getEdges() async => emptyMode
      ? const []
      : const [
          RoadEdge(
            id: 'val_baq',
            from: 'valledupar',
            to: 'barranquilla',
            name: 'Ruta 80 – Troncal',
            corridorCode: '8003',
            source: 'ANI/INVÍAS',
            distanceM: 305672,
            durationS: 15120,
            tollCoverage: 'verified',
            unsupportedCostRule: false,
            active: true,
            tolls: [],
          ),
        ];

  @override
  Future<List<TollItem>> getTolls() async => const [];

  @override
  Future<RouteComparison> compareRoutes({
    required String origin,
    required String destination,
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
    bool includeTrace = true,
  }) async {
    return RouteComparison.fromJson({
      'dataset_id': 'pera_colombia_capitales_v1',
      'revision_number': 1,
      'revision_id': 'rev-1',
      'engine_version': 'pera-engine/2',
      'calculated_at': '2026-11-27T21:00:00Z',
      'origin': {
        'id': 'valledupar',
        'name': 'Valledupar',
        'department': 'Cesar',
        'divipola_code': '20001',
        'lon': -73.2594,
        'lat': 10.4605,
        'is_capital': true,
        'active': true,
        'road_connected': true,
      },
      'destination': {
        'id': 'barranquilla',
        'name': 'Barranquilla',
        'department': 'Atlántico',
        'divipola_code': '08001',
        'lon': -74.8155,
        'lat': 10.9780,
        'is_capital': true,
        'active': true,
        'road_connected': true,
      },
      'profile': {
        'efficiency_m_per_l': efficiencyMPerL,
        'price_cent_per_l': priceCentPerL,
        'vehicle_category': vehicleCategory,
      },
      'distinct_route_count': 2,
      'results': [
        {
          'criterion': 'total_cost',
          'status': 'ok',
          'message': 'OK',
          'node_ids': ['valledupar', 'barranquilla'],
          'node_names': ['Valledupar', 'Barranquilla'],
          'edge_ids': ['val_baq'],
          'edges': [
            {
              'id': 'val_baq',
              'from': 'valledupar',
              'from_name': 'Valledupar',
              'to': 'barranquilla',
              'to_name': 'Barranquilla',
              'name': 'Ruta 80 – Troncal',
              'corridor_code': '8003',
              'distance_m': 305672,
              'duration_s': 15120,
              'source': 'ANI/INVÍAS',
              'toll_coverage': 'verified',
            },
          ],
          'charged_tolls': [
            {
              'passage_id': 'p1',
              'station_id': 'ani:100',
              'name': 'Valencia',
              'edge_id': 'val_baq',
              'amount_cop_cent': 1250000,
              'department': 'Cesar',
              'source': 'ANI',
              'lon': -73.43,
              'lat': 10.25,
            },
          ],
          'distance_m': 305672,
          'duration_s': 15120,
          'fuel_liters': 24.45,
          'fuel_cost_cent': 9781504,
          'toll_cost_cent': 6440000,
          'total_cost_cent': 16221504,
          'settled_states': 8,
          'coordinates': [
            [-73.2594, 10.4605],
            [-74.8155, 10.9780],
          ],
          'schematic': false,
          'warnings': [],
          'trace_truncated': false,
          'trace': [
            {
              'step': 1,
              'kind': 'pop',
              'node_id': 'valledupar',
              'node_name': 'Valledupar',
              'edge_id': '',
              'accumulated_weight': 0,
            },
            {
              'step': 2,
              'kind': 'goal',
              'node_id': 'barranquilla',
              'node_name': 'Barranquilla',
              'edge_id': 'val_baq',
              'accumulated_weight': 16221504,
            },
          ],
        },
      ],
    });
  }

  @override
  Future<DashboardStats> getStatistics({String category = 'I'}) async =>
      DashboardStats.fromJson({
        'dataset_id': 'pera_colombia_capitales_v1',
        'revision_number': 1,
        'revision_id': 'rev-1',
        'generated_at': '2026-11-27T21:00:00Z',
        'vehicle_category': category,
        'network_summary': {
          'active_capitals': emptyMode ? 0 : 32,
          'road_connected_capitals': emptyMode ? 0 : 27,
          'unconnected_capitals': emptyMode ? 0 : 5,
          'unique_corridors': emptyMode ? 0 : 56,
          'active_edges': emptyMode ? 0 : 112,
          'unique_toll_stations': emptyMode ? 0 : 103,
          'weakly_connected_components': emptyMode ? 0 : 6,
        },
        'distance_stats': {
          'population': 'Corredores activos',
          'unit': 'km',
          'count': 2,
          'excluded_null': 0,
          'min': 111.9,
          'max': 305.7,
          'mean': 208.8,
          'median': 208.8,
          'histogram': [
            {'label': '100-200', 'count': 1},
            {'label': '200-350', 'count': 1},
          ],
        },
        'toll_stats': {
          'population': 'Peajes Cat I',
          'unit': 'COP',
          'count': 2,
          'excluded_null': 0,
          'min': 12500.0,
          'max': 13300.0,
          'mean': 12900.0,
          'median': 12900.0,
          'histogram': [
            {'label': '12000-14000', 'count': 2},
          ],
        },
        'bars_tolls_by_department': {
          'population': 'Peajes por depto',
          'items': [
            {'label': 'Cesar', 'count': 4},
            {'label': 'Atlántico', 'count': 3},
          ],
        },
        'bars_costliest_corridors': {
          'population': 'Corredores más costosos',
          'items': [
            {
              'label': 'Valledupar–Barranquilla',
              'corridor': 'Ruta 80',
              'toll_cop': 64400.0,
              'distance_km': 305.7,
              'tolls_count': 6,
            },
          ],
        },
        'query_stats': {'total_queries': 3, 'recent': []},
      });

  @override
  Future<HealthInfo> initializeSession({
    required String mode,
    int? expectedRevision,
    bool confirmReset = true,
    Map<String, dynamic>? payload,
  }) async {
    emptyMode = mode == 'empty';
    return getHealth();
  }

  @override
  Future<void> createNode(Map<String, dynamic> body) async {}
  @override
  Future<void> updateNode(String id, Map<String, dynamic> body) async {}
  @override
  Future<void> deleteNode(String id, {int? expectedRevision}) async {}
  @override
  Future<void> createEdge(Map<String, dynamic> body) async {}
  @override
  Future<void> updateEdge(String id, Map<String, dynamic> body) async {}
  @override
  Future<void> deleteEdge(String id, {int? expectedRevision}) async {}
  @override
  Future<void> upsertToll(String edgeId, Map<String, dynamic> body) async {}
  @override
  Future<void> deleteToll(String passageId, {int? expectedRevision}) async {}
  @override
  Future<Map<String, dynamic>> exportDataset() async => {'schema_version': '1.0'};
  @override
  Future<ImportPreviewResult> previewImport(Map<String, dynamic> payload) async =>
      const ImportPreviewResult(
        candidateId: 'c1',
        baseRevision: 1,
        contentSha256: 'abc',
        valid: true,
        errors: [],
        nodesCount: 2,
        edgesCount: 1,
        tollsCount: 0,
      );
  @override
  Future<HealthInfo> commitImport(
    String candidateId, {
    int? expectedRevision,
    String? idempotencyKey,
  }) => getHealth();

  @override
  Future<PilotCordialidadResult> getPilotCordialidad(
    String direction, {
    int? efficiencyMPerL,
    int? priceCentPerL,
  }) async => PilotCordialidadResult.fromJson({
    'direction': direction,
    'revision': 'exp-1',
    'review_date': '2026-11-27',
    'distance_m': 111942,
    'toll_total_cent': 2590000,
    'metrics': {
      'duration_s': 4836,
      'model_kmh': 83.3,
      'fuel_cent': 3582144,
      'total_cent': 6172144,
      'litres': 8.96,
    },
    'coordinates': [
      [-75.44, 10.40],
      [-74.83, 10.94],
    ],
    'tolls': [],
  });
  @override
  void close() {}
}

void main() {
  testWidgets(
    'Navega por Viaje, Desvíos, Peajes y Ajustes en VíaClara y activa Modo Técnico',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = FakePeraApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiOverrideProvider.overrideWithValue(fake),
            mapTilesDefaultProvider.overrideWithValue(false),
          ],
          child: const PeraApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Brand & default consumer mode
      expect(find.text('VíaClara'), findsOneWidget);
      expect(find.text('Valledupar'), findsWidgets);
      expect(find.textContaining('162.215,04'), findsWidgets);
      expect(find.text('Piloto OSM'), findsNothing);

      // Switch to Desvíos tab (road closures first, Dijkstra collapsed)
      await tester.tap(find.text('Desvíos'));
      await tester.pumpAndSettle();
      expect(find.text('Cierres y desvíos viales'), findsOneWidget);
      expect(find.text('Red vial de Colombia'), findsOneWidget);

      // Switch to Peajes tab
      await tester.tap(find.text('Peajes'));
      await tester.pumpAndSettle();
      expect(find.text('Peajes de Colombia'), findsOneWidget);
      expect(find.textContaining('27 de 32 capitales'), findsOneWidget);

      // Switch to Ajustes tab
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('Ajustes y red vial'), findsOneWidget);
      expect(find.text('Colombia Completa'), findsOneWidget);

      // Expand Modo Técnico · PERA (Parcial 3) and toggle ON
      final techHeader = find.text('Modo Técnico · PERA (Parcial 3)');
      await tester.ensureVisible(techHeader);
      await tester.pumpAndSettle();
      await tester.tap(techHeader);
      await tester.pumpAndSettle();
      final techToggle = find.text('Mostrar controles técnicos en toda la app');
      await tester.ensureVisible(techToggle);
      await tester.pumpAndSettle();
      await tester.tap(techToggle);
      await tester.pumpAndSettle();
      final emptyBtn = find.textContaining('Iniciar vacío');
      await tester.ensureVisible(emptyBtn);
      await tester.pumpAndSettle();
      expect(emptyBtn, findsOneWidget);

      // Verify Desvíos now displays Dijkstra MinHeap expanded
      await tester.tap(find.text('Desvíos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('MinHeap Dijkstra'), findsOneWidget);
      expect(find.textContaining('Paso 2 de 2'), findsOneWidget);

      // Verify Viaje now shows Piloto OSM pill
      await tester.tap(find.text('Viaje'));
      await tester.pumpAndSettle();
      expect(find.text('Piloto OSM'), findsOneWidget);
    },
  );

  testWidgets('Sesión vacía muestra estado sin carga automática (T18)', (
    tester,
  ) async {
    final fake = FakePeraApi(emptyMode: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiOverrideProvider.overrideWithValue(fake),
          mapTilesDefaultProvider.overrideWithValue(false),
        ],
        child: const PeraApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Sesión iniciada vacía'), findsOneWidget);
    expect(find.text('Cargar red de Colombia'), findsOneWidget);
  });

  testWidgets(
    'Modales, diálogos CRUD y cambio de viewport no lanzan _dependents.isEmpty ni controller-disposed',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = FakePeraApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiOverrideProvider.overrideWithValue(fake),
            mapTilesDefaultProvider.overrideWithValue(false),
          ],
          child: const PeraApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open vehicle profile sheet, focus field, apply & settle exit animation
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextFormField).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '14,2');
      await tester.tap(find.text('Aplicar y recalcular'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.textContaining('14,2 km/L'), findsOneWidget);

      // 2. Open city picker, search, select Leticia, then open Origen and dismiss
      await tester.tap(find.text('Destino'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Leticia');
      await tester.pump();
      await tester.tap(find.text('Leticia').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Origen'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(50, 50));
      await tester.pumpAndSettle();

      // 3. Open Ajustes -> Modo Técnico -> Piloto OSM modal, switch direction, dismiss
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final techHeader = find.text('Modo Técnico · PERA (Parcial 3)');
      await tester.ensureVisible(techHeader);
      await tester.pumpAndSettle();
      await tester.tap(techHeader);
      await tester.pumpAndSettle();
      final pilotBtn = find.text('Piloto OSM Forense · La Cordialidad');
      await tester.ensureVisible(pilotBtn);
      await tester.pumpAndSettle();
      await tester.tap(pilotBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('B/quilla → Cartagena'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(50, 50));
      await tester.pumpAndSettle();

      // 4. Open & close Import JSON and New City dialogs
      final importCard = find.text('Importar archivo');
      await tester.ensureVisible(importCard);
      await tester.pumpAndSettle();
      await tester.tap(importCard);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      await tester.dragFrom(const Offset(216, 400), const Offset(0, 800));
      await tester.pumpAndSettle();
      final destinosTab = find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text('Destinos'),
      );
      await tester.tap(destinosTab);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nuevo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // 5. Return to Viaje and simulate transient 0x0 viewport resize and recovery
      await tester.tap(find.text('Viaje'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = Size.zero;
      await tester.pump();
      tester.view.physicalSize = const Size(1080, 2400);
      await tester.pumpAndSettle();
      expect(find.text('VíaClara'), findsOneWidget);
    },
  );
}
