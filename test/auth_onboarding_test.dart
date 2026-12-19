import 'dart:io';

import 'package:blocade/core/theme.dart';
import 'package:blocade/screens/auth_screen.dart';
import 'package:blocade/screens/onboarding_screen.dart';
import 'package:blocade/services/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Inter', [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
  ]);
  await load('Gelasio', [
    'Gelasio-Regular.ttf',
    'Gelasio-SemiBold.ttf',
    'Gelasio-Bold.ttf',
    'Gelasio-Italic.ttf',
  ]);
}

Widget _app(Widget home) => MaterialApp(
  theme: buildAppTheme(),
  locale: const Locale('fr'),
  supportedLocales: const [Locale('fr')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  // Laisse le temps à l'animation de scroll du champ actif de se terminer
  // avant de taper, sinon le hit-test vise une position intermédiaire.
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSession.instance.debugReset();
  });

  testWidgets('Onboarding : 3 étapes puis Commencer', (tester) async {
    var done = 0;
    await tester.pumpWidget(_app(OnboardingScreen(onDone: () => done++)));
    await tester.pumpAndSettle();

    expect(find.text('Trace ton chemin.'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-skip')), findsOneWidget);

    await _tapKey(tester, 'onboarding-next');
    await tester.pumpAndSettle();
    expect(find.text('Dresse tes murs.'), findsOneWidget);

    await _tapKey(tester, 'onboarding-next');
    await tester.pumpAndSettle();
    expect(find.text('Joue à plusieurs.'), findsOneWidget);

    await _tapKey(tester, 'onboarding-next');
    await tester.pumpAndSettle();
    expect(done, 1);
  });

  testWidgets('Onboarding : Passer termine immédiatement', (tester) async {
    var done = 0;
    await tester.pumpWidget(_app(OnboardingScreen(onDone: () => done++)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pump();
    expect(done, 1);
  });

  testWidgets('Onboarding : icônes des étapes côte à côte et cliquables', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(_app(OnboardingScreen(onDone: () => done++)));
    await tester.pumpAndSettle();

    final i0 = find.byKey(const ValueKey('onboarding-icon-0'));
    final i1 = find.byKey(const ValueKey('onboarding-icon-1'));
    final i2 = find.byKey(const ValueKey('onboarding-icon-2'));
    expect(i0, findsOneWidget);
    expect(i1, findsOneWidget);
    expect(i2, findsOneWidget);

    final c0 = tester.getCenter(i0);
    final c1 = tester.getCenter(i1);
    final c2 = tester.getCenter(i2);
    expect(c0.dy, closeTo(c1.dy, 0.01));
    expect(c1.dy, closeTo(c2.dy, 0.01));
    expect(c0.dx, lessThan(c1.dx));
    expect(c1.dx, lessThan(c2.dx));

    await tester.tap(i2);
    await tester.pumpAndSettle();
    expect(find.text('Joue à plusieurs.'), findsOneWidget);

    await tester.tap(i0);
    await tester.pumpAndSettle();
    expect(find.text('Trace ton chemin.'), findsOneWidget);
  });

  testWidgets(
    'Écran d’auth hors-ligne : fournisseurs visibles mais désactivés',
    (tester) async {
      await tester.pumpWidget(_app(const AuthScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Bon retour.'), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-offline-notice')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-google')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-apple')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-guest')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-forgot')), findsOneWidget);
      expect(find.text('Continuer avec Google'), findsOneWidget);
      expect(find.text('Continuer avec Apple'), findsOneWidget);

      final google = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('auth-google')),
      );
      final apple = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('auth-apple')),
      );
      expect(google.onPressed, isNull);
      expect(apple.onPressed, isNull);
    },
  );

  testWidgets('Connexion e-mail : validation puis message hors-ligne', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'pas-un-email',
    );
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('adresse e-mail valide'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'joueur@example.com',
    );
    await tester.enterText(find.byKey(const ValueKey('auth-password')), '');
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('Renseigne ton mot de passe'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('Supabase n’est pas configuré'), findsOneWidget);
  });

  testWidgets('Inscription : pseudo, confirmation et validations', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthScreen()));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'auth-tab-signup');
    expect(find.text('Créer ton compte.'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-confirm')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'nouveau@example.com',
    );
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('Choisis un pseudo'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('auth-name')), 'Camille');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), '123');
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('au moins 6 caractères'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-confirm')),
      'autre123',
    );
    await _tapKey(tester, 'auth-submit');
    expect(find.textContaining('ne correspondent pas'), findsOneWidget);
  });

  testWidgets('Mot de passe oublié : boîte de dialogue et erreur hors-ligne', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthScreen()));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'auth-forgot');
    await tester.pumpAndSettle();
    expect(find.text('Mot de passe oublié'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('forgot-email')),
      'joueur@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('forgot-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Supabase non configuré'), findsOneWidget);
  });

  testWidgets('Continuer en invité : session locale puis accueil accessible', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthScreen()));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'auth-guest');
    await tester.pumpAndSettle();
    expect(AppSession.instance.hasSession, isTrue);
    expect(AppSession.instance.guestLocal, isTrue);
    expect(AppSession.instance.displayName, 'Invité');

    final err = await AppSession.instance.signOut();
    expect(err, isNull);
    expect(AppSession.instance.hasSession, isFalse);
  });

  test(
    'AppSession : OAuth et e-mail hors-ligne renvoient des erreurs claires',
    () async {
      final google = await AppSession.instance.signInWithOAuth(
        OAuthProvider.google,
      );
      expect(google, contains('Supabase non configuré'));
      final apple = await AppSession.instance.signInWithOAuth(
        OAuthProvider.apple,
      );
      expect(apple, contains('désactivée'));
      final mail = await AppSession.instance.signInWithEmail(
        'a@b.fr',
        'secret',
      );
      expect(mail, contains('Supabase non configuré'));
      final up = await AppSession.instance.signUpWithEmail('a@b.fr', 'secret');
      expect(up, contains('Supabase non configuré'));
    },
  );

  test(
    'AppSession : l’invité hors-ligne survit à une réouverture (reload PWA)',
    () async {
      await AppSession.instance.continueOffline();
      expect(AppSession.instance.guestLocal, isTrue);
      expect(AppSession.instance.hasSession, isTrue);

      // Simule un rechargement complet de la PWA : l'état mémoire est perdu,
      // seules les préférences persistent.
      AppSession.instance.debugReset();
      expect(AppSession.instance.hasSession, isFalse);

      await AppSession.instance.init();
      expect(AppSession.instance.guestLocal, isTrue);
      expect(AppSession.instance.hasSession, isTrue);
      expect(AppSession.instance.online, isFalse);
      expect(AppSession.instance.displayName, 'Invité');

      // Se déconnecter efface bien la session locale persistée.
      await AppSession.instance.signOut();
      expect(AppSession.instance.hasSession, isFalse);
      AppSession.instance.debugReset();
      await AppSession.instance.init();
      expect(AppSession.instance.guestLocal, isFalse);
      expect(AppSession.instance.hasSession, isFalse);
    },
  );
}
