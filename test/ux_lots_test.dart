import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/core/theme.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/auth_screen.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/screens/leaderboard_screen.dart';
import 'package:blocade/screens/onboarding_screen.dart';
import 'package:blocade/screens/rules_screen.dart';
import 'package:blocade/screens/setup_screen.dart';
import 'package:blocade/services/local_rankings.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalRankingsStore.instance.debugReset();
    AppSession.instance.debugReset();
  });

  testWidgets('Classements : état vide, barème et lancement d’une partie', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const LeaderboardScreen()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byKey(const ValueKey('leaderboard-info')), findsOneWidget);
    expect(find.byKey(const ValueKey('leaderboard-play')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('leaderboard-info')));
    await tester.pumpAndSettle();
    expect(find.text('Comment ça marche ?'), findsOneWidget);
    await tester.tap(find.text('Compris'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('leaderboard-play')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalModeSetupScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Classements : podium top 3 et carte Ta position', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 3, seed: 12),
      const [
        PlayerInput(name: 'Alice'),
        PlayerInput(name: 'Lucas Moreau', isBot: true),
        PlayerInput(name: 'Inès Bernard', isBot: true),
      ],
    );
    game.abandonPlayer(1, endGame: true);
    game.abandonPlayer(2, endGame: true);
    await LocalRankingsStore.instance.recordGame(game);

    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const LeaderboardScreen()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('TA POSITION'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('leaderboard-my-position')),
      findsOneWidget,
    );
    expect(find.textContaining('Alice'), findsWidgets);
    expect(find.textContaining('Lucas Moreau'), findsWidgets);
    expect(find.byKey(const ValueKey('leaderboard-play')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Règles : sections repliables, mini-schémas et tutoriel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const RulesScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('But du jeu'), findsOneWidget);
    expect(find.textContaining('Règle du non-blocage total'), findsOneWidget);
    expect(find.text('Mur horizontal'), findsOneWidget);
    expect(find.text('Mur vertical'), findsOneWidget);
    expect(find.text('Saut'), findsOneWidget);

    await tester.tap(find.text('But du jeu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Règle du non-blocage total'), findsNothing);

    final bascule = find.text('Mode Bascule / Phare');
    await tester.ensureVisible(bascule);
    await tester.pumpAndSettle();
    await tester.tap(bascule);
    await tester.pumpAndSettle();
    expect(find.text('Bascule'), findsOneWidget);

    final replay = find.byKey(const ValueKey('rules-replay-tutorial'));
    await tester.ensureVisible(replay);
    await tester.pumpAndSettle();
    await tester.tap(replay);
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('Auth : deux cartes invité/hors-ligne et Apple bientôt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AuthScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth-guest')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-offline')), findsOneWidget);
    expect(find.text('Bientôt disponible'), findsOneWidget);
  });

  testWidgets('Partie : l’aide en jeu s’ouvre et se ferme', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 3),
      const [
        PlayerInput(name: 'Humain'),
        PlayerInput(name: 'Bot', isBot: true, botLevel: 0),
      ],
    );
    final controller = LocalGameController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const ValueKey('game-help-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-help-close')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-help-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-help-close')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('GameController : un coup illégal renvoie un message', () {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 3),
      const [
        PlayerInput(name: 'Humain'),
        PlayerInput(name: 'Bot', isBot: true, botLevel: 0),
      ],
    );
    final controller = LocalGameController(game);
    final pawn = game.players.first.pawn;
    final far = Cell(pawn.x == 0 ? 8 : 0, pawn.y == 0 ? 8 : 0);
    final error = controller.submitMove(StepMove(far));
    expect(error, isNotNull);
    expect(error, isNotEmpty);
    controller.disposeController();
  });
}
