import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/ride_state.dart';
import '../../models/road_network.dart';
import '../../models/waypoint.dart';

/// Cache objek geometri & tipografi berbiaya tinggi ([ui.PathMetric], [TextPainter])
/// agar lapisan animasi 60fps di [RoadMapPainter] tidak melakukan alokasi ulang tiap frame.
class RoadMapRenderCache {
  RoadNetworkMap? _lastMap;
  RidingPalette? _lastPalette;
  AStarResult? _lastResult;
  Waypoint? _lastSelectedWaypoint;

  final List<_TrafficTrack> _congestedTracks = [];

  ui.Path? optimalPath;
  ui.PathMetric? optimalMetric;

  ui.Path? alternativePath;
  Offset? alternativeMidpoint;
  TextPainter? alternativeDiffPainter;

  TextPainter? selectedWaypointPainter;

  void sync({
    required RoadNetworkMap map,
    required RidingPalette palette,
    required AStarResult? result,
    required Waypoint? selectedWaypoint,
  }) {
    if (!identical(_lastMap, map) || _lastPalette != palette) {
      _lastMap = map;
      _rebuildCongestedTracks(map, palette);
    }

    if (!identical(_lastResult, result) || _lastPalette != palette) {
      _lastResult = result;
      _rebuildResultPaths(map, palette, result);
    }

    if (_lastSelectedWaypoint?.id != selectedWaypoint?.id ||
        _lastPalette != palette) {
      _lastSelectedWaypoint = selectedWaypoint;
      _rebuildSelectedPainter(selectedWaypoint);
    }

    _lastPalette = palette;
  }

  void _rebuildCongestedTracks(RoadNetworkMap map, RidingPalette palette) {
    _congestedTracks.clear();
    for (final edge in map.edges) {
      if (edge.traffic != RoadTraffic.padat &&
          edge.traffic != RoadTraffic.sedang) {
        continue;
      }
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;

      final p = _buildSingleEdgePath(edge, a, b);
      final metrics = p.computeMetrics().toList();
      if (metrics.isEmpty || metrics.first.length <= 0) continue;

      _congestedTracks.add(
        _TrafficTrack(
          metric: metrics.first,
          color: edge.traffic == RoadTraffic.padat
              ? palette.mapCongestionHigh
              : palette.mapCongestionMedium,
          isHigh: edge.traffic == RoadTraffic.padat,
        ),
      );
    }
  }

  void _rebuildResultPaths(
    RoadNetworkMap map,
    RidingPalette palette,
    AStarResult? result,
  ) {
    optimalPath = null;
    optimalMetric = null;
    alternativePath = null;
    alternativeMidpoint = null;
    alternativeDiffPainter = null;

    if (result == null || !result.found || result.edgePath.isEmpty) return;

    final opt = _buildPathFromNodesEdges(map, result.nodePath, result.edgePath);
    final optMetrics = opt.computeMetrics().toList();
    if (optMetrics.isNotEmpty && optMetrics.first.length > 0) {
      optimalPath = opt;
      optimalMetric = optMetrics.first;
    }

    if (result.hasAlternative) {
      final alt = _buildPathFromNodesEdges(
        map,
        result.alternativeNodePath,
        result.alternativeEdgePath,
      );
      final altMetrics = alt.computeMetrics().toList();
      if (altMetrics.isNotEmpty && altMetrics.first.length > 0) {
        alternativePath = alt;
        alternativeMidpoint = altMetrics.first
            .getTangentForOffset(altMetrics.first.length * 0.5)
            ?.position;

        final altMin = result.alternativeEstimatedMinutes;
        if (altMidpointValid && altMin != null) {
          final diffMin = (altMin - result.metrics.estimatedMinutes)
              .round()
              .clamp(1, 99);
          alternativeDiffPainter = TextPainter(
            text: TextSpan(
              text: '+$diffMin mnt',
              style: TextStyle(
                fontFamily: 'SpaceGrotesk',
                color: palette.textPrimary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
        }
      }
    }
  }

  bool get altMidpointValid => alternativeMidpoint != null;

  void _rebuildSelectedPainter(Waypoint? wp) {
    if (wp == null) {
      selectedWaypointPainter = null;
      return;
    }
    selectedWaypointPainter = TextPainter(
      text: TextSpan(
        text: wp.name,
        style: const TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 12.0,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: -0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }
}

class _TrafficTrack {
  const _TrafficTrack({
    required this.metric,
    required this.color,
    required this.isHigh,
  });

  final ui.PathMetric metric;
  final Color color;
  final bool isHigh;
}

ui.Path _buildSingleEdgePath(RoadEdge edge, Offset a, Offset b) {
  final p = ui.Path()..moveTo(a.dx, a.dy);
  if (edge.controlPoint != null) {
    p.quadraticBezierTo(
      edge.controlPoint!.dx,
      edge.controlPoint!.dy,
      b.dx,
      b.dy,
    );
  } else {
    p.lineTo(b.dx, b.dy);
  }
  return p;
}

ui.Path _buildPathFromNodesEdges(
  RoadNetworkMap map,
  List<String> nodePath,
  List<String> edgePath,
) {
  final path = ui.Path();
  if (nodePath.isEmpty) return path;
  final origin = map.nodeById(nodePath.first);
  if (origin == null) return path;

  path.moveTo(origin.position.dx, origin.position.dy);
  for (int i = 0; i < edgePath.length && i + 1 < nodePath.length; i++) {
    final edge = map.edgeById(edgePath[i]);
    final toNode = map.nodeById(nodePath[i + 1]);
    if (edge == null || toNode == null) continue;
    if (edge.controlPoint != null) {
      path.quadraticBezierTo(
        edge.controlPoint!.dx,
        edge.controlPoint!.dy,
        toNode.position.dx,
        toNode.position.dy,
      );
    } else {
      path.lineTo(toNode.position.dx, toNode.position.dy);
    }
  }
  return path;
}

void _drawDashedPath(
  Canvas canvas,
  ui.Path source,
  Paint paint, {
  required double dashLength,
  required double gapLength,
}) {
  final cycle = dashLength + gapLength;
  for (final metric in source.computeMetrics()) {
    double distance = 0.0;
    while (distance < metric.length) {
      final end = math.min(distance + dashLength, metric.length);
      if (end > distance) {
        canvas.drawPath(metric.extractPath(distance, end), paint);
      }
      distance += cycle;
    }
  }
}

/// Lapisan dasar kartografi kota statis yang di-cache via [RepaintBoundary].
/// Hanya menggambar ulang bila struktur jaringan jalan, waypoint terpilih, atau tema berubah
/// sehingga animasi 60fps di lapisan atas berjalan ringan tanpa beban CPU berlebih.
class StaticRoadMapPainter extends CustomPainter {
  const StaticRoadMapPainter({
    required this.palette,
    required this.map,
    required this.waypoints,
    required this.selectedWaypointId,
    required this.customWaypoint,
  });

  final RidingPalette palette;
  final RoadNetworkMap map;
  final List<Waypoint> waypoints;
  final String? selectedWaypointId;
  final Waypoint? customWaypoint;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Latar dasar & kisi blok kartografi ultra-halus.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = palette.mapGround,
    );

    _paintUrbanGridAtmosphere(canvas, size);
    _paintGeographicDecor(canvas);
    _paintCommuterRailCorridor(canvas);
    _paintStaticRoadNetwork(canvas);
    _paintStaticWaypoints(canvas);
  }

  void _paintUrbanGridAtmosphere(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = palette.textMuted.withValues(
        alpha: palette.isDark ? 0.05 : 0.045,
      )
      ..strokeWidth = 1.0;

    for (double x = 140; x < size.width; x += 140) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 140; y < size.height; y += 140) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _paintGeographicDecor(Canvas canvas) {
    // Sungai utama melengkung & anak kanal perkotaan.
    if (map.riverPath.length >= 2) {
      final river = ui.Path()
        ..moveTo(map.riverPath.first.dx, map.riverPath.first.dy);
      for (int i = 0; i < map.riverPath.length - 1; i++) {
        final curr = map.riverPath[i];
        final next = map.riverPath[i + 1];
        final mid = Offset((curr.dx + next.dx) / 2, (curr.dy + next.dy) / 2);
        river.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
      }
      river.lineTo(map.riverPath.last.dx, map.riverPath.last.dy);

      canvas.drawPath(
        river,
        Paint()
          ..color = palette.mapRiver.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 66
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        river,
        Paint()
          ..color = palette.mapRiver
          ..style = PaintingStyle.stroke
          ..strokeWidth = 44
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

      // Kanal sekunder menyambung kawasan pesisir utara-barat.
      final canal = ui.Path()
        ..moveTo(220, 320)
        ..quadraticBezierTo(620, 420, 980, 620)
        ..quadraticBezierTo(1180, 740, 1280, 760);
      canvas.drawPath(
        canal,
        Paint()
          ..color = palette.mapRiver.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22
          ..strokeCap = StrokeCap.round,
      );
    }

    // Taman kota & gugus blok bangunan urban.
    final parkPaint = Paint()..color = palette.mapPark;
    final treePaint = Paint()
      ..color = palette.statusSuccess.withValues(
        alpha: palette.isDark ? 0.25 : 0.18,
      );
    final parkTrailPaint = Paint()
      ..color = Colors.white.withValues(alpha: palette.isDark ? 0.10 : 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final buildingShadowPaint = Paint()..color = palette.mapBuildingShadow;
    final buildingPaint = Paint()..color = palette.mapBuilding;

    for (final item in map.parksAndBlocks) {
      final rrect = RRect.fromRectAndRadius(
        item.rect,
        Radius.circular(item.cornerRadius),
      );
      if (item.isPark) {
        canvas.drawRRect(rrect, parkPaint);
        canvas.drawOval(
          Rect.fromCenter(
            center: item.rect.center,
            width: item.rect.width * 0.56,
            height: item.rect.height * 0.42,
          ),
          parkTrailPaint,
        );
        canvas.drawCircle(
          item.rect.center.translate(-22, -10),
          18,
          treePaint,
        );
        canvas.drawCircle(
          item.rect.center.translate(24, 14),
          14,
          treePaint,
        );
      } else {
        canvas.drawRRect(rrect.shift(const Offset(3, 4)), buildingShadowPaint);
        canvas.drawRRect(rrect, buildingPaint);
      }
    }

    // Alun-alun taman tengah di Bundaran Senayan.
    final rbNode = map.nodeById('n_rb_n');
    final rbSouth = map.nodeById('n_rb_s');
    if (rbNode != null && rbSouth != null) {
      final center = Offset(
        (rbNode.position.dx + rbSouth.position.dx) / 2,
        (rbNode.position.dy + rbSouth.position.dy) / 2,
      );
      canvas.drawCircle(center, 44, parkPaint);
      canvas.drawCircle(center, 18, Paint()..color = palette.mapRiver);
    }

    // Label distrik kartografi halus.
    for (final district in map.districts) {
      final tp = TextPainter(
        text: TextSpan(
          text: district.title,
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 3.2,
            color: palette.mapDistrictLabel,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        district.position - Offset(tp.width / 2, tp.height / 2),
      );
    }
  }

  void _paintCommuterRailCorridor(Canvas canvas) {
    final railPath = ui.Path()
      ..moveTo(520, 420)
      ..quadraticBezierTo(1060, 510, 1460, 460)
      ..quadraticBezierTo(1560, 740, 1490, 960)
      ..quadraticBezierTo(1580, 1280, 1780, 1520);

    canvas.drawPath(
      railPath,
      Paint()
        ..color = palette.textMuted.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );
    _drawDashedPath(
      canvas,
      railPath,
      Paint()
        ..color = palette.cardBg.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
      dashLength: 7,
      gapLength: 7,
    );
  }

  void _paintStaticRoadNetwork(Canvas canvas) {
    // Pass 0: Bayangan jalan layang/tol.
    for (final edge in map.edges) {
      if (edge.roadClass != RoadClass.expressway) continue;
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;
      canvas.drawPath(
        _buildSingleEdgePath(edge, a, b).shift(const Offset(0, 4)),
        Paint()
          ..color = Colors.black.withValues(alpha: palette.isDark ? 0.34 : 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Pass 1: Bingkai (casing) luar ruas jalan.
    for (final edge in map.edges) {
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;

      final casingWidth = switch (edge.roadClass) {
        RoadClass.expressway => 21.0,
        RoadClass.arterial => 16.0,
        RoadClass.avenue => 12.0,
        RoadClass.street => 8.6,
      };
      final casingColor = edge.roadClass == RoadClass.expressway
          ? palette.mapExpresswayCasing
          : palette.mapRoadCasing;

      canvas.drawPath(
        _buildSingleEdgePath(edge, a, b),
        Paint()
          ..color = casingColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = casingWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Pass 2: Permukaan jalan, markah tengah, serta dasar status macet/blokade.
    for (final edge in map.edges) {
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;

      final roadPath = _buildSingleEdgePath(edge, a, b);
      final innerWidth = switch (edge.roadClass) {
        RoadClass.expressway => 15.0,
        RoadClass.arterial => 11.5,
        RoadClass.avenue => 8.2,
        RoadClass.street => 5.6,
      };

      final roadColor = switch (edge.roadClass) {
        RoadClass.expressway => palette.mapExpressway,
        RoadClass.arterial => palette.mapHighway,
        RoadClass.avenue || RoadClass.street => palette.mapRoad,
      };

      canvas.drawPath(
        roadPath,
        Paint()
          ..color = roadColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = innerWidth
          ..strokeCap = StrokeCap.round,
      );

      if (edge.roadClass == RoadClass.expressway &&
          edge.traffic != RoadTraffic.blocked) {
        _drawDashedPath(
          canvas,
          roadPath,
          Paint()
            ..color = palette.mapExpresswayCasing.withValues(alpha: 0.72)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
          dashLength: 14,
          gapLength: 12,
        );
      } else if (edge.roadClass == RoadClass.arterial &&
          edge.traffic != RoadTraffic.blocked) {
        _drawDashedPath(
          canvas,
          roadPath,
          Paint()
            ..color = palette.mapHighwayCenter.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
          dashLength: 10,
          gapLength: 10,
        );
      }

      if (edge.traffic == RoadTraffic.sedang) {
        canvas.drawPath(
          roadPath,
          Paint()
            ..color = palette.mapCongestionMedium.withValues(alpha: 0.34)
            ..style = PaintingStyle.stroke
            ..strokeWidth = innerWidth * 0.62
            ..strokeCap = StrokeCap.round,
        );
      } else if (edge.traffic == RoadTraffic.padat) {
        canvas.drawPath(
          roadPath,
          Paint()
            ..color = palette.mapCongestionHigh.withValues(alpha: 0.52)
            ..style = PaintingStyle.stroke
            ..strokeWidth = innerWidth * 0.68
            ..strokeCap = StrokeCap.round,
        );
      } else if (edge.traffic == RoadTraffic.blocked) {
        _drawDashedPath(
          canvas,
          roadPath,
          Paint()
            ..color = palette.statusDanger.withValues(alpha: 0.78)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
          dashLength: 7,
          gapLength: 7,
        );
        final mid = edge.midpoint(a, b);
        canvas.drawCircle(mid, 9.5, Paint()..color = palette.cardBg);
        canvas.drawCircle(mid, 8.0, Paint()..color = palette.statusDanger);
        final xPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          mid + const Offset(-3, -3),
          mid + const Offset(3, 3),
          xPaint,
        );
        canvas.drawLine(
          mid + const Offset(-3, 3),
          mid + const Offset(3, -3),
          xPaint,
        );
      }
    }

    // Pass 3: Label nama jalan utama (dieksekusi 1x di cache statis).
    final labeledNames = <String>{};
    for (final edge in map.edges) {
      if (edge.roadClass != RoadClass.expressway &&
          edge.roadClass != RoadClass.arterial) {
        continue;
      }
      if (edge.lengthUnits < 165 || !labeledNames.add(edge.roadName)) {
        continue;
      }
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;
      _paintRoadNameTag(canvas, edge.midpoint(a, b), edge.roadName, edge.roadClass);
    }

    // Pass 4: Simpul persimpangan jalan.
    for (final node in map.nodes) {
      final r = node.isMajorIntersection ? 5.4 : 3.6;
      canvas.drawCircle(
        node.position,
        r + 1.5,
        Paint()..color = palette.mapRoadCasing,
      );
      canvas.drawCircle(
        node.position,
        r,
        Paint()..color = palette.mapHighway,
      );
      if (node.isMajorIntersection) {
        canvas.drawCircle(
          node.position,
          2.0,
          Paint()..color = palette.mapHighwayCenter.withValues(alpha: 0.45),
        );
      }
    }
  }

  void _paintRoadNameTag(
    Canvas canvas,
    Offset center,
    String roadName,
    RoadClass roadClass,
  ) {
    final isExp = roadClass == RoadClass.expressway;
    final painter = TextPainter(
      text: TextSpan(
        text: roadName,
        style: TextStyle(
          fontFamily: 'Satoshi',
          color: isExp
              ? (palette.isDark
                    ? const Color(0xFFFDE68A)
                    : const Color(0xFF92400E))
              : palette.textMuted.withValues(alpha: 0.88),
          fontSize: 9.2,
          fontWeight: isExp ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: 132);

    final rect = Rect.fromCenter(
      center: center,
      width: painter.width + 10,
      height: painter.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(5)),
      Paint()
        ..color = isExp
            ? palette.mapExpressway.withValues(alpha: 0.92)
            : palette.cardBg.withValues(alpha: 0.82),
    );
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  void _paintStaticWaypoints(Canvas canvas) {
    final allPins = <Waypoint>[
      ...waypoints,
      ?customWaypoint,
    ];
    for (final wp in allPins) {
      if (wp.id == selectedWaypointId) continue;
      final center = wp.position;

      canvas.drawCircle(
        center.translate(0, 2),
        9.0,
        Paint()..color = Colors.black.withValues(alpha: 0.16),
      );
      canvas.drawCircle(center, 9.0, Paint()..color = Colors.white);
      canvas.drawCircle(center, 6.4, Paint()..color = wp.accentColor);

      final tp = TextPainter(
        text: TextSpan(
          text: wp.name,
          style: TextStyle(
            fontFamily: 'Satoshi',
            fontSize: 11.0,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
            letterSpacing: -0.1,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

      final pillW = tp.width + 16;
      final pillH = tp.height + 8;
      final dx = (center.dx - pillW / 2).clamp(
        8.0,
        map.worldSize.width - pillW - 8.0,
      );
      final dy = (center.dy - 20.0 - pillH).clamp(
        8.0,
        map.worldSize.height - pillH - 8.0,
      );

      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(dx, dy, pillW, pillH),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        pillRect.shift(const Offset(0, 3)),
        Paint()
          ..color = Colors.black.withValues(
            alpha: palette.isDark ? 0.34 : 0.10,
          ),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = palette.cardBg.withValues(alpha: 0.94),
      );
      tp.paint(canvas, Offset(dx + 8, dy + 4));
    }
  }

  @override
  bool shouldRepaint(covariant StaticRoadMapPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.map != map ||
        oldDelegate.waypoints != waypoints ||
        oldDelegate.selectedWaypointId != selectedWaypointId ||
        oldDelegate.customWaypoint != customWaypoint;
  }
}

/// Lapisan dinamis ringan 60fps di atas [StaticRoadMapPainter]:
/// Hanya menggambar pulsa lalu lintas pada ruas padat, gelombang cabang A*,
/// garis rute optimal + alternatif dari cache, penanda rider, & pin tujuan terpilih.
class RoadMapPainter extends CustomPainter {
  RoadMapPainter({
    required this.palette,
    required this.map,
    required this.cache,
    required this.riderOriginNodeId,
    required this.selectedWaypoint,
    required this.activeResult,
    required this.phase,
    required this.showSearchOverlay,
    required this.searchProgress,
    required this.rideProgress,
    required this.pulseAnimation,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RidingPalette palette;
  final RoadNetworkMap map;
  final RoadMapRenderCache cache;
  final String riderOriginNodeId;
  final Waypoint? selectedWaypoint;
  final AStarResult? activeResult;
  final RidePhase phase;
  final bool showSearchOverlay;
  final ValueNotifier<double> searchProgress;
  final ValueNotifier<double> rideProgress;
  final Animation<double> pulseAnimation;

  @override
  void paint(Canvas canvas, Size size) {
    cache.sync(
      map: map,
      palette: palette,
      result: activeResult,
      selectedWaypoint: selectedWaypoint,
    );

    _paintTrafficFlowPulses(canvas);

    if (showSearchOverlay && activeResult != null) {
      _paintAStarBranchWave(canvas, activeResult!);
    }

    _paintAlternativeRoute(canvas);
    _paintOptimalRoute(canvas);
    _paintOriginMarker(canvas);
    _paintSelectedWaypoint(canvas);
    _paintRider(canvas);
  }

  void _paintTrafficFlowPulses(Canvas canvas) {
    final pulse = pulseAnimation.value;
    for (final track in cache._congestedTracks) {
      final len = track.metric.length;
      if (len <= 10) continue;
      final spacing = track.isHigh ? 34.0 : 44.0;
      final phaseShift = pulse * spacing;
      final dotPaint = Paint()..color = track.color.withValues(alpha: 0.92);
      for (double d = phaseShift; d < len; d += spacing) {
        final tangent = track.metric.getTangentForOffset(d);
        if (tangent != null) {
          canvas.drawCircle(tangent.position, track.isHigh ? 2.4 : 2.0, dotPaint);
        }
      }
    }
  }

  void _paintAStarBranchWave(Canvas canvas, AStarResult result) {
    final steps = result.steps;
    if (steps.isEmpty) return;

    final rawProgress = searchProgress.value.clamp(0.0, 1.0);
    final waveFrac = (rawProgress / 0.78).clamp(0.0, 1.0);
    final maxStepIdx = (waveFrac * (steps.length - 1)).round().clamp(
      0,
      steps.length - 1,
    );
    final isStillScanning = rawProgress < 0.78;

    final closedEdgeIds = <String>{};
    final openEdgeIds = <String>{};
    final evaluatedNodeIds = <String>{};

    for (int i = 0; i <= maxStepIdx; i++) {
      final step = steps[i];
      evaluatedNodeIds.add(step.currentNodeId);
      if (step.arrivedEdgeId != null) {
        closedEdgeIds.add(step.arrivedEdgeId!);
        openEdgeIds.remove(step.arrivedEdgeId!);
      }
      for (final candidateEdgeId in step.newlyOpenedEdgeIds) {
        if (!closedEdgeIds.contains(candidateEdgeId)) {
          openEdgeIds.add(candidateEdgeId);
        }
      }
    }

    final closedPaint = Paint()
      ..color = palette.astarClosedEdge.withValues(
        alpha: isStillScanning ? 0.56 : 0.26,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    for (final edgeId in closedEdgeIds) {
      final edge = map.edgeById(edgeId);
      if (edge == null) continue;
      final a = map.nodeById(edge.fromNodeId)?.position;
      final b = map.nodeById(edge.toNodeId)?.position;
      if (a == null || b == null) continue;
      canvas.drawPath(_buildSingleEdgePath(edge, a, b), closedPaint);
    }

    if (isStillScanning || phase == RidePhase.routeReady) {
      final openPaint = Paint()
        ..color = palette.astarOpenEdge.withValues(
          alpha: isStillScanning ? 0.88 : 0.42,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;

      for (final edgeId in openEdgeIds) {
        final edge = map.edgeById(edgeId);
        if (edge == null) continue;
        final a = map.nodeById(edge.fromNodeId)?.position;
        final b = map.nodeById(edge.toNodeId)?.position;
        if (a == null || b == null) continue;
        canvas.drawPath(_buildSingleEdgePath(edge, a, b), openPaint);
      }
    }

    for (final nodeId in evaluatedNodeIds) {
      final node = map.nodeById(nodeId);
      if (node == null) continue;
      canvas.drawCircle(
        node.position,
        6.0,
        Paint()
          ..color = palette.astarClosedEdge.withValues(
            alpha: isStillScanning ? 0.40 : 0.20,
          ),
      );
    }

    if (isStillScanning) {
      final currentNode = map.nodeById(steps[maxStepIdx].currentNodeId);
      if (currentNode != null) {
        canvas.drawCircle(
          currentNode.position,
          17.0,
          Paint()..color = palette.astarActiveScanner.withValues(alpha: 0.28),
        );
        canvas.drawCircle(
          currentNode.position,
          8.5,
          Paint()..color = palette.astarActiveScanner,
        );
      }
    }
  }

  void _paintAlternativeRoute(Canvas canvas) {
    final altPath = cache.alternativePath;
    if (altPath == null) return;

    canvas.drawPath(
      altPath,
      Paint()
        ..color = palette.mapRoadCasing.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      altPath,
      Paint()
        ..color = palette.routeAlternative.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final mid = cache.alternativeMidpoint;
    final tp = cache.alternativeDiffPainter;
    if (mid != null && tp != null) {
      final pillRect = Rect.fromCenter(
        center: mid.translate(0, -14),
        width: tp.width + 14,
        height: tp.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pillRect.shift(const Offset(0, 2)), const Radius.circular(8)),
        Paint()..color = Colors.black.withValues(alpha: 0.14),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pillRect, const Radius.circular(8)),
        Paint()..color = palette.cardBg.withValues(alpha: 0.96),
      );
      tp.paint(
        canvas,
        Offset(
          pillRect.center.dx - tp.width / 2,
          pillRect.center.dy - tp.height / 2,
        ),
      );
    }
  }

  void _paintOptimalRoute(Canvas canvas) {
    final metric = cache.optimalMetric;
    if (metric == null) return;
    final totalLength = metric.length;
    if (totalLength <= 0) return;

    final rawSearch = searchProgress.value.clamp(0.0, 1.0);
    final revealFrac = phase == RidePhase.searchingPath
        ? ((rawSearch - 0.68) / 0.32).clamp(0.0, 1.0)
        : 1.0;

    if (revealFrac <= 0.0) return;

    final revealedLength = totalLength * revealFrac;
    final splitOffset =
        (phase == RidePhase.riding ||
            phase == RidePhase.paused ||
            phase == RidePhase.arrived)
        ? (totalLength * rideProgress.value.clamp(0.0, 1.0))
        : 0.0;

    final revealedPath = revealFrac >= 0.999 && cache.optimalPath != null
        ? cache.optimalPath!
        : metric.extractPath(0.0, revealedLength);

    canvas.drawPath(
      revealedPath,
      Paint()
        ..color = palette.routeRemaining.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (splitOffset < revealedLength) {
      final remainingPath = splitOffset <= 0.0 && revealFrac >= 0.999 && cache.optimalPath != null
          ? cache.optimalPath!
          : metric.extractPath(splitOffset, revealedLength);

      final casingColor = palette.isDark
          ? const Color(0xFF0369A1)
          : const Color(0xFF1558B0);

      canvas.drawPath(
        remainingPath,
        Paint()
          ..color = casingColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        remainingPath,
        Paint()
          ..color = palette.routeRemaining
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

      final chevronPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      const spacing = 38.0;
      final flowShift = pulseAnimation.value * spacing;
      for (double d = splitOffset + 16.0 + flowShift;
          d < revealedLength - 10.0;
          d += spacing) {
        final tangent = metric.getTangentForOffset(d);
        if (tangent != null) {
          canvas.save();
          canvas.translate(tangent.position.dx, tangent.position.dy);
          canvas.rotate(math.atan2(tangent.vector.dy, tangent.vector.dx));
          final chevron = ui.Path()
            ..moveTo(-2.6, -2.8)
            ..lineTo(1.8, 0)
            ..lineTo(-2.6, 2.8);
          canvas.drawPath(chevron, chevronPaint);
          canvas.restore();
        }
      }
    }

    if (splitOffset > 1.0) {
      final traveledPath = metric.extractPath(0.0, splitOffset);
      canvas.drawPath(
        traveledPath,
        Paint()
          ..color = palette.routeTraveled.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        traveledPath,
        Paint()
          ..color = palette.routeTraveled
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _paintOriginMarker(Canvas canvas) {
    final originNodeId = (activeResult != null && activeResult!.found)
        ? activeResult!.originNodeId
        : riderOriginNodeId;
    final node = map.nodeById(originNodeId);
    if (node == null) return;

    final center = node.position;
    canvas.drawCircle(
      center,
      14.0,
      Paint()..color = palette.brandSecondary.withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, 9.0, Paint()..color = Colors.white);
    canvas.drawCircle(center, 5.8, Paint()..color = palette.brandSecondary);
  }

  void _paintSelectedWaypoint(Canvas canvas) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    final center = wp.position;
    final pulse = pulseAnimation.value;

    canvas.drawCircle(
      center,
      16.0 + pulse * 18.0,
      Paint()
        ..color = palette.statusDanger.withValues(alpha: (1.0 - pulse) * 0.35),
    );
    canvas.drawCircle(
      center,
      14.5,
      Paint()..color = palette.statusDanger.withValues(alpha: 0.2),
    );
    canvas.drawCircle(center, 10.5, Paint()..color = Colors.white);
    canvas.drawCircle(center, 7.2, Paint()..color = palette.statusDanger);
    canvas.drawCircle(center, 2.8, Paint()..color = Colors.white);

    final tp = cache.selectedWaypointPainter;
    if (tp != null) {
      final pillW = tp.width + 16;
      final pillH = tp.height + 8;
      final dx = (center.dx - pillW / 2).clamp(
        8.0,
        map.worldSize.width - pillW - 8.0,
      );
      final dy = (center.dy - 20.0 - pillH).clamp(
        8.0,
        map.worldSize.height - pillH - 8.0,
      );
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(dx, dy, pillW, pillH),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        pillRect.shift(const Offset(0, 3)),
        Paint()..color = Colors.black.withValues(alpha: 0.24),
      );
      canvas.drawRRect(pillRect, Paint()..color = palette.etaCardBg);
      tp.paint(canvas, Offset(dx + 8, dy + 4));
    }
  }

  void _paintRider(Canvas canvas) {
    Offset riderPos = map.nodeById(riderOriginNodeId)?.position ?? Offset.zero;
    double headingAngle = -math.pi / 6;

    final metric = cache.optimalMetric;
    if (metric != null &&
        metric.length > 0 &&
        (phase == RidePhase.riding ||
            phase == RidePhase.paused ||
            phase == RidePhase.arrived ||
            phase == RidePhase.routeReady ||
            phase == RidePhase.searchingPath)) {
      final progress =
          (phase == RidePhase.riding ||
              phase == RidePhase.paused ||
              phase == RidePhase.arrived)
          ? rideProgress.value.clamp(0.0, 1.0)
          : 0.0;
      final tangent = metric.getTangentForOffset(metric.length * progress);
      if (tangent != null) {
        riderPos = tangent.position;
        headingAngle = math.atan2(tangent.vector.dy, tangent.vector.dx);
      }
    }

    final pulse = pulseAnimation.value;

    if (phase == RidePhase.riding || phase == RidePhase.routeReady) {
      final ringColor = phase == RidePhase.riding
          ? palette.statusSuccess
          : palette.brandPrimary;
      canvas.drawCircle(
        riderPos,
        15.0 + pulse * 18.0,
        Paint()..color = ringColor.withValues(alpha: (1.0 - pulse) * 0.32),
      );
    }

    canvas.save();
    canvas.translate(riderPos.dx, riderPos.dy);
    canvas.rotate(headingAngle);
    canvas.scale(1.22, 1.22);

    if (phase == RidePhase.riding || palette.isDark) {
      final beamPath = ui.Path()
        ..moveTo(10, 0)
        ..lineTo(34, -12)
        ..lineTo(34, 12)
        ..close();
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(10, 0),
            const Offset(34, 0),
            [
              const Color(0xFFFDE047).withValues(alpha: 0.42),
              const Color(0xFFFDE047).withValues(alpha: 0.0),
            ],
          ),
      );
    }

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 3), width: 26, height: 14),
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );

    final tirePaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12.5, -2.5, 6, 5),
        const Radius.circular(2),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6.5, -2.5, 6, 5),
        const Radius.circular(2),
      ),
      tirePaint,
    );

    final bodyPath = ui.Path()
      ..moveTo(-10.5, -4.8)
      ..lineTo(4.5, -5.2)
      ..quadraticBezierTo(11.5, 0, 4.5, 5.2)
      ..lineTo(-10.5, 4.8)
      ..quadraticBezierTo(-13, 0, -10.5, -4.8)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = const Color(0xFF1E293B));
    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    canvas.drawLine(
      const Offset(4.8, -7.8),
      const Offset(4.8, 7.8),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6, -5.6, 7.5, 11.2),
        const Radius.circular(3.5),
      ),
      Paint()..color = palette.brandPrimary,
    );

    canvas.drawCircle(
      const Offset(-0.4, 0),
      4.5,
      Paint()..color = Colors.white,
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0.0, 0), radius: 3.5),
      -0.85,
      1.7,
      true,
      Paint()..color = const Color(0xFF0F172A),
    );

    canvas.drawCircle(
      const Offset(9.5, 0),
      1.7,
      Paint()..color = const Color(0xFFFEF08A),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant RoadMapPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.map != map ||
        oldDelegate.riderOriginNodeId != riderOriginNodeId ||
        oldDelegate.selectedWaypoint != selectedWaypoint ||
        oldDelegate.activeResult != activeResult ||
        oldDelegate.phase != phase ||
        oldDelegate.showSearchOverlay != showSearchOverlay;
  }
}
