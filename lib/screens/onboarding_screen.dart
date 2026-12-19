import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/common.dart';

class _OnboardingStep {
  final String label;
  final String title;
  final String body;
  const _OnboardingStep(this.label, this.title, this.body);
}

const List<_OnboardingStep> _steps = [
  _OnboardingStep(
    'ÉTAPE 1 SUR 3',
    'Trace ton chemin.',
    'Déplace ton pion case par case, saute par-dessus ton adversaire et '
        'atteins ton objectif le premier. Les murs des autres te barrent la '
        'route : trouve la faille.',
  ),
  _OnboardingStep(
    'ÉTAPE 2 SUR 3',
    'Dresse tes murs.',
    'Choisis un mur horizontal ou vertical, puis glisse-le sur la grille. '
        'Chaque mur porte la couleur de son joueur. Un mur ne peut jamais '
        'bloquer totalement un adversaire.',
  ),
  _OnboardingStep(
    'ÉTAPE 3 SUR 3',
    'Joue à plusieurs.',
    'De 2 à 6 joueurs sur grille carrée ou hexagonale : Classique, Bullseye, '
        'Bascule et Battle Royale, en local ou en ligne. Connecte-toi pour '
        'retrouver ton profil et tes amis.',
  ),
];

const List<IconData> _stepIcons = [
  Icons.route_rounded,
  Icons.grid_on_rounded,
  Icons.groups_rounded,
];

/// Premier lancement : trois planches illustrées présentant les règles clés.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= _steps.length - 1) {
      widget.onDone();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToStep(int i) {
    if (i == _page) return;
    _controller.animateToPage(
      i,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _steps.length - 1;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Image.asset(
                        'assets/branding/logo.png',
                        width: 26,
                        height: 26,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Rempart',
                      style: AppText.display(size: 18, height: 1.0),
                    ),
                    const Spacer(),
                    Opacity(
                      opacity: isLast ? 0 : 1,
                      child: IgnorePointer(
                        ignoring: isLast,
                        child: TextButton(
                          key: const ValueKey('onboarding-skip'),
                          onPressed: widget.onDone,
                          child: const Text('Passer'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
                child: Row(
                  key: const ValueKey('onboarding-step-icons'),
                  children: [
                    for (var i = 0; i < _steps.length; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: i == _steps.length - 1 ? 0 : 8,
                          ),
                          child: Semantics(
                            button: true,
                            selected: i == _page,
                            label: _steps[i].title,
                            child: InkWell(
                              key: ValueKey('onboarding-icon-$i'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _goToStep(i),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                height: 44,
                                decoration: BoxDecoration(
                                  color: i == _page
                                      ? AppColors.ink
                                      : AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: i == _page
                                        ? AppColors.ink
                                        : AppColors.borderStrong,
                                    width: 1.4,
                                  ),
                                ),
                                child: Icon(
                                  _stepIcons[i],
                                  size: 21,
                                  color: i == _page
                                      ? AppColors.surface
                                      : AppColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _steps.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) =>
                      _OnboardingPage(step: _steps[i], stepIndex: i),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
                child: Row(
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _steps.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _page ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: i == _page
                                  ? AppColors.ink
                                  : AppColors.borderStrong,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    FilledButton(
                      key: const ValueKey('onboarding-next'),
                      onPressed: _next,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(isLast ? 'Commencer' : 'Suivant'),
                          const SizedBox(width: 8),
                          Icon(
                            isLast
                                ? Icons.check_rounded
                                : Icons.arrow_forward_rounded,
                            size: 17,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  final _OnboardingStep step;
  final int stepIndex;
  const _OnboardingPage({required this.step, required this.stepIndex});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, constraints.maxHeight - 22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: AspectRatio(
                    aspectRatio: 1.12,
                    child: SectionCard(
                      padding: const EdgeInsets.all(12),
                      child: _OnboardingArt(step: stepIndex),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  step.label,
                  style: AppText.sectionLabel.copyWith(
                    color: AppColors.mint,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  step.title,
                  style: AppText.display(size: 30, height: 1.08),
                ),
                const SizedBox(height: 10),
                Text(step.body, style: AppText.body(size: 14, height: 1.5)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingArt extends StatefulWidget {
  final int step;
  const _OnboardingArt({required this.step});

  @override
  State<_OnboardingArt> createState() => _OnboardingArtState();
}

class _OnboardingArtState extends State<_OnboardingArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant _OnboardingArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _OnboardingArtPainter(widget.step, _controller.value),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _OnboardingArtPainter extends CustomPainter {
  final int step;
  final double progress;
  _OnboardingArtPainter(this.step, [this.progress = 1.0]);

  static const _gridColor = Color(0xFFD8C9A8);
  static const _tileColor = Color(0xFFF2E9D4);
  static const _wood = AppColors.wood;
  static const _woodLight = AppColors.woodLight;
  static const _brass = AppColors.gold;
  static const _ink = AppColors.ink;
  static const _cream = Color(0xFFFBF8F1);

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height) - 8;
    if (side <= 0) return;
    final board = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: side,
      height: side,
    );
    final rimPaint = Paint()..color = _wood;
    canvas.drawRRect(
      RRect.fromRectAndRadius(board, Radius.circular(side * 0.07)),
      rimPaint,
    );
    final inner = board.deflate(side * 0.05);
    final innerRR = RRect.fromRectAndRadius(
      inner,
      Radius.circular(side * 0.045),
    );
    canvas.drawRRect(innerRR, Paint()..color = _tileColor);

    canvas.save();
    canvas.clipRRect(innerRR);
    final gridPaint = Paint()
      ..color = _gridColor
      ..strokeWidth = math.max(1.5, side * 0.007);
    for (var i = 1; i < 5; i++) {
      final t = i / 5;
      final x = inner.left + inner.width * t;
      final y = inner.top + inner.height * t;
      canvas.drawLine(Offset(x, inner.top), Offset(x, inner.bottom), gridPaint);
      canvas.drawLine(Offset(inner.left, y), Offset(inner.right, y), gridPaint);
    }
    canvas.restore();

    Offset cell(int col, int row) => Offset(
      inner.left + inner.width * (col + 0.5) / 5,
      inner.top + inner.height * (row + 0.5) / 5,
    );
    Offset gridX(double col, double row) => Offset(
      inner.left + inner.width * col / 5,
      inner.top + inner.height * row / 5,
    );

    switch (step) {
      case 0:
        _paintPath(canvas, inner, cell);
      case 1:
        _paintWalls(canvas, inner, cell, gridX);
      default:
        _paintMulti(canvas, inner);
    }
  }

  void _paintPath(Canvas canvas, Rect inner, Offset Function(int, int) cell) {
    final r = inner.width * 0.075;
    final start = cell(0, 4);
    final target = cell(4, 0);
    final route = [(1, 4), (1, 3), (2, 3), (2, 1), (3, 1), (3, 0)];
    for (final p in route) {
      final c = cell(p.$1, p.$2);
      canvas.drawCircle(c, r * 0.22, Paint()..color = _mintSoft);
      canvas.drawCircle(
        c,
        r * 0.08,
        Paint()..color = AppColors.mint.withValues(alpha: 0.8),
      );
    }
    _paintTarget(canvas, target, r * 0.85);
    // Pion adverse à enjamber.
    _paintPawn(canvas, cell(2, 2), AppColors.red, r * 0.9);
    // Le pion avance le long du trajet puis saute par-dessus l'adversaire.
    final waypoints = <Offset>[
      start,
      cell(1, 4),
      cell(1, 3),
      cell(2, 3),
      cell(2, 1),
      cell(3, 1),
      cell(3, 0),
      target,
    ];
    final eased = Curves.easeInOutCubic.transform(progress.clamp(0.0, 1.0));
    final pos = eased * (waypoints.length - 1);
    final idx = pos.floor().clamp(0, waypoints.length - 2);
    final frac = pos - idx;
    var pawn = Offset.lerp(waypoints[idx], waypoints[idx + 1], frac)!;
    if (idx == 3) {
      // Segment de saut (2,3) -> (2,1) : arc au-dessus du pion adverse.
      pawn = pawn.translate(0, -math.sin(math.pi * frac) * r * 1.7);
    }
    _paintPawn(canvas, pawn, AppColors.mint, r);
  }

  void _paintWalls(
    Canvas canvas,
    Rect inner,
    Offset Function(int, int) cell,
    Offset Function(double, double) gridX,
  ) {
    final r = inner.width * 0.075;
    final eH = Curves.easeOutCubic.transform((progress / 0.55).clamp(0.0, 1.0));
    final eV = Curves.easeOutCubic.transform(
      ((progress - 0.35) / 0.65).clamp(0.0, 1.0),
    );
    _paintTarget(canvas, cell(4, 0), r * 0.85);
    _paintPawn(canvas, cell(0, 4), AppColors.mint, r);
    canvas.save();
    canvas.clipRect(inner);
    // Mur permanent horizontal (2 cases) : glisse depuis la gauche.
    final hCenter = gridX(2.0, 3.0).translate(-(1 - eH) * inner.width * 0.5, 0);
    _paintWall(
      canvas,
      hCenter,
      inner.width * 0.4,
      vertical: false,
      color: _wood,
      highlight: _woodLight,
    );
    // Mur du second joueur, vertical (2 cases) : glisse depuis le haut.
    final vCenter = gridX(3.0, 1.0).translate(0, -(1 - eV) * inner.width * 0.5);
    _paintWall(
      canvas,
      vCenter,
      inner.width * 0.4,
      vertical: true,
      color: AppColors.playerColor(1),
      highlight: Color.lerp(AppColors.playerColor(1), Colors.white, 0.35)!,
    );
    canvas.restore();
  }

  void _paintMulti(Canvas canvas, Rect inner) {
    final c = inner.center;
    final orbit = inner.width * 0.30;
    final r = inner.width * 0.062;
    final centerR = inner.width * 0.10;
    canvas.drawCircle(
      c,
      centerR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, inner.width * 0.022)
        ..color = _brass,
    );
    canvas.drawCircle(c, centerR * 0.32, Paint()..color = _brass);
    canvas.drawCircle(
      c,
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = AppColors.borderStrong.withValues(alpha: 0.8),
    );
    final colors = [
      AppColors.mint,
      AppColors.red,
      AppColors.blue,
      AppColors.gold,
      AppColors.purple,
      AppColors.orange,
    ];
    for (var i = 0; i < colors.length; i++) {
      final t = ((progress - i * 0.07) / 0.45).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final pop = Curves.easeOutBack.transform(t);
      final angle =
          -math.pi / 2 + i * (2 * math.pi / colors.length) + (1 - t) * 0.6;
      final pos = Offset(
        c.dx + math.cos(angle) * orbit,
        c.dy + math.sin(angle) * orbit,
      );
      _paintPawn(canvas, pos, colors[i], r * 0.95 * math.min(pop, 1.15));
    }
  }

  static const _mintSoft = Color(0x333D7A63);

  void _paintTarget(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, r * 0.24)
        ..color = _brass,
    );
    canvas.drawCircle(c, r * 0.24, Paint()..color = _brass);
  }

  void _paintWall(
    Canvas canvas,
    Offset c,
    double length, {
    required bool vertical,
    required Color color,
    required Color highlight,
  }) {
    final th = length * 0.22;
    final rect = vertical
        ? Rect.fromCenter(center: c, width: th, height: length)
        : Rect.fromCenter(center: c, width: length, height: th);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(th * 0.42));
    canvas.drawRRect(rr, Paint()..color = _ink);
    final innerRect = rect.deflate(math.max(1.6, th * 0.12));
    canvas.drawRRect(
      RRect.fromRectAndRadius(innerRect, Radius.circular(th * 0.36)),
      Paint()..color = color,
    );
    // Reflet clair
    if (vertical) {
      canvas.drawLine(
        Offset(rect.center.dx - th * 0.14, rect.top + th * 0.35),
        Offset(rect.center.dx - th * 0.14, rect.bottom - th * 0.35),
        Paint()
          ..color = highlight
          ..strokeWidth = th * 0.22
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        Offset(rect.left + th * 0.2, c.dy),
        Offset(rect.right - th * 0.2, c.dy),
        Paint()
          ..color = _ink
          ..strokeWidth = 1.4,
      );
    } else {
      canvas.drawLine(
        Offset(rect.left + th * 0.35, rect.center.dy - th * 0.14),
        Offset(rect.right - th * 0.35, rect.center.dy - th * 0.14),
        Paint()
          ..color = highlight
          ..strokeWidth = th * 0.22
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        Offset(c.dx, rect.top + th * 0.2),
        Offset(c.dx, rect.bottom - th * 0.2),
        Paint()
          ..color = _ink
          ..strokeWidth = 1.4,
      );
    }
  }

  void _paintPawn(Canvas canvas, Offset pos, Color color, double r) {
    final outline = Paint()
      ..color = _cream
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.5, r * 0.26)
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    final headCenter = pos.translate(0, -r * 0.5);
    final headR = r * 0.52;
    final body = Path()
      ..moveTo(pos.dx - r * 0.34, pos.dy - r * 0.02)
      ..lineTo(pos.dx + r * 0.34, pos.dy - r * 0.02)
      ..lineTo(pos.dx + r * 0.68, pos.dy + r * 0.72)
      ..lineTo(pos.dx - r * 0.68, pos.dy + r * 0.72)
      ..close();
    canvas.drawPath(body, outline);
    canvas.drawPath(body, fill);
    canvas.drawCircle(headCenter, headR + outline.strokeWidth / 2, outline);
    canvas.drawCircle(headCenter, headR, fill);
  }

  @override
  bool shouldRepaint(covariant _OnboardingArtPainter oldDelegate) =>
      oldDelegate.step != step || oldDelegate.progress != progress;
}
