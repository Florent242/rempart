import 'dart:math';

import 'game.dart';
import 'models.dart';

/// IA simple mais efficace : évaluation heuristique à 1 coup.
/// [difficulty] 0 = facile, 1 = moyen, 2 = difficile.
class BotEngine {
  static Move? chooseMove(BlocadeGame game, {int? difficulty, Random? rng}) {
    final level = difficulty ?? game.currentPlayer.botLevel;
    final random = rng ?? Random(game.config.seed + game.version * 31);
    final moves = game.legalMoves();
    if (moves.isEmpty) return null;

    final me = game.current;
    final active = game.activeIndices().where((i) => i != me).toList();
    final myPad = game.isBeacon && !game.targetMoved ? game.pads[me] : null;
    final padDistanceBefore = myPad == null || game.padsActivated.contains(me)
        ? 0
        : game.distanceBetween(game.players[me].pawn, myPad);

    // On limite les murs évalués pour garder un temps de réponse court.
    final steps = <Move>[];
    final breaks = <Move>[];
    final walls = <Move>[];
    for (final m in moves) {
      if (m is StepMove) {
        steps.add(m);
      } else if (m is BreakWallMove) {
        breaks.add(m);
      } else {
        walls.add(m);
      }
    }
    // Échantillonne les murs si énormément de possibilités (pentagone/hex).
    if (walls.length > 70) {
      walls.shuffle(random);
      walls.removeRange(70, walls.length);
    }
    final candidates = <Move>[...steps, ...breaks, ...walls];

    double bestScore = -1e18;
    Move best = candidates.first;

    for (final move in candidates) {
      final sim = game.clone();
      sim.applyMove(move, validate: false);
      var score = 0.0;

      if (sim.isFinished) {
        if (sim.winners.contains(me)) {
          score += 1e9;
        } else {
          score -= 1e9;
        }
      }

      final myDist = sim.players[me].eliminated
          ? 1000
          : sim.objectiveDistance(me);
      score -= myDist * 100.0;

      for (final o in active) {
        if (sim.players[o].eliminated) {
          // Éliminer un adversaire en arène est excellent.
          score += 400.0;
          continue;
        }
        final od = sim.objectiveDistance(o);
        score += od * (65.0 / max(1, active.length)) * 1.6;
      }

      if (myPad != null) {
        if (sim.padsActivated.contains(me)) {
          score += 45.0;
        } else if (!sim.players[me].eliminated) {
          final d = sim.distanceBetween(sim.players[me].pawn, myPad);
          if (d >= 0) {
            score += (padDistanceBefore - d) * 35.0;
          }
        }
        // Après bascule, viser la nouvelle destination est déjà pris en compte
        // via objectiveDistance.
      }

      // Léger bonus pour conserver ses murs, et pour les murs fragiles
      // (moins précieux car cassables).
      if (move is PlaceWallMove) {
        score -= move.fragile ? 2.0 : 7.0;
        if (sim.isArena) score -= 3.0;
      }
      if (move is BreakWallMove) {
        score -= 8.0;
      }

      // Bruit selon difficulté.
      if (level == 0) {
        score += random.nextDouble() * 120.0 - 60.0;
      } else if (level == 1) {
        score += random.nextDouble() * 24.0 - 12.0;
      } else {
        score += random.nextDouble() * 3.0 - 1.5;
      }

      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }
}
