import 'dart:math';

import 'models.dart';

/// Géométrie d'un plateau : cases, voisinage, arêtes, objectifs et figures.
class BoardGeometry {
  final BoardKind kind;

  /// Identifiant lisible de la figure (ex: "hex-6", "pentagone").
  final String figureId;
  final String figureLabel;
  final List<Cell> cells;
  final Set<String> _cellSet;
  final List<Cell> spawns;
  final Cell center;

  /// Rayon de la zone sûre initiale (arena) ou rayon géométrique.
  final int radius;

  /// Pour le mode classique : bord d'arrivée de chaque joueur (lignes y).
  final List<int>? goalRows;

  late final Map<String, List<Cell>> _neighbors;
  late final Map<String, Edge> edgesByKey;
  late final List<Edge> edges;

  /// Index de chaque case dans [cells] (évite les maps de String dans les
  /// parcours de graphe, très coûteux en JavaScript).
  late final Map<String, int> cellIndex;

  /// Voisins de la case d'indice `i`, sous forme d'indices de [cells].
  late final List<List<int>> neighborIndices;

  /// Clé d'arête entre la case `i` et son voisin `k` (même ordre que
  /// [neighborIndices]).
  late final List<List<String>> neighborEdgeKeys;

  /// Emplacements de murs valides :
  /// - grille carrée : créneaux de 2 cases (clé = deux arêtes unitaires
  ///   triées séparées par « + ») ;
  /// - grille hexagonale : chaque arête unitaire (un côté de l'hexagone).
  late final List<String> wallSlots;
  late final Set<String> _wallSlotSet;

  BoardGeometry._({
    required this.kind,
    required this.figureId,
    required this.figureLabel,
    required this.cells,
    required this.spawns,
    required this.center,
    required this.radius,
    this.goalRows,
  }) : _cellSet = {for (final c in cells) c.key} {
    _neighbors = {};
    for (final c in cells) {
      _neighbors[c.key] = _computeNeighbors(c);
    }
    final map = <String, Edge>{};
    for (final c in cells) {
      for (final n in _neighbors[c.key]!) {
        // On ne garde chaque arête qu'une fois.
        if (c.key.compareTo(n.key) < 0) {
          final e = Edge.between(c, n);
          map[e.key] = e;
        }
      }
    }
    edgesByKey = map;
    edges = map.values.toList(growable: false);
    final index = <String, int>{};
    for (var i = 0; i < cells.length; i++) {
      index[cells[i].key] = i;
    }
    cellIndex = index;
    neighborIndices = <List<int>>[];
    neighborEdgeKeys = <List<String>>[];
    for (final c in cells) {
      final nb = _neighbors[c.key] ?? const <Cell>[];
      neighborIndices.add([for (final n in nb) index[n.key]!]);
      neighborEdgeKeys.add([for (final n in nb) Edge.keyOf(c, n)]);
    }
    if (kind == BoardKind.hex) {
      wallSlots = edgesByKey.keys.toList(growable: false);
    } else {
      wallSlots = _computeSquareWallSlots();
    }
    _wallSlotSet = wallSlots.toSet();
  }

  // -------------------------------------------------------------------------
  // Murs : créneaux de 2 cases (carré) ou arêtes unitaires (hexagone)
  // -------------------------------------------------------------------------

  /// Clé canonique d'un mur à partir de ses arêtes unitaires bloquées.
  static String wallKeyFromEdges(Iterable<String> edges) {
    final list = edges.toSet().toList()..sort();
    return list.join('+');
  }

  /// Arêtes unitaires réellement bloquées par un mur.
  ///
  /// Un ancien état carré à une seule arête reste lisible ; un mur carré
  /// standard en bloque deux.
  List<String> wallUnitEdges(String wallKey) {
    if (wallKey.contains('+')) {
      return wallKey
          .split('+')
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return [wallKey];
  }

  bool wallCoversEdge(String wallKey, String edgeKey) {
    if (wallKey == edgeKey) return true;
    return wallUnitEdges(wallKey).contains(edgeKey);
  }

  bool isWallSlot(String wallKey) => _wallSlotSet.contains(wallKey);

  List<String> _computeSquareWallSlots() {
    final slots = <String>[];
    for (final c in cells) {
      final right = Cell(c.x + 1, c.y);
      final down = Cell(c.x, c.y + 1);
      final diag = Cell(c.x + 1, c.y + 1);
      if (!contains(right) || !contains(down) || !contains(diag)) continue;
      // Mur vertical (ligne entre deux colonnes) : bloque les arêtes
      // gauche-droite des deux rangées superposées.
      final top = Edge.keyOf(c, right);
      final bottom = Edge.keyOf(down, diag);
      if (edgesByKey.containsKey(top) && edgesByKey.containsKey(bottom)) {
        slots.add(wallKeyFromEdges([top, bottom]));
      }
      // Mur horizontal (ligne entre deux rangées) : bloque les arêtes
      // haut-bas des deux colonnes voisines.
      final left = Edge.keyOf(c, down);
      final rightEdge = Edge.keyOf(right, diag);
      if (edgesByKey.containsKey(left) && edgesByKey.containsKey(rightEdge)) {
        slots.add(wallKeyFromEdges([left, rightEdge]));
      }
    }
    return slots;
  }

  /// Orientation d'un mur carré de 2 cases : 'v' (ligne verticale) ou
  /// 'h' (ligne horizontale). Null pour un hexagone ou un ancien mur 1 case.
  String? wallOrientation(String wallKey) {
    if (kind != BoardKind.square) return null;
    final edges = wallUnitEdges(wallKey);
    if (edges.length != 2) return null;
    final cells0 = Edge.cellsFromKey(edges.first);
    if (cells0.length != 2) return null;
    if (cells0[0].y == cells0[1].y) return 'v';
    if (cells0[0].x == cells0[1].x) return 'h';
    return null;
  }

  /// Coin haut-gauche du bloc 2×2 de cases entourant le centre d'un mur carré.
  (int, int)? wallAnchor(String wallKey) {
    if (kind != BoardKind.square) return null;
    final edges = wallUnitEdges(wallKey);
    if (edges.length != 2) return null;
    var minX = 1 << 30;
    var minY = 1 << 30;
    var count = 0;
    for (final e in edges) {
      for (final c in Edge.cellsFromKey(e)) {
        if (c.x < minX) minX = c.x;
        if (c.y < minY) minY = c.y;
        count++;
      }
    }
    if (count == 0) return null;
    return (minX, minY);
  }

  /// Deux murs sont incompatibles s'ils se chevauchent (une même arête
  /// bloquée) ou, sur grille carrée, s'ils se croisent en croix.
  bool wallsConflict(String a, String b) {
    if (a == b) return true;
    final ea = wallUnitEdges(a).toSet();
    final eb = wallUnitEdges(b).toSet();
    if (ea.any(eb.contains)) return true;
    if (kind != BoardKind.square) return false;
    final oa = wallOrientation(a);
    final ob = wallOrientation(b);
    if (oa == null || ob == null || oa == ob) return false;
    final aa = wallAnchor(a);
    final ab = wallAnchor(b);
    return aa != null && aa == ab;
  }

  bool contains(Cell c) => _cellSet.contains(c.key);

  bool containsXY(int x, int y) => _cellSet.contains('$x,$y');

  List<Cell> neighbors(Cell c) => _neighbors[c.key] ?? const [];

  List<Cell> _computeNeighbors(Cell c) {
    final result = <Cell>[];
    if (kind == BoardKind.square) {
      const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
      for (final d in dirs) {
        final n = Cell(c.x + d.$1, c.y + d.$2);
        if (_cellSet.contains(n.key)) result.add(n);
      }
    } else {
      // Axial pointy-top : 6 directions.
      const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, -1), (-1, 1)];
      for (final d in dirs) {
        final n = Cell(c.x + d.$1, c.y + d.$2);
        if (_cellSet.contains(n.key)) result.add(n);
      }
    }
    return result;
  }

  /// Vecteur (dx, dy) entre deux cases adjacentes, ou null sinon.
  (int, int)? directionBetween(Cell from, Cell to) {
    if (kind == BoardKind.square) {
      final dx = to.x - from.x;
      final dy = to.y - from.y;
      if (dx.abs() + dy.abs() == 1) return (dx, dy);
      return null;
    } else {
      final dx = to.x - from.x;
      final dy = to.y - from.y;
      const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, -1), (-1, 1)];
      for (final d in dirs) {
        if (d.$1 == dx && d.$2 == dy) return d;
      }
      return null;
    }
  }

  /// Distance géométrique sans murs (Manhattan ou distance cubique hex).
  int baseDistance(Cell a, Cell b) {
    if (kind == BoardKind.square) {
      return (a.x - b.x).abs() + (a.y - b.y).abs();
    }
    final dq = a.x - b.x;
    final dr = a.y - b.y;
    final ds = -dq - dr;
    return (dq.abs() + dr.abs() + ds.abs()) ~/ 2;
  }

  /// Distance à la zone (métrique de rétrécissement de l'arène).
  int zoneDistance(Cell c) {
    if (kind == BoardKind.square) {
      return max((c.x - center.x).abs(), (c.y - center.y).abs());
    }
    return baseDistance(c, center);
  }

  /// Cellules formant le bord d'arrivée du joueur [playerIndex] en mode classique.
  List<Cell> goalCellsFor(int playerIndex) {
    if (goalRows == null) return [center];
    final row = goalRows![playerIndex];
    return cells.where((c) => c.y == row).toList(growable: false);
  }

  /// Parcours le plus court (sans murs) entre [from] et [to].
  List<Cell> pathWithoutWalls(Cell from, Cell to) {
    final prev = <String, String>{};
    final queue = <Cell>[from];
    final seen = <String>{from.key};
    var head = 0;
    while (head < queue.length) {
      final cur = queue[head++];
      if (cur == to) break;
      for (final n in neighbors(cur)) {
        if (seen.add(n.key)) {
          prev[n.key] = cur.key;
          queue.add(n);
        }
      }
    }
    if (!seen.contains(to.key)) return [from];
    final path = <Cell>[to];
    var key = to.key;
    while (key != from.key) {
      key = prev[key]!;
      path.add(Cell.parse(key));
    }
    return path.reversed.toList();
  }

  Map<String, dynamic> toJson() => {'kind': kind.name, 'figureId': figureId};
}

/// Définition d'une carte du mode Parcours : une grille biscornue où tous
/// les joueurs partent sur la ligne du bas et visent la ligne du haut.
class RunMap {
  final String id;
  final String label;
  final List<String> rows;

  const RunMap({required this.id, required this.label, required this.rows});
}

/// Catalogue des parcours insolites (au moins 7 formes originales).
class RunMaps {
  static const List<RunMap> maps = [
    RunMap(
      id: 'bouteille',
      label: 'Bouteille',
      rows: [
        '..#####',
        '..#####',
        '...###.',
        '...###.',
        '...###.',
        '..#####',
        '..#####',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
        '#######',
      ],
    ),
    RunMap(
      id: 'croissant',
      label: 'Croissant',
      rows: [
        '###...........###',
        '####.........####',
        '####.........####',
        '#####.......#####',
        '.######...######.',
        '.###############.',
        '..#############..',
        '...###########...',
        '....#########....',
        '.....#######.....',
      ],
    ),
    RunMap(
      id: 'serpent',
      label: 'Serpent',
      rows: [
        '############',
        '############',
        '############',
        '###.........',
        '###.........',
        '###.........',
        '###.........',
        '###.........',
        '#########...',
        '#########...',
        '#########...',
        '......###...',
        '......###...',
        '......###...',
        '#########...',
        '#########...',
        '#########...',
      ],
    ),
    RunMap(
      id: 'clef',
      label: 'Clef',
      rows: [
        '...###.....',
        '...###.....',
        '...###.....',
        '...######..',
        '...######..',
        '...###.....',
        '...######..',
        '...######..',
        '...###.....',
        '...###.....',
        '.#########.',
        '.#########.',
        '.##.....##.',
        '.##.....##.',
        '.##.....##.',
        '.#########.',
        '.#########.',
      ],
    ),
    RunMap(
      id: 'botte',
      label: 'Botte',
      rows: [
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..#####....',
        '..########.',
        '.##########',
        '.##########',
        '.##########',
      ],
    ),
    RunMap(
      id: 'avion',
      label: 'Avion',
      rows: [
        '.......#.......',
        '......###......',
        '......###......',
        '......###......',
        '......###......',
        '.....#####.....',
        '...#########...',
        '.#############.',
        '...#########...',
        '.....#####.....',
        '......###......',
        '......###......',
        '....#######....',
        '...#########...',
        '...#########...',
        '...#########...',
        '...#########...',
      ],
    ),
    RunMap(
      id: 'poisson',
      label: 'Poisson',
      rows: [
        '......#......',
        '.....###.....',
        '....#####....',
        '...#######...',
        '..#########..',
        '..#########..',
        '..#########..',
        '..#########..',
        '..#########..',
        '...#######...',
        '....#####....',
        '.....###.....',
        '....#####....',
        '...#######...',
        '..#########..',
        '..#########..',
      ],
    ),
    RunMap(
      id: 'banane',
      label: 'Banane',
      rows: [
        '....#####....',
        '...#######...',
        '..#########..',
        '..#########..',
        '...########..',
        '....########.',
        '.....########',
        '......#######',
        '.......######',
        '.......######',
        '......#######',
        '.....########',
        '....########.',
        '..#########..',
        '..#########..',
        '..#########..',
        '..#########..',
      ],
    ),
    RunMap(
      id: 'escargot',
      label: 'Escargot',
      rows: [
        '#############',
        '#############',
        '##.........##',
        '##########.##',
        '##########.##',
        '####....##.##',
        '######..##.##',
        '######..##.##',
        '##########.##',
        '##########.##',
        '...........##',
        '#############',
        '#############',
      ],
    ),
  ];

  static RunMap byId(String? id) {
    if (id == null) return maps.first;
    return maps.firstWhere((m) => m.id == id, orElse: () => maps.first);
  }
}

/// Fabrique de plateaux selon le mode et le nombre de joueurs.
class BoardFactory {
  static BoardGeometry build(
    GameMode mode,
    int playerCount, {
    String? runShape,
  }) {
    switch (mode) {
      case GameMode.classic:
        return _squareClassic(playerCount);
      case GameMode.bullseye:
      case GameMode.beacon:
        return _centerBoard(playerCount);
      case GameMode.arena:
        return _arenaBoard(playerCount);
      case GameMode.run:
        return _runBoard(playerCount, runShape);
    }
  }

  // -------------------------------------------------------------------------
  // Parcours : carte biscornue, départ commun sur la ligne du bas, arrivée en
  // haut. 2 à 6 joueurs (n'importe quelle carte accepte 6 départs).
  // -------------------------------------------------------------------------
  static BoardGeometry _runBoard(int n, String? runShape) {
    if (n < 2 || n > 6) {
      throw ArgumentError('Parcours : nombre de joueurs non supporté ($n).');
    }
    final map = RunMaps.byId(runShape);
    final rows = map.rows;
    final width = rows.map((r) => r.length).reduce(max);
    final cells = <Cell>[];
    for (var y = 0; y < rows.length; y++) {
      final row = rows[y];
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '#') cells.add(Cell(x, y));
      }
    }
    final height = rows.length;
    final bottom = cells.where((c) => c.y == height - 1).toList()
      ..sort((a, b) => a.x.compareTo(b.x));
    if (bottom.length < n) {
      throw StateError('Parcours ${map.id}: pas assez de cases de départ.');
    }
    final spawns = <Cell>[];
    for (var i = 0; i < n; i++) {
      final idx = n == 1
          ? bottom.length ~/ 2
          : (i * (bottom.length - 1) / (n - 1)).round();
      spawns.add(bottom[idx]);
    }
    // Centre géométrique indicatif (case la plus proche du barycentre).
    double sx = 0, sy = 0;
    for (final c in cells) {
      sx += c.x;
      sy += c.y;
    }
    final mx = sx / cells.length;
    final my = sy / cells.length;
    Cell center = cells.first;
    var best = double.infinity;
    for (final c in cells) {
      final d = (c.x - mx) * (c.x - mx) + (c.y - my) * (c.y - my);
      if (d < best) {
        best = d;
        center = c;
      }
    }
    return BoardGeometry._(
      kind: BoardKind.square,
      figureId: 'run-${map.id}',
      figureLabel: 'Parcours · ${map.label}',
      cells: cells,
      spawns: spawns,
      center: center,
      radius: max(width, height) ~/ 2,
      goalRows: List<int>.filled(n, 0),
    );
  }

  /// Taille du carré classique : 9×9 (8 pas) pour 2–3 joueurs, 11×11
  /// (10 pas) pour 4–5 joueurs afin de garder des cases lisibles au doigt.
  static int classicSize(int playerCount) {
    if (playerCount <= 3) return 9;
    return 11;
  }

  // -------------------------------------------------------------------------
  // Classique : course vers le bord opposé.
  // 2 joueurs -> bords opposés ; 3 à 5 joueurs -> tous partent du bas et
  // courent vers la ligne du haut (le premier arrivé gagne).
  // -------------------------------------------------------------------------
  static BoardGeometry _squareClassic(int n) {
    if (n < 2 || n > 5) {
      throw ArgumentError('Le mode classique se joue à 2, 3, 4 ou 5 joueurs.');
    }
    final size = classicSize(n);
    final cells = <Cell>[];
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        cells.add(Cell(x, y));
      }
    }
    final center = Cell(size ~/ 2, size ~/ 2);
    final spawns = n == 2
        ? [Cell(size ~/ 2, size - 1), Cell(size ~/ 2, 0)]
        : [
            for (var i = 0; i < n; i++)
              Cell(((2 * i + 1) * size) ~/ (2 * n), size - 1),
          ];
    return BoardGeometry._(
      kind: BoardKind.square,
      figureId: n == 2 ? 'square-${size}x$size' : 'square-${size}x$size-multi',
      figureLabel: n == 2
          ? 'Carré $size×$size'
          : 'Carré $size×$size · départ commun',
      cells: cells,
      spawns: spawns,
      center: center,
      radius: size ~/ 2,
      goalRows: n == 2 ? [0, size - 1] : List<int>.filled(n, 0),
    );
  }

  // -------------------------------------------------------------------------
  // Bullseye / Beacon : course au centre. Figures compactes et classiques,
  // avec au moins 8 pas entre le départ et le centre sur grille carrée
  // (6 pas sur les hexagones R6, pour garder des cases lisibles).
  // 2 -> carré 9×9 (coins opposés), 3 -> hexagone R6,
  // 4 -> carré 9×9 (4 coins), 5 -> pentagone (distance 8),
  // 6 -> hexagone R6.
  // -------------------------------------------------------------------------
  static BoardGeometry _centerBoard(int n) {
    switch (n) {
      case 2:
        return _squareBullseye(2);
      case 3:
        return _hexBoard(radius: 6, playerCount: 3);
      case 4:
        return _squareBullseye(4);
      case 5:
        return _squarePentagon();
      case 6:
        return _hexBoard(radius: 6, playerCount: 6);
      default:
        throw ArgumentError('Nombre de joueurs non supporté: $n');
    }
  }

  static BoardGeometry _squareBullseye(int n) {
    const size = 9;
    final cells = <Cell>[];
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        cells.add(Cell(x, y));
      }
    }
    // À 2 joueurs, départs dans deux coins opposés (8 pas jusqu'au centre).
    // À 4 joueurs, un départ dans chaque coin (8 pas également).
    final spawns = n == 2
        ? const [Cell(0, 8), Cell(8, 0)]
        : const [Cell(0, 8), Cell(8, 0), Cell(8, 8), Cell(0, 0)];
    return BoardGeometry._(
      kind: BoardKind.square,
      figureId: n == 2 ? 'square-9x9' : 'square-9x9-4coins',
      figureLabel: n == 2 ? 'Carré 9×9' : 'Carré 9×9 (4 coins)',
      cells: cells,
      spawns: spawns,
      center: const Cell(4, 4),
      radius: 4,
    );
  }

  static BoardGeometry _squarePentagon() {
    // Pentagone compact (apothème 6.4) sur grille carrée : les 5 départs
    // sont à 8 pas de Manhattan du centre et répartis autour de lui.
    const apothem = 6.4;
    final dirs = <(double, double)>[];
    for (var k = 0; k < 5; k++) {
      final a = 2 * pi * k / 5 - pi / 2;
      dirs.add((cos(a), sin(a)));
    }
    final cells = <Cell>[];
    for (var y = -10; y <= 10; y++) {
      for (var x = -10; x <= 10; x++) {
        var inside = true;
        for (final d in dirs) {
          if (x * d.$1 + y * d.$2 > apothem + 1e-9) {
            inside = false;
            break;
          }
        }
        if (inside) cells.add(Cell(x, y));
      }
    }
    // 5 départs sur le même anneau de Manhattan (distance 8 du centre),
    // répartis au plus près de 72° les uns des autres.
    const spawns = [
      Cell(2, -6),
      Cell(6, -2),
      Cell(3, 5),
      Cell(-3, 5),
      Cell(-6, -2),
    ];
    for (final s in spawns) {
      if (!cells.contains(s)) {
        throw StateError('Départ hors plateau: $s');
      }
    }
    return BoardGeometry._(
      kind: BoardKind.square,
      figureId: 'square-pentagone',
      figureLabel: 'Pentagone (grille carrée)',
      cells: cells,
      spawns: spawns,
      center: const Cell(0, 0),
      radius: 8,
    );
  }

  // -------------------------------------------------------------------------
  // Hexagone régulier (grille hexagonale, coordonnées axiales).
  // -------------------------------------------------------------------------
  static BoardGeometry _hexBoard({
    required int radius,
    required int playerCount,
  }) {
    final cells = <Cell>[];
    for (var q = -radius; q <= radius; q++) {
      for (var r = -radius; r <= radius; r++) {
        final s = -q - r;
        if (max(q.abs(), max(r.abs(), s.abs())) <= radius) {
          cells.add(Cell(q, r));
        }
      }
    }
    final spawns = hexBoundarySpawns(radius, playerCount);
    return BoardGeometry._(
      kind: BoardKind.hex,
      figureId: 'hex-r$radius-$playerCount',
      figureLabel: playerCount == 3
          ? 'Hexagone (3 côtés alternés)'
          : 'Hexagone (6 côtés)',
      cells: cells,
      spawns: spawns,
      center: const Cell(0, 0),
      radius: radius,
    );
  }

  // -------------------------------------------------------------------------
  // Arène Battle Royale : carte compacte et lisible.
  // 2/4 -> carré 13×13 ; 3/5/6 -> hexagone R6 (127 cases).
  // -------------------------------------------------------------------------
  static BoardGeometry _arenaBoard(int n) {
    if (n == 2 || n == 4) {
      final cells = <Cell>[];
      for (var y = 0; y < 13; y++) {
        for (var x = 0; x < 13; x++) {
          cells.add(Cell(x, y));
        }
      }
      final spawns = n == 2
          ? const [Cell(6, 12), Cell(6, 0)]
          : const [Cell(6, 12), Cell(12, 6), Cell(6, 0), Cell(0, 6)];
      return BoardGeometry._(
        kind: BoardKind.square,
        figureId: 'arena-square-13',
        figureLabel: 'Arène carrée 13×13',
        cells: cells,
        spawns: spawns,
        center: const Cell(6, 6),
        radius: 6,
      );
    }
    if (n < 2 || n > 6) {
      throw ArgumentError('Arène: nombre de joueurs non supporté ($n).');
    }
    const radius = 6;
    final cells = <Cell>[];
    for (var q = -radius; q <= radius; q++) {
      for (var r = -radius; r <= radius; r++) {
        final s = -q - r;
        if (max(q.abs(), max(r.abs(), s.abs())) <= radius) {
          cells.add(Cell(q, r));
        }
      }
    }
    final spawns = hexBoundarySpawns(radius, n);
    return BoardGeometry._(
      kind: BoardKind.hex,
      figureId: 'arena-hex-r$radius-$n',
      figureLabel: 'Arène hexagonale R$radius',
      cells: cells,
      spawns: spawns,
      center: const Cell(0, 0),
      radius: radius,
    );
  }

  /// Retourne [count] cellules du bord de l'hexagone de rayon [radius],
  /// également réparties sur le périmètre (en partant du milieu d'un côté).
  static List<Cell> hexBoundarySpawns(int radius, int count) {
    final ring = hexRing(radius);
    final total = ring.length;
    final result = <Cell>[];
    final used = <int>{};
    for (var k = 0; k < count; k++) {
      var idx = ((k * total) / count).round() % total;
      while (used.contains(idx)) {
        idx = (idx + 1) % total;
      }
      used.add(idx);
      result.add(ring[idx]);
    }
    return result;
  }

  /// Anneau hexagonale de rayon [radius], ordonné en partant du milieu
  /// du côté "est" (radius, -radius/2 arrondi) puis dans le sens horaire.
  static List<Cell> hexRing(int radius) {
    if (radius <= 0) return const [Cell(0, 0)];
    // Les 6 coins dans l'ordre horaire en coordonnées axiales (q, r).
    final corners = <(int, int)>[
      (radius, 0),
      (radius, -radius),
      (0, -radius),
      (-radius, 0),
      (-radius, radius),
      (0, radius),
    ];
    // Décalage pour démarrer au milieu du côté (radius, 0) -> (radius, -radius).
    final ring = <(int, int)>[];
    // Parcours du périmètre complet en partant du coin (radius, 0).
    for (var side = 0; side < 6; side++) {
      final a = corners[side];
      final b = corners[(side + 1) % 6];
      final dq = (b.$1 - a.$1) ~/ radius;
      final dr = (b.$2 - a.$2) ~/ radius;
      for (var t = 0; t < radius; t++) {
        ring.add((a.$1 + dq * t, a.$2 + dr * t));
      }
    }
    // Rotation de ring.length/12 (milieu du premier côté quand radius impair
    // ou pair, on prend le barycentre entier le plus proche: radius/2).
    final shift = radius ~/ 2;
    final rotated = <(int, int)>[];
    for (var t = 0; t < ring.length; t++) {
      rotated.add(ring[(t + shift) % ring.length]);
    }
    return rotated.map((p) => Cell(p.$1, p.$2)).toList(growable: false);
  }
}
