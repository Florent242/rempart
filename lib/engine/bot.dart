import 'dart:math';

import 'game.dart';
import 'models.dart';

/// IA de Rempart.
///
/// Les bots jouent sérieusement à tous les niveaux : le niveau ne change que
/// la finesse du choix (bruit décisionnel), pas la qualité des heuristiques.
/// Ils bloquent en priorité le joueur le plus proche de son objectif et
/// acceptent de déclarer forfait quand plus aucun chemin ne mène au but.
class BotEngine {
  /// Nombre maximal de murs simulés par tour (les plus pertinents sont
  /// conservés pour garder un temps de réponse court).
  static const int _maxWallCandidates = 56;

  /// Vrai quand le bot n'a plus aucune solution et doit abandonner.
  static bool shouldResign(BlocadeGame game) {
    final me = game.current;
    if (game.players[me].eliminated) return false;
    if (game.objectiveDistance(me) < 0) return true;
    return game.legalMoves().isEmpty;
  }

  /// Évaluation d'un état pour le joueur [me].
  static double _stateScore(
    BlocadeGame sim,
    int me,
    List<int> active,
    Map<int, int> before,
    int myBefore,
  ) {
    if (sim.isFinished) {
      return sim.winners.contains(me) ? 1e9 : -1e9;
    }
    if (sim.players[me].eliminated) return -1e8;
    if (sim.isArena) return _arenaScore(sim, me, active);

    final myDist = sim.objectiveDistance(me);
    var score = myDist < 0 ? -1e7 : -myDist * 165.0;

    // Le bot le plus proche de son but est la vraie menace : le ralentir
    // vaut plus que ralentir un joueur déjà distancé.
    var leaderGain = 0;
    for (final o in active) {
      if (sim.players[o].eliminated) {
        if (sim.isArena) score += 900.0;
        continue;
      }
      final od = sim.objectiveDistance(o);
      if (od < 0) {
        // Objectif muré : l'adversaire est neutralisé.
        score += 850.0;
        continue;
      }
      score += od * 48.0;
      final was = before[o] ?? od;
      if (od > was) leaderGain += od - was;
    }
    // Bonus direct pour un mur qui rallonge réellement les trajets adverses.
    score += leaderGain * 72.0;

    // Être derrière la course rend la défense prioritaire.
    if (myBefore >= 0 && leaderGain > 0) {
      var lead = 0;
      for (final o in active) {
        if (sim.players[o].eliminated) continue;
        final d = before[o] ?? 0;
        if (d >= 0 && d < myBefore) lead++;
      }
      if (lead > 0) score += leaderGain * 45.0 * lead;
    }

    // Le pion à un pas de la victoire doit être bloqué à tout prix, même
    // dans une partie à plus de trois joueurs.
    for (final o in active) {
      if (sim.players[o].eliminated) continue;
      final od = sim.objectiveDistance(o);
      if (od == 0) score -= 4000.0;
      if (od == 1) score -= 2200.0;
      if (od == 2) score -= 300.0;
    }
    return score;
  }

  /// Évaluation spécifique de l'Arène : les couronnes priment sur tout,
  /// puis on ralentit les adversaires qui courent vers la leur.
  static double _arenaScore(BlocadeGame sim, int me, List<int> active) {
    final myCrowns = sim.crownsTaken[me] ?? 0;
    var score = myCrowns * 2400.0;
    if (myCrowns >= BlocadeGame.crownsToWin - 1) score += 700.0;
    final myDist = sim.objectiveDistance(me);
    score += myDist < 0 ? -4000.0 : -myDist * 175.0;

    var threat = 0;
    for (final o in active) {
      if (sim.players[o].eliminated) {
        score += 650.0;
        continue;
      }
      final oc = sim.crownsTaken[o] ?? 0;
      score -= oc * 1500.0;
      if (oc >= BlocadeGame.crownsToWin - 1) score -= 900.0;
      final od = sim.objectiveDistance(o);
      if (od >= 0) score += od * 55.0;
      if (od >= 0 && od <= 2) {
        final malus = (3 - od) * 420.0;
        score -= malus;
        if (oc >= BlocadeGame.crownsToWin - 1) {
          // L'adversaire peut gagner dès son prochain passage sur une
          // couronne : on le neutralise en priorité.
          score -= (3 - od) * 2200.0;
          threat++;
        }
      }
      if (od == 0) score -= 2500.0;
    }
    if (threat > 0 && myCrowns < BlocadeGame.crownsToWin - 1) {
      score -= 200.0 * threat;
    }

    // Rester dans la zone sûre (et idéalement pas collé à la tempête).
    final zd = sim.board.zoneDistance(sim.players[me].pawn);
    final margin = sim.safeRadius - zd;
    if (margin < 0) {
      score -= 1e7;
    } else if (margin == 0) {
      score -= 180.0;
    } else if (margin == 1) {
      score -= 45.0;
    }
    return score;
  }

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

    final steps = <Move>[];
    final walls = <PlaceWallMove>[];
    for (final m in moves) {
      if (m is StepMove) {
        steps.add(m);
      } else if (m is PlaceWallMove) {
        walls.add(m);
      }
    }

    // Cible défensive : l'adversaire le plus proche de son objectif.
    final before = <int, int>{
      for (final i in active) i: game.objectiveDistance(i),
    };
    final myBefore = game.objectiveDistance(me);
    int? leader;
    var bestDist = 1 << 30;
    for (final o in active) {
      final d = before[o] ?? 1 << 30;
      if (d >= 0 && d < bestDist) {
        bestDist = d;
        leader = o;
      }
    }
    final leaderPath = leader == null
        ? const <String>{}
        : (game.goalPathEdges(leader) ?? const <String>{});

    // On garde les murs qui coupent le trajet du meneur, puis on complète.
    int overlap(PlaceWallMove w) {
      var n = 0;
      for (final e in game.board.wallUnitEdges(w.edgeKey)) {
        if (leaderPath.contains(e)) n++;
      }
      return n;
    }

    if (walls.length > _maxWallCandidates) {
      walls.sort((a, b) {
        final d = overlap(b) - overlap(a);
        if (d != 0) return d;
        return a.edgeKey.compareTo(b.edgeKey);
      });
      final head = walls.take(_maxWallCandidates).toList(growable: false);
      // Un peu de variété pour ne pas être totalement prévisible.
      walls
        ..clear()
        ..addAll(head);
    }

    final candidates = <Move>[...steps, ...walls];
    var bestScore = -1e18;
    Move best = candidates.first;

    for (final move in candidates) {
      final sim = game.clone();
      sim.applyMove(move, validate: false);
      var score = _stateScore(sim, me, active, before, myBefore);

      if (myPad != null) {
        if (sim.padsActivated.contains(me)) {
          score += 55.0;
        } else if (!sim.players[me].eliminated) {
          final d = sim.distanceBetween(sim.players[me].pawn, myPad);
          if (d >= 0) score += (padDistanceBefore - d) * 40.0;
        }
      }

      // Les murs sont une ressource précieuse : on ne les gaspille pas.
      if (move is PlaceWallMove) {
        score -= 11.0;
        if (sim.isArena) score -= 4.0;
        // Bonus explicite si le mur coupe le trajet du meneur.
        score += overlap(move) * 30.0;
      }

      // Le niveau ne change que la précision du choix : même en facile, le
      // bot reste un adversaire sérieux.
      if (level <= 0) {
        score += random.nextDouble() * 26.0 - 13.0;
      } else if (level == 1) {
        score += random.nextDouble() * 9.0 - 4.5;
      } else {
        score += random.nextDouble() * 1.6 - 0.8;
      }

      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }
}
