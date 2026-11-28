import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/pera_api.dart';
import '../models/pera_models.dart';

const defaultPeraApiUrl = String.fromEnvironment(
  'PERA_API',
  defaultValue: 'http://127.0.0.1:8765',
);

class ApiUrlNotifier extends Notifier<String> {
  @override
  String build() => defaultPeraApiUrl;
  void setUrl(String url) => state = url.trim();
}

final apiUrlProvider = NotifierProvider<ApiUrlNotifier, String>(
  ApiUrlNotifier.new,
);

// Can be overridden in tests with a fake PeraApi.
final apiOverrideProvider = Provider<PeraApi?>((ref) => null);

final apiProvider = Provider<PeraApi>((ref) {
  final custom = ref.watch(apiOverrideProvider);
  if (custom != null) return custom;
  return HttpPeraApi(ref.watch(apiUrlProvider));
});

class PeraWorkspaceState {
  final bool loading;
  final String? error;
  final HealthInfo? health;
  final List<CityNode> nodes;
  final List<RoadEdge> edges;
  final List<TollItem> tolls;
  final DashboardStats? stats;
  final String statsCategory;
  final RouteComparison? activeComparison;
  final String selectedCriterion;
  final List<RouteComparison> savedHistory;

  const PeraWorkspaceState({
    this.loading = false,
    this.error,
    this.health,
    this.nodes = const [],
    this.edges = const [],
    this.tolls = const [],
    this.stats,
    this.statsCategory = 'I',
    this.activeComparison,
    this.selectedCriterion = 'total_cost',
    this.savedHistory = const [],
  });

  List<CityNode> get capitals =>
      nodes.where((n) => n.isCapital).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  List<CityNode> get activeCapitals =>
      capitals.where((n) => n.active).toList();

  List<CityNode> get activeLocations =>
      nodes.where((n) => n.active).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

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
    RouteComparison? activeComparison,
    bool clearComparison = false,
    String? selectedCriterion,
    List<RouteComparison>? savedHistory,
  }) => PeraWorkspaceState(
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    health: health ?? this.health,
    nodes: nodes ?? this.nodes,
    edges: edges ?? this.edges,
    tolls: tolls ?? this.tolls,
    stats: stats ?? this.stats,
    statsCategory: statsCategory ?? this.statsCategory,
    activeComparison: clearComparison
        ? null
        : (activeComparison ?? this.activeComparison),
    selectedCriterion: selectedCriterion ?? this.selectedCriterion,
    savedHistory: savedHistory ?? this.savedHistory,
  );
}

class PeraController extends Notifier<PeraWorkspaceState> {
  @override
  PeraWorkspaceState build() {
    Future.microtask(refreshAll);
    return const PeraWorkspaceState(loading: true);
  }

  PeraApi get _api => ref.read(apiProvider);

  Future<void> refreshAll({String? statsCategory}) async {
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
      state = state.copyWith(
        loading: false,
        clearError: true,
        health: results[0] as HealthInfo,
        nodes: results[1] as List<CityNode>,
        edges: results[2] as List<RoadEdge>,
        tolls: results[3] as List<TollItem>,
        stats: results[4] as DashboardStats,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
    }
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
    state = state.copyWith(activeComparison: saved.asSaved(), clearError: true);
  }

  Future<RouteComparison?> compare({
    required String origin,
    required String destination,
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
    bool includeTrace = true,
  }) async {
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
      final updatedHistory = [
        cmp.asSaved(),
        ...state.savedHistory.take(7),
      ];
      state = state.copyWith(
        loading: false,
        activeComparison: cmp,
        savedHistory: updatedHistory,
      );
      // Refresh statistics quietly so query count updates in Dashboard
      unawaited(
        _api
            .getStatistics(category: state.statsCategory)
            .then<void>((s) {
              state = state.copyWith(stats: s);
            })
            .catchError((_) {}),
      );
      return cmp;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return null;
    }
  }

  Future<String?> initializeSession(
    String mode, {
    Map<String, dynamic>? payload,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _api.initializeSession(
        mode: mode,
        expectedRevision: state.health?.revisionNumber,
        confirmReset: true,
        payload: payload,
      );
      state = state.copyWith(clearComparison: true);
      await refreshAll();
      return null;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return e.toString();
    }
  }

  Future<String?> toggleEdgeActive(RoadEdge edge, {bool recalculate = false}) async {
    try {
      await _api.updateEdge(edge.id, {
        'active': !edge.active,
        'expected_revision': state.health?.revisionNumber,
      });
      await refreshAll();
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
      await refreshAll();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> mutate(Future<void> Function(int? rev) op) async {
    try {
      await op(state.health?.revisionNumber);
      await refreshAll();
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}

void unawaited(Future<void> f) {}

final peraControllerProvider =
    NotifierProvider<PeraController, PeraWorkspaceState>(PeraController.new);
