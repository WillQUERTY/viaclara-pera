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
      roadConnectedCapitals:
          (j['road_connected_capitals'] as num?)?.toInt() ?? 0,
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
        .map(
          (t) => TollItem.fromJson({
            ...t as Map<String, dynamic>,
            'edge_id': j['id'],
          }),
        )
        .toList(),
  );
}
