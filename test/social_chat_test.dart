import 'package:blocade/core/chat.dart';
import 'package:blocade/screens/account_screen.dart';
import 'package:blocade/screens/friends_screen.dart';
import 'package:blocade/services/room_service.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ChatMessage : aller-retour payload et valeurs par défaut', () {
    final sentAt = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final msg = ChatMessage(
      userId: 'u1',
      name: 'Alice',
      text: 'Salut !',
      sentAt: sentAt,
    );
    final payload = msg.toPayload();
    final parsed = ChatMessage.fromPayload(payload);
    expect(parsed.userId, 'u1');
    expect(parsed.name, 'Alice');
    expect(parsed.text, 'Salut !');
    expect(parsed.sentAt.millisecondsSinceEpoch, sentAt.millisecondsSinceEpoch);

    final fallback = ChatMessage.fromPayload({'text': '  coucou  '});
    expect(fallback.userId, '');
    expect(fallback.name, 'Joueur');
    expect(fallback.text, 'coucou');
  });

  test('describeOnlineError traduit les erreurs amis', () {
    expect(describeOnlineError('FRIEND_NOT_FOUND'), contains('introuvable'));
    expect(describeOnlineError('ALREADY_FRIENDS'), contains('déjà amis'));
    expect(describeOnlineError('CANNOT_ADD_SELF'), contains('toi-même'));
    expect(describeOnlineError('REQUEST_PENDING'), contains('attente'));
    expect(describeOnlineError('ROOM_NOT_LOBBY'), contains('plus en attente'));
    expect(describeOnlineError('NOT_FRIENDS'), contains('ami'));
  });

  testWidgets('Écran Mon compte hors-ligne : pseudo et message clair', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AccountScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Mon compte'), findsOneWidget);
    expect(find.text('HORS-LIGNE'), findsOneWidget);
    expect(
      find.textContaining('Mode hors-ligne : tes parties restent'),
      findsOneWidget,
    );
    expect(find.textContaining('Supabase'), findsNothing);
    expect(find.text('COMPTE E-MAIL'), findsNothing);
    expect(find.textContaining('profiles'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'NouveauPseudo');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(AppSession.instance.displayName, 'NouveauPseudo');
  });

  testWidgets('Écran Amis hors-ligne : message explicite', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FriendsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Amis'), findsOneWidget);
    expect(
      find.textContaining('nécessitent une connexion Supabase'),
      findsOneWidget,
    );
  });

  testWidgets('Mon compte hors-ligne expose le pseudo sans blocs inutiles', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AccountScreen()));
    await tester.pumpAndSettle();
    expect(find.text('PSEUDO'), findsOneWidget);
    expect(find.text('HORS-LIGNE'), findsOneWidget);
  });
}
