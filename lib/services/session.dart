import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_config.dart';
import 'presence.dart';

/// Session applicative : initialise Supabase, gère l'inscription / connexion
/// (e-mail, Google, invité anonyme) et le profil (pseudo, code ami).
/// La connexion Apple est désactivée pour le moment.
class AppSession extends ChangeNotifier {
  AppSession._();

  static final AppSession instance = AppSession._();

  /// Mémorise le choix « Jouer hors-ligne sans connexion » : sans cela, un
  /// retour arrière ou une réouverture de la PWA ramenait à l'écran de
  /// connexion (la session local n'existait qu'en mémoire).
  static const String _localGuestKey = 'rempart_local_guest_v1';

  bool _ready = false;
  bool _backendReady = false;
  bool _online = false;
  bool _guestLocal = false;
  String? _error;
  String? _userId;
  String _displayName = 'Joueur';
  String _friendCode = '';
  StreamSubscription<AuthState>? _authSub;
  bool _passwordRecoveryPending = false;

  bool get ready => _ready;
  bool get configured => AppConfig.isSupabaseConfigured;

  /// Vrai si le client Supabase est initialisé (même sans utilisateur).
  bool get backendReady => _backendReady;

  /// Vrai si Supabase est initialisé ET qu'un utilisateur est authentifié.
  bool get online => _online;

  /// Vrai si l'utilisateur a choisi de jouer en invité local hors-ligne.
  bool get guestLocal => _guestLocal;

  /// Vrai si l'accueil doit être accessible (compte en ligne ou invité local).
  bool get hasSession => _online || _guestLocal;

  String? get error => _error;
  String? get userId => _userId;
  String get displayName => _displayName;

  /// Code court (6 caractères) à partager pour ajouter un ami.
  String get friendCode => _friendCode;

  /// Client Supabase utilisable pour les fonctionnalités en ligne (authentifié).
  SupabaseClient? get client => _online ? _rawClient : null;

  SupabaseClient? get _rawClient {
    if (!_backendReady) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Vrai après ouverture de l'application via un lien de réinitialisation
  /// de mot de passe (il faut proposer un nouveau mot de passe).
  bool get passwordRecoveryPending => _passwordRecoveryPending;

  bool get isAnonymous {
    if (!_online) return true;
    try {
      return Supabase.instance.client.auth.currentUser?.isAnonymous ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Vrai pour un compte permanent (e-mail, Google ou Apple historique).
  bool get isRegistered => _online && !isAnonymous;

  String? get email {
    if (!_online) return null;
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  /// Libellé court du fournisseur de connexion : GOOGLE, APPLE ou E-MAIL.
  String get providerLabel {
    if (!_online) return 'HORS-LIGNE';
    if (isAnonymous) return 'INVITÉ';
    try {
      final meta =
          Supabase.instance.client.auth.currentUser?.appMetadata ?? const {};
      final provider = (meta['provider'] as String? ?? '').toLowerCase();
      if (provider == 'google') return 'GOOGLE';
      if (provider == 'apple') return 'APPLE';
      final providers = meta['providers'];
      if (providers is List && providers.contains('google')) {
        return 'GOOGLE';
      }
      if (providers is List && providers.contains('apple')) {
        return 'APPLE';
      }
    } catch (_) {}
    return 'E-MAIL';
  }

  Future<void> init() async {
    final savedLocalGuest = await _readLocalGuest();
    if (!configured) {
      _ready = true;
      _backendReady = false;
      _online = false;
      _guestLocal = savedLocalGuest;
      if (savedLocalGuest) _displayName = 'Invité';
      _error = null;
      notifyListeners();
      return;
    }
    try {
      if (!_isSupabaseInitialized()) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabaseAnonKey,
        );
      }
      _backendReady = true;
      final c = Supabase.instance.client;
      final user = c.auth.currentUser;
      if (user != null) {
        // On rend la main immédiatement avec les informations locales de la
        // session : le profil réseau et la présence sont chargés en arrière-plan.
        _online = true;
        _guestLocal = false;
        _userId = user.id;
        _displayName = _nameFromMetadata(user) ?? 'Joueur';
        if (savedLocalGuest) unawaited(_writeLocalGuest(false));
      } else {
        _online = false;
        _userId = null;
        _guestLocal = savedLocalGuest;
        if (savedLocalGuest) _displayName = 'Invité';
      }
      _listenAuth();
      _error = null;
      _ready = true;
      notifyListeners();
      if (user != null) {
        unawaited(_hydrateUser(user));
      }
      return;
    } catch (e) {
      _backendReady = false;
      _online = false;
      _guestLocal = savedLocalGuest;
      if (savedLocalGuest) _displayName = 'Invité';
      _error = _friendlyInitError(e);
    }
    _ready = true;
    notifyListeners();
  }

  Future<bool> _readLocalGuest() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_localGuestKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _writeLocalGuest(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (enabled) {
        await prefs.setBool(_localGuestKey, true);
      } else {
        await prefs.remove(_localGuestKey);
      }
    } catch (_) {
      // Stockage indisponible : la session local reste en mémoire.
    }
  }

  /// Complète la session avec le profil Supabase et la présence en ligne.
  Future<void> _hydrateUser(User user) async {
    await _loadOrCreateProfile(user);
    if (_online && _userId == user.id) {
      _startPresence();
      notifyListeners();
    }
  }

  bool _isSupabaseInitialized() {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> retry() async {
    _ready = false;
    _error = null;
    notifyListeners();
    await init();
  }

  void _listenAuth() {
    _authSub?.cancel();
    try {
      final c = Supabase.instance.client;
      _authSub = c.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          _passwordRecoveryPending = true;
          notifyListeners();
          return;
        }
        if (state.event == AuthChangeEvent.signedOut) {
          _online = false;
          _userId = null;
          _friendCode = '';
          _displayName = 'Joueur';
          unawaited(OnlinePresence.instance.stop());
          notifyListeners();
          return;
        }
        if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.userUpdated ||
            state.event == AuthChangeEvent.initialSession) {
          final user = state.session?.user;
          if (user != null) {
            _guestLocal = false;
            unawaited(_applyUser(user));
          }
        }
      });
    } catch (_) {}
  }

  void _startPresence() {
    final c = client;
    final uid = userId;
    if (c == null || uid == null) return;
    unawaited(OnlinePresence.instance.start(c, uid));
  }

  void consumePasswordRecovery() {
    if (!_passwordRecoveryPending) return;
    _passwordRecoveryPending = false;
    notifyListeners();
  }

  Future<void> _applyUser(User user, {bool notify = true}) async {
    _online = true;
    _guestLocal = false;
    await _writeLocalGuest(false);
    _userId = user.id;
    await _loadOrCreateProfile(user);
    _startPresence();
    if (notify) notifyListeners();
  }

  Future<void> _loadOrCreateProfile(User user) async {
    final c = _rawClient;
    if (c == null) return;
    try {
      final row = await c
          .from('profiles')
          .select('display_name, friend_code')
          .eq('id', user.id)
          .maybeSingle();
      final existingName = (row?['display_name'] as String?)?.trim();
      if (row != null &&
          existingName != null &&
          existingName.isNotEmpty &&
          existingName != 'Joueur') {
        _displayName = existingName;
        _friendCode = row['friend_code'] as String? ?? '';
        return;
      }
      final metaName = _nameFromMetadata(user);
      final fallback = 'Joueur ${user.id.substring(0, 4).toUpperCase()}';
      _displayName = metaName ?? existingName ?? fallback;
      final saved = await c
          .from('profiles')
          .upsert({'id': user.id, 'display_name': _displayName})
          .select('friend_code')
          .maybeSingle();
      _friendCode =
          saved?['friend_code'] as String? ??
          row?['friend_code'] as String? ??
          '';
    } catch (_) {
      _displayName =
          _nameFromMetadata(user) ??
          'Joueur ${user.id.substring(0, 4).toUpperCase()}';
    }
  }

  String? _nameFromMetadata(User user) {
    final meta = user.userMetadata ?? const {};
    for (final key in const ['display_name', 'full_name', 'name']) {
      final value = meta[key];
      if (value is String && value.trim().isNotEmpty) {
        final trimmed = value.trim();
        return trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
      }
    }
    final mail = user.email;
    if (mail != null && mail.contains('@')) {
      final local = mail.split('@').first.trim();
      if (local.isNotEmpty) {
        return local.length > 20 ? local.substring(0, 20) : local;
      }
    }
    return null;
  }

  /// Recharge le profil depuis le serveur (pseudo, code ami).
  Future<void> refreshProfile() async {
    await _loadProfile();
    notifyListeners();
  }

  Future<void> updateDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _displayName = trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
    notifyListeners();
    final c = _rawClient;
    if (c == null || _userId == null) return;
    try {
      await c.from('profiles').upsert({
        'id': _userId,
        'display_name': _displayName,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // Le pseudo local reste modifié même si le réseau est indisponible.
    }
  }

  /// Continue en invité : session anonyme Supabase si le backend est
  /// disponible, sinon invité local (parties hors-ligne uniquement).
  Future<String?> continueAsGuest() async {
    final c = _rawClient;
    if (c != null) {
      try {
        var user = c.auth.currentUser;
        if (user == null) {
          final res = await c.auth.signInAnonymously();
          user = res.user ?? res.session?.user;
        }
        if (user == null) return 'Connexion invité impossible.';
        _guestLocal = false;
        _error = null;
        await _applyUser(user);
        notifyListeners();
        return null;
      } catch (e) {
        return 'Connexion invité impossible : ${_friendlyAuthError(e)}';
      }
    }
    _guestLocal = true;
    _online = false;
    _userId = null;
    _error = null;
    await _writeLocalGuest(true);
    if (_displayName.isEmpty || _displayName == 'Joueur') {
      _displayName = 'Invité';
    }
    notifyListeners();
    return null;
  }

  /// Joue hors-ligne sans aucun compte, même si Supabase est configuré.
  Future<void> continueOffline() async {
    await OnlinePresence.instance.stop();
    _online = false;
    _userId = null;
    _friendCode = '';
    _error = null;
    _guestLocal = true;
    await _writeLocalGuest(true);
    if (_displayName.isEmpty || _displayName == 'Joueur') {
      _displayName = 'Invité';
    }
    notifyListeners();
  }

  /// Connexion e-mail (mot de passe). Remplace la session invité éventuelle.
  Future<String?> signInWithEmail(String email, String password) async {
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    if (email.trim().isEmpty || password.isEmpty) {
      return 'Renseigne un e-mail et un mot de passe.';
    }
    try {
      final res = await c.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (res.user != null) {
        _guestLocal = false;
        await _applyUser(res.user!);
        notifyListeners();
      }
      return null;
    } catch (e) {
      return 'Connexion impossible : ${_friendlyAuthError(e)}';
    }
  }

  Future<String?> signUpWithEmail(
    String email,
    String password, {
    String? displayName,
  }) async {
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    if (email.trim().isEmpty || !email.trim().contains('@')) {
      return 'Renseigne une adresse e-mail valide.';
    }
    if (password.length < 6) {
      return 'Renseigne un e-mail et un mot de passe d’au moins 6 caractères.';
    }
    final chosenName = (displayName ?? _displayName).trim();
    final name = chosenName.isEmpty
        ? 'Joueur'
        : (chosenName.length > 20 ? chosenName.substring(0, 20) : chosenName);
    try {
      final res = await c.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': name},
      );
      if (res.session == null) {
        return 'Compte créé ! Confirme ton adresse e-mail (lien reçu par '
            'mail), puis connecte-toi.';
      }
      if (res.user != null) {
        _guestLocal = false;
        await _applyUser(res.user!);
        notifyListeners();
      }
      return null;
    } catch (e) {
      return 'Inscription impossible : ${_friendlyAuthError(e)}';
    }
  }

  /// Connexion OAuth (Google ou Apple) via le navigateur système.
  /// La session est finalisée au retour par le deep link
  /// `rempart://login-callback` (écouté par supabase_flutter).
  Future<String?> signInWithOAuth(OAuthProvider provider) async {
    if (provider == OAuthProvider.apple && !AppConfig.appleSignInEnabled) {
      return 'La connexion avec Apple est désactivée pour le moment.';
    }
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    final label = provider == OAuthProvider.google ? 'Google' : 'Apple';
    try {
      final ok = await c.auth.signInWithOAuth(
        provider,
        redirectTo: AppConfig.oauthRedirect,
        // Sur mobile le navigateur système est nécessaire ; sur le web,
        // Supabase revient directement dans l'onglet courant.
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!ok) return 'Impossible d’ouvrir la page de connexion $label.';
      return null;
    } catch (e) {
      return 'Connexion $label impossible : ${_friendlyAuthError(e)}';
    }
  }

  /// Déconnexion complète : renvoie vers l'écran de connexion.
  Future<String?> signOut() async {
    final c = _rawClient;
    _guestLocal = false;
    await _writeLocalGuest(false);
    if (c != null) {
      try {
        await c.auth.signOut();
      } catch (e) {
        return 'Déconnexion impossible : ${_friendlyAuthError(e)}';
      }
    }
    await OnlinePresence.instance.stop();
    _online = false;
    _userId = null;
    _friendCode = '';
    _displayName = 'Joueur';
    notifyListeners();
    return null;
  }

  /// Déconnecte le compte e-mail et repasse en session anonyme.
  Future<String?> signOutToAnonymous() async {
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    try {
      await c.auth.signOut();
      _online = false;
      _userId = null;
      _friendCode = '';
      _displayName = 'Joueur';
      await OnlinePresence.instance.stop();
      final res = await c.auth.signInAnonymously();
      final user = res.user ?? res.session?.user;
      if (user == null) return 'Connexion anonyme impossible.';
      _guestLocal = false;
      await _writeLocalGuest(false);
      _online = true;
      _error = null;
      await _applyUser(user);
      notifyListeners();
      return null;
    } catch (e) {
      return 'Déconnexion impossible : ${_friendlyAuthError(e)}';
    }
  }

  /// Envoie un e-mail de réinitialisation du mot de passe.
  Future<String?> sendPasswordResetEmail(String email) async {
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    final trimmed = email.trim();
    if (trimmed.isEmpty || !trimmed.contains('@') || trimmed.contains(' ')) {
      return 'Renseigne une adresse e-mail valide.';
    }
    try {
      await c.auth.resetPasswordForEmail(
        trimmed,
        redirectTo: AppConfig.passwordResetRedirect,
      );
      return null;
    } catch (e) {
      return 'Envoi impossible : ${_friendlyAuthError(e)}';
    }
  }

  /// Change le mot de passe de la session courante (après lien de
  /// réinitialisation ou depuis le compte connecté).
  Future<String?> updatePassword(String password) async {
    if (password.length < 6) {
      return 'Le mot de passe doit contenir au moins 6 caractères.';
    }
    final c = _rawClient;
    if (c == null) return 'Supabase non configuré.';
    try {
      await c.auth.updateUser(UserAttributes(password: password));
      return null;
    } catch (e) {
      return 'Modification impossible : ${_friendlyAuthError(e)}';
    }
  }

  Future<void> _loadProfile() async {
    final c = client;
    if (c == null || _userId == null) return;
    try {
      final row = await c
          .from('profiles')
          .select('display_name, friend_code')
          .eq('id', _userId!)
          .maybeSingle();
      final n = row?['display_name'] as String?;
      if (n != null && n.trim().isNotEmpty) _displayName = n;
      final fc = row?['friend_code'] as String?;
      if (fc != null && fc.isNotEmpty) _friendCode = fc;
    } catch (_) {}
  }

  String _friendlyAuthError(Object e) {
    if (e is AuthException) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid login credentials')) {
        return 'E-mail ou mot de passe incorrect.';
      }
      if (m.contains('email not confirmed')) {
        return 'Confirme ton adresse e-mail avant de te connecter.';
      }
      if (m.contains('already registered') ||
          m.contains('already been registered')) {
        return 'Un compte existe déjà avec cet e-mail. Connecte-toi.';
      }
      if (m.contains('anonymous') &&
          (m.contains('disabled') || m.contains('not enabled'))) {
        return 'Les connexions invité sont désactivées dans Supabase '
            '(Authentication > Providers > Anonymous).';
      }
      if (m.contains('rate limit') || m.contains('too many')) {
        return 'Trop de tentatives. Réessaie dans quelques minutes.';
      }
      if (m.contains('provider is not enabled') ||
          m.contains('unsupported provider')) {
        return 'Ce fournisseur n’est pas encore activé. Utilise l’e-mail ou '
            'continue en invité.';
      }
      return e.message;
    }
    return e.toString();
  }

  String _friendlyInitError(Object e) {
    final msg = e.toString();
    if (msg.contains('anonymous')) {
      return 'Les connexions anonymes sont désactivées dans Supabase '
          '(Authentication > Providers > Anonymous).';
    }
    return msg;
  }

  /// Réinitialise l'état local (tests widgets uniquement).
  @visibleForTesting
  void debugReset() {
    _ready = true;
    _backendReady = false;
    _online = false;
    _guestLocal = false;
    _error = null;
    _userId = null;
    _displayName = 'Joueur';
    _friendCode = '';
    _passwordRecoveryPending = false;
    notifyListeners();
  }
}
