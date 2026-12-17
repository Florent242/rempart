import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Fond papier ivoire : dégradé très doux et trame de points discrète.
class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF8F4EB), AppColors.bg, Color(0xFFEDE6D7)],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: CustomPaint(painter: const _PaperDotPainter(), child: child),
    );
  }
}

class _PaperDotPainter extends CustomPainter {
  const _PaperDotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8C7B5C).withValues(alpha: 0.06);
    const step = 28.0;
    for (double y = 14; y < size.height; y += step) {
      final odd = ((y - 14) / step).round().isOdd;
      for (double x = odd ? 28 : 14; x < size.width; x += step * 2) {
        canvas.drawCircle(Offset(x, y), 0.9, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final bool highlight;

  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);
    final bg = color ?? AppColors.surface;
    final side = BorderSide(
      color: highlight ? AppColors.ink : AppColors.border,
      width: highlight ? 1.4 : 1.0,
    );
    const shadow = [
      BoxShadow(color: Color(0x102B2418), blurRadius: 2, offset: Offset(0, 1)),
    ];
    if (onTap == null) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.fromBorderSide(side),
          boxShadow: shadow,
        ),
        child: child,
      );
    }
    return Container(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: shadow),
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: radius, side: side),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: AppColors.ink.withValues(alpha: 0.06),
          highlightColor: AppColors.ink.withValues(alpha: 0.03),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Entrée de menu : icône discrète, titre serif, sous-titre et chevron.
class BigMenuButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;
  final String? badge;

  const BigMenuButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: SectionCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: AppText.display(size: 17.5, height: 1.1),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: color.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            badge!,
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              color: color,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.arrow_forward_rounded,
              color: enabled ? AppColors.textMuted : AppColors.border,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill({super.key, required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: AppText.sans,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class PlayerDot extends StatelessWidget {
  final int index;
  final double size;
  const PlayerDot({super.key, required this.index, this.size = 12});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.playerColor(index);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.55),
          width: size * 0.09,
        ),
      ),
    );
  }
}

String modeLabel(dynamic mode) {
  final name = mode.toString().split('.').last;
  switch (name) {
    case 'classic':
      return 'Classique';
    case 'bullseye':
      return 'Bullseye';
    case 'beacon':
      return 'Bascule';
    case 'arena':
      return 'Arène BR';
    case 'run':
      return 'Parcours';
    default:
      return name;
  }
}

String modeDescription(dynamic mode) {
  final name = mode.toString().split('.').last;
  switch (name) {
    case 'classic':
      return '2 à 5 joueurs. Bords opposés à 2, ligne du haut à 3–5.';
    case 'bullseye':
      return 'Course au centre, 2 à 6 joueurs, figure adaptée.';
    case 'beacon':
      return 'Atteins ta balise : la destination bascule une seule fois, '
          'au point le plus loin et le plus équidistant de tous.';
    case 'arena':
      return 'Battle Royale : ramasse 2 Couronnes, la zone se referme toutes '
          'les 30 s.';
    case 'run':
      return 'Parcours biscornu : départ commun en bas, arrivée en haut.';
    default:
      return '';
  }
}

IconData modeIcon(dynamic mode) {
  final name = mode.toString().split('.').last;
  switch (name) {
    case 'classic':
      return Icons.flag_rounded;
    case 'bullseye':
      return Icons.track_changes_rounded;
    case 'beacon':
      return Icons.sync_alt_rounded;
    case 'arena':
      return Icons.local_fire_department_rounded;
    case 'run':
      return Icons.route_rounded;
    default:
      return Icons.sports_esports_rounded;
  }
}

Color modeColor(dynamic mode) {
  final name = mode.toString().split('.').last;
  switch (name) {
    case 'classic':
      return AppColors.mint;
    case 'bullseye':
      return AppColors.red;
    case 'beacon':
      return AppColors.purple;
    case 'arena':
      return AppColors.orange;
    case 'run':
      return AppColors.gold;
    default:
      return AppColors.mint;
  }
}

/// Zone de contenu centrée et limitée en largeur pour les tablettes :
/// garde les formulaires et listes lisibles sur grand écran.
class MaxWidthScroll extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double maxWidth;

  const MaxWidthScroll({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.maxWidth = 760,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(padding: padding, child: child),
      ),
    );
  }
}
