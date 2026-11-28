import 'package:latlong2/latlong.dart';

import 'network_models.dart';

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
