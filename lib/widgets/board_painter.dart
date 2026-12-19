import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../engine/models.dart';
import '../engine/game.dart';
import 'board_layout.dart';

/// Outils de la barre d'actions.
///
/// Sur grille carrée, un mur se choisit d'abord par son orientation
/// (`wallH`/`wallV`) avant d'être glissé sur la grille ; sur grille
/// hexagonale, `wall` couvre n'importe quel côté.
enum BoardTool {
  none,
  wallH,
  wallV,
  wall;

  /// Vrai pour un outil de pose de mur.
  bool get isWallPlacement => this != none;

  /// 'h' (mur horizontal), 'v' (mur vertical) ou null (hexagone / autre).
  String? get orientation => switch (this) {
    BoardTool.wallH => 'h',
    BoardTool.wallV => 'v',
    _ => null,
  };
}

/// Peint tout le plateau : cases, objectifs, balises, murs, pions et aides.
class BoardPainter extends CustomPainter {
  final BlocadeGame game;
  final BoardLayout layout;
  final BoardTool tool;
  final Set<String> legalSteps;
  final List<String> legalWallEdges;
  final bool canAct;
  final bool showHints;
  final double pulse;

  /// Affiche les numéros des joueurs sur les pions (désactivé sur les
  /// mini-aperçus de plateau où les pions sont trop petits).
  final bool showPawnNumbers;

  /// Emplacement de mur survolé pendant un glisser-déposer (aperçu fantôme).
  final String? previewWallKey;

  /// Version de l'état de jeu au moment de la construction : sert à éviter
  /// de repeindre tout le plateau à chaque rafraîchissement d'horloge.
  final int gameVersion;

  BoardPainter({
    required this.game,
    required this.layout,
    required this.tool,
    required this.legalSteps,
    required this.legalWallEdges,
    required this.canAct,
    this.showHints = true,
    required this.pulse,
    this.showPawnNumbers = true,
    this.previewWallKey,
  }) : gameVersion = game.version;

  static final Paint _fill = Paint()..style = PaintingStyle.fill;
  static final Paint _stroke = Paint()..style = PaintingStyle.stroke;

  Path _cellPath(Offset c, double r) {
    final path = Path();
    if (layout.board.kind == BoardKind.square) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 2, height: r * 2),
          Radius.circular(r * 0.3),
        ),
      );
    }
    // La grille hexagonale est tournée avec le plateau : la tuile doit suivre
    // la même rotation pour rester alignée sur ses voisines.
    final rotDeg = layout.rotation * 180 / pi;
    for (var i = 0; i < 6; i++) {
      final a = (60 * i - 90 + rotDeg) * pi / 180;
      final p = Offset(c.dx + cos(a) * r, c.dy + sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Le plateau peut être zoomé (arène) : on découpe strictement le dessin
    // pour ne jamais déborder sur l'interface autour.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final board = game.board;
    final current = game.isFinished ? -1 : game.current;
    final viewRect = Offset.zero & size;

    // ---------------------------------------------------------------------
    // 1. Cases
    // ---------------------------------------------------------------------
    for (final cell in board.cells) {
      final c = layout.center(cell);
      // Les cases hors écran (zoom arène) ne sont pas peintes.
      if (!viewRect.overlaps(
        Rect.fromCircle(center: c, radius: layout.tileRadius + 2),
      )) {
        continue;
      }
      final path = _cellPath(c, layout.tileRadius);

      Color fillColor = AppColors.tile;
      var inZone = true;
      if (game.isArena) {
        final zd = board.zoneDistance(cell);
        inZone = zd <= game.safeRadius;
      }

      // Teinte des bords d'arrivée en mode classique et parcours.
      // Une ligne partagée par plusieurs joueurs (classique 3–5, parcours)
      // est dorée ; un bord propre à un joueur prend sa couleur.
      if ((game.config.mode == GameMode.classic ||
              game.config.mode == GameMode.run) &&
          board.goalRows != null) {
        final owners = <int>[];
        for (var pi = 0; pi < board.goalRows!.length; pi++) {
          if (board.goalRows![pi] == cell.y) owners.add(pi);
        }
        if (owners.isNotEmpty) {
          final goalColor = owners.length == 1
              ? AppColors.playerColor(owners.first)
              : AppColors.gold;
          fillColor = Color.lerp(fillColor, goalColor, 0.34)!;
        }
      }

      if (!inZone) {
        fillColor = Color.lerp(AppColors.tile, const Color(0xFF5A1F2E), 0.72)!;
      }

      // Ombre légère sous la case (simple décalage, sans flou coûteux).
      canvas.drawPath(
        path.shift(const Offset(0, 1.5)),
        Paint()..color = Colors.black.withValues(alpha: inZone ? 0.18 : 0.3),
      );
      _fill.color = fillColor;
      canvas.drawPath(path, _fill);

      // Liseré supérieur clair (effet volume).
      _stroke
        ..color = Colors.white.withValues(alpha: inZone ? 0.35 : 0.06)
        ..strokeWidth = 1.0;
      canvas.drawPath(path, _stroke);

      // Bord de case.
      _stroke
        ..color = inZone ? AppColors.tileEdge : const Color(0xFF3A1420)
        ..strokeWidth = 1.2;
      canvas.drawPath(path, _stroke);

      if (game.isArena && board.zoneDistance(cell) == game.safeRadius) {
        _stroke
          ..color = AppColors.gold.withValues(alpha: 0.9)
          ..strokeWidth = 2.4;
        canvas.drawPath(path, _stroke);
      }
    }

    // ---------------------------------------------------------------------
    // 2. Objectifs : destination, couronnes de l'arène, bords d'arrivée
    // ---------------------------------------------------------------------
    if (game.isCenterMode) {
      final tc = layout.center(game.target);
      final r = layout.tileRadius;
      canvas.drawCircle(
        tc,
        r * (0.78 + pulse * 0.12),
        Paint()..color = AppColors.gold.withValues(alpha: 0.16 + pulse * 0.12),
      );
      _stroke
        ..color = AppColors.gold.withValues(alpha: 0.95)
        ..strokeWidth = 2.2;
      canvas.drawCircle(tc, r * 0.66, _stroke);
      _fill.color = AppColors.gold;
      canvas.drawPath(_starPath(tc, r * 0.42), _fill);
      _fill.color = const Color(0xFFFFF3C4);
      canvas.drawCircle(tc, r * 0.12, _fill);
    } else if (game.isArena) {
      // Les couronnes à ramasser : étoiles dorées rayonnantes.
      for (final crown in game.crowns) {
        final c = layout.center(crown);
        final r = layout.tileRadius;
        canvas.drawCircle(
          c,
          r * (0.74 + pulse * 0.10),
          Paint()
            ..color = AppColors.gold.withValues(alpha: 0.18 + pulse * 0.10),
        );
        _stroke
          ..color = AppColors.gold.withValues(alpha: 0.95)
          ..strokeWidth = 2.0;
        canvas.drawCircle(c, r * 0.60, _stroke);
        _fill.color = AppColors.gold;
        canvas.drawPath(_starPath(c, r * 0.40), _fill);
        _fill.color = const Color(0xFFFFF3C4);
        canvas.drawCircle(c, r * 0.11, _fill);
      }
    } else if (board.goalRows != null) {
      // Petits chevrons sur les bords d'arrivée (or si ligne partagée).
      final goalColors = <int, Color>{};
      for (var pi = 0; pi < board.goalRows!.length; pi++) {
        final row = board.goalRows![pi];
        final existing = goalColors[row];
        final own = AppColors.playerColor(pi);
        goalColors[row] = existing == null || existing == own
            ? own
            : AppColors.gold;
      }
      for (final cell in board.cells) {
        final row = board.goalRows!.contains(cell.y) ? cell.y : null;
        if (row == null) continue;
        final color = goalColors[row]!;
        final c = layout.center(cell);
        final p = Path();
        final r = layout.tileRadius * 0.28;
        p.moveTo(c.dx - r, c.dy + r * 0.4);
        p.lineTo(c.dx, c.dy - r * 0.4);
        p.lineTo(c.dx + r, c.dy + r * 0.4);
        _stroke
          ..color = color.withValues(alpha: 0.65)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(p, _stroke);
      }
    }

    // ---------------------------------------------------------------------
    // 3. Balises du mode Bascule
    // ---------------------------------------------------------------------
    if (game.isBeacon) {
      for (final e in game.pads.entries) {
        final c = layout.center(e.value);
        final r = layout.tileRadius;
        final color = AppColors.playerColor(e.key);
        final activated = game.padsActivated.contains(e.key);
        if (activated) {
          _fill.color = color.withValues(alpha: 0.28);
          canvas.drawCircle(c, r * 0.58, _fill);
        }
        _drawDashedCircle(
          canvas,
          c,
          r * 0.62,
          color.withValues(alpha: 0.95),
          width: 2.2,
          dash: 5,
          gap: 4,
          phase: pulse * 6,
        );
        _fill.color = color.withValues(alpha: activated ? 0.95 : 0.75);
        // Petit losange central.
        final d = r * 0.2;
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - d)
            ..lineTo(c.dx + d, c.dy)
            ..lineTo(c.dx, c.dy + d)
            ..lineTo(c.dx - d, c.dy)
            ..close(),
          _fill,
        );
        if (activated) {
          _stroke
            ..color = Colors.white.withValues(alpha: 0.95)
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round;
          canvas.drawPath(
            Path()
              ..moveTo(c.dx - r * 0.18, c.dy)
              ..lineTo(c.dx - r * 0.03, c.dy + r * 0.15)
              ..lineTo(c.dx + r * 0.22, c.dy - r * 0.15),
            _stroke,
          );
        }
      }
    }

    // ---------------------------------------------------------------------
    // 4. Aides : pas légaux et marqueurs de murs
    // ---------------------------------------------------------------------
    if (showHints && canAct && tool == BoardTool.none) {
      for (final key in legalSteps) {
        final c = layout.centers[key]!;
        final r = layout.tileRadius;
        _fill.color = AppColors.mint.withValues(alpha: 0.30);
        canvas.drawCircle(c, r * 0.58, _fill);
        _fill.color = AppColors.mint.withValues(alpha: 0.70 + pulse * 0.3);
        canvas.drawCircle(c, r * 0.22 * (1 + pulse * 0.18), _fill);
      }
    }

    // ---------------------------------------------------------------------
    // 5. Murs
    // ---------------------------------------------------------------------
    final previewKey = previewWallKey;
    for (final wall in game.walls.values) {
      _drawWallAt(canvas, wall.edgeKey, owner: wall.owner);
    }

    // Marqueurs pour poser un mur (longueur réelle du mur : 2 cases sur
    // grille carrée, un côté sur hexagone).
    if (showHints && canAct && tool.isWallPlacement) {
      final color = AppColors.playerColor(game.current);
      for (final key in legalWallEdges) {
        if (key == previewKey) continue;
        final pose = layout.wallPose(key);
        if (pose == null) continue;
        final twoCells =
            layout.board.kind == BoardKind.square &&
            layout.board.wallUnitEdges(key).length == 2;
        if (twoCells) {
          final dir = pose.direction;
          final half = pose.length * 0.43;
          _stroke
            ..color = color.withValues(alpha: 0.26 + pulse * 0.10)
            ..strokeWidth = max(2.0, layout.tileRadius * 0.15)
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            pose.center - dir * half,
            pose.center + dir * half,
            _stroke,
          );
        }
        final mr = layout.tileRadius * (0.20 + pulse * 0.04);
        _fill.color = color.withValues(alpha: 0.88);
        canvas.drawCircle(pose.center, mr, _fill);
        _stroke
          ..color = Colors.white.withValues(alpha: 0.95)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          pose.center.translate(-mr * 0.45, 0),
          pose.center.translate(mr * 0.45, 0),
          _stroke,
        );
        canvas.drawLine(
          pose.center.translate(0, -mr * 0.45),
          pose.center.translate(0, mr * 0.45),
          _stroke,
        );
      }
    }

    // ---------------------------------------------------------------------
    // 6. Pions
    // ---------------------------------------------------------------------
    for (final p in game.players) {
      if (p.eliminated) continue;
      final c = layout.center(p.pawn);
      final r =
          layout.tileRadius * (board.kind == BoardKind.square ? 0.64 : 0.56);
      final color = AppColors.playerColor(p.index);
      final isCurrent = p.index == current;

      if (isCurrent) {
        canvas.drawCircle(
          c,
          r + 5 + pulse * 2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = color.withValues(alpha: 0.55 + pulse * 0.4),
        );
        canvas.drawCircle(
          c,
          r + 9 + pulse * 3,
          Paint()..color = color.withValues(alpha: 0.18),
        );
      }
      canvas.drawCircle(
        c.translate(0, 2),
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.24),
      );
      _fill.shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        colors: [
          Color.lerp(color, Colors.white, 0.35)!,
          color,
          Color.lerp(color, Colors.black, 0.28)!,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, _fill);
      _fill.shader = null;
      _stroke
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 1.6;
      canvas.drawCircle(c, r, _stroke);
      _fill.color = Colors.white.withValues(alpha: 0.32);
      canvas.drawCircle(c.translate(-r * 0.3, -r * 0.35), r * 0.22, _fill);

      // Numéro du joueur.
      if (showPawnNumbers) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${p.index + 1}',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: max(10.0, r * 0.95),
              shadows: const [Shadow(color: Colors.black54, blurRadius: 2)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // ---------------------------------------------------------------------
    // 7. Aperçu du mur en glisser-déposer : peint devant tout le reste
    // (pions compris) pour rester visible au-dessus du doigt.
    // ---------------------------------------------------------------------
    if (showHints &&
        canAct &&
        tool.isWallPlacement &&
        previewKey != null &&
        layout.wallPose(previewKey) != null) {
      _drawWallAt(
        canvas,
        previewKey,
        owner: game.current,
        opacity: 0.86,
        glow: true,
      );
    }
    canvas.restore();
  }

  void _drawWallAt(
    Canvas canvas,
    String wallKey, {
    required int owner,
    double opacity = 1.0,
    bool glow = false,
  }) {
    final pose = layout.wallPose(wallKey);
    if (pose == null) return;
    final twoCells =
        layout.board.kind == BoardKind.square &&
        layout.board.wallUnitEdges(wallKey).length == 2;
    final thickness = layout.board.kind == BoardKind.square
        ? layout.tileRadius * 0.34
        : layout.tileRadius * 0.27;
    final bounds = Rect.fromCenter(
      center: pose.center,
      width: max(pose.length, thickness) + 16,
      height: max(pose.length, thickness) + 16,
    );
    if (opacity < 1.0) {
      canvas.saveLayer(
        bounds,
        Paint()..color = Colors.white.withValues(alpha: opacity),
      );
    } else {
      canvas.save();
    }
    canvas.translate(pose.center.dx, pose.center.dy);
    canvas.rotate(pose.angle);
    final wallLength = pose.length;

    // Le mur porte la couleur de son propriétaire.
    final base = AppColors.playerColor(owner);
    final light = Color.lerp(base, Colors.white, 0.38)!;
    final dark = Color.lerp(base, Colors.black, 0.32)!;

    if (glow) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: wallLength + 8,
            height: thickness + 12,
          ),
          Radius.circular(thickness),
        ),
        Paint()..color = base.withValues(alpha: 0.26),
      );
    }

    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(0, 2.5),
        width: wallLength,
        height: thickness,
      ),
      Radius.circular(thickness * 0.42),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset.zero,
        width: wallLength,
        height: thickness,
      ),
      Radius.circular(thickness * 0.42),
    );
    _fill.shader =
        LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [light, base, dark],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(
          Rect.fromCenter(
            center: Offset.zero,
            width: wallLength,
            height: thickness,
          ),
        );
    canvas.drawRRect(rect, _fill);
    _fill.shader = null;
    _stroke
      ..color = Colors.black.withValues(alpha: 0.38)
      ..strokeWidth = 1.0;
    canvas.drawRRect(rect, _stroke);

    // Reflet supérieur.
    _stroke
      ..color = Colors.white.withValues(alpha: 0.42)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-wallLength * 0.40, -thickness * 0.22),
      Offset(wallLength * 0.40, -thickness * 0.22),
      _stroke,
    );

    // Mur carré de 2 cases : joint central entre les deux blocs.
    if (twoCells) {
      _stroke
        ..color = Colors.black.withValues(alpha: 0.28)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(0, -thickness * 0.44),
        Offset(0, thickness * 0.44),
        _stroke,
      );
      _stroke
        ..color = Colors.white.withValues(alpha: 0.22)
        ..strokeWidth = 1.0;
      canvas.drawLine(
        Offset(1.2, -thickness * 0.40),
        Offset(1.2, thickness * 0.40),
        _stroke,
      );
    }

    canvas.restore();
  }

  Path _starPath(Offset c, double r) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final p = Offset(c.dx + cos(a) * rr, c.dy + sin(a) * rr);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset c,
    double r,
    Color color, {
    required double width,
    required double dash,
    required double gap,
    required double phase,
  }) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color;
    final circumference = 2 * pi * r;
    final count = max(6, (circumference / (dash + gap)).floor());
    final step = 2 * pi / count;
    final dashAngle = step * (dash / (dash + gap));
    for (var i = 0; i < count; i++) {
      final start = phase + i * step;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        start,
        dashAngle,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BoardPainter oldDelegate) {
    if (oldDelegate.game != game || oldDelegate.gameVersion != gameVersion) {
      return true;
    }
    if (oldDelegate.layout != layout &&
        (oldDelegate.layout.size != layout.size ||
            oldDelegate.layout.rotation != layout.rotation ||
            oldDelegate.layout.cellSpacing != layout.cellSpacing ||
            oldDelegate.layout.zoom != layout.zoom ||
            oldDelegate.layout.tileRadius != layout.tileRadius)) {
      return true;
    }
    return oldDelegate.tool != tool ||
        oldDelegate.canAct != canAct ||
        oldDelegate.showHints != showHints ||
        oldDelegate.pulse != pulse ||
        oldDelegate.showPawnNumbers != showPawnNumbers ||
        oldDelegate.previewWallKey != previewWallKey ||
        !setEquals(oldDelegate.legalSteps, legalSteps) ||
        !listEquals(oldDelegate.legalWallEdges, legalWallEdges);
  }
}
