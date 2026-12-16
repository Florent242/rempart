import 'package:flutter/material.dart';

/// Route d'écran Blocade : fondu + léger glissement horizontal, désactivée
/// si le système demande de réduire les animations.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  AppPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final reduceMotion =
              MediaQuery.maybeOf(context)?.disableAnimations ?? false;
          if (reduceMotion) return child;
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          final slide = Tween<Offset>(
            begin: const Offset(0.05, 0),
            end: Offset.zero,
          ).animate(curved);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(position: slide, child: child),
          );
        },
      );
}

/// Raccourci pour pousser un écran avec la transition standard de l'app.
Future<T?> pushAppPage<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(AppPageRoute<T>(builder: (_) => page));
}

/// Raccourci pour remplacer l'écran courant avec la transition standard.
Future<T?> replaceAppPage<T>(BuildContext context, Widget page) {
  return Navigator.of(
    context,
  ).pushReplacement<T, dynamic>(AppPageRoute<T>(builder: (_) => page));
}

/// Route standard paramétrée par une [builder], pour les écrans qui ont
/// besoin du contexte de navigation (dialogues, retours).
AppPageRoute<T> appPageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder);
