import 'package:flutter/material.dart';

import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/models.dart';
import 'common.dart';
import '../screens/rules_screen.dart';

/// Fiche d'aide compacte ouverte depuis une partie : règles essentielles,
/// rappel du mode courant et raccourcis clavier (web / ordinateur).
Future<void> showGameHelpSheet(
  BuildContext context, {
  required GameMode mode,
  required BoardKind kind,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.82;
      return Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(top: BorderSide(color: AppColors.wood, width: 2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 10, 0),
              child: Column(
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.mint.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.help_outline_rounded,
                          size: 19,
                          color: AppColors.mint,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Aide en jeu',
                          style: TextStyle(
                            fontFamily: AppText.serif,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('game-help-close'),
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HelpBlock(
                      title: 'TON TOUR',
                      children: [
                        _HelpLine(
                          icon: Icons.directions_walk_rounded,
                          text:
                              'Déplace ton pion d’une case sur un point vert, '
                              'ou pose un mur.',
                        ),
                        _HelpLine(
                          icon: Icons.double_arrow_rounded,
                          text:
                              'Saut : par-dessus un pion voisin si la case '
                              'd’arrivée est libre.',
                        ),
                        _HelpLine(
                          icon: Icons.grid_on_rounded,
                          text: kind == BoardKind.hex
                              ? 'Mur : choisis Mur, puis glisse-le sur la '
                                    'grille et relâche pour le poser.'
                              : 'Mur : choisis Horizontal ou Vertical, puis '
                                    'glisse-le sur la grille et relâche pour '
                                    'le poser.',
                        ),
                        _HelpLine(
                          icon: Icons.block_rounded,
                          text:
                              'Un mur ne peut jamais empêcher totalement un '
                              'adversaire d’atteindre son objectif.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _HelpBlock(
                      title: 'MODE · ${modeLabel(mode).toUpperCase()}',
                      children: [
                        Text(
                          modeDescription(mode),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _HelpBlock(
                      title: 'RACCOURCIS CLAVIER',
                      hint: 'Sur ordinateur et dans le navigateur',
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: const [
                            _ShortcutKey(
                              keyLabel: 'H',
                              label: 'Mur horizontal',
                            ),
                            _ShortcutKey(keyLabel: 'V', label: 'Mur vertical'),
                            _ShortcutKey(
                              keyLabel: 'R',
                              label: 'Pivoter le mur',
                            ),
                            _ShortcutKey(keyLabel: 'Échap', label: 'Annuler'),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      key: const ValueKey('game-help-rules'),
                      onPressed: () {
                        final nav = Navigator.of(sheetContext);
                        nav.pop();
                        nav.push(appPageRoute((_) => const RulesScreen()));
                      },
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text('Voir toutes les règles'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _HelpBlock extends StatelessWidget {
  final String title;
  final String? hint;
  final List<Widget> children;

  const _HelpBlock({required this.title, this.hint, required this.children});

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppText.sectionLabel.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (hint != null)
                Flexible(
                  child: Text(
                    hint!,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _HelpLine extends StatelessWidget {
  final IconData icon;
  final String text;
  const _HelpLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: AppColors.mint),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.text,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutKey extends StatelessWidget {
  final String keyLabel;
  final String label;
  const _ShortcutKey({required this.keyLabel, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: Text(
            keyLabel,
            style: const TextStyle(
              fontFamily: AppText.sans,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
