import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BlocadeGame _game() => BlocadeGame.newGame(
  const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 3),
  const [
    PlayerInput(name: 'Humain'),
    PlayerInput(name: 'Bot', isBot: true, botLevel: 0),
  ],
);

Future<void> _pumpGame(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final game = _game();
  final controller = LocalGameController(game);
  await tester.pumpWidget(
    MaterialApp(home: GameScreen(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('Partie : pas de bandeau d’annonce ni de compteur TOUR', (
    tester,
  ) async {
    await _pumpGame(tester);

    expect(find.textContaining('La partie commence'), findsNothing);
    expect(find.textContaining('TOUR '), findsNothing);
    expect(find.textContaining('Tour '), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Partie : le chrono est à gauche du groupe des murs', (
    tester,
  ) async {
    await _pumpGame(tester);

    final chrono = find.byKey(const ValueKey('chrono-turn'));
    expect(chrono, findsOneWidget);
    final wall = find.byKey(const ValueKey('tool-wallH'));
    expect(wall, findsOneWidget);

    final chronoRect = tester.getRect(chrono);
    final wallRect = tester.getRect(wall);
    expect(
      chronoRect.right,
      lessThanOrEqualTo(wallRect.left + 0.01),
      reason: 'le chrono doit précéder les murs dans la barre d’action',
    );
    expect(
      (chronoRect.center.dy - wallRect.center.dy).abs(),
      lessThan(20),
      reason: 'le chrono doit être sur la même ligne que les murs',
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Partie : cartes joueurs compactes, en bas de la grille', (
    tester,
  ) async {
    await _pumpGame(tester);

    final board = tester.getRect(find.byKey(const ValueKey('board-frame')));
    final player = find.text('Humain');
    expect(player, findsOneWidget);
    final card = tester.getRect(
      find.ancestor(of: player, matching: find.byType(Container)).first,
    );
    expect(card.height, lessThanOrEqualTo(52));
    expect(
      card.bottom,
      lessThanOrEqualTo(board.top + 0.01),
      reason: 'les cartes joueurs sont au-dessus de la grille en portrait',
    );

    await tester.pumpWidget(const SizedBox());
  });
}
