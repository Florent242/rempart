import 'package:flutter/foundation.dart' show kIsWeb;

/// Liens de partage de Rempart (ami, code de salon…).
class AppLinks {
  AppLinks._();

  /// Adresse publique de secours hors web (lien universel vers la PWA).
  static const String _publicBase = 'https://florent242.github.io/rempart/';

  static const String friendCodeParam = 'ami';

  static String? _pendingFriendCode;

  static bool get hasPendingFriendCode =>
      _pendingFriendCode != null && _pendingFriendCode!.isNotEmpty;

  static String? get pendingFriendCode => _pendingFriendCode;

  static String normalizeFriendCode(String code) => code.trim().toUpperCase();

  /// Lien direct à partager pour qu'un ami nous ajoute.
  ///
  /// Sur le web, on réutilise l'origine courante (https://…/rempart/?ami=CODE)
  /// pour que le lien corresponde au déploiement réel. Sur mobile, on pointe
  /// vers la PWA publique, qui ouvre l'application dans le navigateur.
  static String friendShareLink(String code, {Uri? baseUri}) {
    final clean = normalizeFriendCode(code);
    Uri base;
    if (kIsWeb || baseUri != null) {
      base = baseUri ?? Uri.base;
      if (base.scheme.isEmpty || base.host.isEmpty) {
        base = Uri.parse(_publicBase);
      } else {
        final path = base.path.isEmpty ? '/' : base.path;
        base = Uri(
          scheme: base.scheme,
          userInfo: base.userInfo,
          host: base.host,
          port: base.hasPort ? base.port : null,
          path: path,
          queryParameters: {friendCodeParam: clean},
        );
      }
    } else {
      base = Uri.parse(
        _publicBase,
      ).replace(queryParameters: {friendCodeParam: clean});
    }
    return base.toString();
  }

  /// Message prêt à coller dans une messagerie.
  static String friendShareMessage(String code) {
    final clean = normalizeFriendCode(code);
    return 'Ajoute-moi sur Rempart (code ami $clean) : '
        '${friendShareLink(clean)}';
  }

  /// Lit le code ami présent dans l'URL d'ouverture (?ami=ABC123).
  static void captureIncoming({Uri? uri, bool kIsWebOverride = kIsWeb}) {
    try {
      final u = uri ?? Uri.base;
      final raw = u.queryParameters[friendCodeParam];
      if (raw == null) return;
      final code = normalizeFriendCode(raw);
      if (code.isNotEmpty) _pendingFriendCode = code;
    } catch (_) {
      // URL illisible : aucun lien entrant à traiter.
    }
  }

  static String? takePendingFriendCode() {
    final code = _pendingFriendCode;
    _pendingFriendCode = null;
    return code;
  }

  static void clearPendingFriendCode() => _pendingFriendCode = null;
}
