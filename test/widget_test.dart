import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/main.dart';
import 'package:blocade/screens/auth_screen.dart';
import 'package:blocade/screens/home_screen.dart';
import 'package:blocade/screens/onboarding_screen.dart';
import 'package:blocade/screens/rules_screen.dart';
import 'package:blocade/screens/setup_screen.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSession.instance.debugReset();
  });

  testWidgets('Premier lancement : onboarding puis auth puis accueil', (
    tester,
  ) async {
    await tester.pumpWidget(const BlocadeApp());
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);

    final guest = find.byKey(const ValueKey('auth-guest'));
    await tester.ensureVisible(guest);
    await tester.pump();
    await tester.tap(guest);
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Rempart'), findsOneWidget);
    expect(find.text('Jouer en local'), findsOneWidget);
    expect(find.text('Partie en ligne'), findsOneWidget);
    expect(find.text('Battle Royale'), findsOneWidget);
    expect(find.text('Règles & figures'), findsOneWidget);
  });

  testWidgets('Écran de configuration locale : modes et joueurs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: ThemeData.dark(), home: const SetupScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Classique'), findsOneWidget);
    expect(find.text('Bullseye'), findsOneWidget);
    expect(find.text('Bascule'), findsOneWidget);
    expect(find.text('Arène BR'), findsOneWidget);
    expect(find.text('Lancer la partie'), findsOneWidget);
  });

  testWidgets('Écran des règles accessible', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RulesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Règles & figures'), findsOneWidget);
    expect(find.text('But du jeu'), findsOneWidget);
  });

  testWidgets('HomeScreen navigue vers les règles', (tester) async {
    SharedPreferences.setMockInitialValues({'rempart_onboarding_v1': true});
    await AppSession.instance.continueOffline();
    await tester.pumpWidget(const BlocadeApp());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Règles & figures'), 200);
    await tester.tap(find.text('Règles & figures'));
    await tester.pumpAndSettle();
    expect(find.byType(RulesScreen), findsOneWidget);
  });

  test(
    'LocalGameController laisse jouer un humain et déclenche le bot',
    () async {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 7),
        const [
          PlayerInput(name: 'Humain'),
          PlayerInput(name: 'Bot', isBot: true, botLevel: 1),
        ],
      );
      final controller = LocalGameController(game);
      expect(controller.canAct, isTrue);
      final steps = game.stepTargets(0);
      expect(steps, isNotEmpty);
      controller.submitMove(StepMove(steps.first));
      expect(game.players[0].pawn, steps.first);
      await controller.disposeController();
    },
  );
}
