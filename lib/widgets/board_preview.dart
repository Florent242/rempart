import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import 'board_layout.dart';
import 'board_painter.dart';
import 'common.dart';

/// Aperçu miniature d'un plateau réel pour un mode de jeu : mêmes cases,
/// objectifs, balises, couronnes, pions et murs colorés que dans la partie,
/// dessiné dans le cadre bois/encre du plateau.
class BoardPreview extends StatelessWidget {
  final GameMode mode;

  /// Nombre de joueurs représenté (par défaut un choix lisible par mode).
  final int? playerCount;

  /// Carte du parcours (mode Parcours uniquement).
  final String? runShape;
  final double? width;
  final double height;
  final bool showPawnNumbers;
  final bool showSampleWalls;
  final IconData? badgeIcon;
  final Color? accent;
  final double radius;

  const BoardPreview({
    super.key,
    required this.mode,
    this.playerCount,
    this.runShape,
    this.width,
    this.height = 96,
    this.showPawnNumbers = false,
    this.showSampleWalls = true,
    this.badgeIcon,
    this.accent,
    this.radius = 12,
  });

  /// Nombre de joueurs utilisé pour un aperçu de carte générique.
  static int defaultPlayerCount(GameMode mode) {
    switch (mode) {
      case GameMode.classic:
        return 2;
      case GameMode.bullseye:
        return 4;
      case GameMode.beacon:
        return 3;
      case GameMode.arena:
        return 4;
      case GameMode.run:
        return 4;
    }
  }

  static int clampPlayerCount(GameMode mode, int count) {
    final maxCount = mode == GameMode.classic ? 5 : 6;
    return count.clamp(2, maxCount);
  }

  @override
  Widget build(BuildContext context) {
    final count = clampPlayerCount(
      mode,
      playerCount ?? defaultPlayerCount(mode),
    );
    final shape = mode == GameMode.run ? runShape : null;
    final game = _previewGameFor(mode, count, shape, showSampleWalls);

    return Semantics(
      label: 'Aperçu du plateau ${modeLabel(mode)}',
      image: true,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AppColors.wood, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.all(height < 120 ? 4 : 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final layout = BoardLayout.compute(game.board, size);
                  return CustomPaint(
                    size: size,
                    painter: BoardPainter(
                      game: game,
                      layout: layout,
                      tool: BoardTool.none,
                      legalSteps: const {},
                      legalWallEdges: const [],
                      canAct: false,
                      showHints: false,
                      showPawnNumbers: showPawnNumbers,
                      pulse: 0,
                    ),
                  );
                },
              ),
            ),
            if (badgeIcon != null)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.94),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accent ?? AppColors.border,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Icon(
                    badgeIcon,
                    size: 14,
                    color: accent ?? AppColors.mint,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

final Map<String, BlocadeGame> _previewGameCache = {};

/// Vide le cache des aperçus (tests uniquement).
void debugClearBoardPreviewCache() => _previewGameCache.clear();

BlocadeGame _previewGameFor(
  GameMode mode,
  int count,
  String? runShape,
  bool sampleWalls,
) {
  final key = '${mode.name}|$count|${runShape ?? ''}|$sampleWalls';
  final cached = _previewGameCache[key];
  if (cached != null) return cached;
  final game = BlocadeGame.newGame(
    GameConfig(
      mode: mode,
      playerCount: count,
      seed: 11,
      runShape: runShape ?? 'bouteille',
    ),
    [
      for (var i = 0; i < count; i++)
        PlayerInput(name: i == 0 ? 'Vous' : 'Bot ${i + 1}', isBot: i > 0),
    ],
  );
  if (sampleWalls) _placeSampleWalls(game);
  _previewGameCache[key] = game;
  return game;
}

/// Dispose quelques murs colorés représentatifs autour du centre du plateau
/// pour que l'aperçu montre immédiatement le principe des murs.
void _placeSampleWalls(BlocadeGame game) {
  final board = game.board;
  final slots = board.wallSlots;
  if (slots.isEmpty) return;
  final layout = BoardLayout.compute(board, const Size(240, 240));
  const center = Offset(120, 120);
  final candidates = <(String, double)>[];
  for (final key in slots) {
    final pose = layout.wallPose(key);
    if (pose == null) continue;
    final offset = pose.center - center;
    final d = offset.distance;
    // Écarte le centre immédiat (cible, balises, couronnes) et les bords
    // extrêmes pour garder des murs lisibles au cœur du plateau.
    if (d < layout.tileRadius * 2.2 || d > layout.tileRadius * 9.0) continue;
    candidates.add((key, atan2(offset.dy, offset.dx)));
  }
  if (candidates.isEmpty) return;
  candidates.sort((a, b) => a.$2.compareTo(b.$2));

  final wanted = min(5, max(3, game.players.length));
  final picked = <String>[];
  final step = max(1, candidates.length ~/ (wanted + 1));
  for (var i = 0; i < candidates.length && picked.length < wanted; i += step) {
    final key = candidates[i].$1;
    if (!board.isWallSlot(key)) continue;
    if (picked.any((k) => board.wallsConflict(k, key))) continue;
    picked.add(key);
    game.walls[key] = WallState(
      edgeKey: key,
      owner: picked.length % game.players.length,
    );
  }
}
