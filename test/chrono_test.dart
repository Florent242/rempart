import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:flutter_test/flutter_test.dart';

BlocadeGame _game({
  GameMode mode = GameMode.bullseye,
  int players = 3,
  int seed = 5,
}) {
  return BlocadeGame.newGame(
    GameConfig(mode: mode, playerCount: players, seed: seed),
    [for (var i = 0; i < players; i++) PlayerInput(name: 'J${i + 1}')],
  );
}

void main() {
  test('Chrono de tour : 1 min 10 s sans jouer = forfait', () {
    final game = _game();
    const t0 = 1000000;
    game.startClock(t0);
    expect(game.checkTimeout(t0 + 69999), isFalse);
    expect(game.players[0].eliminated, isFalse);
    expect(game.checkTimeout(t0 + 70000), isTrue);
    expect(game.players[0].eliminated, isTrue);
    expect(game.message, contains('1 min 10 s'));
    expect(game.isFinished, isFalse);
    expect(game.current, 1);
    expect(game.remainingTurnMs(t0 + 70000), BlocadeGame.turnLimitMs);
  });

  test('Chrono de réflexion : 3 min cumulées par joueur = forfait', () {
    final game = _game();
    const base = 1000000;
    game.startClock(base);
    expect(game.thinkTimeLeftMs[0], BlocadeGame.thinkLimitMs);

    void play(int player, int at) {
      game.applyMove(StepMove(game.stepTargets(player).first), nowMs: at);
    }

    // Tour 1 de J0 : 65 s de réflexion. J1 et J2 jouent vite.
    play(0, base + 65000);
    expect(game.thinkTimeLeftMs[0], 115000);
    play(1, base + 65500);
    play(2, base + 66000);
    expect(game.current, 0);

    // Tour 2 de J0 : encore 65 s (chaque tour reste sous 1 min 10 s).
    play(0, base + 131000);
    expect(game.thinkTimeLeftMs[0], 50000);
    play(1, base + 131500);
    play(2, base + 132000);
    expect(game.current, 0);

    // Tour 3 de J0 : il ne lui reste que 50 s de réflexion ; à 50 s pile
    // (moins que la limite de 70 s du tour), c'est la règle des 3 min qui
    // déclenche le forfait.
    final turnStart = base + 132000;
    expect(game.remainingThinkMs(0, turnStart), 50000);
    expect(game.checkTimeout(turnStart + 49000), isFalse);
    expect(game.checkTimeout(turnStart + 50000), isTrue);
    expect(game.players[0].eliminated, isTrue);
    expect(game.message, contains('3 min de réflexion'));
  });

  test('Les deux règles s’appliquent : le tour de 1 min 10 s prime', () {
    final game = _game();
    const t0 = 2000000;
    game.startClock(t0);
    // Même avec 3 min de réflexion restantes, 70 s sur un seul tour élimine.
    expect(game.thinkTimeLeftMs[0], BlocadeGame.thinkLimitMs);
    expect(game.checkTimeout(t0 + 70000), isTrue);
    expect(game.message, contains('1 min 10 s'));
    expect(game.players[0].eliminated, isTrue);
  });

  test('Un coup joué au-delà de la limite déclenche aussi le forfait', () {
    final game = _game();
    const t0 = 3000000;
    game.startClock(t0);
    final steps = game.stepTargets(0);
    game.applyMove(StepMove(steps.first), nowMs: t0 + 70000);
    expect(game.players[0].eliminated, isTrue);
    expect(game.players[0].pawn, isNot(steps.first));
    expect(game.message, contains('1 min 10 s'));
  });

  test('Chronos : aller-retour JSON fidèle', () {
    final game = _game();
    const t0 = 4000000;
    game.startClock(t0);
    game.applyMove(StepMove(game.stepTargets(0).first), nowMs: t0 + 45000);
    final parsed = BlocadeGame.fromJson(game.toJson());
    expect(parsed.thinkTimeLeftMs[0], game.thinkTimeLeftMs[0]);
    expect(parsed.thinkTimeLeftMs[0], 135000);
    expect(parsed.turnStartedAtMs, game.turnStartedAtMs);
    expect(parsed.current, game.current);
    final t1 = t0 + 45000;
    expect(parsed.checkTimeout(t1 + 70000), isTrue);
  });

  test('Les chronos sont désactivés tant que startClock n’est pas appelé', () {
    final game = _game();
    expect(game.turnStartedAtMs, 0);
    expect(game.remainingTurnMs(123456), BlocadeGame.turnLimitMs);
    expect(game.checkTimeout(123456), isFalse);
    expect(game.turnStartedAtMs, 123456);
  });
}
