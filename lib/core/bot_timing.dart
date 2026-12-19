import 'dart:math';

/// Temps de réflexion des bots, volontairement irrégulier pour donner
/// l'impression d'un joueur humain : la plupart des coups sont joués
/// rapidement, mais le bot marque parfois une hésitation, et plus rarement
/// une vraie prise de temps avant de se décider.
class BotTiming {
  BotTiming._();

  static final Random _defaultRandom = Random();

  /// Délai avant de jouer le coup du bot.
  ///
  /// [level] (0 à 3) ralentit légèrement la réflexion des bots les plus forts.
  /// [random] permet de rendre les tests déterministes.
  static Duration nextDelay({int level = 1, Random? random}) {
    final r = random ?? _defaultRandom;
    final l = level.clamp(0, 3);
    final minMs = switch (l) {
      0 => 480,
      1 => 620,
      2 => 760,
      _ => 900,
    };
    final maxMs = switch (l) {
      0 => 950,
      1 => 1250,
      2 => 1550,
      _ => 1850,
    };
    var ms = minMs + r.nextInt(maxMs - minMs + 1);

    final roll = r.nextDouble();
    if (roll < 0.06) {
      // Grosse hésitation rare : le bot semble peser le pour et le contre.
      ms += 2600 + r.nextInt(2200);
    } else if (roll < 0.30) {
      // Hésitation visible, sans casser le rythme de la partie.
      ms += 900 + r.nextInt(1500);
    } else if (roll < 0.55) {
      // Petite prise de temps, comme un joueur qui vérifie son coup.
      ms += 250 + r.nextInt(550);
    }
    return Duration(milliseconds: ms);
  }
}
