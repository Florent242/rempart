import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/friday_arena_screen.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'LocalGameController.resign : forfait et victoire de l’adversaire',
    () async {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 31),
        const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
      );
      final controller = LocalGameController(game);
      expect(controller.canResign, isTrue);

      await controller.resign();

      expect(game.isFinished, isTrue);
      expect(game.winners, [1]);
      expect(game.players[0].eliminated, isTrue);
      expect(game.message, contains('Alice déclare forfait'));
      expect(game.message, contains('Bob gagne'));
      await controller.disposeController();
    },
  );

  test(
    'LocalGameController.resign : à plusieurs, tous les actifs gagnent',
    () async {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 32),
        const [
          PlayerInput(name: 'Alice'),
          PlayerInput(name: 'Bob'),
          PlayerInput(name: 'Cara'),
        ],
      );
      final controller = LocalGameController(game);
      await controller.resign();

      expect(game.isFinished, isTrue);
      expect(game.winners, [1, 2]);
      expect(game.players[0].eliminated, isTrue);
      await controller.disposeController();
    },
  );

  testWidgets(
    'Bouton Resigner sous les murs : confirmation puis victoire adverse',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 33),
        const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
      );
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 80));

      final resign = find.byKey(const ValueKey('resign-button'));
      expect(resign, findsOneWidget);
      final wallH = find.byKey(const ValueKey('tool-wallH'));
      expect(wallH, findsOneWidget);
      expect(
        tester.getTopLeft(resign).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(wallH).dy),
        reason: 'le bouton Resigner doit être placé sous la zone des murs',
      );

      await tester.tap(resign);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Déclarer forfait ?'), findsOneWidget);
      expect(find.textContaining('Bob remporte la victoire'), findsOneWidget);
      expect(game.isFinished, isFalse);

      await tester.tap(find.byKey(const ValueKey('resign-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(game.isFinished, isTrue);
      expect(game.winners, [1]);
      expect(find.text('Partie terminée'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Spectateur de l’Arène : aucun bouton Resigner', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.arena, playerCount: 4, seed: 34),
      const [
        PlayerInput(name: 'A', isBot: true, botLevel: 1),
        PlayerInput(name: 'B', isBot: true, botLevel: 1),
        PlayerInput(name: 'C', isBot: true, botLevel: 1),
        PlayerInput(name: 'D', isBot: true, botLevel: 1),
      ],
    );
    final controller = SpectatorGameController(game);
    expect(controller.supportsResign, isFalse);
    expect(controller.canResign, isFalse);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('resign-button')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
