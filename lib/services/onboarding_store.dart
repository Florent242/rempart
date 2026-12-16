import 'package:shared_preferences/shared_preferences.dart';

/// Mémorise que l'onboarding a déjà été vu sur cet appareil.
class OnboardingStore {
  OnboardingStore._();

  static const String _key = 'rempart_onboarding_v1';

  static Future<bool> hasSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return true;
    }
  }

  static Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {
      // Stockage local indisponible : l'utilisateur reverra l'onboarding.
    }
  }

  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}
