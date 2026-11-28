import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/pera_api.dart';
import '../data/models/models.dart';

const defaultPeraApiUrl = String.fromEnvironment(
  'PERA_API',
  defaultValue: 'http://155.133.22.12:8765',
);

class ApiUrlNotifier extends Notifier<String> {
  @override
  String build() => defaultPeraApiUrl;
  void setUrl(String url) => state = url.trim();
}

final apiUrlProvider = NotifierProvider<ApiUrlNotifier, String>(
  ApiUrlNotifier.new,
);

/// Override in widget tests to disable live network map tiles.
final mapTilesDefaultProvider = Provider<bool>((ref) => true);

class TabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void setTab(int index) => state = index;
}

final tabIndexProvider = NotifierProvider<TabIndexNotifier, int>(
  TabIndexNotifier.new,
);

/// Override in widget tests with a fake [PeraApi] implementation.
final apiOverrideProvider = Provider<PeraApi?>((ref) => null);

final apiProvider = Provider<PeraApi>((ref) {
  final custom = ref.watch(apiOverrideProvider);
  if (custom != null) return custom;
  final api = HttpPeraApi(ref.watch(apiUrlProvider));
  ref.onDispose(api.close);
  return api;
});

class TripConfig {
  final String? originId;
  final String? destId;
  final String vehicleCategory;
  final int efficiencyMPerL;
  final int priceCentPerL;

  const TripConfig({
    this.originId,
    this.destId,
    this.vehicleCategory = 'I',
    this.efficiencyMPerL = 12500,
    this.priceCentPerL = 400000,
  });

  TripConfig copyWith({
    String? originId,
    String? destId,
    bool clearEndpoints = false,
    String? vehicleCategory,
    int? efficiencyMPerL,
    int? priceCentPerL,
  }) => TripConfig(
    originId: clearEndpoints ? null : (originId ?? this.originId),
    destId: clearEndpoints ? null : (destId ?? this.destId),
    vehicleCategory: vehicleCategory ?? this.vehicleCategory,
    efficiencyMPerL: efficiencyMPerL ?? this.efficiencyMPerL,
    priceCentPerL: priceCentPerL ?? this.priceCentPerL,
  );
}

class PeraWorkspaceState {
  final bool loading;
  final String? error;
  final HealthInfo? health;
  final List<CityNode> nodes;
  final List<RoadEdge> edges;
  final List<TollItem> tolls;
  final DashboardStats? stats;
  final String statsCategory;
  final TripConfig trip;
  final RouteComparison? activeComparison;
  final String selectedCriterion;
  final List<RouteComparison> savedHistory;
  final bool technicalMode;
  final bool useMapTiles;

  const PeraWorkspaceState({
    this.loading = false,
    this.error,
    this.health,
    this.nodes = const [],
    this.edges = const [],
    this.tolls = const [],
    this.stats,
    this.statsCategory = 'I',
    this.trip = const TripConfig(),
    this.activeComparison,
    this.selectedCriterion = 'total_cost',
    this.savedHistory = const [],
    this.technicalMode = false,
    this.useMapTiles = true,
  });

  List<CityNode> get capitals =>
      nodes.where((n) => n.isCapital).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  List<CityNode> get activeCapitals =>
      capitals.where((n) => n.active).toList();

  List<CityNode> get activeLocations =>
      nodes.where((n) => n.active).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  CityNode? findActiveNode(String? id) {
    if (id == null) return null;
    for (final n in nodes) {
      if (n.active && n.id == id) return n;
    }
    return null;
  }

  PeraWorkspaceState copyWith({
    bool? loading,
    String? error,
    bool clearError = false,
    HealthInfo? health,
    List<CityNode>? nodes,
    List<RoadEdge>? edges,
    List<TollItem>? tolls,
    DashboardStats? stats,
    String? statsCategory,
    TripConfig? trip,
    RouteComparison? activeComparison,
    bool clearComparison = false,
    String? selectedCriterion,
    List<RouteComparison>? savedHistory,
    bool? technicalMode,
    bool? useMapTiles,
  }) => PeraWorkspaceState(
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    health: health ?? this.health,
    nodes: nodes ?? this.nodes,
    edges: edges ?? this.edges,
    tolls: tolls ?? this.tolls,
    stats: stats ?? this.stats,
    statsCategory: statsCategory ?? this.statsCategory,
    trip: trip ?? this.trip,
    activeComparison: clearComparison
        ? null
        : (activeComparison ?? this.activeComparison),
    selectedCriterion: selectedCriterion ?? this.selectedCriterion,
    savedHistory: savedHistory ?? this.savedHistory,
    technicalMode: technicalMode ?? this.technicalMode,
    useMapTiles: useMapTiles ?? this.useMapTiles,
  );
}

class PeraController extends Notifier<PeraWorkspaceState> {
  int _compareSeq = 0;

  @override
  PeraWorkspaceState build() {
    final tilesDefault = ref.watch(mapTilesDefaultProvider);
    Future.microtask(refreshAll);
    return PeraWorkspaceState(loading: true, useMapTiles: tilesDefault);
  }

  void setTechnicalMode(bool enabled) {
    state = state.copyWith(technicalMode: enabled);
  }

  void toggleMapTiles() {
    state = state.copyWith(useMapTiles: !state.useMapTiles);
  }

  PeraApi get _api => ref.read(apiProvider);

  TripConfig _reconcileTrip(List<CityNode> nodes, TripConfig current) {
    final active = nodes.where((n) => n.active).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (active.isEmpty) {
      return current.copyWith(clearEndpoints: true);
    }
    final ids = active.map((n) => n.id).toSet();
    final origin = (current.originId != null && ids.contains(current.originId))
        ? current.originId
        : (ids.contains('valledupar') ? 'valledupar' : active.first.id);
    final dest = (current.destId != null && ids.contains(current.destId))
        ? current.destId
        : (ids.contains('barranquilla')
              ? 'barranquilla'
              : (active.length > 1 ? active[1].id : active.first.id));
    return current.copyWith(originId: origin, destId: dest);
  }

  Future<void> refreshAll({String? statsCategory, bool autoCompare = true}) async {
    final cat = statsCategory ?? state.statsCategory;
    state = state.copyWith(loading: true, clearError: true, statsCategory: cat);
    try {
      final results = await Future.wait([
        _api.getHealth(),
        _api.getNodes(onlyCapitals: false),
        _api.getEdges(),
        _api.getTolls(),
        _api.getStatistics(category: cat),
      ]);
      final nodes = results[1] as List<CityNode>;
      final reconciledTrip = _reconcileTrip(nodes, state.trip);
      state = state.copyWith(
        loading: false,
        clearError: true,
        health: results[0] as HealthInfo,
        nodes: nodes,
        edges: results[2] as List<RoadEdge>,
        tolls: results[3] as List<TollItem>,
        stats: results[4] as DashboardStats,
        trip: reconciledTrip,
      );
      if (autoCompare &&
          state.activeComparison == null &&
          reconciledTrip.originId != null &&
          reconciledTrip.destId != null &&
          state.activeLocations.length >= 2) {
        await compareCurrent();
      }
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
    }
  }

  Future<void> setEndpoints({String? originId, String? destId}) async {
    state = state.copyWith(
      trip: state.trip.copyWith(originId: originId, destId: destId),
    );
    await compareCurrent();
  }

  Future<void> swapEndpoints() async {
    final t = state.trip;
    if (t.originId == null || t.destId == null) return;
    state = state.copyWith(
      trip: t.copyWith(originId: t.destId, destId: t.originId),
    );
    await compareCurrent();
  }

  Future<void> updateVehicleProfile({
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
  }) async {
    state = state.copyWith(
      trip: state.trip.copyWith(
        efficiencyMPerL: efficiencyMPerL,
        priceCentPerL: priceCentPerL,
        vehicleCategory: vehicleCategory,
      ),
    );
    await compareCurrent();
  }

  Future<RouteComparison?> compareCurrent({bool includeTrace = true}) {
    final t = state.trip;
    if (t.originId == null || t.destId == null) return Future.value(null);
    return compare(
      origin: t.originId!,
      destination: t.destId!,
      efficiencyMPerL: t.efficiencyMPerL,
      priceCentPerL: t.priceCentPerL,
      vehicleCategory: t.vehicleCategory,
      includeTrace: includeTrace,
    );
  }

  Future<void> refreshStatistics(String category) async {
    state = state.copyWith(statsCategory: category);
    try {
      final stats = await _api.getStatistics(category: category);
      state = state.copyWith(stats: stats, clearError: true);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void selectCriterion(String criterion) {
    state = state.copyWith(selectedCriterion: criterion);
  }

  void openSavedComparison(RouteComparison saved) {
    state = state.copyWith(
      activeComparison: saved.asSaved(),
      trip: state.trip.copyWith(
        originId: saved.origin.id,
        destId: saved.destination.id,
      ),
      clearError: true,
    );
  }

  Future<RouteComparison?> compare({
    required String origin,
    required String destination,
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
    bool includeTrace = true,
  }) async {
    final seq = ++_compareSeq;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final cmp = await _api.compareRoutes(
        origin: origin,
        destination: destination,
        efficiencyMPerL: efficiencyMPerL,
        priceCentPerL: priceCentPerL,
        vehicleCategory: vehicleCategory,
        includeTrace: includeTrace,
      );
      if (seq != _compareSeq) return null; // Drop stale out-of-order response
      final updatedHistory = [cmp.asSaved(), ...state.savedHistory.take(7)];
      state = state.copyWith(
        loading: false,
        activeComparison: cmp,
        savedHistory: updatedHistory,
      );
      // Quietly sync dashboard query count without blocking UI
      unawaited(
        _api
            .getStatistics(category: state.statsCategory)
            .then<void>((s) {
              if (seq == _compareSeq) {
                state = state.copyWith(stats: s);
              }
            })
            .catchError((_) {}),
      );
      return cmp;
    } catch (e) {
      if (seq == _compareSeq) {
        state = state.copyWith(loading: false, error: e.toString());
      }
      return null;
    }
  }

  Future<String?> initializeSession(
    String mode, {
    Map<String, dynamic>? payload,
  }) async {
    ++_compareSeq; // Invalidate any in-flight comparison against previous revision
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _api.initializeSession(
        mode: mode,
        expectedRevision: state.health?.revisionNumber,
        confirmReset: true,
        payload: payload,
      );
      state = state.copyWith(clearComparison: true);
      await refreshAll(autoCompare: mode != 'empty');
      return null;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return e.toString();
    }
  }

  Future<String?> toggleEdgeActive(
    RoadEdge edge, {
    bool recalculate = false,
  }) async {
    try {
      await _api.updateEdge(edge.id, {
        'active': !edge.active,
        'expected_revision': state.health?.revisionNumber,
      });
      await refreshAll(autoCompare: false);
      final active = state.activeComparison;
      if (recalculate && active != null && !active.isSavedSnapshot) {
        await compare(
          origin: active.origin.id,
          destination: active.destination.id,
          efficiencyMPerL: active.efficiencyMPerL,
          priceCentPerL: active.priceCentPerL,
          vehicleCategory: active.vehicleCategory,
          includeTrace: true,
        );
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> toggleNodeActive(CityNode node) async {
    try {
      await _api.updateNode(node.id, {
        'active': !node.active,
        'expected_revision': state.health?.revisionNumber,
      });
      await refreshAll(autoCompare: false);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> mutate(Future<void> Function(int? rev) op) async {
    try {
      await op(state.health?.revisionNumber);
      await refreshAll(autoCompare: false);
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}

final peraControllerProvider =
    NotifierProvider<PeraController, PeraWorkspaceState>(PeraController.new);
