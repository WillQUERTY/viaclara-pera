import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../data/models/models.dart';

class GraphCanvasPainter extends CustomPainter {
  final List<CityNode> nodes;
  final List<RoadEdge> edges;
  final Set<String> visitedNodes;
  final Set<String> relaxedEdges;
  final Set<String> finalPathEdges;
  final Set<String> finalPathNodes;
  final List<String> finalPathOrdered;
  final String? currentNodeId;
  final String? originId;
  final String? destId;

  static const _majorLabels = {
    'bogota',
    'medellin',
    'cali',
    'barranquilla',
    'cartagena',
    'valledupar',
    'bucaramanga',
    'pasto',
    'villavicencio',
    'san_andres',
    'leticia',
  };

  GraphCanvasPainter({
    required this.nodes,
    required this.edges,
    required this.visitedNodes,
    required this.relaxedEdges,
    required this.finalPathEdges,
    required this.finalPathNodes,
    required this.finalPathOrdered,
    required this.currentNodeId,
    required this.originId,
    required this.destId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (nodes.isEmpty) return;
    final mainland = nodes.where((n) => n.lon > -79.5 && n.lat > -2.0).toList();
    final refNodes = mainland.length >= 2 ? mainland : nodes;
    double minLon = refNodes.first.lon, maxLon = refNodes.first.lon;
    double minLat = refNodes.first.lat, maxLat = refNodes.first.lat;
    for (final n in refNodes) {
      minLon = math.min(minLon, n.lon);
      maxLon = math.max(maxLon, n.lon);
      minLat = math.min(minLat, n.lat);
      maxLat = math.max(maxLat, n.lat);
    }
    final lonSpan = math.max(0.5, maxLon - minLon);
    final latSpan = math.max(0.5, maxLat - minLat);
    const padX = 34.0;
    const padY = 26.0;

    Offset project(CityNode n) {
      final nx = ((n.lon - minLon) / lonSpan).clamp(0.0, 1.0);
      final ny = 1.0 - ((n.lat - minLat) / latSpan).clamp(0.0, 1.0);
      return Offset(
        padX + nx * (size.width - 2 * padX),
        padY + ny * (size.height - 2 * padY),
      );
    }

    final posMap = {for (final n in nodes) n.id: project(n)};
    final denseGraph = nodes.length > 80;

    final labeledPathNodes = <String>{};
    if (finalPathOrdered.length <= 6) {
      labeledPathNodes.addAll(finalPathOrdered);
    } else {
      labeledPathNodes.add(finalPathOrdered.first);
      labeledPathNodes.add(finalPathOrdered.last);
      final stride = (finalPathOrdered.length / 4).ceil();
      for (int i = stride; i < finalPathOrdered.length - 1; i += stride) {
        labeledPathNodes.add(finalPathOrdered[i]);
      }
    }

    final baseEdgePaint = Paint()
      ..color = Colors.white.withValues(alpha: denseGraph ? 0.16 : 0.14)
      ..strokeWidth = denseGraph ? 0.85 : 1.1;
    final inactivePaint = Paint()
      ..color = const Color(0xffef4444)
      ..strokeWidth = 2.2;
    final relaxedPaint = Paint()
      ..color = const Color(0xfff59e0b).withValues(alpha: 0.85)
      ..strokeWidth = denseGraph ? 1.8 : 2.3;
    final pathPaint = Paint()
      ..color = const Color(0xff2dd4bf)
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;

    for (final e in edges) {
      final a = posMap[e.from];
      final b = posMap[e.to];
      if (a == null || b == null) continue;
      if (!e.active) {
        canvas.drawLine(a, b, inactivePaint);
      } else if (finalPathEdges.contains(e.id)) {
        canvas.drawLine(a, b, pathPaint);
      } else if (relaxedEdges.contains(e.id)) {
        canvas.drawLine(a, b, relaxedPaint);
      } else {
        canvas.drawLine(a, b, baseEdgePaint);
      }
    }

    for (final n in nodes) {
      final p = posMap[n.id]!;
      final isEndpoint = n.id == originId || n.id == destId;
      final isCurrent = n.id == currentNodeId;
      final onFinal = finalPathNodes.contains(n.id);

      if (isEndpoint || isCurrent) {
        canvas.drawCircle(
          p,
          12,
          Paint()
            ..color =
                (isCurrent ? const Color(0xfff59e0b) : const Color(0xff2dd4bf))
                    .withValues(alpha: 0.25),
        );
      }

      Color fill = n.isCapital
          ? Colors.white.withValues(alpha: 0.72)
          : Colors.white.withValues(alpha: denseGraph ? 0.34 : 0.25);
      double radius = n.isCapital ? 3.5 : (denseGraph ? 1.7 : 2.3);
      if (!n.active) {
        fill = const Color(0xffef4444);
      } else if (isEndpoint) {
        fill = const Color(0xff2dd4bf);
        radius = 6.2;
      } else if (isCurrent) {
        fill = const Color(0xfff59e0b);
        radius = 5.6;
      } else if (onFinal) {
        fill = const Color(0xff5eead4);
        radius = denseGraph ? 3.6 : 5.0;
      } else if (visitedNodes.contains(n.id)) {
        fill = const Color(0xff38bdf8);
        radius = denseGraph ? 2.8 : 4.6;
      }
      canvas.drawCircle(p, radius, Paint()..color = fill);
    }

    // Priority label pass with bounding-box collision avoidance
    final placedRects = <Rect>[];
    final labelQueue = <CityNode>[
      for (final n in nodes)
        if (n.id == originId || n.id == destId) n,
      for (final n in nodes)
        if (_majorLabels.contains(n.id) && n.id != originId && n.id != destId)
          n,
      for (final n in nodes)
        if (labeledPathNodes.contains(n.id) &&
            n.id != originId &&
            n.id != destId &&
            !_majorLabels.contains(n.id))
          n,
    ];

    for (final n in labelQueue) {
      final p = posMap[n.id]!;
      final isEndpoint = n.id == originId || n.id == destId;
      final onFinal = finalPathNodes.contains(n.id);
      final shortName = n.name.split(',').first.split('(').first.trim();
      final tp = TextPainter(
        text: TextSpan(
          text: shortName,
          style: TextStyle(
            color: isEndpoint
                ? Colors.white
                : (onFinal
                      ? const Color(0xff99f6e4)
                      : Colors.white.withValues(alpha: 0.68)),
            fontSize: isEndpoint ? 10.5 : 8.8,
            fontWeight: isEndpoint || onFinal
                ? FontWeight.w800
                : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final candidates = <Offset>[
        if (n.id == 'san_andres') Offset(p.dx - 6, p.dy + 8),
        if (n.id == 'barranquilla')
          Offset(p.dx - tp.width * 0.55, p.dy - tp.height - 10),
        if (n.id == 'cartagena' || n.id == 'cali' || n.id == 'medellin')
          Offset(p.dx - tp.width - 8, p.dy - tp.height / 2),
        Offset(p.dx + 8, p.dy - tp.height / 2),
        Offset(p.dx - tp.width - 8, p.dy - tp.height / 2),
        Offset(p.dx - tp.width / 2, p.dy - tp.height - 8),
        Offset(p.dx - tp.width / 2, p.dy + 8),
      ];

      Offset? chosen;
      Rect? chosenRect;
      for (final raw in candidates) {
        final dx = raw.dx.clamp(4.0, size.width - tp.width - 4);
        final dy = raw.dy.clamp(4.0, size.height - tp.height - 4);
        final rect = Rect.fromLTWH(dx, dy, tp.width, tp.height).inflate(2.0);
        if (!placedRects.any((r) => r.overlaps(rect))) {
          chosen = Offset(dx, dy);
          chosenRect = rect;
          break;
        }
      }
      if (chosen == null && isEndpoint) {
        final dx = (p.dx + 8).clamp(4.0, size.width - tp.width - 4);
        final dy = (p.dy - tp.height / 2).clamp(
          4.0,
          size.height - tp.height - 4,
        );
        chosen = Offset(dx, dy);
        chosenRect = Rect.fromLTWH(dx, dy, tp.width, tp.height).inflate(2.0);
      }
      if (chosen != null && chosenRect != null) {
        placedRects.add(chosenRect);
        tp.paint(canvas, chosen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant GraphCanvasPainter old) => true;
}
