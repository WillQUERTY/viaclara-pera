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
    tollsByDepartment:
        ((j['bars_tolls_by_department']?['items'] as List?) ?? [])
            .map((e) => HistogramBin.fromJson(e))
            .toList(),
    costliestPopulation: j['bars_costliest_corridors']?['population'] ?? '',
    costliestCorridors:
        ((j['bars_costliest_corridors']?['items'] as List?) ?? [])
            .map((e) => CorridorCostBar.fromJson(e))
            .toList(),
    totalQueries: (j['query_stats']?['total_queries'] as num?)?.toInt() ?? 0,
    recentQueries: List<Map<String, dynamic>>.from(
      j['query_stats']?['recent'] ?? const [],
    ),
  );
}
