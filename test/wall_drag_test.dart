import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BlocadeGame _classicGame(int seed) => BlocadeGame.newGame(
  GameConfig(mode: GameMode.classic, playerCount: 2, seed: seed),
  const [
    PlayerInput(name: 'Humain'),
    PlayerInput(name: 'Bot', isBot: true, botLevel: 0),
  ],
);

Finder _board() =>
    find.byWidgetPredicate((w) => w is GestureDetector && w.onPanStart != null);

void main() {
  testWidgets(
    'Mur horizontal : choisir la barre horizontale puis la déposer sur la grille',
    (tester) async {
      final game = _classicGame(3);
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Sur grille carrée, pas de bouton « Mur » générique : deux orientations.
      expect(find.byKey(const ValueKey('tool-wallH')), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-wallV')), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-wall')), findsNothing);

      final boardCenter = tester.getCenter(_board());
      final button = find.byKey(const ValueKey('tool-wallH'));
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(boardCenter);
      await tester.pump(const Duration(milliseconds: 80));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      expect(game.walls, isNotEmpty);
      final key = game.walls.keys.first;
      expect(key.contains('+'), isTrue);
      expect(game.board.wallOrientation(key), 'h');
      expect(game.players[0].wallsLeft, 9);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Mur vertical sélectionné : glisser sur le plateau dépose un mur vertical',
    (tester) async {
      final game = _classicGame(4);
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const ValueKey('tool-wallV')));
      await tester.pump(const Duration(milliseconds: 50));
      final center = tester.getCenter(_board());
      final gesture = await tester.startGesture(center + const Offset(-40, 0));
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(center);
      await tester.pump(const Duration(milliseconds: 60));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      expect(game.walls, isNotEmpty);
      final key = game.walls.keys.first;
      expect(game.board.wallOrientation(key), 'v');
      expect(game.players[0].wallsLeft, 9);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Mur fragile horizontal : orientation et stock fragile dédiés', (
    tester,
  ) async {
    final game = _classicGame(5);
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('tool-fragileH')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-fragileV')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-fragile')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tool-fragileH')));
    await tester.pump(const Duration(milliseconds: 50));
    final center = tester.getCenter(_board());
    final gesture = await tester.startGesture(center + const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 40));
    await gesture.moveTo(center);
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));

    expect(game.walls, isNotEmpty);
    final wall = game.walls.values.first;
    expect(wall.fragile, isTrue);
    expect(game.board.wallOrientation(wall.edgeKey), 'h');
    expect(game.players[0].fragileWallsLeft, 1);
    expect(game.players[0].wallsLeft, 10);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Hexagone : un seul bouton Mur et un seul Fragile (pas H/V)', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 3),
      List.generate(
        3,
        (i) => PlayerInput(name: 'J$i', isBot: i > 0, botLevel: 0),
      ),
    );
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('tool-wall')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-fragile')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-wallH')), findsNothing);
    expect(find.byKey(const ValueKey('tool-fragileV')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
