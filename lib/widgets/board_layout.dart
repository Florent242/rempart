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

  /// Rotation appliquée au plateau (radians) pour que le joueur local voie
  /// toujours son côté de départ en bas de l'écran.
  final double rotation;

  /// Zoom appliqué par rapport à la vue « plateau entier » (1 = tout voir).
  /// Utilisé par l'arène pour se recentrer sur la zone sûre.
  final double zoom;

  /// Bande dessinée du plateau (cases, murs de bord, pions) dans les
  /// coordonnées du layout, sans les grandes marges vides de la zone.
  late final Rect contentBounds = _computeContentBounds();

  BoardLayout._({
    required this.board,
    required this.centers,
    required this.edgeMidpoints,
    required this.tileRadius,
    required this.cellSpacing,
    required this.size,
    this.rotation = 0,
    this.zoom = 1,
  });

  Rect _computeContentBounds() {
    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    for (final c in centers.values) {
      if (c.dx < minX) minX = c.dx;
      if (c.dx > maxX) maxX = c.dx;
      if (c.dy < minY) minY = c.dy;
      if (c.dy > maxY) maxY = c.dy;
    }
    if (!minX.isFinite) return Rect.zero;
    // Marge pour les tuiles, les murs et le halo du pion : un glissement
    // peut amener le bord du plateau jusqu'au bord de l'écran.
    final pad = tileRadius * 1.18 + 4;
    return Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
  }

  /// Rotation à appliquer pour que le côté de départ du joueur
  /// [playerIndex] apparaisse en bas de l'écran.
  ///
  /// Seules les rotations qui conservent la grille sont utilisées : multiples
  /// de 90° sur une grille carrée, de 60° sur une grille hexagonale. Les
  /// plateaux sans symétrie exploitable (pentagone) restent tels quels.
  static double rotationForPlayer(BoardGeometry board, int playerIndex) {
    if (playerIndex < 0 || playerIndex >= board.spawns.length) return 0;
    // Les parcours se lisent toujours de bas en haut : tout le monde partage
    // la même ligne de départ et la même ligne d'arrivée.
    if (board.figureId.startsWith('run-')) return 0;
    final spawn = board.spawns[playerIndex];
    final center = board.center;
    double dx;
    double dy;
    if (board.kind == BoardKind.square) {
      dx = (spawn.x - center.x).toDouble();
      dy = (spawn.y - center.y).toDouble();
      // Pentagone : aucune rotation de 90° n'aligne un côté sur le bas.
      if (dx != 0 && dy != 0) return 0;
    } else {
      dx = sqrt(3) * ((spawn.x - center.x) + (spawn.y - center.y) / 2.0);
      dy = 1.5 * (spawn.y - center.y);
    }
    if (dx == 0 && dy == 0) return 0;
    final step = board.kind == BoardKind.square ? pi / 2 : pi / 3;
    // Le côté du joueur doit pointer vers le bas de l'écran (+y).
    return _snapAngle(pi / 2 - atan2(dy, dx), step);
  }

  static double _snapAngle(double angle, double step) {
    final k = (angle / step).roundToDouble();
    var r = k * step;
    if (r >= pi) r -= 2 * pi;
    if (r < -pi) r += 2 * pi;
    return r;
  }

  factory BoardLayout.compute(
    BoardGeometry board,
    Size size, {
    double rotation = 0,
    double? focusRadius,
  }) {
    final raw = <String, Offset>{
      for (final c in board.cells)
        c.key: board.kind == BoardKind.square
            ? Offset(c.x.toDouble(), c.y.toDouble())
            // Pointy-top axial : x = sqrt(3) * (q + r/2), y = 1.5 * r
            : Offset(sqrt(3) * (c.x + c.y / 2.0), 1.5 * c.y),
    };
    if (rotation != 0) {
      final cosR = cos(rotation);
      final sinR = sin(rotation);
      for (final key in raw.keys.toList(growable: false)) {
        final p = raw[key]!;
        raw[key] = Offset(p.dx * cosR - p.dy * sinR, p.dx * sinR + p.dy * cosR);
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

    const pad = 6.0;
    final availW = max(1.0, size.width - pad * 2);
    final availH = max(1.0, size.height - pad * 2);
    final fitScale = min(availW / rawW, availH / rawH);
    var scale = fitScale;

    // Zoom optionnel sur une zone centrale (arène) : on ne rétrécit jamais
    // sous la vue « plateau entier ».
    if (focusRadius != null && focusRadius > 0) {
      final focusExtent = board.kind == BoardKind.square
          ? focusRadius + 0.6
          : focusRadius * 1.5 + 1.2;
      final spanW = focusExtent * 2 + extX * 2;
      final spanH = focusExtent * 2 + extY * 2;
      final focusScale = min(availW / spanW, availH / spanH);
      if (focusScale > scale) scale = focusScale;
    }

    final centerRaw = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final originX = size.width / 2 - centerRaw.dx * scale;
    final originY = size.height / 2 - centerRaw.dy * scale;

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
      tileRadius: board.kind == BoardKind.square ? scale * 0.49 : scale * 0.94,
      cellSpacing: scale,
      size: size,
      rotation: rotation,
      zoom: fitScale == 0 ? 1 : scale / fitScale,
    );
  }

  Offset center(Cell c) => centers[c.key]!;

  /// Case sous le doigt, ou null.
  ///
  /// La zone de toucher couvre tout le pavage (coins compris) autour de la
  /// case la plus proche : un appui un peu décalé reste pris en compte.
  Cell? cellAt(Offset p) {
    Cell? best;
    var bestDist = double.infinity;
    final hit = board.kind == BoardKind.square
        ? cellSpacing * 0.78
        : cellSpacing * 1.05;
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
    final tol = tolerance ?? cellSpacing * 0.95;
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
    final tol = tolerance ?? tileRadius * 0.9;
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
