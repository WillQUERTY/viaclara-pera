import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/models.dart';

class PeraApiException implements Exception {
  final int? statusCode;
  final String message;
  const PeraApiException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

abstract class PeraApi {
  Future<HealthInfo> getHealth();
  Future<List<CityNode>> getNodes({bool onlyCapitals = false});
  Future<List<RoadEdge>> getEdges();
  Future<List<TollItem>> getTolls();
  Future<RouteComparison> compareRoutes({
    required String origin,
    required String destination,
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
    bool includeTrace = true,
  });
  Future<DashboardStats> getStatistics({String category = 'I'});
  Future<HealthInfo> initializeSession({
    required String mode,
    int? expectedRevision,
    bool confirmReset = true,
    Map<String, dynamic>? payload,
  });
  Future<void> createNode(Map<String, dynamic> body);
  Future<void> updateNode(String id, Map<String, dynamic> body);
  Future<void> deleteNode(String id, {int? expectedRevision});
  Future<void> createEdge(Map<String, dynamic> body);
  Future<void> updateEdge(String id, Map<String, dynamic> body);
  Future<void> deleteEdge(String id, {int? expectedRevision});
  Future<void> upsertToll(String edgeId, Map<String, dynamic> body);
  Future<void> deleteToll(String passageId, {int? expectedRevision});
  Future<Map<String, dynamic>> exportDataset();
  Future<ImportPreviewResult> previewImport(Map<String, dynamic> payload);
  Future<HealthInfo> commitImport(
    String candidateId, {
    int? expectedRevision,
    String? idempotencyKey,
  });
  Future<PilotCordialidadResult> getPilotCordialidad(
    String direction, {
    int? efficiencyMPerL,
    int? priceCentPerL,
  });
  void close() {}
}

class HttpPeraApi implements PeraApi {
  final String baseUrl;
  final http.Client _client;
  final bool _ownsClient;

  HttpPeraApi(this.baseUrl, {http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  @override
  void close() {
    if (_ownsClient) _client.close();
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final clean = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$clean$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() req,
  ) async {
    try {
      final res = await req().timeout(const Duration(seconds: 12));
      final bodyText = utf8.decode(res.bodyBytes);
      final dynamic decoded = bodyText.isEmpty ? {} : jsonDecode(bodyText);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded is Map<String, dynamic> ? decoded : {'data': decoded};
      }
      String msg = 'Error del servidor (HTTP ${res.statusCode})';
      if (decoded is Map<String, dynamic>) {
        msg = (decoded['error'] ?? decoded['detail'] ?? msg).toString();
      }
      throw PeraApiException(msg, statusCode: res.statusCode);
    } on PeraApiException {
      rethrow;
    } on TimeoutException {
      throw const PeraApiException(
        'Tiempo de espera agotado. Verifica que el servidor Python esté activo.',
      );
    } catch (_) {
      throw const PeraApiException(
        'No hay conexión con el backend PERA. Revisa la URL o el túnel adb reverse.',
      );
    }
  }

  static const _jsonHeaders = {
    'Content-Type': 'application/json; charset=utf-8',
  };

  @override
  Future<HealthInfo> getHealth() async =>
      HealthInfo.fromJson(await _send(() => _client.get(_uri('/api/v1/health'))));

  @override
  Future<List<CityNode>> getNodes({bool onlyCapitals = false}) async {
    final data = await _send(
      () => _client.get(
        _uri('/api/v1/nodes', {'only_capitals': '$onlyCapitals'}),
      ),
    );
    return ((data['items'] as List?) ?? [])
        .map((e) => CityNode.fromJson(e))
        .toList();
  }

  @override
  Future<List<RoadEdge>> getEdges() async {
    final data = await _send(() => _client.get(_uri('/api/v1/edges')));
    return ((data['items'] as List?) ?? [])
        .map((e) => RoadEdge.fromJson(e))
        .toList();
  }

  @override
  Future<List<TollItem>> getTolls() async {
    final data = await _send(() => _client.get(_uri('/api/v1/tolls')));
    return ((data['items'] as List?) ?? [])
        .map((e) => TollItem.fromJson(e))
        .toList();
  }

  @override
  Future<RouteComparison> compareRoutes({
    required String origin,
    required String destination,
    required int efficiencyMPerL,
    required int priceCentPerL,
    required String vehicleCategory,
    bool includeTrace = true,
  }) async {
    final data = await _send(
      () => _client.post(
        _uri('/api/v1/routes/compare'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'origin': origin,
          'destination': destination,
          'efficiency_m_per_l': efficiencyMPerL,
          'price_cent_per_l': priceCentPerL,
          'vehicle_category': vehicleCategory,
          'include_trace': includeTrace,
        }),
      ),
    );
    return RouteComparison.fromJson(data);
  }

  @override
  Future<DashboardStats> getStatistics({String category = 'I'}) async =>
      DashboardStats.fromJson(
        await _send(
          () => _client.get(_uri('/api/v1/statistics', {'category': category})),
        ),
      );

  @override
  Future<HealthInfo> initializeSession({
    required String mode,
    int? expectedRevision,
    bool confirmReset = true,
    Map<String, dynamic>? payload,
  }) async => HealthInfo.fromJson(
    await _send(
      () => _client.post(
        _uri('/api/v1/sessions/initialize'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'mode': mode,
          'expected_revision': expectedRevision,
          'confirm_reset': confirmReset,
          'payload': ?payload,
        }),
      ),
    ),
  );

  @override
  Future<void> createNode(Map<String, dynamic> body) async {
    await _send(
      () => _client.post(
        _uri('/api/v1/nodes'),
        headers: _jsonHeaders,
        body: jsonEncode(body),
      ),
    );
  }

  @override
  Future<void> updateNode(String id, Map<String, dynamic> body) async {
    await _send(
      () => _client.patch(
        _uri('/api/v1/nodes/$id'),
        headers: _jsonHeaders,
        body: jsonEncode(body),
      ),
    );
  }

  @override
  Future<void> deleteNode(String id, {int? expectedRevision}) async {
    await _send(
      () => _client.delete(
        _uri(
          '/api/v1/nodes/$id',
          expectedRevision == null
              ? null
              : {'expected_revision': '$expectedRevision'},
        ),
      ),
    );
  }

  @override
  Future<void> createEdge(Map<String, dynamic> body) async {
    await _send(
      () => _client.post(
        _uri('/api/v1/edges'),
        headers: _jsonHeaders,
        body: jsonEncode(body),
      ),
    );
  }

  @override
  Future<void> updateEdge(String id, Map<String, dynamic> body) async {
    await _send(
      () => _client.patch(
        _uri('/api/v1/edges/$id'),
        headers: _jsonHeaders,
        body: jsonEncode(body),
      ),
    );
  }

  @override
  Future<void> deleteEdge(String id, {int? expectedRevision}) async {
    await _send(
      () => _client.delete(
        _uri(
          '/api/v1/edges/$id',
          expectedRevision == null
              ? null
              : {'expected_revision': '$expectedRevision'},
        ),
      ),
    );
  }

  @override
  Future<void> upsertToll(String edgeId, Map<String, dynamic> body) async {
    await _send(
      () => _client.post(
        _uri('/api/v1/edges/$edgeId/tolls'),
        headers: _jsonHeaders,
        body: jsonEncode(body),
      ),
    );
  }

  @override
  Future<void> deleteToll(String passageId, {int? expectedRevision}) async {
    await _send(
      () => _client.delete(
        _uri(
          '/api/v1/tolls/$passageId',
          expectedRevision == null
              ? null
              : {'expected_revision': '$expectedRevision'},
        ),
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> exportDataset() =>
      _send(() => _client.get(_uri('/api/v1/datasets/export')));

  @override
  Future<ImportPreviewResult> previewImport(
    Map<String, dynamic> payload,
  ) async => ImportPreviewResult.fromJson(
    await _send(
      () => _client.post(
        _uri('/api/v1/imports/preview'),
        headers: _jsonHeaders,
        body: jsonEncode({'payload': payload}),
      ),
    ),
  );

  @override
  Future<HealthInfo> commitImport(
    String candidateId, {
    int? expectedRevision,
    String? idempotencyKey,
  }) async => HealthInfo.fromJson(
    await _send(
      () => _client.post(
        _uri('/api/v1/imports/$candidateId/commit'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'expected_revision': expectedRevision,
          'idempotency_key': ?idempotencyKey,
        }),
      ),
    ),
  );

  @override
  Future<PilotCordialidadResult> getPilotCordialidad(
    String direction, {
    int? efficiencyMPerL,
    int? priceCentPerL,
  }) async => PilotCordialidadResult.fromJson(
    await _send(
      () => _client.get(
        _uri('/api/v1/pilot/cordialidad/$direction', {
          if (efficiencyMPerL != null) 'm_per_l': '$efficiencyMPerL',
          if (priceCentPerL != null) 'cent_per_l': '$priceCentPerL',
        }),
      ),
    ),
  );
}
