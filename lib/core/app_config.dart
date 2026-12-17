import 'package:flutter/foundation.dart' show kIsWeb;

/// Configuration Supabase fournie via `--dart-define`.
///
/// Exemple :
/// flutter run \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJhbGci...
class AppConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String _passwordResetRedirectEnv = String.fromEnvironment(
    'PASSWORD_RESET_REDIRECT',
  );
  static const String _oauthRedirectEnv = String.fromEnvironment(
    'OAUTH_REDIRECT',
  );

  /// La connexion Apple est désactivée pour le moment (identifiants Apple
  /// Developer non configurés). Le bouton reste visible mais inactif et
  /// `AppSession.signInWithOAuth` refuse proprement le fournisseur.
  static const bool appleSignInEnabled = false;

  /// URL de redirection du lien « mot de passe oublié ».
  /// À déclarer aussi dans Supabase : Authentication > URL Configuration.
  /// Sur le web, la redirection revient à l'origine de l'application.
  static String get passwordResetRedirect {
    if (kIsWeb) {
      if (_passwordResetRedirectEnv.isNotEmpty) {
        return _passwordResetRedirectEnv;
      }
      return _webBaseUrl;
    }
    return _passwordResetRedirectEnv.isEmpty
        ? 'rempart://reset-password'
        : _passwordResetRedirectEnv;
  }

  /// URL de retour OAuth (Google / Apple).
  /// À déclarer aussi dans Supabase : Authentication > URL Configuration.
  /// Sur le web, Supabase renvoie vers l'origine courante (localhost ou
  /// domaine de déploiement) et `supabase_flutter` lit le lien au chargement.
  static String get oauthRedirect {
    if (kIsWeb) {
      if (_oauthRedirectEnv.isNotEmpty) return _oauthRedirectEnv;
      return _webBaseUrl;
    }
    return _oauthRedirectEnv.isEmpty
        ? 'rempart://login-callback'
        : _oauthRedirectEnv;
  }

  /// URL de base du site web (origine + chemin de déploiement), sans
  /// paramètre de requête ni fragment : `resolve('.')` gère aussi un
  /// déploiement sous un sous-chemin (GitHub Pages, etc.).
  static String get _webBaseUrl => Uri.base.resolve('.').toString();

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
