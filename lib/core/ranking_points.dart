import '../engine/models.dart';

/// Barème des points de classement en ligne (miroir SQL exact dans
/// `supabase/migrations/0009_rankings_points.sql`).
///
/// Une victoire rapporte une base de 30 points, multipliée par le facteur
/// du mode et par le facteur du nombre de participants (plus il y a
/// d'adversaires, plus la victoire est belle). Une défaite rapporte 20 % de
/// la victoire correspondante. La fourchette va de +27 (Classique à 2) à
/// +109 (Arène à 6), pour booster le classement sans le rendre absurde.
class RankingPoints {
  const RankingPoints._();

  static const int baseWinPoints = 30;
  static const double participationRate = 0.2;

  static double modeFactor(GameMode mode) {
    switch (mode) {
      case GameMode.classic:
        return 0.9;
      case GameMode.bullseye:
        return 1.0;
      case GameMode.beacon:
        return 1.1;
      case GameMode.run:
        return 1.2;
      case GameMode.arena:
        return 1.4;
    }
  }

  /// À 2 joueurs : ×1,0 ; chaque joueur supplémentaire ajoute +0,4.
  static double playerCountFactor(int playerCount) {
    final n = playerCount < 2 ? 2 : playerCount;
    return 1 + 0.4 * (n - 2);
  }

  static int winPoints({required GameMode mode, required int playerCount}) {
    return (baseWinPoints *
            modeFactor(mode) *
            playerCountFactor(playerCount))
        .round();
  }

  static int lossPoints({required GameMode mode, required int playerCount}) {
    return (winPoints(mode: mode, playerCount: playerCount) *
            participationRate)
        .round();
  }

  static int pointsFor({
    required GameMode mode,
    required int playerCount,
    required bool won,
  }) {
    return won
        ? winPoints(mode: mode, playerCount: playerCount)
        : lossPoints(mode: mode, playerCount: playerCount);
  }
}
