import 'package:latlong2/latlong.dart';

LatLng lonLatToPoint(List<dynamic> xy) =>
    LatLng((xy[1] as num).toDouble(), (xy[0] as num).toDouble());

class HealthInfo {
  final String status;
  final String engineVersion;
  final String sessionMode;
  final String datasetId;
  final int revisionNumber;
  final String revisionId;
  final bool synchronized;
  final int activeNodes;
  final int activeCapitals;
  final int activeMunicipalities;
  final int roadConnectedCapitals;
  final int activeEdges;
  final int uniqueTollStations;

  const HealthInfo({
    required this.status,
    required this.engineVersion,
    required this.sessionMode,
    required this.datasetId,
    required this.revisionNumber,
    required this.revisionId,
    required this.synchronized,
    required this.activeNodes,
    required this.activeCapitals,
    this.activeMunicipalities = 0,
    required this.roadConnectedCapitals,
    required this.activeEdges,
    required this.uniqueTollStations,
  });

  factory HealthInfo.fromJson(Map<String, dynamic> j) {
    final nodes = (j['active_nodes'] as num?)?.toInt() ?? 0;
    final caps = (j['active_capitals'] as num?)?.toInt() ?? 0;
    return HealthInfo(
      status: j['status'] ?? 'unknown',
      engineVersion: j['engine_contract_version'] ?? '',
      sessionMode: j['session_mode'] ?? 'empty',
      datasetId: j['dataset_id'] ?? '',
      revisionNumber: (j['revision_number'] as num?)?.toInt() ?? 0,
      revisionId: j['revision_id'] ?? '',
      synchronized: j['synchronized'] == true,
      activeNodes: nodes,
      activeCapitals: caps,
      activeMunicipalities:
          (j['active_municipalities'] as num?)?.toInt() ??
          (nodes > caps ? nodes - caps : 0),
      roadConnectedCapitals: (j['road_connected_capitals'] as num?)?.toInt() ?? 0,
      activeEdges: (j['active_edges'] as num?)?.toInt() ?? 0,
      uniqueTollStations: (j['unique_toll_stations'] as num?)?.toInt() ?? 0,
    );
  }
}

class CityNode {
  final String id;
  final String name;
  final String department;
  final String divipolaCode;
  final String kind;
  final double lon;
  final double lat;
  final bool isCapital;
  final bool active;
  final bool roadConnected;

  const CityNode({
    required this.id,
    required this.name,
    required this.department,
    required this.divipolaCode,
    required this.kind,
    required this.lon,
    required this.lat,
    required this.isCapital,
    required this.active,
    required this.roadConnected,
  });

  factory CityNode.fromJson(Map<String, dynamic> j) => CityNode(
    id: j['id'],
    name: j['name'] ?? j['id'],
    department: j['department'] ?? '',
    divipolaCode: j['divipola_code'] ?? '',
    kind: j['kind'] ?? 'city',
    lon: (j['lon'] as num).toDouble(),
    lat: (j['lat'] as num).toDouble(),
    isCapital: j['is_capital'] == true,
    active: j['active'] != false,
    roadConnected: j['road_connected'] != false,
  );
}

class TollItem {
  final String passageId;
  final String stationId;
  final String edgeId;
  final String edgeName;
  final String name;
  final String department;
  final String source;
  final double? lon;
  final double? lat;
  final bool active;
  final Map<String, int> tariffsCopCent;

  const TollItem({
    required this.passageId,
    required this.stationId,
    required this.edgeId,
    required this.edgeName,
    required this.name,
    required this.department,
    required this.source,
    required this.lon,
    required this.lat,
    required this.active,
    required this.tariffsCopCent,
  });

  factory TollItem.fromJson(Map<String, dynamic> j) => TollItem(
    passageId: j['passage_id'],
    stationId: j['station_id'],
    edgeId: j['edge_id'] ?? '',
    edgeName: j['edge_name'] ?? '',
    name: j['name'] ?? '',
    department: j['department'] ?? '',
    source: j['source'] ?? '',
    lon: (j['lon'] as num?)?.toDouble(),
    lat: (j['lat'] as num?)?.toDouble(),
    active: j['active'] != false,
    tariffsCopCent: {
      for (final e in ((j['tariffs_cop_cent'] as Map?) ?? {}).entries)
        e.key.toString(): (e.value as num).toInt(),
    },
  );
}

class RoadEdge {
  final String id;
  final String from;
  final String to;
  final String name;
  final String corridorCode;
  final String source;
  final int distanceM;
  final int? durationS;
  final String tollCoverage;
  final bool unsupportedCostRule;
  final bool active;
  final List<TollItem> tolls;

  const RoadEdge({
    required this.id,
    required this.from,
    required this.to,
    required this.name,
    required this.corridorCode,
    required this.source,
    required this.distanceM,
    required this.durationS,
    required this.tollCoverage,
    required this.unsupportedCostRule,
    required this.active,
    required this.tolls,
  });

  factory RoadEdge.fromJson(Map<String, dynamic> j) => RoadEdge(
    id: j['id'],
    from: j['from'],
    to: j['to'],
    name: j['name'] ?? j['id'],
    corridorCode: j['corridor_code'] ?? '',
    source: j['source'] ?? '',
    distanceM: (j['distance_m'] as num).toInt(),
    durationS: (j['duration_s'] as num?)?.toInt(),
    tollCoverage: j['toll_coverage'] ?? 'unknown',
    unsupportedCostRule: j['unsupported_cost_rule'] == true,
    active: j['active'] != false,
    tolls: ((j['tolls'] as List?) ?? [])
        .map((t) => TollItem.fromJson({...t as Map<String, dynamic>, 'edge_id': j['id']}))
        .toList(),
  );
}

class RouteSegment {
  final String id;
  final String from;
  final String fromName;
  final String to;
  final String toName;
  final String name;
  final String corridorCode;
  final int distanceM;
  final int? durationS;
  final String source;
  final String tollCoverage;

  const RouteSegment({
    required this.id,
    required this.from,
    required this.fromName,
    required this.to,
    required this.toName,
    required this.name,
    required this.corridorCode,
    required this.distanceM,
    required this.durationS,
    required this.source,
    required this.tollCoverage,
  });

  factory RouteSegment.fromJson(Map<String, dynamic> j) => RouteSegment(
    id: j['id'],
    from: j['from'],
    fromName: j['from_name'] ?? j['from'],
    to: j['to'],
    toName: j['to_name'] ?? j['to'],
    name: j['name'] ?? j['id'],
    corridorCode: j['corridor_code'] ?? '',
    distanceM: (j['distance_m'] as num).toInt(),
    durationS: (j['duration_s'] as num?)?.toInt(),
    source: j['source'] ?? '',
    tollCoverage: j['toll_coverage'] ?? 'unknown',
  );
}

class ChargedToll {
  final String passageId;
  final String stationId;
  final String name;
  final String edgeId;
  final int amountCopCent;
  final String department;
  final String source;
  final double? lon;
  final double? lat;

  const ChargedToll({
    required this.passageId,
    required this.stationId,
    required this.name,
    required this.edgeId,
    required this.amountCopCent,
    required this.department,
    required this.source,
    required this.lon,
    required this.lat,
  });

  factory ChargedToll.fromJson(Map<String, dynamic> j) => ChargedToll(
    passageId: j['passage_id'] ?? '',
    stationId: j['station_id'] ?? '',
    name: j['name'] ?? '',
    edgeId: j['edge_id'] ?? '',
    amountCopCent: (j['amount_cop_cent'] as num).toInt(),
    department: j['department'] ?? '',
    source: j['source'] ?? '',
    lon: (j['lon'] as num?)?.toDouble(),
    lat: (j['lat'] as num?)?.toDouble(),
  );
}

class TraceStep {
  final int step;
  final String kind;
  final String nodeId;
  final String nodeName;
  final String edgeId;
  final int accumulatedWeight;

  const TraceStep({
    required this.step,
    required this.kind,
    required this.nodeId,
    required this.nodeName,
    required this.edgeId,
    required this.accumulatedWeight,
  });

  factory TraceStep.fromJson(Map<String, dynamic> j) => TraceStep(
    step: (j['step'] as num).toInt(),
    kind: j['kind'] ?? '',
    nodeId: j['node_id'] ?? '',
    nodeName: j['node_name'] ?? j['node_id'] ?? '',
    edgeId: j['edge_id'] ?? '',
    accumulatedWeight: (j['accumulated_weight'] as num).toInt(),
  );
}

class RouteOutcome {
  final String criterion;
  final String status;
  final String message;
  final List<String> nodeIds;
  final List<String> nodeNames;
  final List<String> edgeIds;
  final List<RouteSegment> edges;
  final List<ChargedToll> chargedTolls;
  final int distanceM;
  final int? durationS;
  final double? fuelLiters;
  final int? fuelCostCent;
  final int? tollCostCent;
  final int? totalCostCent;
  final int settledStates;
  final List<LatLng> coordinates;
  final bool schematic;
  final List<String> warnings;
  final bool traceTruncated;
  final List<TraceStep> trace;

  const RouteOutcome({
    required this.criterion,
    required this.status,
    required this.message,
    required this.nodeIds,
    required this.nodeNames,
    required this.edgeIds,
    required this.edges,
    required this.chargedTolls,
    required this.distanceM,
    required this.durationS,
    required this.fuelLiters,
    required this.fuelCostCent,
    required this.tollCostCent,
    required this.totalCostCent,
    required this.settledStates,
    required this.coordinates,
    required this.schematic,
    required this.warnings,
    required this.traceTruncated,
    required this.trace,
  });

  bool get hasPath => status == 'ok' || status == 'partial';

  factory RouteOutcome.fromJson(Map<String, dynamic> j) => RouteOutcome(
    criterion: j['criterion'],
    status: j['status'],
    message: j['message'] ?? '',
    nodeIds: List<String>.from(j['node_ids'] ?? const []),
    nodeNames: List<String>.from(j['node_names'] ?? const []),
    edgeIds: List<String>.from(j['edge_ids'] ?? const []),
    edges: ((j['edges'] as List?) ?? [])
        .map((e) => RouteSegment.fromJson(e))
        .toList(),
    chargedTolls: ((j['charged_tolls'] as List?) ?? [])
        .map((t) => ChargedToll.fromJson(t))
        .toList(),
    distanceM: (j['distance_m'] as num?)?.toInt() ?? 0,
    durationS: (j['duration_s'] as num?)?.toInt(),
    fuelLiters: (j['fuel_liters'] as num?)?.toDouble(),
    fuelCostCent: (j['fuel_cost_cent'] as num?)?.toInt(),
    tollCostCent: (j['toll_cost_cent'] as num?)?.toInt(),
    totalCostCent: (j['total_cost_cent'] as num?)?.toInt(),
    settledStates: (j['settled_states'] as num?)?.toInt() ?? 0,
    coordinates: ((j['coordinates'] as List?) ?? [])
        .map((p) => lonLatToPoint(p))
        .toList(),
    schematic: j['schematic'] == true,
    warnings: List<String>.from(j['warnings'] ?? const []),
    traceTruncated: j['trace_truncated'] == true,
    trace: ((j['trace'] as List?) ?? [])
        .map((ev) => TraceStep.fromJson(ev))
        .toList(),
  );
}

class RouteComparison {
  final String datasetId;
  final int revisionNumber;
  final String revisionId;
  final String engineVersion;
  final String calculatedAt;
  final CityNode origin;
  final CityNode destination;
  final String vehicleCategory;
  final int efficiencyMPerL;
  final int priceCentPerL;
  final int distinctRouteCount;
  final List<RouteOutcome> results;
  final bool isSavedSnapshot;

  const RouteComparison({
    required this.datasetId,
    required this.revisionNumber,
    required this.revisionId,
    required this.engineVersion,
    required this.calculatedAt,
    required this.origin,
    required this.destination,
    required this.vehicleCategory,
    required this.efficiencyMPerL,
    required this.priceCentPerL,
    required this.distinctRouteCount,
    required this.results,
    this.isSavedSnapshot = false,
  });

  RouteOutcome? byCriterion(String c) {
    for (final r in results) {
      if (r.criterion == c) return r;
    }
    return results.isNotEmpty ? results.first : null;
  }

  RouteComparison asSaved() => RouteComparison(
    datasetId: datasetId,
    revisionNumber: revisionNumber,
    revisionId: revisionId,
    engineVersion: engineVersion,
    calculatedAt: calculatedAt,
    origin: origin,
    destination: destination,
    vehicleCategory: vehicleCategory,
    efficiencyMPerL: efficiencyMPerL,
    priceCentPerL: priceCentPerL,
    distinctRouteCount: distinctRouteCount,
    results: results,
    isSavedSnapshot: true,
  );

  factory RouteComparison.fromJson(Map<String, dynamic> j) => RouteComparison(
    datasetId: j['dataset_id'] ?? '',
    revisionNumber: (j['revision_number'] as num?)?.toInt() ?? 0,
    revisionId: j['revision_id'] ?? '',
    engineVersion: j['engine_version'] ?? '',
    calculatedAt: j['calculated_at'] ?? '',
    origin: CityNode.fromJson(j['origin']),
    destination: CityNode.fromJson(j['destination']),
    vehicleCategory: j['profile']?['vehicle_category'] ?? 'I',
    efficiencyMPerL: (j['profile']?['efficiency_m_per_l'] as num?)?.toInt() ?? 12500,
    priceCentPerL: (j['profile']?['price_cent_per_l'] as num?)?.toInt() ?? 400000,
    distinctRouteCount: (j['distinct_route_count'] as num?)?.toInt() ?? 0,
    results: ((j['results'] as List?) ?? [])
        .map((r) => RouteOutcome.fromJson(r))
        .toList(),
  );
}

class HistogramBin {
  final String label;
  final int count;
  const HistogramBin({required this.label, required this.count});
  factory HistogramBin.fromJson(Map<String, dynamic> j) => HistogramBin(
    label: j['label'] ?? '',
    count: (j['count'] as num?)?.toInt() ?? 0,
  );
}

class MetricDistribution {
  final String population;
  final String unit;
  final int count;
  final int excludedNull;
  final double? min;
  final double? max;
  final double? mean;
  final double? median;
  final double? stdev;
  final List<HistogramBin> histogram;

  const MetricDistribution({
    required this.population,
    required this.unit,
    required this.count,
    required this.excludedNull,
    required this.min,
    required this.max,
    required this.mean,
    required this.median,
    required this.stdev,
    required this.histogram,
  });

  factory MetricDistribution.fromJson(Map<String, dynamic> j) =>
      MetricDistribution(
        population: j['population'] ?? '',
        unit: j['unit'] ?? '',
        count: (j['count'] as num?)?.toInt() ?? 0,
        excludedNull: (j['excluded_null'] as num?)?.toInt() ?? 0,
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
        mean: (j['mean'] as num?)?.toDouble(),
        median: (j['median'] as num?)?.toDouble(),
        stdev: (j['stdev'] as num?)?.toDouble(),
        histogram: ((j['histogram'] as List?) ?? [])
            .map((b) => HistogramBin.fromJson(b))
            .toList(),
      );
}

class CorridorCostBar {
  final String label;
  final String corridor;
  final double tollCop;
  final double distanceKm;
  final int tollsCount;

  const CorridorCostBar({
    required this.label,
    required this.corridor,
    required this.tollCop,
    required this.distanceKm,
    required this.tollsCount,
  });

  factory CorridorCostBar.fromJson(Map<String, dynamic> j) => CorridorCostBar(
    label: j['label'] ?? '',
    corridor: j['corridor'] ?? '',
    tollCop: (j['toll_cop'] as num?)?.toDouble() ?? 0,
    distanceKm: (j['distance_km'] as num?)?.toDouble() ?? 0,
    tollsCount: (j['tolls_count'] as num?)?.toInt() ?? 0,
  );
}

class DashboardStats {
  final String datasetId;
  final int revisionNumber;
  final String revisionId;
  final String generatedAt;
  final String category;
  final Map<String, dynamic> networkSummary;
  final MetricDistribution distanceStats;
  final MetricDistribution tollStats;
  final String deptPopulation;
  final List<HistogramBin> tollsByDepartment;
  final String costliestPopulation;
  final List<CorridorCostBar> costliestCorridors;
  final int totalQueries;
  final List<Map<String, dynamic>> recentQueries;

  const DashboardStats({
    required this.datasetId,
    required this.revisionNumber,
    required this.revisionId,
    required this.generatedAt,
    required this.category,
    required this.networkSummary,
    required this.distanceStats,
    required this.tollStats,
    required this.deptPopulation,
    required this.tollsByDepartment,
    required this.costliestPopulation,
    required this.costliestCorridors,
    required this.totalQueries,
    required this.recentQueries,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
    datasetId: j['dataset_id'] ?? '',
    revisionNumber: (j['revision_number'] as num?)?.toInt() ?? 0,
    revisionId: j['revision_id'] ?? '',
    generatedAt: j['generated_at'] ?? '',
    category: j['vehicle_category'] ?? 'I',
    networkSummary: Map<String, dynamic>.from(j['network_summary'] ?? {}),
    distanceStats: MetricDistribution.fromJson(j['distance_stats'] ?? {}),
    tollStats: MetricDistribution.fromJson(j['toll_stats'] ?? {}),
    deptPopulation: j['bars_tolls_by_department']?['population'] ?? '',
    tollsByDepartment: ((j['bars_tolls_by_department']?['items'] as List?) ?? [])
        .map((e) => HistogramBin.fromJson(e))
        .toList(),
    costliestPopulation: j['bars_costliest_corridors']?['population'] ?? '',
    costliestCorridors: ((j['bars_costliest_corridors']?['items'] as List?) ?? [])
        .map((e) => CorridorCostBar.fromJson(e))
        .toList(),
    totalQueries: (j['query_stats']?['total_queries'] as num?)?.toInt() ?? 0,
    recentQueries: List<Map<String, dynamic>>.from(
      j['query_stats']?['recent'] ?? const [],
    ),
  );
}

class ImportPreviewResult {
  final String candidateId;
  final int baseRevision;
  final String contentSha256;
  final bool valid;
  final List<String> errors;
  final int nodesCount;
  final int edgesCount;
  final int tollsCount;

  const ImportPreviewResult({
    required this.candidateId,
    required this.baseRevision,
    required this.contentSha256,
    required this.valid,
    required this.errors,
    required this.nodesCount,
    required this.edgesCount,
    required this.tollsCount,
  });

  factory ImportPreviewResult.fromJson(Map<String, dynamic> j) {
    final rep = (j['report'] as Map<String, dynamic>?) ?? {};
    return ImportPreviewResult(
      candidateId: j['candidate_id'] ?? '',
      baseRevision: (j['base_revision'] as num?)?.toInt() ?? 0,
      contentSha256: j['content_sha256'] ?? '',
      valid: j['valid'] == true,
      errors: List<String>.from(rep['errors'] ?? const []),
      nodesCount: (rep['nodes_count'] as num?)?.toInt() ?? 0,
      edgesCount: (rep['edges_count'] as num?)?.toInt() ?? 0,
      tollsCount: (rep['tolls_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class PilotCordialidadResult {
  final String direction;
  final String revision;
  final String reviewDate;
  final int distanceM;
  final int durationS;
  final double modelKmh;
  final int tollTotalCent;
  final int? fuelCent;
  final int? totalCent;
  final double? litres;
  final List<LatLng> coordinates;
  final List<Map<String, dynamic>> tolls;

  const PilotCordialidadResult({
    required this.direction,
    required this.revision,
    required this.reviewDate,
    required this.distanceM,
    required this.durationS,
    required this.modelKmh,
    required this.tollTotalCent,
    required this.fuelCent,
    required this.totalCent,
    required this.litres,
    required this.coordinates,
    required this.tolls,
  });

  factory PilotCordialidadResult.fromJson(Map<String, dynamic> j) =>
      PilotCordialidadResult(
        direction: j['direction'] ?? 'ida',
        revision: j['revision'] ?? '',
        reviewDate: j['review_date'] ?? '',
        distanceM: (j['distance_m'] as num).toInt(),
        durationS: (j['metrics']?['duration_s'] as num?)?.toInt() ?? 0,
        modelKmh: (j['metrics']?['model_kmh'] as num?)?.toDouble() ?? 0,
        tollTotalCent: (j['toll_total_cent'] as num).toInt(),
        fuelCent: (j['metrics']?['fuel_cent'] as num?)?.toInt(),
        totalCent: (j['metrics']?['total_cent'] as num?)?.toInt(),
        litres: (j['metrics']?['litres'] as num?)?.toDouble(),
        coordinates: ((j['coordinates'] as List?) ?? [])
            .map((p) => lonLatToPoint(p))
            .toList(),
        tolls: List<Map<String, dynamic>>.from(j['tolls'] ?? const []),
      );
}
