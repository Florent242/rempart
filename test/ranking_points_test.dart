import 'package:blocade/controllers/game_controller.dart';
import 'package:blocade/core/bot_names.dart';
import 'package:blocade/core/ranking_points.dart';
import 'package:blocade/core/theme.dart';
import 'package:blocade/screens/leaderboard_screen.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/models.dart';
import 'package:blocade/screens/game_screen.dart';
import 'package:blocade/services/local_rankings.dart';
import 'package:blocade/services/room_service.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OnlineFinishedController extends LocalGameController {
  _OnlineFinishedController(super.game);

  @override
  bool get isOnline => true;

  @override
  int? get myPlayerIndex => 0;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalRankingsStore.instance.debugReset();
    AppSession.instance.debugReset();
  });

  test(
    'Pseudos des bots : prénoms et noms élégants, sans chiffres ni points',
    () {
      expect(botPlayerNames.length, greaterThanOrEqualTo(32));
      expect(botPlayerNames.toSet().length, botPlayerNames.length);
      final ugly = RegExp(r'[0-9._]');
      for (final name in botPlayerNames) {
        expect(name.contains(' '), isTrue, reason: name);
        expect(ugly.hasMatch(name), isFalse, reason: name);
        expect(name.toLowerCase(), isNot(contains('bot')), reason: name);
        expect(name.toLowerCase(), isNot(contains('ia')), reason: name);
      }
      final picked = pickBotNames(
        count: 5,
        exclude: const ['Camille Laurent'],
        seed: 17,
      );
      expect(picked.length, 5);
      expect(picked.toSet().length, 5);
      expect(picked, isNot(contains('Camille Laurent')));
    },
  );

  test('Barème de points : de +27 à +109 pour une victoire', () {
    expect(RankingPoints.winPoints(mode: GameMode.classic, playerCount: 2), 27);
    expect(RankingPoints.winPoints(mode: GameMode.classic, playerCount: 3), 38);
    expect(RankingPoints.winPoints(mode: GameMode.beacon, playerCount: 4), 59);
    expect(RankingPoints.winPoints(mode: GameMode.run, playerCount: 4), 65);
    expect(RankingPoints.winPoints(mode: GameMode.arena, playerCount: 6), 109);
    expect(RankingPoints.lossPoints(mode: GameMode.classic, playerCount: 2), 5);
    expect(RankingPoints.lossPoints(mode: GameMode.arena, playerCount: 6), 22);
    expect(
      RankingPoints.pointsFor(
        mode: GameMode.classic,
        playerCount: 2,
        won: false,
      ),
      5,
    );
  });

  test(
    'LeaderboardEntry lit les points et retombe sur 30 pts par victoire',
    () {
      final entry = LeaderboardEntry.fromMap({
        'user_id': 'u1',
        'mode': 'classic',
        'display_name': 'Alice',
        'wins': 2,
        'games': 3,
        'points': 81,
      });
      expect(entry.points, 81);
      final legacy = LeaderboardEntry.fromMap({
        'user_id': 'u2',
        'mode': 'classic',
        'display_name': 'Bob',
        'wins': 2,
        'games': 3,
      });
      expect(legacy.points, 60);
    },
  );

  test('describeOnlineError explique les migrations 0009 et 0010', () {
    expect(
      describeOnlineError('column mode_rankings.points does not exist'),
      contains('0009_rankings_points.sql'),
    );
    expect(
      describeOnlineError(
        'Could not find the function public.record_local_result',
      ),
      contains('0010_local_rankings.sql'),
    );
  });

  test('Classements locaux : les bots joués figurent au classement', () async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 5),
      const [
        PlayerInput(name: 'Alice'),
        PlayerInput(name: 'Camille Laurent', isBot: true),
      ],
    );
    game.abandonPlayer(1, endGame: true);
    await LocalRankingsStore.instance.recordGame(game);

    var entries = await LocalRankingsStore.instance.entriesFor(
      GameMode.classic,
    );
    expect(entries.length, 2);
    expect(entries.first.displayName, 'Alice');
    expect(entries.first.points, 27);
    expect(entries.first.wins, 1);
    final bot = entries.firstWhere((e) => e.displayName == 'Camille Laurent');
    expect(bot.points, 5);
    expect(bot.games, 1);
    expect(bot.userId, startsWith('bot:'));

    // Revanche : le bot gagne et cumule aussi ses points.
    final next = game.rematch();
    next.abandonPlayer(0, endGame: true);
    await LocalRankingsStore.instance.recordGame(next);

    entries = await LocalRankingsStore.instance.entriesFor(GameMode.classic);
    final byName = {for (final e in entries) e.displayName: e};
    expect(byName['Alice']!.points, 32);
    expect(byName['Alice']!.games, 2);
    expect(byName['Camille Laurent']!.points, 32);
    expect(byName['Camille Laurent']!.wins, 1);

    // En attente de synchronisation, les parties locales sont fusionnées au
    // classement en ligne sans double comptage.
    final merged = await LocalRankingsStore.instance.mergePending(
      const [],
      GameMode.classic,
    );
    final mergedByName = {for (final e in merged) e.displayName: e};
    expect(mergedByName['Alice']!.points, 32);
    expect(mergedByName['Camille Laurent']!.points, 32);
  });

  testWidgets('Classements hors-ligne : accessibles et bots visibles', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 8),
      const [
        PlayerInput(name: 'Alice'),
        PlayerInput(name: 'Lucas Moreau', isBot: true),
      ],
    );
    game.abandonPlayer(1, endGame: true);
    await LocalRankingsStore.instance.recordGame(game);

    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const LeaderboardScreen()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('Classements'), findsOneWidget);
    expect(find.text('LOCAL'), findsOneWidget);
    expect(find.textContaining('Alice'), findsOneWidget);
    expect(find.textContaining('Lucas Moreau'), findsOneWidget);
    expect(find.textContaining('27'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Fin de partie en ligne : le gain de points est affiché', (
    tester,
  ) async {
    final game = BlocadeGame.newGame(
      const GameConfig(mode: GameMode.classic, playerCount: 2, seed: 41),
      const [PlayerInput(name: 'Alice'), PlayerInput(name: 'Bob')],
    );
    game.abandonPlayer(1, endGame: true);
    final controller = _OnlineFinishedController(game);
    await tester.pumpWidget(
      MaterialApp(home: GameScreen(controller: controller)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byKey(const ValueKey('ranking-points-gain')), findsOneWidget);
    expect(find.textContaining('+27 points'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
