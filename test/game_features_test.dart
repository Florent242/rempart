import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/core/chat.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ChatLocalController extends LocalGameController {
  _ChatLocalController(super.game);

  final List<ChatMessage> _messages = [];

  @override
  bool get isOnline => true;

  @override
  int? get myPlayerIndex => 0;

  @override
  List<ChatMessage> get chatMessages => List.unmodifiable(_messages);

  void emit(ChatMessage message) {
    _messages.add(message);
    notifyListeners();
  }
}

class _OnlineFinishedController extends LocalGameController {
  _OnlineFinishedController(super.game);

  @override
  bool get isOnline => true;

  @override
  int? get myPlayerIndex => 0;

  @override
  bool get canRematch => true;
}

void main() {
  setUp(() {
    AppSession.instance.debugReset();
  });

  testWidgets(
    'Chat : nouvel message affiché en bas 3 s sans bloquer la grille',
    (tester) async {
      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 3),
        const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
      );
      final controller = _ChatLocalController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump(const Duration(milliseconds: 60));

      controller.emit(
        ChatMessage(
          userId: 'u2',
          name: 'Bob',
          text: 'Bien joué !',
          sentAt: DateTime.now(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final toast = find.byKey(const ValueKey('chat-toast'));
      expect(toast, findsOneWidget);
      expect(find.textContaining('Bob : Bien joué !'), findsOneWidget);
      final ignore = tester.widget<IgnorePointer>(
        find.ancestor(of: toast, matching: find.byType(IgnorePointer)).first,
      );
      expect(ignore.ignoring, isTrue);

      // Toujours visible après 2 s, disparu après 3 s.
      await tester.pump(const Duration(seconds: 2));
      expect(toast, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(toast, findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Fin de partie en ligne : proposition d’ajouter les adversaires',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 9),
        const [
          PlayerInput(name: 'Alice', userId: 'u1'),
          PlayerInput(name: 'Bob', userId: 'u2'),
        ],
      );
      game.abandonPlayer(1, endGame: true);
      final controller = _OnlineFinishedController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.text('INVITER MES ADVERSAIRES'), findsOneWidget);
      expect(find.text('Copier mon lien ami'), findsNothing);
      expect(find.byKey(const ValueKey('add-friend-u2')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-friend-u1')), findsNothing);
      expect(find.text('Bob'), findsWidgets);
      expect(find.text('Inviter'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('add-friend-u2')));
      await tester.pump();
      expect(find.textContaining('Connecte-toi en ligne'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Fin de partie sans adversaire identifiable : ni lien ami ni invitation',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final game = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 9),
        const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
      );
      game.abandonPlayer(1, endGame: true);
      final controller = _OnlineFinishedController(game);
      await tester.pumpWidget(
        MaterialApp(home: GameScreen(controller: controller)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.text('INVITER MES ADVERSAIRES'), findsNothing);
      expect(find.text('Copier mon lien ami'), findsNothing);
      expect(find.byKey(const ValueKey('add-friend-u2')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
