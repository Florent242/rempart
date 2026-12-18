import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/widgets/board_layout.dart';
import 'package:blocade/widgets/board_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _board() => find.byKey(const ValueKey('board-viewport'));

Finder _boardPaint() => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is BoardPainter,
);

BoardPainter _boardPainter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_boardPaint()).painter! as BoardPainter;

BlocadeGame _classicGame([int seed = 3]) => BlocadeGame.newGame(
  GameConfig(mode: GameMode.classic, playerCount: 2, seed: seed),
  const [
    PlayerInput(name: 'Humain'),
    PlayerInput(name: 'Bot', isBot: true, botLevel: 0),
  ],
);

BlocadeGame _modeGame(GameMode mode, int n) => BlocadeGame.newGame(
  GameConfig(mode: mode, playerCount: n, seed: 5),
  List.generate(n, (i) => PlayerInput(name: 'J$i', isBot: i > 0)),
);

void main() {
  testWidgets('Plateau : zoom par défaut ×2,5 et cases agrandies', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _classicGame();
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('×2,5'), findsOneWidget);
    final view = tester.getSize(_board());
    final painter = _boardPainter(tester);
    expect(painter.layout.size.width, closeTo(view.width * 2.5, 0.01));
    expect(painter.layout.size.height, closeTo(view.height * 2.5, 0.01));

    final fit = BoardLayout.compute(game.board, view);
    expect(
      painter.layout.cellSpacing / fit.cellSpacing,
      greaterThan(2.4),
      reason: 'les cases doivent être environ 2,5× plus grandes',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau : zoom ×2,5 appliqué à toutes les cartes et modes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cases = <(GameMode, int)>[
      (GameMode.classic, 2),
      (GameMode.classic, 5),
      (GameMode.bullseye, 3),
      (GameMode.beacon, 2),
      (GameMode.arena, 4),
      (GameMode.run, 4),
    ];
    for (final (mode, n) in cases) {
      final game = _modeGame(mode, n);
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('×2,5'), findsOneWidget, reason: 'mode=$mode n=$n');
      final view = tester.getSize(_board());
      final painter = _boardPainter(tester);
      expect(
        painter.layout.size.width,
        closeTo(view.width * 2.5, 0.01),
        reason: 'mode=$mode n=$n',
      );
      expect(
        painter.layout.size.height,
        closeTo(view.height * 2.5, 0.01),
        reason: 'mode=$mode n=$n',
      );
      expect(
        painter.layout.cellSpacing,
        greaterThan(36),
        reason: 'case trop petite pour le doigt (mode=$mode n=$n)',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Plateau zoomé : toucher une cible visible déplace le pion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _classicGame();
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final targetCell = game.stepTargets(0).first;
    final painter = _boardPainter(tester);
    final boardTopLeft = tester.getTopLeft(_boardPaint());
    final target = boardTopLeft + painter.layout.center(targetCell);
    expect(
      tester.getRect(_board()).contains(target),
      isTrue,
      reason: 'la cible doit être visible dans la vue zoomée',
    );

    await tester.tapAt(target);
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.players[0].pawn, targetCell);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau : boutons de zoom et recentrage', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _classicGame();
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey('board-zoom-in')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('board-zoom-out')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×2,5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('board-zoom-fit')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('board-zoom-out')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('board-zoom-in')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×1,5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('board-center')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('×1,5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau zoomé : glisser à un doigt déplace la vue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _classicGame();
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final center = tester.getCenter(_board());
    final before = tester.getTopLeft(_boardPaint());
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(20, 30));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveBy(const Offset(20, 30));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 30));
    final after = tester.getTopLeft(_boardPaint());
    expect((after - before).distance, greaterThan(6));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau zoomé : le pincement à deux doigts zoome', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _classicGame();
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final view = tester.getSize(_board());
    final center = tester.getCenter(_board());
    final g1 = await tester.startGesture(center - const Offset(24, 0));
    final g2 = await tester.startGesture(center + const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g1.moveBy(const Offset(-36, 0));
    await g2.moveBy(const Offset(36, 0));
    await tester.pump(const Duration(milliseconds: 40));
    await g1.up();
    await g2.up();
    await tester.pump(const Duration(milliseconds: 40));

    expect(find.text('×2,5'), findsNothing);
    expect(
      _boardPainter(tester).layout.size.width,
      greaterThan(view.width * 2.5),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
