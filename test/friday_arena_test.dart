import 'package:blocade/core/friday_arena.dart';
import 'package:blocade/core/share_link.dart';
import 'package:blocade/screens/friday_arena_screen.dart';
import 'package:blocade/services/room_service.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSession.instance.debugReset();
  });

  group('Calendrier de L’Arène du Vendredi', () {
    test('Hiver : prochain vendredi 20h30 Paris = 19h30 UTC', () {
      final now = DateTime.utc(2026, 12, 17, 12); // jeudi
      final next = FridayArenaSchedule.nextEventUtc(now);
      expect(next, DateTime.utc(2026, 12, 18, 19, 30));
      expect(next.difference(now), const Duration(hours: 31, minutes: 30));
      expect(FridayArenaSchedule.weekKey(now), '2026-12-18');
      expect(FridayArenaSchedule.isLive(now), isFalse);
    });

    test('Été : vendredi 20h30 Paris = 18h30 UTC', () {
      final now = DateTime.utc(2026, 7, 1, 10); // mercredi
      final next = FridayArenaSchedule.nextEventUtc(now);
      expect(next, DateTime.utc(2026, 7, 3, 18, 30));
      expect(FridayArenaSchedule.weekKey(now), '2026-07-03');
    });

    test('Créneau en direct vendredi 20h30–23h30 et semaine suivante', () {
      final start = DateTime.utc(2026, 12, 18, 19, 30);
      expect(FridayArenaSchedule.isLive(start), isTrue);
      expect(
        FridayArenaSchedule.isLive(
          start.add(const Duration(hours: 2, minutes: 59)),
        ),
        isTrue,
      );
      expect(
        FridayArenaSchedule.isLive(start.add(const Duration(hours: 3))),
        isFalse,
      );
      final next = FridayArenaSchedule.nextEventUtc(
        start.add(const Duration(minutes: 30)),
      );
      expect(next, DateTime.utc(2026, 12, 25, 19, 30));
      expect(
        FridayArenaSchedule.weekKey(start.add(const Duration(hours: 5))),
        '2026-12-18',
      );
    });

    test('Formatage du compte à rebours', () {
      expect(
        FridayArenaSchedule.formatCountdown(
          const Duration(days: 1, hours: 7, minutes: 30),
        ),
        '1 j 07:30:00',
      );
      expect(
        FridayArenaSchedule.formatCountdown(
          const Duration(hours: 4, minutes: 5, seconds: 9),
        ),
        '04:05:09',
      );
    });
  });

  group('Lien de partage ami', () {
    test('Construit un lien avec le paramètre ami et un message prêt', () {
      final link = AppLinks.friendShareLink(
        'abc123',
        baseUri: Uri.parse('https://exemple.fr/rempart/'),
      );
      expect(link, 'https://exemple.fr/rempart/?ami=ABC123');
      final message = AppLinks.friendShareMessage('abc123');
      expect(message, contains('ABC123'));
      expect(message, contains('ami=ABC123'));
    });

    test('Capture le code ami entrant depuis l’URL', () {
      AppLinks.clearPendingFriendCode();
      AppLinks.captureIncoming(
        uri: Uri.parse('https://florent242.github.io/rempart/?ami=xyz789'),
      );
      expect(AppLinks.hasPendingFriendCode, isTrue);
      expect(AppLinks.takePendingFriendCode(), 'XYZ789');
      expect(AppLinks.takePendingFriendCode(), isNull);
    });
  });

  test('describeOnlineError explique les migrations 0008', () {
    expect(
      describeOnlineError('claim_friday_ticket: function does not exist'),
      contains('0008_friday_arena.sql'),
    );
    expect(
      describeOnlineError(StateError('FRIEND_CODE_MISSING')),
      contains('code ami'),
    );
  });

  testWidgets(
    'Arène du Vendredi : hors direct, Assister et Participer sont désactivés',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: FridayArenaScreen(now: () => DateTime.utc(2026, 12, 17, 12)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('L’Arène du Vendredi'), findsOneWidget);
      expect(find.text('1 j 07:30:00'), findsOneWidget);
      expect(
        find.textContaining('2 Tickets du Vendredi disponibles'),
        findsOneWidget,
      );
      expect(find.textContaining('uniquement le vendredi'), findsOneWidget);

      final watch = tester.widget<FilledButton>(
        find.byKey(const ValueKey('friday-watch')),
      );
      final play = tester.widget<FilledButton>(
        find.byKey(const ValueKey('friday-play')),
      );
      expect(watch.onPressed, isNull);
      expect(play.onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('friday-watch')));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(FridaySpectatorScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Arène du Vendredi : en direct, Assister est accessible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: FridayArenaScreen(now: () => DateTime.utc(2026, 12, 18, 20)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('EN DIRECT'), findsOneWidget);
    expect(
      find.textContaining('2 Tickets du Vendredi disponibles'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('friday-watch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(FridaySpectatorScreen), findsOneWidget);
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Participer consomme les deux tickets hebdomadaires puis se désactive',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: FridayArenaScreen(now: () => DateTime.utc(2026, 12, 18, 20)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const ValueKey('friday-play')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(FridayParticipationScreen), findsOneWidget);
      expect(find.textContaining('Manche 1/3'), findsWidgets);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('friday_local_tickets_2026-12-18'), 1);

      // Retour au hub : il reste un ticket.
      await tester.tap(find.byTooltip('Retour').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FridayArenaScreen), findsOneWidget);
      expect(
        find.textContaining('1 Ticket du Vendredi disponible'),
        findsOneWidget,
      );

      // Deuxième participation : le second ticket est consommé.
      await tester.tap(find.byKey(const ValueKey('friday-play')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FridayParticipationScreen), findsOneWidget);
      expect(prefs.getInt('friday_local_tickets_2026-12-18'), 0);
      await tester.tap(find.byTooltip('Retour').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Aucun ticket restant'), findsOneWidget);
      final play = tester.widget<FilledButton>(
        find.byKey(const ValueKey('friday-play')),
      );
      expect(play.onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
