import 'dart:math';

import 'geometry.dart';
import 'models.dart';

/// Moteur de règles complet de Blocade (Dart pur, sans dépendance Flutter).
///
/// Gère :
/// - grilles carrée et hexagonale, figures par nombre de joueurs ;
/// - déplacement, saut par-dessus un pion, pose de murs ;
/// - murs fragiles (2 par joueur) et cassage (1 seule fois par joueur) ;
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
    this.message,
    this.alert,
  });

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
    final fragile = fragileWallBudget(config.mode, config.playerCount);
    final players = <PlayerState>[];
    for (var i = 0; i < config.playerCount; i++) {
      players.add(
        PlayerState(
          index: i,
          name: inputs[i].name,
          pawn: board.spawns[i],
          wallsLeft: permanent,
          fragileWallsLeft: fragile,
          breakTokens: 1,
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
      message: 'La partie commence.',
    );
    return game;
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
    final dist = path.length - 1;
    final step = max(1, dist ~/ 3);
    final idx = min(step, max(0, path.length - 2));
    return path[idx];
  }

  static int wallBudget(GameMode mode, int playerCount) {
    if (mode == GameMode.arena) {
      return max(2, 16 ~/ playerCount);
    }
    if (mode == GameMode.classic) return 10;
    return max(3, 20 ~/ playerCount);
  }

  static int fragileWallBudget(GameMode mode, int playerCount) {
    return 2;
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
  /// pourrait poser un mur (permanent ou fragile), sans violer la règle du
  /// non-blocage.
  ///
  /// Sur grille carrée, un emplacement est un mur de 2 cases (deux arêtes
  /// unitaires) ; sur grille hexagonale, c'est une arête unitaire.
  List<String> legalWallSlots() {
    final p = currentPlayer;
    if (p.eliminated) return const [];
    if (p.wallsLeft <= 0 && p.fragileWallsLeft <= 0) return const [];
    final result = <String>[];
    for (final key in board.wallSlots) {
      if (walls.values.any((w) => board.wallsConflict(key, w.edgeKey))) {
        continue;
      }
      if (_canPlaceWall(key)) result.add(key);
    }
    return result;
  }

  /// Alias historique : renvoie désormais des clés d'emplacements de murs
  /// (créneaux de 2 cases sur grille carrée, arêtes sur hexagone).
  List<String> legalWallEdges() => legalWallSlots();

  bool _canPlaceWall(String wallKey) {
    for (final p in players) {
      if (p.eliminated) continue;
      if (!_canReachObjective(p.index, extraWallKey: wallKey)) {
        return false;
      }
    }
    return true;
  }

  /// Murs fragiles que le joueur courant peut casser (pion adjacent à l'une
  /// des arêtes couvertes par le mur).
  List<String> legalBreakWalls() {
    final p = currentPlayer;
    if (p.eliminated || p.breakTokens <= 0) return const [];
    final result = <String>[];
    for (final w in walls.values) {
      if (!w.fragile) continue;
      var adjacent = false;
      for (final ek in board.wallUnitEdges(w.edgeKey)) {
        final cells = Edge.cellsFromKey(ek);
        if (cells.length == 2 && (cells[0] == p.pawn || cells[1] == p.pawn)) {
          adjacent = true;
          break;
        }
      }
      if (adjacent) result.add(w.edgeKey);
    }
    return result;
  }

  /// Alias historique des murs cassables (clés de murs).
  List<String> legalBreakEdges() => legalBreakWalls();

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
      if (p.fragileWallsLeft > 0) {
        for (final slot in slots) {
          moves.add(PlaceWallMove(edgeKey: slot, fragile: true));
        }
      }
      for (final wallKey in legalBreakWalls()) {
        moves.add(BreakWallMove(wallKey));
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
        if (move.fragile) {
          if (p.fragileWallsLeft <= 0) return false;
        } else {
          if (p.wallsLeft <= 0) return false;
        }
        if (!board.isWallSlot(move.edgeKey)) return false;
        if (walls.values.any(
          (w) => board.wallsConflict(move.edgeKey, w.edgeKey),
        )) {
          return false;
        }
        return _canPlaceWall(move.edgeKey);
      case BreakWallMove():
        return legalBreakWalls().contains(move.edgeKey);
    }
  }

  // -------------------------------------------------------------------------
  // Application d'un coup
  // -------------------------------------------------------------------------

  void applyMove(Move move, {bool validate = true}) {
    if (status != GameStatus.playing) {
      throw const IllegalMoveException('La partie est terminée.');
    }
    if (validate && !isLegal(move)) {
      throw const IllegalMoveException('Coup illégal.');
    }
    alert = null;
    switch (move) {
      case StepMove():
        _applyStep(move);
      case PlaceWallMove():
        _applyWall(move);
      case BreakWallMove():
        _applyBreak(move);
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
    players[current] = p.copyWith(
      wallsLeft: move.fragile ? p.wallsLeft : p.wallsLeft - 1,
      fragileWallsLeft: move.fragile
          ? p.fragileWallsLeft - 1
          : p.fragileWallsLeft,
    );
    walls[move.edgeKey] = WallState(
      edgeKey: move.edgeKey,
      owner: current,
      fragile: move.fragile,
    );
    message = move.fragile
        ? '${p.name} pose un mur fragile.'
        : '${p.name} pose un mur.';
  }

  void _applyBreak(BreakWallMove move) {
    final p = currentPlayer;
    players[current] = p.copyWith(breakTokens: p.breakTokens - 1);
    walls.remove(move.edgeKey);
    message = '${p.name} brise un mur fragile (bélier utilisé).';
    alert = '${p.name} brise un mur fragile !';
  }

  /// Conditions de victoire : bord opposé (classique) ou destination (centre).
  bool isWinningCell(int playerIndex, Cell c) {
    if (config.mode == GameMode.classic) {
      return board.goalRows != null && c.y == board.goalRows![playerIndex];
    }
    return c == target;
  }

  void _finish(List<int> winnerIndices, String msg) {
    status = GameStatus.finished;
    winners = List.unmodifiable(winnerIndices);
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

    if (isArena &&
        wrapped &&
        round > 1 &&
        (round - 1) % config.arenaShrinkEveryRounds == 0) {
      _shrinkZone();
      if (status == GameStatus.finished) return;
      // Le joueur courant a pu être éliminé pendant le rétrécissement.
      var guard = 0;
      while (players[current].eliminated && guard < players.length) {
        current = (current + 1) % players.length;
        guard++;
      }
    }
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
    final dist = <String, int>{start.key: 0};
    final queue = <Cell>[start];
    var head = 0;
    while (head < queue.length) {
      final cur = queue[head++];
      final d = dist[cur.key]!;
      for (final n in board.neighbors(cur)) {
        final ek = Edge.keyOf(cur, n);
        if (_wallBlockingEdge(ek) != null) continue;
        if (extraWallKey != null && board.wallCoversEdge(extraWallKey, ek)) {
          continue;
        }
        if (dist.containsKey(n.key)) continue;
        dist[n.key] = d + 1;
        queue.add(n);
      }
    }
    return dist;
  }

  bool _canReachObjective(int playerIndex, {String? extraWallKey}) {
    final p = players[playerIndex];
    final dist = _bfsDistances(p.pawn, extraWallKey: extraWallKey);
    if (config.mode == GameMode.classic) {
      final row = board.goalRows![playerIndex];
      for (final c in board.cells) {
        if (c.y == row && dist.containsKey(c.key)) return true;
      }
      return false;
    }
    return dist.containsKey(target.key);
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
