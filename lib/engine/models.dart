import 'dart:math';

/// Type de grille utilisée par le plateau.
enum BoardKind { square, hex }

/// Modes de jeu de Blocade.
enum GameMode {
  /// Course classique à 2 joueurs (9x9) : atteindre le bord opposé.
  classic,

  /// Course au centre (2 à 6 joueurs, figures adaptées).
  bullseye,

  /// Course au centre avec une destination qui bascule une seule fois,
  /// lorsque tous les joueurs ont atteint leur balise dédiée.
  beacon,

  /// Bataille royale : la zone se referme à chaque manche.
  arena,
}

enum GameStatus { playing, finished }

/// Case du plateau.
/// - grille carrée : x = colonne, y = ligne (y vers le bas)
/// - grille hexagonale : x = q, y = r (coordonnées axiales pointy-top)
class Cell {
  final int x;
  final int y;

  const Cell(this.x, this.y);

  String get key => '$x,$y';

  static Cell parse(String key) {
    final parts = key.split(',');
    return Cell(int.parse(parts[0]), int.parse(parts[1]));
  }

  @override
  bool operator ==(Object other) =>
      other is Cell && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Cell($x,$y)';

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory Cell.fromJson(Map<String, dynamic> json) =>
      Cell((json['x'] as num).toInt(), (json['y'] as num).toInt());
}

/// Arête entre deux cases adjacentes (support d'un mur).
class Edge {
  final Cell a;
  final Cell b;

  Edge._(this.a, this.b);

  static Edge between(Cell a, Cell b) {
    return a.key.compareTo(b.key) <= 0 ? Edge._(a, b) : Edge._(b, a);
  }

  String get key => '${a.key}|${b.key}';

  static String keyOf(Cell a, Cell b) => between(a, b).key;

  static List<Cell> cellsFromKey(String key) {
    final parts = key.split('|');
    return [Cell.parse(parts[0]), Cell.parse(parts[1])];
  }

  @override
  bool operator ==(Object other) => other is Edge && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

class WallState {
  final String edgeKey;
  final int owner;
  final bool fragile;

  const WallState({
    required this.edgeKey,
    required this.owner,
    required this.fragile,
  });

  WallState copy() =>
      WallState(edgeKey: edgeKey, owner: owner, fragile: fragile);

  Map<String, dynamic> toJson() => {
    'edge': edgeKey,
    'owner': owner,
    'fragile': fragile,
  };

  factory WallState.fromJson(Map<String, dynamic> json) => WallState(
    edgeKey: json['edge'] as String,
    owner: (json['owner'] as num).toInt(),
    fragile: json['fragile'] as bool? ?? false,
  );
}

class PlayerState {
  final int index;
  final String name;
  final Cell pawn;
  final int wallsLeft;
  final int fragileWallsLeft;
  final int breakTokens;
  final bool eliminated;
  final bool isBot;
  final int botLevel;
  final String? userId;

  const PlayerState({
    required this.index,
    required this.name,
    required this.pawn,
    required this.wallsLeft,
    required this.fragileWallsLeft,
    required this.breakTokens,
    this.eliminated = false,
    this.isBot = false,
    this.botLevel = 1,
    this.userId,
  });

  PlayerState copyWith({
    String? name,
    Cell? pawn,
    int? wallsLeft,
    int? fragileWallsLeft,
    int? breakTokens,
    bool? eliminated,
    bool? isBot,
    int? botLevel,
    String? userId,
  }) {
    return PlayerState(
      index: index,
      name: name ?? this.name,
      pawn: pawn ?? this.pawn,
      wallsLeft: wallsLeft ?? this.wallsLeft,
      fragileWallsLeft: fragileWallsLeft ?? this.fragileWallsLeft,
      breakTokens: breakTokens ?? this.breakTokens,
      eliminated: eliminated ?? this.eliminated,
      isBot: isBot ?? this.isBot,
      botLevel: botLevel ?? this.botLevel,
      userId: userId ?? this.userId,
    );
  }

  Map<String, dynamic> toJson() => {
    'index': index,
    'name': name,
    'pawn': pawn.toJson(),
    'wallsLeft': wallsLeft,
    'fragileWallsLeft': fragileWallsLeft,
    'breakTokens': breakTokens,
    'eliminated': eliminated,
    'isBot': isBot,
    'botLevel': botLevel,
    'userId': userId,
  };

  factory PlayerState.fromJson(Map<String, dynamic> json) => PlayerState(
    index: (json['index'] as num).toInt(),
    name: json['name'] as String,
    pawn: Cell.fromJson(json['pawn'] as Map<String, dynamic>),
    wallsLeft: (json['wallsLeft'] as num).toInt(),
    fragileWallsLeft: (json['fragileWallsLeft'] as num).toInt(),
    breakTokens: (json['breakTokens'] as num).toInt(),
    eliminated: json['eliminated'] as bool? ?? false,
    isBot: json['isBot'] as bool? ?? false,
    botLevel: (json['botLevel'] as num?)?.toInt() ?? 1,
    userId: json['userId'] as String?,
  );
}

/// Paramètres d'une partie.
class GameConfig {
  final GameMode mode;
  final int playerCount;
  final int seed;

  /// Nombre de manches complètes avant que la bascule (mode beacon)
  /// puisse se déclencher, même si toutes les balises sont activées.
  final int beaconMinRound;

  /// Nombre de manches entre deux rétrécissements de zone (mode arena).
  final int arenaShrinkEveryRounds;

  const GameConfig({
    required this.mode,
    required this.playerCount,
    this.seed = 42,
    this.beaconMinRound = 2,
    this.arenaShrinkEveryRounds = 2,
  });

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'playerCount': playerCount,
    'seed': seed,
    'beaconMinRound': beaconMinRound,
    'arenaShrinkEveryRounds': arenaShrinkEveryRounds,
  };

  factory GameConfig.fromJson(Map<String, dynamic> json) => GameConfig(
    mode: GameMode.values.byName(json['mode'] as String),
    playerCount: (json['playerCount'] as num).toInt(),
    seed: (json['seed'] as num?)?.toInt() ?? 42,
    beaconMinRound: (json['beaconMinRound'] as num?)?.toInt() ?? 2,
    arenaShrinkEveryRounds:
        (json['arenaShrinkEveryRounds'] as num?)?.toInt() ?? 2,
  );

  static GameConfig create(GameMode mode, int playerCount, {int? seed}) {
    return GameConfig(
      mode: mode,
      playerCount: playerCount,
      seed: seed ?? Random().nextInt(1 << 30),
    );
  }
}

/// Description d'un joueur à la création de la partie.
class PlayerInput {
  final String name;
  final bool isBot;
  final int botLevel;
  final String? userId;

  const PlayerInput({
    required this.name,
    this.isBot = false,
    this.botLevel = 1,
    this.userId,
  });
}

// ---------------------------------------------------------------------------
// Actions
// ---------------------------------------------------------------------------

sealed class Move {
  const Move();

  Map<String, dynamic> toJson();

  static Move fromJson(Map<String, dynamic> json) {
    switch (json['type'] as String) {
      case 'step':
        return StepMove(Cell.fromJson(json['to'] as Map<String, dynamic>));
      case 'wall':
        return PlaceWallMove(
          edgeKey: json['edge'] as String,
          fragile: json['fragile'] as bool? ?? false,
        );
      case 'break':
        return BreakWallMove(json['edge'] as String);
      default:
        throw ArgumentError('Action inconnue: ${json['type']}');
    }
  }
}

class StepMove extends Move {
  final Cell to;

  const StepMove(this.to);

  @override
  Map<String, dynamic> toJson() => {'type': 'step', 'to': to.toJson()};

  @override
  bool operator ==(Object other) => other is StepMove && other.to == to;

  @override
  int get hashCode => Object.hash('step', to);
}

class PlaceWallMove extends Move {
  final String edgeKey;
  final bool fragile;

  const PlaceWallMove({required this.edgeKey, this.fragile = false});

  @override
  Map<String, dynamic> toJson() => {
    'type': 'wall',
    'edge': edgeKey,
    'fragile': fragile,
  };

  @override
  bool operator ==(Object other) =>
      other is PlaceWallMove &&
      other.edgeKey == edgeKey &&
      other.fragile == fragile;

  @override
  int get hashCode => Object.hash('wall', edgeKey, fragile);
}

class BreakWallMove extends Move {
  final String edgeKey;

  const BreakWallMove(this.edgeKey);

  @override
  Map<String, dynamic> toJson() => {'type': 'break', 'edge': edgeKey};

  @override
  bool operator ==(Object other) =>
      other is BreakWallMove && other.edgeKey == edgeKey;

  @override
  int get hashCode => Object.hash('break', edgeKey);
}

class IllegalMoveException implements Exception {
  final String message;
  const IllegalMoveException(this.message);

  @override
  String toString() => message;
}
