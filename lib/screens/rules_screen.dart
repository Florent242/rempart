import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'onboarding_screen.dart';

// ---------------------------------------------------------------------------
// Règles
// ---------------------------------------------------------------------------

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  void _replayTutorial(BuildContext context) {
    Navigator.of(context).push(
      appPageRoute(
        (routeContext) => OnboardingScreen(
          onDone: () => Navigator.of(routeContext).maybePop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Règles & figures',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const Pill(text: 'AIDE', color: AppColors.gold),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('rules-replay-tutorial'),
                        onPressed: () => _replayTutorial(context),
                        icon: const Icon(
                          Icons.play_circle_outline_rounded,
                          size: 19,
                        ),
                        label: const Text('Revoir le tutoriel'),
                      ),
                      const SizedBox(height: 12),
                      const _RuleSection(
                        icon: Icons.flag_rounded,
                        color: AppColors.mint,
                        title: 'But du jeu',
                        initiallyExpanded: true,
                        body:
                            'Chaque joueur déplace son pion sur la grille et '
                            'pose des murs pour ralentir les autres. À ton tour, '
                            'tu choisis UNE action :\n'
                            '• déplacer ton pion d’une case (ou sauter par-dessus '
                            'un pion adjacent si la case d’arrivée est libre) ;\n'
                            '• poser un mur : choisis d’abord son orientation — '
                            'mur horizontal (—) ou vertical (|) — puis '
                            'glisse-le sur la grille jusqu’au créneau voulu et '
                            'relâche ; sur hexagone, choisis Mur puis '
                            'glisse-le.\n\n'
                            'Chaque mur porte la couleur de son joueur. Sur '
                            'grille carrée, un mur couvre DEUX cases le long '
                            'd’une ligne de la grille (horizontal ou vertical) ; '
                            'sur grille hexagonale, il bloque un seul côté. Deux '
                            'murs ne peuvent ni se chevaucher ni se croiser. '
                            'Pendant le glisser, un aperçu fantôme se cale sur le '
                            'créneau valide le plus proche de la bonne '
                            'orientation : relâche pour déposer.\n\n'
                            'Règle du non-blocage total : il est interdit de '
                            'poser un mur si cela empêche un joueur actif '
                            'd’atteindre son objectif.',
                        diagrams: ['hWall', 'vWall', 'jump'],
                      ),
                      _RuleSection(
                        icon: Icons.track_changes_rounded,
                        color: AppColors.red,
                        title: 'Classique & Bullseye',
                        body:
                            '• Classique : 2 à 5 joueurs sur grille carrée. '
                            'À 2 joueurs, chacun court vers le bord opposé '
                            '(matérialisé par des chevrons de sa couleur). '
                            'À 3–5 joueurs, tous partent du bas et le premier '
                            'à atteindre la ligne du haut gagne.\n\n'
                            '• Bullseye : course au centre pour 2 à 6 joueurs, '
                            'avec 6 à 8 pas jusqu’à la destination selon la '
                            'figure. Le premier pion à atteindre la case dorée '
                            'gagne.\n\n'
                            'Figures compactes selon le nombre de joueurs :\n'
                            '• 2 joueurs → carré 9×9 (départs aux coins opposés)\n'
                            '• 3 joueurs → hexagone de rayon 6\n'
                            '• 4 joueurs → carré 9×9 (un départ par coin)\n'
                            '• 5 joueurs → pentagone sur grille carrée\n'
                            '• 6 joueurs → hexagone de rayon 6\n\n'
                            'Murs : 10 en Classique, sinon max(3, 20 ÷ nombre '
                            'de joueurs). Sur grille carrée, chaque mur posé '
                            'couvre 2 cases.',
                      ),
                      const _RuleSection(
                        icon: Icons.sync_alt_rounded,
                        color: AppColors.purple,
                        title: 'Mode Bascule / Phare',
                        body:
                            'Mode à part, jouable de 2 à 6 joueurs.\n\n'
                            'Chaque joueur possède une balise dédiée (cercle en '
                            'pointillés à sa couleur) placée juste devant son '
                            'départ — facile à atteindre en un pas.\n\n'
                            'Quand un joueur passe sur sa balise, celle-ci '
                            's’active (coche blanche). Dès que TOUTES les balises '
                            'sont activées ET que la manche minimale (2) est '
                            'atteinte, la destination dorée bascule UNE SEULE '
                            'FOIS vers une nouvelle case : le point libre le plus '
                            'éloigné possible et le plus équidistant de tous les '
                            'joueurs, toujours atteignable par chacun.\n\n'
                            'Si un pion atteint la cible avant la bascule, il '
                            'gagne immédiatement. Après la bascule, la nouvelle '
                            'cible devient l’unique objectif.',
                        diagrams: ['bascule'],
                      ),
                      const _RuleSection(
                        icon: Icons.local_fire_department_rounded,
                        color: AppColors.orange,
                        title: 'Arène Battle Royale',
                        body:
                            '2 à 6 joueurs. Carte compacte : carré 13×13 pour 2 '
                            'et 4 joueurs, hexagone de rayon 6 pour 3, 5 et 6 '
                            'joueurs.\n\n'
                            'Course aux Couronnes : 3 Couronnes dorées '
                            'apparaissent dans la zone sûre (loin des départs). '
                            'Ramasse 2 Couronnes pour remporter la Battle '
                            'Royale ! Le centre n’est plus une victoire '
                            'automatique : camper ne suffit pas, il faut aller '
                            'chercher et défendre les Couronnes.\n\n'
                            'La zone sûre se referme d’un cran toutes les 30 '
                            'secondes (compte à rebours affiché, contour doré) ; '
                            'le plateau zoome alors sur la zone pour rester '
                            'lisible. Les pions hors zone sont éliminés après '
                            'avertissement, et les Couronnes restées dehors sont '
                            'relancées dans la zone sûre. Le dernier survivant '
                            'gagne aussi. Budget de murs : max(3, 24 ÷ nombre de '
                            'joueurs).\n\n'
                            'Le second visage du Battle Royale est le tournoi à '
                            'élimination directe (2, 4 ou 8 joueurs) : chaque '
                            'match est une partie de Rempart, le vainqueur passe '
                            'au tour suivant jusqu’à la finale.',
                      ),
                      const _RuleSection(
                        icon: Icons.route_rounded,
                        color: AppColors.gold,
                        title: 'Parcours',
                        body:
                            '2 à 6 joueurs sur une carte biscornue : '
                            'Bouteille, Croissant, Serpent, Clef, Botte, Avion, '
                            'Poisson, Banane ou Escargot. Tous les pions '
                            'partent sur la même ligne du bas et courent vers la '
                            'ligne d’arrivée en haut (matérialisée en doré). Le '
                            'premier arrivé gagne.\n\n'
                            'Chaque carte garde ses détours et ses couloirs : '
                            'les murs y sont très efficaces. Budget de murs : '
                            'max(5, 18 ÷ nombre de joueurs).',
                      ),
                      const _RuleSection(
                        icon: Icons.public_rounded,
                        color: AppColors.blue,
                        title: 'Multijoueur en ligne',
                        body:
                            '• Salle privée : crée une salle, partage le code à '
                            '6 caractères, l’hôte lance la partie.\n'
                            '• Matchmaking rapide : file d’attente par mode et '
                            'nombre de joueurs ; la partie démarre dès que le '
                            'salon est complet.\n'
                            '• L’hôte est autoritaire : il valide les coups, '
                            'diffuse l’état complet par Realtime et le sauvegarde '
                            'dans Supabase.\n'
                            '• Tournoi en ligne : inscriptions automatiques, '
                            'bracket généré à la complétion, salles de match '
                            'créées à la demande et vainqueurs reportés '
                            'automatiquement.\n'
                            '• Classements : victoires et parties jouées par '
                            'mode (Classique, Bullseye, Bascule, Arène, '
                            'Parcours), visibles depuis l’accueil et le hub en '
                            'ligne. Toutes les parties en ligne terminées '
                            'comptent, y compris les revanches et les parties '
                            'complétées automatiquement.',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RuleSection extends StatefulWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final bool initiallyExpanded;
  final List<String> diagrams;

  const _RuleSection({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    this.initiallyExpanded = false,
    this.diagrams = const [],
  });

  @override
  State<_RuleSection> createState() => _RuleSectionState();
}

class _RuleSectionState extends State<_RuleSection> {
  late bool _open = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              child: InkWell(
                key: ValueKey('rule-header-${widget.title}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(widget.icon, color: color, size: 19),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            fontFamily: AppText.serif,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            height: 1.15,
                          ),
                        ),
                      ),
                      Icon(
                        _open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.textMuted,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.body,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                              height: 1.45,
                            ),
                          ),
                          if (widget.diagrams.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final kind in widget.diagrams)
                                  _MiniDiagram(kind: kind),
                              ],
                            ),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniDiagram extends StatelessWidget {
  final String kind;
  const _MiniDiagram({required this.kind});

  String get _label {
    switch (kind) {
      case 'hWall':
        return 'Mur horizontal';
      case 'vWall':
        return 'Mur vertical';
      case 'jump':
        return 'Saut';
      case 'bascule':
        return 'Bascule';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _label,
      child: Container(
        width: 86,
        padding: const EdgeInsets.fromLTRB(7, 7, 7, 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 62,
              height: 62,
              child: CustomPaint(painter: _DiagramPainter(kind)),
            ),
            const SizedBox(height: 4),
            Text(
              _label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagramPainter extends CustomPainter {
  final String kind;
  const _DiagramPainter(this.kind);

  static const _tile = Color(0xFFF2E9D4);
  static const _grid = Color(0xFFD8C9A8);
  static const _wood = AppColors.wood;
  static const _cream = Color(0xFFFBF8F1);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(9));
    canvas.drawRRect(rrect, Paint()..color = _tile);
    canvas.save();
    canvas.clipRRect(rrect);

    const n = 4;
    final gridPaint = Paint()
      ..color = _grid
      ..strokeWidth = 1;
    for (var i = 1; i < n; i++) {
      final t = i / n;
      canvas.drawLine(
        Offset(rect.left + rect.width * t, rect.top),
        Offset(rect.left + rect.width * t, rect.bottom),
        gridPaint,
      );
      canvas.drawLine(
        Offset(rect.left, rect.top + rect.height * t),
        Offset(rect.right, rect.top + rect.height * t),
        gridPaint,
      );
    }

    Offset cell(int col, int row) => Offset(
      rect.left + rect.width * (col + 0.5) / n,
      rect.top + rect.height * (row + 0.5) / n,
    );
    double cw() => rect.width / n;

    switch (kind) {
      case 'hWall':
        _drawWall(
          canvas,
          Offset(rect.center.dx - cw() * 0.5, rect.center.dy),
          cw() * 2,
          cw() * 0.42,
        );
        _pawn(canvas, cell(0, 2), cw() * 0.3, AppColors.mint);
        _pawn(canvas, cell(2, 1), cw() * 0.3, AppColors.red);
        _arrow(
          canvas,
          cell(0, 2) + Offset(cw() * 0.3, -cw() * 0.2),
          cell(0, 1) + Offset(cw() * 0.3, cw() * 0.15),
          AppColors.mint,
        );
      case 'vWall':
        _drawWall(
          canvas,
          Offset(rect.center.dx, rect.center.dy - cw() * 0.5),
          cw() * 2,
          cw() * 0.42,
          vertical: true,
        );
        _pawn(canvas, cell(1, 2), cw() * 0.3, AppColors.mint);
        _pawn(canvas, cell(2, 1), cw() * 0.3, AppColors.red);
        _arrow(
          canvas,
          cell(2, 2) + Offset(cw() * 0.05, -cw() * 0.25),
          cell(2, 1) + Offset(cw() * 0.05, cw() * 0.2),
          AppColors.mint,
        );
      case 'jump':
        final from = cell(1, 3);
        final over = cell(1, 2);
        final to = cell(1, 1);
        _pawn(canvas, over, cw() * 0.28, AppColors.red);
        _pawn(canvas, from, cw() * 0.3, AppColors.mint);
        final path = Path()
          ..moveTo(from.dx, from.dy - cw() * 0.2)
          ..quadraticBezierTo(
            rect.right - cw() * 0.2,
            from.dy - cw() * 0.75,
            to.dx,
            to.dy - cw() * 0.05,
          );
        canvas.drawPath(
          path,
          Paint()
            ..color = AppColors.mint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
        _chevron(canvas, Offset(to.dx, to.dy - cw() * 0.18), AppColors.mint);
        _target(canvas, to, cw() * 0.36);
      case 'bascule':
        final from = cell(0, 1);
        final to = cell(3, 2);
        _target(canvas, from, cw() * 0.48);
        _target(canvas, to, cw() * 0.48);
        _dashedArc(canvas, from, to, rect);
        _pawn(canvas, cell(1, 3), cw() * 0.3, AppColors.mint);
    }

    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.borderStrong,
    );
  }

  void _drawWall(
    Canvas canvas,
    Offset center,
    double length,
    double thickness, {
    bool vertical = false,
  }) {
    final rect = vertical
        ? Rect.fromCenter(center: center, width: thickness, height: length)
        : Rect.fromCenter(center: center, width: length, height: thickness);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(thickness * 0.42));
    canvas.drawRRect(rr, Paint()..color = _wood);
    final inner = rect.deflate(thickness * 0.2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, Radius.circular(thickness * 0.3)),
      Paint()..color = AppColors.mint,
    );
  }

  void _pawn(Canvas canvas, Offset pos, double r, Color color) {
    final outline = Paint()
      ..color = _cream
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, r * 0.3);
    canvas.drawCircle(
      pos.translate(0, -r * 0.35),
      r * 0.55,
      Paint()..color = color,
    );
    canvas.drawCircle(pos, r * 0.95, outline);
  }

  void _target(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2, r * 0.3)
        ..color = AppColors.gold,
    );
    canvas.drawCircle(c, r * 0.28, Paint()..color = AppColors.gold);
  }

  void _arrow(Canvas canvas, Offset from, Offset to, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(from, to, paint);
    _chevron(canvas, to, color);
  }

  void _chevron(Canvas canvas, Offset tip, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(tip.dx - 4, tip.dy - 4)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + 4, tip.dy - 4);
    canvas.drawPath(path, paint);
  }

  void _dashedArc(Canvas canvas, Offset from, Offset to, Rect rect) {
    final paint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const steps = 9;
    for (var i = 0; i < steps; i += 2) {
      final t0 = i / steps;
      final t1 = (i + 1) / steps;
      Offset pt(double t) {
        final x = from.dx + (to.dx - from.dx) * t;
        final y =
            from.dy +
            (to.dy - from.dy) * t -
            rect.height * 0.22 * math.sin(math.pi * t);
        return Offset(x, y);
      }

      canvas.drawLine(pt(t0), pt(t1), paint);
    }
    _chevron(canvas, to - const Offset(4, 4), AppColors.gold);
  }

  @override
  bool shouldRepaint(covariant _DiagramPainter oldDelegate) =>
      oldDelegate.kind != kind;
}
