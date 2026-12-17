/// Pseudos élégants des bots : prénoms et noms français, sans chiffres,
/// underscores ni préfixe « Bot » (aucun signe distinctif visible en jeu).
const List<String> botPlayerNames = [
  'Camille Laurent',
  'Lucas Moreau',
  'Inès Bernard',
  'Yanis Dubois',
  'Chloé Martin',
  'Nathan Lefèvre',
  'Marie Garnier',
  'Maxime Roux',
  'Sarah Mercier',
  'Hugo Fontaine',
  'Lina Girard',
  'Manon Morel',
  'Jade Lambert',
  'Théo Bonnet',
  'Alice Perrin',
  'Gabin Marchand',
  'Louise Vidal',
  'Mathis Caron',
  'Zoé Lemoine',
  'Raphaël Guérin',
  'Emma Faure',
  'Clément Blanchard',
  'Elsa Leroy',
  'Sacha Renault',
  'Nina Chevalier',
  'Valentin Arnaud',
  'Lola Barbier',
  'Arthur Renaud',
  'Juliette Aubry',
  'Baptiste Gauthier',
  'Margaux Dufour',
  'Étienne Rolland',
  'Céleste Maillard',
  'Antoine Leclerc',
  'Ophélie Dumont',
  'Gaspard Humbert',
  'Solène Vasseur',
  'Adrien Collet',
  'Élodie Pichon',
  'Aurélien Delacroix',
];

/// Choisit [count] pseudos distincts, sans collision avec [exclude].
///
/// [seed] décale la sélection de façon déterministe (pratique pour les
/// arènes hebdomadaires ou les matchs de secours), tout en parcourant toute
/// la liste sans répétition.
List<String> pickBotNames({
  required int count,
  Iterable<String> exclude = const [],
  int? seed,
}) {
  final used = {for (final name in exclude) name.trim().toLowerCase()};
  final out = <String>[];
  if (count <= 0 || botPlayerNames.isEmpty) return out;
  final start = seed == null ? 0 : seed.abs() % botPlayerNames.length;
  // 7 est premier avec 40 : le parcours visite les 40 pseudos une fois.
  const step = 7;
  for (var k = 0; k < botPlayerNames.length && out.length < count; k++) {
    final candidate = botPlayerNames[(start + k * step) % botPlayerNames.length];
    if (used.add(candidate.toLowerCase())) out.add(candidate);
  }
  return out;
}
