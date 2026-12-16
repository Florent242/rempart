import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/services/session.dart';
import 'package:blocade/widgets/password_reset_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _AbandonTestController extends LocalGameController {
  _AbandonTestController(super.game);

  bool abandonCalled = false;

  @override
  bool get requiresExitConfirmation => true;

  @override
  Future<void> abandon() async {
    abandonCalled = true;
    game.abandonPlayer(0, endGame: true);
    notifyListeners();
  }
}

void main() {
  test(
    'abandonPlayer : hôte qui quitte termine la partie et sacre les autres',
    () {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 11),
        const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
      );
      game.abandonPlayer(0, endGame: true);
      expect(game.isFinished, isTrue);
      expect(game.winners, [1]);
      expect(game.players[0].eliminated, isTrue);
      expect(game.message, contains('Bob gagne'));
    },
  );

  test(
    'abandonPlayer : à 3 joueurs la partie continue tant qu’il en reste 2',
    () {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 12),
        const [
          PlayerInput(name: 'Alice'),
          PlayerInput(name: 'Bob'),
          PlayerInput(name: 'Cara'),
        ],
      );
      game.abandonPlayer(0);
      expect(game.isFinished, isFalse);
      expect(game.players[0].eliminated, isTrue);
      expect(game.alert, contains('Alice a abandonné'));
      expect(game.currentPlayer.eliminated, isFalse);
    },
  );

  test('abandonPlayer : le dernier survivant gagne', () async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 13),
      const [
        PlayerInput(name: 'Alice'),
        PlayerInput(name: 'Bob'),
        PlayerInput(name: 'Cara'),
      ],
    );
    game.abandonPlayer(0);
    game.abandonPlayer(1);
    expect(game.isFinished, isTrue);
    expect(game.winners, [2]);
  });

  test(
    'AppSession.sendPasswordResetEmail hors-ligne renvoie une erreur claire',
    () async {
      final err = await AppSession.instance.sendPasswordResetEmail('a@b.fr');
      expect(err, contains('Supabase non configuré'));
    },
  );

  test('AppSession.updatePassword valide la longueur', () async {
    final err = await AppSession.instance.updatePassword('123');
    expect(err, contains('6 caractères'));
  });

  testWidgets('PasswordResetDialog affiche les champs et erreurs de saisie', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PasswordResetDialog())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nouveau mot de passe'), findsWidgets);
    expect(find.text('Valider'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '123');
    await tester.tap(find.text('Valider'));
    await tester.pump();
    expect(find.textContaining('6 caractères'), findsOneWidget);
  });

  testWidgets('GameScreen demande confirmation avant d’abandonner en ligne', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.bullseye, playerCount: 2, seed: 21),
      const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
    );
    final controller = _AbandonTestController(game);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GameScreen(controller: controller),
                  ),
                ),
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(GameScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Quitter la partie ?'), findsOneWidget);
    expect(controller.abandonCalled, isFalse);

    await tester.tap(find.text('Rester'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(controller.abandonCalled, isFalse);
    expect(find.byType(GameScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Quitter la partie'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.abandonCalled, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
