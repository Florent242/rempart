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

void _expectAllTilesInside(BoardLayout layout, Size view, {String? reason}) {
  final radius = layout.tileRadius;
  for (final cell in layout.board.cells) {
    final c = layout.center(cell);
    expect(
      c.dx - radius,
      greaterThanOrEqualTo(-0.01),
      reason:
          'case ${cell.key} coupée à gauche${reason == null ? '' : ' ($reason)'}',
    );
    expect(
      c.dx + radius,
      lessThanOrEqualTo(view.width + 0.01),
      reason:
          'case ${cell.key} coupée à droite${reason == null ? '' : ' ($reason)'}',
    );
    expect(
      c.dy - radius,
      greaterThanOrEqualTo(-0.01),
      reason:
          'case ${cell.key} coupée en haut${reason == null ? '' : ' ($reason)'}',
    );
    expect(
      c.dy + radius,
      lessThanOrEqualTo(view.height + 0.01),
      reason:
          'case ${cell.key} coupée en bas${reason == null ? '' : ' ($reason)'}',
    );
  }
}

void main() {
  testWidgets('Plateau : toute la grille tient dans son cadre, sans zoom', (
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

    // Aucun bouton ni libellé de zoom : la grille occupe la vue d'ensemble.
    expect(find.byKey(const ValueKey('board-zoom-controls')), findsNothing);
    expect(find.byKey(const ValueKey('board-zoom-in')), findsNothing);
    expect(find.byKey(const ValueKey('board-zoom-out')), findsNothing);
    expect(find.byKey(const ValueKey('board-zoom-label')), findsNothing);

    final view = tester.getSize(_board());
    final frame = tester.getRect(find.byKey(const ValueKey('board-frame')));
    final boardRect = tester.getRect(_board());
    expect(frame.left, lessThanOrEqualTo(boardRect.left + 0.01));
    expect(frame.top, lessThanOrEqualTo(boardRect.top + 0.01));
    expect(frame.right, greaterThanOrEqualTo(boardRect.right - 0.01));
    expect(frame.bottom, greaterThanOrEqualTo(boardRect.bottom - 0.01));

    final painter = _boardPainter(tester);
    expect(painter.layout.size.width, closeTo(view.width, 0.01));
    expect(painter.layout.size.height, closeTo(view.height, 0.01));
    final fit = BoardLayout.compute(game.board, view);
    expect(painter.layout.cellSpacing, closeTo(fit.cellSpacing, 0.01));
    expect(painter.layout.zoom, closeTo(1.0, 0.01));
    _expectAllTilesInside(painter.layout, view, reason: 'classique 2');

    // Le CustomPaint ne dépasse pas la vue : le cadre contient toute la grille.
    final paintRect = tester.getRect(_boardPaint());
    expect(paintRect.width, closeTo(view.width, 0.01));
    expect(paintRect.height, closeTo(view.height, 0.01));
    expect(frame.contains(paintRect.topLeft), isTrue);
    expect(
      frame.contains(paintRect.bottomRight - const Offset(0.01, 0.01)),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau : toutes les cartes et modes tiennent dans la vue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cases = <(GameMode, int)>[
      (GameMode.classic, 2),
      (GameMode.classic, 5),
      (GameMode.bullseye, 2),
      (GameMode.bullseye, 3),
      (GameMode.bullseye, 4),
      (GameMode.bullseye, 5),
      (GameMode.bullseye, 6),
      (GameMode.beacon, 2),
      (GameMode.beacon, 5),
      (GameMode.arena, 2),
      (GameMode.arena, 4),
      (GameMode.arena, 6),
      (GameMode.run, 2),
      (GameMode.run, 4),
      (GameMode.run, 6),
    ];
    for (final (mode, n) in cases) {
      final game = _modeGame(mode, n);
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(const ValueKey('board-zoom-controls')),
        findsNothing,
        reason: 'mode=$mode n=$n',
      );
      final view = tester.getSize(_board());
      final painter = _boardPainter(tester);
      expect(
        painter.layout.size.width,
        closeTo(view.width, 0.01),
        reason: 'mode=$mode n=$n',
      );
      expect(
        painter.layout.size.height,
        closeTo(view.height, 0.01),
        reason: 'mode=$mode n=$n',
      );
      if (mode != GameMode.arena) {
        expect(
          painter.layout.zoom,
          closeTo(1.0, 0.01),
          reason: 'mode=$mode n=$n',
        );
        _expectAllTilesInside(painter.layout, view, reason: 'mode=$mode n=$n');
      } else {
        // L'arène garde son zoom de caméra sur la zone sûre, mais le plateau
        // reste contenu dans le cadre et peut être déplacé pour voir les bords.
        expect(
          painter.layout.zoom,
          greaterThanOrEqualTo(1.0),
          reason: 'arena n=$n',
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Plateau : toucher une cible visible déplace le pion', (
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
      reason: 'la cible doit être visible dans la vue d’ensemble',
    );

    await tester.tapAt(target);
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.players[0].pawn, targetCell);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Plateau : le glissement ne sort jamais la grille de son cadre', (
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

    final view = tester.getRect(_board());
    final frame = tester.getRect(find.byKey(const ValueKey('board-frame')));
    final before = tester.getRect(_boardPaint());
    final center = tester.getCenter(_board());
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(40, 50));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveBy(const Offset(30, 30));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 30));
    final after = tester.getRect(_boardPaint());
    expect(after.width, closeTo(before.width, 0.01));
    expect(after.height, closeTo(before.height, 0.01));
    expect(after.left, greaterThanOrEqualTo(frame.left - 0.01));
    expect(after.top, greaterThanOrEqualTo(frame.top - 0.01));
    expect(after.right, lessThanOrEqualTo(frame.right + 0.01));
    expect(after.bottom, lessThanOrEqualTo(frame.bottom + 0.01));
    // Toute la grille reste dans la vue, même après un glissement.
    _expectAllTilesInside(_boardPainter(tester).layout, view.size);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Arène zoomée : glisser à un doigt déplace la vue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = _modeGame(GameMode.arena, 2);
    // L'arène ne zoome qu'une fois la zone sûre refermée.
    for (var i = 0; i < 4; i++) {
      expect(game.shrinkZone(), isTrue);
    }
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final layout = _boardPainter(tester).layout;
    expect(
      layout.zoom,
      greaterThan(1.01),
      reason: 'l’arène zoome sur la zone sûre et déborde donc de la vue',
    );
    final before = tester.getTopLeft(_boardPaint());
    final center = tester.getCenter(_board());
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(25, 30));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveBy(const Offset(25, 30));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 30));
    final after = tester.getTopLeft(_boardPaint());
    expect((after - before).distance, greaterThan(4));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Mur déposé depuis la barre : posé là où il est affiché, pas sous le doigt',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final game = _classicGame(3);
      final controller = LocalGameController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      final target = tester.getCenter(_board());
      final button = find.byKey(const ValueKey('tool-wallH'));
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(target);
      await tester.pump(const Duration(milliseconds: 80));

      final layout = _boardPainter(tester).layout;
      final finger = target - tester.getTopLeft(_boardPaint());
      final ghost = finger - const Offset(0, 58);
      expect(_boardPainter(tester).previewWallKey, isNotNull);

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      expect(game.walls, isNotEmpty);
      final pose = layout.wallPose(game.walls.keys.first);
      expect(pose, isNotNull);
      final center = pose!.center;
      expect(
        (center - ghost).distance,
        lessThan((center - finger).distance),
        reason: 'le mur doit être posé sous le fantôme (au-dessus du doigt)',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
