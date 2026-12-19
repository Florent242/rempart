import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/share_link.dart';
import 'core/theme.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/onboarding_store.dart';
import 'services/session.dart';
import 'widgets/common.dart';
import 'widgets/password_reset_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLinks.captureIncoming();
  // On affiche l'application immédiatement : l'initialisation Supabase et le
  // profil se terminent en arrière-plan derrière l'écran de chargement.
  runApp(const BlocadeApp());
  unawaited(AppSession.instance.init());
}

class BlocadeApp extends StatefulWidget {
  const BlocadeApp({super.key});

  @override
  State<BlocadeApp> createState() => _BlocadeAppState();
}

class _BlocadeAppState extends State<BlocadeApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  bool _recoveryDialogOpen = false;

  @override
  void initState() {
    super.initState();
    AppSession.instance.addListener(_onSessionChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onSessionChanged());
  }

  @override
  void dispose() {
    AppSession.instance.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!AppSession.instance.passwordRecoveryPending || _recoveryDialogOpen) {
      return;
    }
    _recoveryDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navContext = _navigatorKey.currentContext;
      if (!mounted || navContext == null) {
        _recoveryDialogOpen = false;
        return;
      }
      await showDialog<void>(
        context: navContext,
        barrierDismissible: false,
        builder: (_) => const PasswordResetDialog(),
      );
      _recoveryDialogOpen = false;
      AppSession.instance.consumePasswordRecovery();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rempart',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: buildAppTheme(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: 1.3,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const _RootGate(),
    );
  }
}

/// Aiguillage racine : onboarding (premier lancement) → écran d'auth →
/// accueil, selon l'état de session.
class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  bool _loading = true;
  bool _onboarded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Onboarding et session sont lus en parallèle pour réduire l'attente.
    final results = await Future.wait([
      OnboardingStore.hasSeen(),
      _waitForSession(),
    ]);
    if (!mounted) return;
    setState(() {
      _onboarded = results.first as bool;
      _loading = false;
    });
  }

  Future<void> _waitForSession() async {
    final session = AppSession.instance;
    if (session.ready) return;
    final completer = Completer<void>();
    void listener() {
      if (session.ready && !completer.isCompleted) {
        completer.complete();
      }
    }

    session.addListener(listener);
    if (session.ready && !completer.isCompleted) completer.complete();
    try {
      await completer.future;
    } finally {
      session.removeListener(listener);
    }
  }

  Future<void> _finishOnboarding() async {
    await OnboardingStore.markSeen();
    if (!mounted) return;
    setState(() => _onboarded = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _GateSplash();
    return AnimatedBuilder(
      animation: AppSession.instance,
      builder: (context, _) {
        if (!_onboarded) {
          return OnboardingScreen(onDone: _finishOnboarding);
        }
        if (!AppSession.instance.hasSession) {
          return const AuthScreen();
        }
        return const HomeScreen();
      },
    );
  }
}

class _GateSplash extends StatelessWidget {
  const _GateSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/branding/logo.png',
                        width: 64,
                        height: 64,
                        filterQuality: FilterQuality.medium,
                      ),
                      const SizedBox(height: 14),
                      Text('Rempart', style: AppText.display(size: 28)),
                    ],
                  ),
                ),
              ),
              // Crédit seul, sans logo Utopia, tout en bas de l'écran.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                child: Text(
                  'by Utopia Software Entertainment',
                  textAlign: TextAlign.center,
                  style: AppText.body(size: 11.5, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
