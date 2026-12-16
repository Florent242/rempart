import 'dart:math';

import 'geometry.dart';
import 'models.dart';

/// Moteur de règles complet de Blocade (Dart pur, sans dépendance Flutter).
///
/// Gère :
/// - grilles carrée et hexagonale, figures par nombre de joueurs ;
/// - déplacement, saut par-dessus un pion, pose de murs ;
/// - règle du non-blocage total ;
/// - mode Bascule (destination mobile une seule fois via balises) ;
/// - mode Arène (zone qui se referme, éliminations) ;
/// - sérialisation JSON pour le multijoueur Supabase.
class BlocadeGame {
  final GameConfig config;
  final BoardGeometry board;

  List<PlayerState> players;
  Map<String, WallState> walls;
  int current;
  int round;
  GameStatus status;
  List<int> winners;
  Cell target;
  bool targetMoved;
  Set<int> padsActivated;
  Map<int, Cell> pads;
  int safeRadius;
  int version;

  /// Numéro du match dans une série de revanches (commence à 1).
  int matchNumber;

  /// Victoires cumulées du duel, par indice de joueur.
  final Map<int, int> seriesWins;

  String? message;

  /// Dernier événement important (bascule, élimination…) pour l'UI.
  String? alert;

  BlocadeGame._({
    required this.config,
    required this.board,
    required this.players,
    required this.walls,
    required this.current,
    required this.round,
    required this.status,
    required this.winners,
    required this.target,
    required this.targetMoved,
    required this.padsActivated,
    required this.pads,
    required this.safeRadius,
    required this.version,
    this.matchNumber = 1,
    Map<int, int>? seriesWins,
    this.message,
    this.alert,
  }) : seriesWins = seriesWins ?? <int, int>{};

  // -------------------------------------------------------------------------
  // Caches de calcul (murs bloqués, trajets vers l'objectif, murs légaux)
  //
  // La règle du non-blocage impose un parcours de graphe par emplacement de
  // mur et par joueur. Recalculer cela à chaque image ou pour chaque coup de
  // bot bloquait l'interface (plusieurs centaines de ms). On mémorise donc
  // l'état par `version` et on ne relance un parcours que pour les murs qui
  // coupent réellement le trajet courant d'un joueur.
  // -------------------------------------------------------------------------

  int _cacheVersion = -1;
  Set<String> _blockedUnits = const <String>{};
  Set<String> _wallAnchorsH = const <String>{};
  Set<String> _wallAnchorsV = const <String>{};
  List<Set<String>?> _goalPaths = const <Set<String>?>[];
  List<String>? _legalSlotsCache;

  /// Invalide les caches (appelé dès qu'un mur ou un pion change).
  void _invalidateCaches() => _cacheVersion = -1;

  void _ensureCaches() {
    if (_cacheVersion == version) return;
    final units = <String>{};
    final anchorsH = <String>{};
    final anchorsV = <String>{};
    for (final w in walls.values) {
      units.addAll(board.wallUnitEdges(w.edgeKey));
      final o = board.wallOrientation(w.edgeKey);
      final a = board.wallAnchor(w.edgeKey);
      if (o != null && a != null) {
        final key = '${a.$1},${a.$2}';
        (o == 'h' ? anchorsH : anchorsV).add(key);
      }
    }
    _blockedUnits = units;
    _wallAnchorsH = anchorsH;
    _wallAnchorsV = anchorsV;
    _goalPaths = [
      for (var i = 0; i < players.length; i++)
        players[i].eliminated ? null : _pathEdgesToGoal(players[i].pawn, i),
    ];
    _legalSlotsCache = null;
    _cacheVersion = version;
  }

  /// Arêtes du plus court trajet du pion vers son objectif (null si
  /// l'objectif est déjà inaccessible, ensemble vide s'il est dessus).
  Set<String>? _pathEdgesToGoal(Cell start, int playerIndex) {
    final n = board.cells.length;
    final startIdx = board.cellIndex[start.key];
    if (startIdx == null) return null;
    final prev = List<int>.filled(n, -1);
    final prevEdge = List<String?>.filled(n, null);
    final seen = List<bool>.filled(n, false);
    final queue = List<int>.filled(n, 0);
    var head = 0;
    var tail = 0;
    queue[tail++] = startIdx;
    seen[startIdx] = true;
    final goalRow = config.mode == GameMode.classic
        ? board.goalRows![playerIndex]
        : null;
    var goalIdx = -1;
    while (head < tail) {
      final cur = queue[head++];
      final cell = board.cells[cur];
      if (goalRow != null ? cell.y == goalRow : cell == target) {
        goalIdx = cur;
        break;
      }
      final nbs = board.neighborIndices[cur];
      final eks = board.neighborEdgeKeys[cur];
      for (var k = 0; k < nbs.length; k++) {
        final nb = nbs[k];
        if (seen[nb]) continue;
        if (_blockedUnits.contains(eks[k])) continue;
        seen[nb] = true;
        prev[nb] = cur;
        prevEdge[nb] = eks[k];
        queue[tail++] = nb;
      }
    }
    if (goalIdx < 0) return null;
    final edges = <String>{};
    var cur = goalIdx;
    while (cur != startIdx) {
      final ek = prevEdge[cur];
      if (ek != null) edges.add(ek);
      final p = prev[cur];
      if (p < 0) break;
      cur = p;
    }
    return edges;
  }

  // -------------------------------------------------------------------------
  // Création
  // -------------------------------------------------------------------------

  factory BlocadeGame.newGame(GameConfig config, List<PlayerInput> inputs) {
    if (inputs.length != config.playerCount) {
      throw ArgumentError(
        'Nombre de joueurs incohérent: ${inputs.length} pour ${config.playerCount}',
      );
    }
    final board = BoardFactory.build(config.mode, config.playerCount);
    final permanent = wallBudget(config.mode, config.playerCount);
    final players = <PlayerState>[];
    for (var i = 0; i < config.playerCount; i++) {
      players.add(
        PlayerState(
          index: i,
          name: inputs[i].name,
          pawn: board.spawns[i],
          wallsLeft: permanent,
          isBot: inputs[i].isBot,
          botLevel: inputs[i].botLevel,
          userId: inputs[i].userId,
        ),
      );
    }
    final pads = <int, Cell>{};
    if (config.mode == GameMode.beacon) {
      for (var i = 0; i < config.playerCount; i++) {
        pads[i] = _computePad(board, board.spawns[i], board.center, i);
      }
    }
    final game = BlocadeGame._(
      config: config,
      board: board,
      players: players,
      walls: {},
      current: 0,
      round: 1,
      status: GameStatus.playing,
      winners: const [],
      target: board.center,
      targetMoved: false,
      padsActivated: {},
      pads: pads,
      safeRadius: config.mode == GameMode.arena ? board.radius : 0,
      version: 1,
      matchNumber: 1,
      seriesWins: <int, int>{},
      message: 'La partie commence.',
    );
    return game;
  }

  /// Revanche : mêmes joueurs, mêmes sièges, nouveau tirage, et les victoires
  /// du duel sont conservées.
  BlocadeGame rematch({int? seed}) {
    final inputs = [
      for (final p in players)
        PlayerInput(
          name: p.name,
          isBot: p.isBot,
          botLevel: p.botLevel,
          userId: p.userId,
        ),
    ];
    final next = BlocadeGame.newGame(
      GameConfig(
        mode: config.mode,
        playerCount: config.playerCount,
        seed: seed ?? (config.seed + 1),
        beaconMinRound: config.beaconMinRound,
        arenaShrinkEveryRounds: config.arenaShrinkEveryRounds,
      ),
      inputs,
    );
    next.seriesWins.addAll(seriesWins);
    next.matchNumber = matchNumber + 1;
    // La version continue de croître : les clients en ligne ne prennent pas
    // la revanche pour un état périmé.
    next.version = version + 1;
    return next;
  }

  /// Balise d'activation du mode Bascule : à quelques pas du départ, en
  /// direction du centre (donc très facile à atteindre).
  static Cell _computePad(
    BoardGeometry board,
    Cell spawn,
    Cell target,
    int playerIndex,
  ) {
    final path = board.pathWithoutWalls(spawn, target);
    // Toujours à un pas du départ : la balise doit rester très facile à activer.
    final idx = path.length > 1 ? 1 : 0;
    return path[idx];
  }

  static int wallBudget(GameMode mode, int playerCount) {
    if (mode == GameMode.arena) {
      return max(3, 24 ~/ playerCount);
    }
    if (mode == GameMode.classic) return 10;
    return max(3, 20 ~/ playerCount);
  }

  // -------------------------------------------------------------------------
  // Accesseurs
  // -------------------------------------------------------------------------

  PlayerState get currentPlayer => players[current];

  bool get isBeacon => config.mode == GameMode.beacon;
  bool get isArena => config.mode == GameMode.arena;
  bool get isCenterMode => config.mode != GameMode.classic;
  bool get isFinished => status == GameStatus.finished;

  List<int> activeIndices() =>
      players.where((p) => !p.eliminated).map((p) => p.index).toList();

  int get activeCount => players.where((p) => !p.eliminated).length;

  PlayerState? pawnAt(Cell c, {int? except}) {
    for (final p in players) {
      if (p.eliminated || p.index == except) continue;
      if (p.pawn == c) return p;
    }
    return null;
  }

  /// Mur bloquant une arête unitaire, ou null.
  String? _wallBlockingEdge(String edgeKey) {
    _ensureCaches();
    if (!_blockedUnits.contains(edgeKey)) return null;
    for (final w in walls.values) {
      if (board.wallCoversEdge(w.edgeKey, edgeKey)) return w.edgeKey;
    }
    return null;
  }

  bool edgeBlocked(Cell a, Cell b) =>
      _wallBlockingEdge(Edge.keyOf(a, b)) != null;

  /// Cases atteignables en un seul coup de pion (pas ou saut).
  List<Cell> stepTargets(int playerIndex) {
    final me = players[playerIndex];
    if (me.eliminated) return const [];
    final from = me.pawn;
    final result = <Cell>[];
    for (final n in board.neighbors(from)) {
      if (edgeBlocked(from, n)) continue;
      final occ = pawnAt(n, except: playerIndex);
      if (occ == null) {
        result.add(n);
      } else {
        // Saut par-dessus un pion : on continue tout droit d'une case.
        final dir = board.directionBetween(from, n);
        if (dir == null) continue;
        final jump = Cell(n.x + dir.$1, n.y + dir.$2);
        if (!board.contains(jump)) continue;
        if (edgeBlocked(n, jump)) continue;
        if (pawnAt(jump, except: playerIndex) != null) continue;
        result.add(jump);
      }
    }
    return result;
  }

  /// Tous les emplacements de murs vides sur lesquels le joueur courant
  /// pourrait poser un mur, sans violer la règle du non-blocage.
  ///
  /// Sur grille carrée, un emplacement est un mur de 2 cases (deux arêtes
  /// unitaires) ; sur grille hexagonale, c'est une arête unitaire.
  List<String> legalWallSlots() {
    final p = currentPlayer;
    if (p.eliminated) return const [];
    if (p.wallsLeft <= 0) return const [];
    final cached = _legalSlotsCache;
    if (cached != null && _cacheVersion == version) return cached;
    _ensureCaches();
    final result = <String>[];
    for (final key in board.wallSlots) {
      if (_conflictsWithPlacedWall(key)) continue;
      if (_canPlaceWall(key)) result.add(key);
    }
    _legalSlotsCache = result;
    return result;
  }

  /// Alias historique : renvoie désormais des clés d'emplacements de murs
  /// (créneaux de 2 cases sur grille carrée, arêtes sur hexagone).
  List<String> legalWallEdges() => legalWallSlots();

  /// Vrai si [wallKey] chevauche un mur posé ou le croise en croix.
  bool _conflictsWithPlacedWall(String wallKey) {
    for (final e in board.wallUnitEdges(wallKey)) {
      if (_blockedUnits.contains(e)) return true;
    }
    final o = board.wallOrientation(wallKey);
    if (o == null) return false;
    final a = board.wallAnchor(wallKey);
    if (a == null) return false;
    final key = '${a.$1},${a.$2}';
    return (o == 'h' ? _wallAnchorsV : _wallAnchorsH).contains(key);
  }

  bool _canPlaceWall(String wallKey) {
    _ensureCaches();
    final cover = <String>{for (final e in board.wallUnitEdges(wallKey)) e};
    for (var i = 0; i < players.length; i++) {
      final p = players[i];
      if (p.eliminated) continue;
      final path = _goalPaths[i];
      // Objectif déjà inaccessible : aucun mur ne peut aggraver la situation,
      // mais on conserve la règle historique (pose refusée).
      if (path == null) return false;
      if (path.isEmpty) continue;
      // Le trajet actuel ne passe par aucune arête du mur : il reste ouvert.
      if (!path.any(cover.contains)) continue;
      if (!_reachesGoalIgnoring(p.pawn, i, cover)) return false;
    }
    return true;
  }

  /// Parcours en largeur (indices de cases) qui s'arrête dès que l'objectif
  /// est atteint, en ignorant en plus les arêtes [extraEdges].
  bool _reachesGoalIgnoring(
    Cell start,
    int playerIndex,
    Set<String> extraEdges,
  ) {
    final startIdx = board.cellIndex[start.key];
    if (startIdx == null) return false;
    final n = board.cells.length;
    final seen = List<bool>.filled(n, false);
    final queue = List<int>.filled(n, 0);
    var head = 0;
    var tail = 0;
    queue[tail++] = startIdx;
    seen[startIdx] = true;
    final goalRow = config.mode == GameMode.classic
        ? board.goalRows![playerIndex]
        : null;
    while (head < tail) {
      final cur = queue[head++];
      final cell = board.cells[cur];
      if (goalRow != null ? cell.y == goalRow : cell == target) return true;
      final nbs = board.neighborIndices[cur];
      final eks = board.neighborEdgeKeys[cur];
      for (var k = 0; k < nbs.length; k++) {
        final nb = nbs[k];
        if (seen[nb]) continue;
        final ek = eks[k];
        if (_blockedUnits.contains(ek)) continue;
        if (extraEdges.contains(ek)) continue;
        seen[nb] = true;
        queue[tail++] = nb;
      }
    }
    return false;
  }

  List<Move> legalMoves([int? playerIndex]) {
    if (status != GameStatus.playing) return [];
    final idx = playerIndex ?? current;
    final p = players[idx];
    if (p.eliminated) return [];
    final moves = <Move>[];
    if (idx == current) {
      for (final c in stepTargets(idx)) {
        moves.add(StepMove(c));
      }
      final slots = legalWallSlots();
      if (p.wallsLeft > 0) {
        for (final slot in slots) {
          moves.add(PlaceWallMove(edgeKey: slot));
        }
      }
    }
    return moves;
  }

  bool isLegal(Move move, [int? playerIndex]) {
    if (status != GameStatus.playing) return false;
    final idx = playerIndex ?? current;
    if (idx != current) return false;
    final p = players[idx];
    if (p.eliminated) return false;
    switch (move) {
      case StepMove():
        return stepTargets(idx).contains(move.to);
      case PlaceWallMove():
        if (p.wallsLeft <= 0) return false;
        if (!board.isWallSlot(move.edgeKey)) return false;
        if (walls.values.any(
          (w) => board.wallsConflict(move.edgeKey, w.edgeKey),
        )) {
          return false;
        }
        return _canPlaceWall(move.edgeKey);
    }
  }

  // -------------------------------------------------------------------------
  // Application d'un coup
  // -------------------------------------------------------------------------

  void applyMove(Move move, {bool validate = true}) {
    if (status != GameStatus.playing) {
      throw const IllegalMoveException('La partie est terminée.');
    }
    _invalidateCaches();
    if (validate && !isLegal(move)) {
      throw const IllegalMoveException('Coup illégal.');
    }
    alert = null;
    switch (move) {
      case StepMove():
        _applyStep(move);
      case PlaceWallMove():
        _applyWall(move);
    }
    if (status != GameStatus.finished) {
      _advanceTurn();
    }
    version++;
  }

  void _applyStep(StepMove move) {
    final p = currentPlayer;
    players[current] = p.copyWith(pawn: move.to);
    var msg = '${p.name} se déplace en ${_label(move.to)}.';

    if (isBeacon &&
        pads[current] == move.to &&
        !padsActivated.contains(current)) {
      padsActivated.add(current);
      msg =
          '$p.name active sa balise '
          '($padsActivated.length/$activeCount).';
    }

    if (isWinningCell(current, move.to)) {
      message = msg;
      _finish([current], '${p.name} atteint la destination et gagne !');
      return;
    }

    if (isBeacon &&
        !targetMoved &&
        round >= config.beaconMinRound &&
        activeIndices().every(padsActivated.contains)) {
      final oldCell = target;
      final moved = _relocateTarget();
      if (moved) {
        message = msg;
        alert =
            'La destination a basculé de ${_label(oldCell)} vers '
            '${_label(target)} !';
        return;
      }
    }
    message = msg;
  }

  void _applyWall(PlaceWallMove move) {
    final p = currentPlayer;
    players[current] = p.copyWith(wallsLeft: p.wallsLeft - 1);
    walls[move.edgeKey] = WallState(edgeKey: move.edgeKey, owner: current);
    message = '${p.name} pose un mur.';
  }

  /// Conditions de victoire : bord opposé (classique) ou destination (centre).
  bool isWinningCell(int playerIndex, Cell c) {
    if (config.mode == GameMode.classic) {
      return board.goalRows != null && c.y == board.goalRows![playerIndex];
    }
    return c == target;
  }

  void _finish(List<int> winnerIndices, String msg) {
    if (status == GameStatus.finished) return;
    status = GameStatus.finished;
    winners = List.unmodifiable(winnerIndices);
    for (final w in winners) {
      seriesWins[w] = (seriesWins[w] ?? 0) + 1;
    }
    alert ??= msg;
    message = msg;
  }

  // -------------------------------------------------------------------------
  // Gestion des tours
  // -------------------------------------------------------------------------

  void _advanceTurn() {
    final alive = activeIndices();
    if (alive.length <= 1) {
      _finish(
        alive,
        alive.isEmpty
            ? 'Plus aucun survivant.'
            : '${players[alive.first].name} est le dernier survivant et gagne !',
      );
      return;
    }
    var next = current;
    do {
      next = (next + 1) % players.length;
    } while (players[next].eliminated);
    final wrapped = next <= current;
    if (wrapped) {
      round++;
    }
    current = next;
  }

  /// Referme la zone d'une couronne. Retourne true si la zone a bougé.
  ///
  /// La fermeture est annoncée à l'avance (compte à rebours) et visualisée
  /// par le zoom du plateau : personne n'est éliminé sans avertissement.
  bool shrinkZone() {
    if (!isArena || status != GameStatus.playing || safeRadius <= 0) {
      return false;
    }
    _invalidateCaches();
    _shrinkZone();
    version++;
    return true;
  }

  void _shrinkZone() {
    safeRadius = max(0, safeRadius - 1);
    final eliminatedNow = <String>[];
    final candidates = <int>[];
    for (final p in players) {
      if (p.eliminated) continue;
      if (board.zoneDistance(p.pawn) > safeRadius) {
        candidates.add(p.index);
      }
    }
    // Si tout le monde sortait de la zone, on garde les plus proches du centre.
    var survivors = activeIndices()
        .where((i) => !candidates.contains(i))
        .toList();
    if (survivors.isEmpty && candidates.isNotEmpty) {
      var minDist = 1 << 30;
      for (final i in candidates) {
        final d = board.zoneDistance(players[i].pawn);
        if (d < minDist) minDist = d;
      }
      final keep = candidates
          .where((i) => board.zoneDistance(players[i].pawn) == minDist)
          .toSet();
      candidates.removeWhere(keep.contains);
    }
    for (final i in candidates) {
      players[i] = players[i].copyWith(eliminated: true);
      eliminatedNow.add(players[i].name);
    }
    alert = eliminatedNow.isEmpty
        ? 'La zone se referme (rayon $safeRadius).'
        : 'La zone se referme : ${eliminatedNow.join(', ')} éliminé(s) !';
    message = alert;
    final alive = activeIndices();
    if (alive.length <= 1) {
      _finish(
        alive,
        alive.isEmpty
            ? 'Plus aucun survivant.'
            : '${players[alive.first].name} remporte la Battle Royale !',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Mode Bascule : relocalisation de la destination
  // -------------------------------------------------------------------------

  /// Choisit la nouvelle destination : la case accessible à tous les joueurs
  /// actifs qui maximise la distance minimale à tous (le plus loin possible
  /// de tout le monde), puis qui minimise l'écart entre les distances
  /// (équidistante), avec départage déterministe seedé.
  bool _relocateTarget() {
    final active = activeIndices();
    if (active.isEmpty) return false;
    final occupied = {for (final i in active) players[i].pawn.key};
    final distMaps = <int, Map<String, int>>{
      for (final i in active) i: _bfsDistances(players[i].pawn),
    };

    final scored = <(int, int, Cell)>[]; // (minDist, spread, cell)
    for (final c in board.cells) {
      if (c == target) continue;
      if (occupied.contains(c.key)) continue;
      final dists = <int>[];
      var reachableAll = true;
      for (final i in active) {
        final d = distMaps[i]![c.key];
        if (d == null) {
          reachableAll = false;
          break;
        }
        dists.add(d);
      }
      if (!reachableAll) continue;
      final minD = dists.reduce(min);
      final maxD = dists.reduce(max);
      scored.add((minD, maxD - minD, c));
    }
    if (scored.isEmpty) return false;

    // Meilleur minDist, puis plus faible écart (équidistance).
    var bestMin = -1;
    var bestSpread = 1 << 30;
    for (final s in scored) {
      if (s.$1 > bestMin || (s.$1 == bestMin && s.$2 < bestSpread)) {
        bestMin = s.$1;
        bestSpread = s.$2;
      }
    }
    final tied =
        scored
            .where((s) => s.$1 == bestMin && s.$2 == bestSpread)
            .map((s) => s.$3)
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final rng = Random(config.seed ^ (round * 7919) ^ (version * 104729));
    final chosen = tied[rng.nextInt(tied.length)];
    target = chosen;
    targetMoved = true;
    return true;
  }

  // -------------------------------------------------------------------------
  // Pathfinding
  // -------------------------------------------------------------------------

  Map<String, int> _bfsDistances(Cell start, {String? extraWallKey}) {
    _ensureCaches();
    final extra = extraWallKey == null
        ? const <String>{}
        : {for (final e in board.wallUnitEdges(extraWallKey)) e};
    final dist = <String, int>{start.key: 0};
    final startIdx = board.cellIndex[start.key];
    if (startIdx == null) return dist;
    final n = board.cells.length;
    final d = List<int>.filled(n, -1);
    d[startIdx] = 0;
    final queue = List<int>.filled(n, 0);
    var head = 0;
    var tail = 0;
    queue[tail++] = startIdx;
    while (head < tail) {
      final cur = queue[head++];
      final nbs = board.neighborIndices[cur];
      final eks = board.neighborEdgeKeys[cur];
      for (var k = 0; k < nbs.length; k++) {
        final nb = nbs[k];
        if (d[nb] >= 0) continue;
        final ek = eks[k];
        if (_blockedUnits.contains(ek)) continue;
        if (extra.contains(ek)) continue;
        d[nb] = d[cur] + 1;
        dist[board.cells[nb].key] = d[nb];
        queue[tail++] = nb;
      }
    }
    return dist;
  }

  /// Arêtes du plus court trajet du joueur vers son objectif.
  ///
  /// `null` si l'objectif est inaccessible, ensemble vide s'il est déjà
  /// atteint. Sert notamment aux bots pour cibler les murs utiles.
  Set<String>? goalPathEdges(int playerIndex) {
    _ensureCaches();
    if (playerIndex < 0 || playerIndex >= _goalPaths.length) return null;
    return _goalPaths[playerIndex];
  }

  /// Distance la plus courte (en tenant compte des murs) du pion [playerIndex]
  /// vers son objectif actuel. Retourne -1 si inaccessible.
  int objectiveDistance(int playerIndex, {Cell? from}) {
    final p = players[playerIndex];
    final start = from ?? p.pawn;
    final dist = _bfsDistances(start);
    if (config.mode == GameMode.classic) {
      final row = board.goalRows![playerIndex];
      var best = -1;
      for (final c in board.cells) {
        if (c.y != row) continue;
        final d = dist[c.key];
        if (d != null && (best == -1 || d < best)) best = d;
      }
      return best;
    }
    return dist[target.key] ?? -1;
  }

  /// Distance entre deux cases en tenant compte des murs (-1 si inaccessible).
  int distanceBetween(Cell a, Cell b) {
    final d = _bfsDistances(a)[b.key];
    return d ?? -1;
  }

  // -------------------------------------------------------------------------
  // Abandon / forfait (parties en ligne)
  // -------------------------------------------------------------------------

  /// Un joueur quitte la partie en cours.
  ///
  /// - avec [endGame] (hôte qui quitte), la partie s'arrête immédiatement et
  ///   les joueurs encore actifs sont déclarés vainqueurs ;
  /// - sinon le joueur est éliminé et la partie continue tant qu'il reste au
  ///   moins deux joueurs actifs (sinon le dernier survivant gagne).
  void abandonPlayer(int playerIndex, {bool endGame = false, String? reason}) {
    if (status != GameStatus.playing) return;
    _invalidateCaches();
    if (playerIndex < 0 || playerIndex >= players.length) return;
    final leaver = players[playerIndex];
    if (!leaver.eliminated) {
      players[playerIndex] = leaver.copyWith(eliminated: true);
    }
    final alive = activeIndices();
    final label = reason ?? '${leaver.name} a abandonné';
    message = label;
    if (endGame) {
      final msg = alive.isEmpty
          ? '$label. Partie terminée.'
          : (alive.length == 1
                ? '$label : ${players[alive.first].name} gagne !'
                : '$label. Partie terminée.');
      _finish(alive, msg);
    } else if (alive.length <= 1) {
      final msg = alive.isEmpty
          ? '$label.'
          : '$label : ${players[alive.first].name} gagne !';
      _finish(alive, msg);
    } else {
      alert = '$label. La partie continue.';
      if (players[current].eliminated) {
        _advanceTurn();
      }
    }
    version++;
  }

  // -------------------------------------------------------------------------
  // Copie (bots / simulations)
  // -------------------------------------------------------------------------

  BlocadeGame clone() {
    return BlocadeGame._(
      config: config,
      board: board,
      players: List<PlayerState>.from(players),
      walls: {for (final e in walls.entries) e.key: e.value.copy()},
      current: current,
      round: round,
      status: status,
      winners: List<int>.from(winners),
      target: target,
      targetMoved: targetMoved,
      padsActivated: Set<int>.from(padsActivated),
      pads: Map<int, Cell>.from(pads),
      safeRadius: safeRadius,
      version: version,
      matchNumber: matchNumber,
      seriesWins: Map<int, int>.from(seriesWins),
      message: message,
      alert: alert,
    );
  }

  // -------------------------------------------------------------------------
  // Sérialisation JSON (réseau Supabase / sauvegarde)
  // -------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'config': config.toJson(),
    'players': players.map((p) => p.toJson()).toList(),
    'walls': walls.values.map((w) => w.toJson()).toList(),
    'current': current,
    'round': round,
    'status': status.name,
    'winners': winners,
    'target': target.toJson(),
    'targetMoved': targetMoved,
    'padsActivated': padsActivated.toList()..sort(),
    'pads': {for (final e in pads.entries) '${e.key}': e.value.toJson()},
    'safeRadius': safeRadius,
    'version': version,
    'matchNumber': matchNumber,
    'seriesWins': {for (final e in seriesWins.entries) '${e.key}': e.value},
    'message': message,
    'alert': alert,
  };

  factory BlocadeGame.fromJson(Map<String, dynamic> json) {
    final config = GameConfig.fromJson(json['config'] as Map<String, dynamic>);
    final board = BoardFactory.build(config.mode, config.playerCount);
    final walls = <String, WallState>{};
    for (final w in (json['walls'] as List? ?? const [])) {
      final ws = WallState.fromJson(w as Map<String, dynamic>);
      walls[ws.edgeKey] = ws;
    }
    final wins = <int, int>{};
    final winsJson = json['seriesWins'];
    if (winsJson is Map) {
      for (final e in winsJson.entries) {
        wins[int.parse(e.key.toString())] = (e.value as num).toInt();
      }
    }
    final pads = <int, Cell>{};
    final padsJson = json['pads'] as Map<String, dynamic>? ?? const {};
    for (final e in padsJson.entries) {
      pads[int.parse(e.key)] = Cell.fromJson(e.value as Map<String, dynamic>);
    }
    return BlocadeGame._(
      config: config,
      board: board,
      players: (json['players'] as List)
          .map((p) => PlayerState.fromJson(p as Map<String, dynamic>))
          .toList(),
      walls: walls,
      current: (json['current'] as num).toInt(),
      round: (json['round'] as num).toInt(),
      status: GameStatus.values.byName(json['status'] as String),
      winners: (json['winners'] as List? ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      target: Cell.fromJson(json['target'] as Map<String, dynamic>),
      targetMoved: json['targetMoved'] as bool? ?? false,
      padsActivated: (json['padsActivated'] as List? ?? const [])
          .map((e) => (e as num).toInt())
          .toSet(),
      pads: pads,
      safeRadius: (json['safeRadius'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 1,
      matchNumber: (json['matchNumber'] as num?)?.toInt() ?? 1,
      seriesWins: wins,
      message: json['message'] as String?,
      alert: json['alert'] as String?,
    );
  }

  String _label(Cell c) {
    if (board.kind == BoardKind.square) {
      const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      final col = letters[c.x.abs() % 26];
      return '$col${c.y + 1}';
    }
    return '(${c.x},${c.y})';
  }
}
