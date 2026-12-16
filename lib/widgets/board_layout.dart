import 'dart:math';

import 'package:flutter/material.dart';

import '../engine/geometry.dart';
import '../engine/models.dart';

/// Position d'un mur sur le plateau : centre, angle le long du mur, longueur.
class WallPose {
  final Offset center;
  final double angle;
  final double length;

  const WallPose({
    required this.center,
    required this.angle,
    required this.length,
  });

  Offset get direction => Offset(cos(angle), sin(angle));

  Offset get start => center - direction * (length / 2);

  Offset get end => center + direction * (length / 2);
}

/// Convertit les coordonnées du plateau (cases, arêtes, murs) en pixels.
class BoardLayout {
  final BoardGeometry board;
  final Map<String, Offset> centers;
  final Map<String, Offset> edgeMidpoints;
  final double tileRadius;
  final double cellSpacing;
  final Size size;

  BoardLayout._({
    required this.board,
    required this.centers,
    required this.edgeMidpoints,
    required this.tileRadius,
    required this.cellSpacing,
    required this.size,
  });

  factory BoardLayout.compute(BoardGeometry board, Size size) {
    final raw = <String, Offset>{};
    for (final c in board.cells) {
      if (board.kind == BoardKind.square) {
        raw[c.key] = Offset(c.x.toDouble(), c.y.toDouble());
      } else {
        // Pointy-top axial : x = sqrt(3) * (q + r/2), y = 1.5 * r
        raw[c.key] = Offset(sqrt(3) * (c.x + c.y / 2.0), 1.5 * c.y);
      }
    }

    double minX = double.infinity, maxX = -double.infinity;
    double minY = double.infinity, maxY = -double.infinity;
    for (final p in raw.values) {
      minX = min(minX, p.dx);
      maxX = max(maxX, p.dx);
      minY = min(minY, p.dy);
      maxY = max(maxY, p.dy);
    }

    final extX = board.kind == BoardKind.square ? 0.5 : sqrt(3) / 2;
    final extY = board.kind == BoardKind.square ? 0.5 : 1.0;
    final rawW = (maxX - minX) + extX * 2;
    final rawH = (maxY - minY) + extY * 2;

    const pad = 10.0;
    final availW = max(1.0, size.width - pad * 2);
    final availH = max(1.0, size.height - pad * 2);
    final scale = min(availW / rawW, availH / rawH);

    final usedW = rawW * scale;
    final usedH = rawH * scale;
    final originX = (size.width - usedW) / 2 - (minX - extX) * scale;
    final originY = (size.height - usedH) / 2 - (minY - extY) * scale;

    final centers = <String, Offset>{
      for (final e in raw.entries)
        e.key: Offset(
          originX + e.value.dx * scale,
          originY + e.value.dy * scale,
        ),
    };

    final midpoints = <String, Offset>{};
    final edges = board.edgesByKey;
    for (final e in edges.entries) {
      final a = centers[e.value.a.key]!;
      final b = centers[e.value.b.key]!;
      midpoints[e.key] = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }

    return BoardLayout._(
      board: board,
      centers: centers,
      edgeMidpoints: midpoints,
      tileRadius: board.kind == BoardKind.square ? scale * 0.475 : scale * 0.94,
      cellSpacing: scale,
      size: size,
    );
  }

  Offset center(Cell c) => centers[c.key]!;

  /// Case sous le doigt, ou null.
  Cell? cellAt(Offset p) {
    Cell? best;
    var bestDist = double.infinity;
    final hit = board.kind == BoardKind.square
        ? tileRadius * 1.12
        : tileRadius * 0.98;
    for (final c in board.cells) {
      final o = centers[c.key]!;
      final d = (o - p).distance;
      if (d < bestDist && d <= hit) {
        bestDist = d;
        best = c;
      }
    }
    return best;
  }

  /// Position géométrique d'un mur.
  ///
  /// Sur grille carrée, un mur standard couvre 2 cases : il s'étend le long
  /// de la frontière entre deux cases, centré sur le sommet de grille, sur
  /// une longueur de deux cases. Une arête hexagonale (ou un ancien mur
  /// carré à une seule arête) reste centrée sur le milieu de l'arête.
  WallPose? wallPose(String wallKey) {
    final edges = board.wallUnitEdges(wallKey);
    if (edges.isEmpty) return null;
    if (board.kind == BoardKind.square && edges.length == 2) {
      final p1 = edgeMidpoints[edges[0]];
      final p2 = edgeMidpoints[edges[1]];
      if (p1 == null || p2 == null) return null;
      final center = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final d = p2 - p1;
      if (d.distance == 0) return null;
      return WallPose(
        center: center,
        angle: atan2(d.dy, d.dx),
        length: cellSpacing * 1.92,
      );
    }
    final key = edges.first;
    final mid = edgeMidpoints[key];
    if (mid == null) return null;
    final cells = Edge.cellsFromKey(key);
    if (cells.length != 2) return null;
    final a = centers[cells[0].key];
    final b = centers[cells[1].key];
    if (a == null || b == null) return null;
    final d = b - a;
    if (d.distance == 0) return null;
    // Le mur est perpendiculaire à l'axe entre les deux cases.
    final angle = atan2(d.dy, d.dx) + pi / 2;
    final length = board.kind == BoardKind.square
        ? cellSpacing * 0.8
        : tileRadius * 1.02;
    return WallPose(center: mid, angle: angle, length: length);
  }

  Offset? wallCenter(String wallKey) => wallPose(wallKey)?.center;

  /// Emplacement de mur candidat le plus proche du point [p].
  String? nearestWallSlot(
    Offset p,
    Iterable<String> candidates, {
    double? tolerance,
  }) {
    final tol = tolerance ?? cellSpacing * 0.72;
    String? best;
    var bestDist = double.infinity;
    for (final key in candidates) {
      final pose = wallPose(key);
      if (pose == null) continue;
      final d = _distanceToSegment(p, pose.start, pose.end);
      if (d <= tol && d < bestDist) {
        bestDist = d;
        best = key;
      }
    }
    return best;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    final proj = a + ab * t;
    return (p - proj).distance;
  }

  /// Arête candidate la plus proche du point [p] (marqueurs de murs).
  String? nearestEdge(
    Offset p,
    Iterable<String> candidates, {
    double? tolerance,
  }) {
    final tol = tolerance ?? tileRadius * 0.65;
    String? best;
    var bestDist = double.infinity;
    for (final key in candidates) {
      final mid = edgeMidpoints[key];
      if (mid == null) continue;
      final d = (mid - p).distance;
      if (d < bestDist && d <= tol) {
        bestDist = d;
        best = key;
      }
    }
    return best;
  }
}
