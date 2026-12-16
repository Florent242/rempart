import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/widgets/board_layout.dart';
import 'package:blocade/widgets/board_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('GameScreen se rend et réagit pour tous les modes', (
    tester,
  ) async {
    final cases = <(GameMode, int)>[
      (GameMode.classic, 2),
      (GameMode.bullseye, 2),
      (GameMode.bullseye, 3),
      (GameMode.bullseye, 4),
      (GameMode.bullseye, 5),
      (GameMode.bullseye, 6),
      (GameMode.beacon, 2),
      (GameMode.beacon, 5),
      (GameMode.arena, 2),
      (GameMode.arena, 3),
      (GameMode.arena, 6),
    ];
    for (final (mode, n) in cases) {
      final game = BlocadeGame.newGame(
        GameConfig(mode: mode, playerCount: n, seed: 3),
        List.generate(
          n,
          (i) => PlayerInput(name: 'J$i', isBot: i > 0, botLevel: 0),
        ),
      );
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byType(GestureDetector),
        findsWidgets,
        reason: 'mode=$mode n=$n',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('BoardPainter dessine sans erreur avec aides actives', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.arena, playerCount: 4, seed: 5),
      List.generate(4, (i) => PlayerInput(name: 'J$i', isBot: i > 0)),
    );
    final size = const Size(360, 420);
    final layout = BoardLayout.compute(game.board, size);
    for (final tool in BoardTool.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: size,
              painter: BoardPainter(
                game: game,
                layout: layout,
                tool: tool,
                legalSteps: {for (final c in game.stepTargets(0)) c.key},
                legalWallEdges: game.legalWallSlots(),
                legalBreakEdges: const {},
                canAct: true,
                pulse: 0.5,
                previewWallKey: game.legalWallSlots().first,
                previewFragile: tool == BoardTool.fragile,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  test('BoardLayout : un mur carré s\'étend sur deux cases', () {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 5),
      const [PlayerInput(name: 'A'), PlayerInput(name: 'B')],
    );
    final layout = BoardLayout.compute(game.board, const Size(400, 400));
    final slot = game.legalWallSlots().firstWhere(
      (k) => game.board.wallOrientation(k) == 'v',
    );
    final pose = layout.wallPose(slot)!;
    expect(pose.length, closeTo(layout.cellSpacing * 1.92, 1e-6));
    // Le centre du mur est le milieu de ses deux arêtes unitaires.
    final edges = game.board.wallUnitEdges(slot);
    final m1 = layout.edgeMidpoints[edges[0]]!;
    final m2 = layout.edgeMidpoints[edges[1]]!;
    expect((pose.center - (m1 + m2) / 2).distance, lessThan(1e-6));
    expect(layout.nearestWallSlot(pose.center, game.legalWallSlots()), slot);
    // Un mur hexagonal reste un côté court.
    final hex = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 5),
      List.generate(3, (i) => PlayerInput(name: 'J$i')),
    );
    final hexLayout = BoardLayout.compute(hex.board, const Size(400, 400));
    final hexSlot = hex.legalWallSlots().first;
    final hexPose = hexLayout.wallPose(hexSlot)!;
    expect(hexPose.length, closeTo(hexLayout.tileRadius * 1.02, 1e-6));
  });
}
