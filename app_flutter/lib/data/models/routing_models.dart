import 'package:latlong2/latlong.dart';

import 'network_models.dart';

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
    efficiencyMPerL:
        (j['profile']?['efficiency_m_per_l'] as num?)?.toInt() ?? 12500,
    priceCentPerL:
        (j['profile']?['price_cent_per_l'] as num?)?.toInt() ?? 400000,
    distinctRouteCount: (j['distinct_route_count'] as num?)?.toInt() ?? 0,
    results: ((j['results'] as List?) ?? [])
        .map((r) => RouteOutcome.fromJson(r))
        .toList(),
  );
}
