import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:blocade/screens/game_screen.dart';

import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/widgets/board_layout.dart';

BlocadeGame _game(GameMode mode, int players) {
  return BlocadeGame.newGame(
    GameConfig(mode: mode, playerCount: players, seed: 3),
    [for (var i = 0; i < players; i++) PlayerInput(name: 'J${i + 1}')],
  );
}

void main() {
  test('Classique : le joueur du haut voit son côté en bas', () {
    final game = _game(GameMode.classic, 2);
    final board = game.board;
    expect(BoardLayout.rotationForPlayer(board, 0), 0);
    expect(BoardLayout.rotationForPlayer(board, 1).abs(), closeTo(pi, 1e-9));

    final size = const Size(400, 400);
    final layout1 = BoardLayout.compute(
      board,
      size,
      rotation: BoardLayout.rotationForPlayer(board, 1),
    );
    final spawn = layout1.center(board.spawns[1]);
    expect(spawn.dy, greaterThan(size.height * 0.5));
    // Son objectif (bord opposé) passe en haut.
    final goal = layout1.center(const Cell(4, 8));
    expect(goal.dy, lessThan(size.height * 0.5));
  });

  test('Bullseye 4 coins : départs aux quatre coins, plateau fixe', () {
    final game = _game(GameMode.bullseye, 4);
    final board = game.board;
    expect(board.spawns, const [
      Cell(0, 8),
      Cell(8, 0),
      Cell(8, 8),
      Cell(0, 0),
    ]);
    for (var i = 0; i < 4; i++) {
      expect(BoardLayout.rotationForPlayer(board, i), 0);
    }
  });

  test('Hexagone / arène : rotation multiple de 60° vers le bas', () {
    for (final spec in [(GameMode.bullseye, 3), (GameMode.arena, 6)]) {
      final game = _game(spec.$1, spec.$2);
      final board = game.board;
      final size = const Size(400, 400);
      for (var i = 0; i < spec.$2; i++) {
        final rot = BoardLayout.rotationForPlayer(board, i);
        final steps = rot / (pi / 3);
        expect(steps, closeTo(steps.roundToDouble(), 1e-9));
        final layout = BoardLayout.compute(board, size, rotation: rot);
        final spawn = layout.center(board.spawns[i]);
        // Le départ est dans la moitié basse (les côtés de l'hexagone sont
        // décalés de 30° : bas-gauche ou bas-droite).
        expect(
          spawn.dy,
          greaterThan(size.height * 0.5),
          reason: '${spec.$1.name} n=${spec.$2} joueur ${i + 1}',
        );
      }
    }
  });

  test('Parcours : carte toujours lue de bas en haut pour tous', () {
    for (final shape in ['bouteille', 'serpent', 'escargot']) {
      final game = BlocadeGame.newGame(
        GameConfig(
          mode: GameMode.run,
          playerCount: 4,
          seed: 3,
          runShape: shape,
        ),
        [for (var i = 0; i < 4; i++) PlayerInput(name: 'J${i + 1}')],
      );
      final board = game.board;
      final layout = BoardLayout.compute(board, const Size(400, 400));
      final topGoal = layout.center(board.cells.firstWhere((c) => c.y == 0));
      for (var i = 0; i < 4; i++) {
        expect(BoardLayout.rotationForPlayer(board, i), 0);
        final spawn = layout.center(board.spawns[i]);
        expect(spawn.dy, greaterThan(topGoal.dy));
      }
    }
  });

  test('Pentagone : plateau laissé tel quel (pas de rotation exacte)', () {
    final game = _game(GameMode.bullseye, 5);
    for (var i = 0; i < 5; i++) {
      expect(BoardLayout.rotationForPlayer(game.board, i), 0);
    }
  });

  test('Plateau tourné : toutes les cases restent dans le cadre', () {
    final game = _game(GameMode.bullseye, 4);
    final board = game.board;
    const size = Size(420, 320);
    for (var i = 0; i < 4; i++) {
      final layout = BoardLayout.compute(
        board,
        size,
        rotation: BoardLayout.rotationForPlayer(board, i),
      );
      final r = layout.tileRadius;
      for (final c in board.cells) {
        final o = layout.center(c);
        expect(o.dx - r, greaterThanOrEqualTo(-0.5));
        expect(o.dy - r, greaterThanOrEqualTo(-0.5));
        expect(o.dx + r, lessThanOrEqualTo(size.width + 0.5));
        expect(o.dy + r, lessThanOrEqualTo(size.height + 0.5));
      }
      // Le toucher retrouve bien la case sous le centre.
      expect(layout.cellAt(layout.center(board.cells[42])), board.cells[42]);
    }
  });

  test('Pass-and-play : la vue suit le joueur humain courant', () {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 9),
      const [PlayerInput(name: 'A'), PlayerInput(name: 'B')],
    );
    final controller = LocalGameController(game);
    expect(controller.viewPlayerIndex, 0);
    controller.submitMove(StepMove(game.stepTargets(0).first));
    expect(game.current, 1);
    expect(controller.viewPlayerIndex, 1);
    controller.submitMove(StepMove(game.stepTargets(1).first));
    expect(game.current, 0);
    expect(controller.viewPlayerIndex, 0);
  });

  test('Partie locale contre un bot : la vue reste sur le siège humain', () {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.arena, playerCount: 4, seed: 9),
      const [
        PlayerInput(name: 'Bot', isBot: true),
        PlayerInput(name: 'Moi'),
        PlayerInput(name: 'Bot 2', isBot: true),
        PlayerInput(name: 'Bot 3', isBot: true),
      ],
    );
    final controller = LocalGameController(game);
    expect(controller.viewPlayerIndex, 1);
  });

  testWidgets(
    "Vue tournée d'un quart de tour : le mur horizontal de l'écran reste "
    'horizontal à l’écran',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 4, seed: 21),
        const [
          PlayerInput(name: 'A'),
          PlayerInput(name: 'B'),
          PlayerInput(name: 'C'),
          PlayerInput(name: 'D'),
        ],
      );
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Le joueur 1 (départ à droite) joue : la vue passe au joueur 2,
      // plateau tourné d'un quart de tour.
      controller.submitMove(StepMove(game.stepTargets(0).first));
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.viewPlayerIndex, 1);
      expect(
        BoardLayout.rotationForPlayer(game.board, 1).abs(),
        closeTo(pi / 2, 1e-9),
      );

      final board = find.byWidgetPredicate(
        (w) => w is GestureDetector && w.onPanStart != null,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tool-wallH'))),
      );
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(tester.getCenter(board));
      await tester.pump(const Duration(milliseconds: 80));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      expect(game.walls, isNotEmpty);
      final key = game.walls.keys.first;
      // Un mur horizontal à l'écran est vertical dans les coordonnées du
      // plateau quand la vue est tournée de 90°.
      expect(game.board.wallOrientation(key), 'v');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
