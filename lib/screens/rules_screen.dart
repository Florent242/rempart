import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/common.dart';

// ---------------------------------------------------------------------------
// Règles
// ---------------------------------------------------------------------------

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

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
                    children: const [
                      _RuleSection(
                        icon: Icons.flag_rounded,
                        color: AppColors.mint,
                        title: 'But du jeu',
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
                      _RuleSection(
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
                      ),
                      _RuleSection(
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
                      _RuleSection(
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
                      _RuleSection(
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

class _RuleSection extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  const _RuleSection({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SectionCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppText.serif,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              body,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textMuted,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
