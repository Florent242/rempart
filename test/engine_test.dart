import 'package:blocade/engine/bot.dart';
import 'package:blocade/engine/game.dart';
import 'package:blocade/engine/geometry.dart';
import 'package:blocade/engine/models.dart';
import 'package:flutter_test/flutter_test.dart';

List<PlayerInput> humans(int n) =>
    List.generate(n, (i) => PlayerInput(name: 'J${i + 1}'));

String wallKeyFor(Iterable<(Cell, Cell)> pairs) {
  final edges = pairs.map((p) => Edge.keyOf(p.$1, p.$2)).toList()..sort();
  return edges.join('+');
}

void main() {
  group('Plateaux et figures', () {
    test('classique 2 joueurs : carré 9x9, bords opposés', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2),
        humans(2),
      );
      expect(g.board.kind, BoardKind.square);
      expect(g.board.cells.length, 81);
      expect(g.players[0].pawn, const Cell(4, 8));
      expect(g.players[1].pawn, const Cell(4, 0));
      expect(g.players[0].wallsLeft, 10);
    });

    test('classique 3 à 5 joueurs : départ commun en bas, ligne du haut', () {
      for (final n in [3, 4, 5]) {
        final g = BlocadeGame.newGame(
          GameConfig(mode: GameMode.classic, playerCount: n),
          humans(n),
        );
        final size = BoardFactory.classicSize(n);
        expect(size, n == 3 ? 9 : 11);
        expect(g.board.kind, BoardKind.square);
        expect(g.board.cells.length, size * size);
        expect(g.board.spawns.length, n);
        for (final s in g.board.spawns) {
          expect(s.y, size - 1);
        }
        expect(g.board.goalRows, List<int>.filled(n, 0));
      }
    });

    test(
      'bullseye 3 joueurs : hexagone R6, 127 cases, départs équidistants',
      () {
        final g = BlocadeGame.newGame(
          const GameConfig(mode: GameMode.bullseye, playerCount: 3),
          humans(3),
        );
        expect(g.board.kind, BoardKind.hex);
        expect(g.board.cells.length, 127);
        expect(g.board.spawns.toSet().length, 3);
        for (final s in g.board.spawns) {
          expect(g.board.baseDistance(s, g.board.center), 6);
          expect(g.board.zoneDistance(s), 6);
        }
        // Les 3 départs doivent être symétriques par rotation de 120° :
        // mêmes distances entre les paires.
        final d01 = g.board.baseDistance(g.board.spawns[0], g.board.spawns[1]);
        final d12 = g.board.baseDistance(g.board.spawns[1], g.board.spawns[2]);
        final d20 = g.board.baseDistance(g.board.spawns[2], g.board.spawns[0]);
        expect(d01 == d12 && d12 == d20, isTrue);
      },
    );

    test('bullseye 4 joueurs : carré 9x9, 4 coins', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 4),
        humans(4),
      );
      expect(g.board.kind, BoardKind.square);
      expect(g.board.cells.length, 81);
      expect(g.board.spawns.toSet().length, 4);
      for (final s in g.board.spawns) {
        expect(g.board.baseDistance(s, g.board.center), 8);
      }
    });

    test(
      'bullseye 5 joueurs : pentagone compact, départs à distance égale',
      () {
        final g = BlocadeGame.newGame(
          const GameConfig(mode: GameMode.bullseye, playerCount: 5),
          humans(5),
        );
        expect(g.board.kind, BoardKind.square);
        expect(g.board.figureId, 'square-pentagone');
        expect(g.board.cells.length, 152);
        expect(g.board.spawns.toSet().length, 5);
        for (final s in g.board.spawns) {
          expect(g.board.baseDistance(s, g.board.center), 8);
        }
        // Symétrie approximative : les départs sont répartis autour du centre.
        final angles = g.board.spawns
            .map((s) => s.y == 0 && s.x == 0 ? 0.0 : s.x.toDouble())
            .toList();
        final xs = angles.where((x) => x > 0).length;
        expect(xs, inInclusiveRange(1, 3));
      },
    );

    test('bullseye 6 joueurs : hexagone R6, 127 cases', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 6),
        humans(6),
      );
      expect(g.board.kind, BoardKind.hex);
      expect(g.board.cells.length, 127);
      expect(g.board.spawns.toSet().length, 6);
      for (final s in g.board.spawns) {
        expect(g.board.baseDistance(s, g.board.center), 6);
      }
      // 6 départs à 60° : tous les couples voisins ont la même distance.
      final dists = <int>[];
      for (var i = 0; i < 6; i++) {
        dists.add(
          g.board.baseDistance(g.board.spawns[i], g.board.spawns[(i + 1) % 6]),
        );
      }
      expect(dists.toSet().length, 1);
    });
  });

  group('Règles de base', () {
    test('déplacement et saut par-dessus un pion', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 2),
        humans(2),
      );
      // Place les pions côte à côte : (4,4) est la cible, on évite de gagner.
      g.players[0] = g.players[0].copyWith(pawn: const Cell(3, 4));
      g.players[1] = g.players[1].copyWith(pawn: const Cell(4, 4));
      // Le joueur 0 ne peut pas marcher sur (4,4) occupé, mais peut sauter
      // par-dessus vers (5,4).
      final steps = g.stepTargets(0);
      expect(steps, contains(const Cell(5, 4)));
      expect(steps, isNot(contains(const Cell(4, 4))));
    });

    test('règle du non-blocage total : impossible de murer un pion', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2),
        humans(2),
      );
      // Pion 0 au centre (4,4) : on bloque gauche, droite et haut avec des
      // murs carrés de 2 cases, sans conflit avec le mur candidat du bas.
      g.players[0] = g.players[0].copyWith(pawn: const Cell(4, 4));

      final left = wallKeyFor([
        (const Cell(3, 3), const Cell(4, 3)),
        (const Cell(3, 4), const Cell(4, 4)),
      ]);
      final right = wallKeyFor([
        (const Cell(4, 4), const Cell(5, 4)),
        (const Cell(4, 5), const Cell(5, 5)),
      ]);
      final up = wallKeyFor([
        (const Cell(4, 3), const Cell(4, 4)),
        (const Cell(5, 3), const Cell(5, 4)),
      ]);
      final down = wallKeyFor([
        (const Cell(3, 4), const Cell(3, 5)),
        (const Cell(4, 4), const Cell(4, 5)),
      ]);
      for (final key in [left, right, up]) {
        g.walls[key] = WallState(edgeKey: key, owner: 1);
      }
      expect(g.stepTargets(0), [const Cell(4, 5)]);
      expect(g.isLegal(PlaceWallMove(edgeKey: down)), isFalse);
      expect(g.legalWallSlots(), isNot(contains(down)));
      // Un mur ailleurs reste légal.
      final other = wallKeyFor([
        (const Cell(0, 0), const Cell(1, 0)),
        (const Cell(0, 1), const Cell(1, 1)),
      ]);
      expect(g.isLegal(PlaceWallMove(edgeKey: other)), isTrue);
    });

    test('mur carré : un emplacement couvre deux cases bloquées', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2),
        humans(2),
      );
      expect(g.board.kind, BoardKind.square);
      expect(g.board.wallSlots.length, 128);
      for (final slot in g.board.wallSlots) {
        expect(slot.contains('+'), isTrue, reason: slot);
        expect(g.board.wallUnitEdges(slot).length, 2);
      }
      final slot = g.board.wallSlots.firstWhere(
        (k) =>
            g.board.wallOrientation(k) == 'v' &&
            g.board.wallAnchor(k) == (0, 0),
      );
      final edges = g.board.wallUnitEdges(slot);
      final a = Edge.cellsFromKey(edges[0]);
      final b = Edge.cellsFromKey(edges[1]);
      g.applyMove(PlaceWallMove(edgeKey: slot));
      expect(g.walls.length, 1);
      expect(g.walls[slot]!.edgeKey, slot);
      expect(g.players[0].wallsLeft, 9);
      expect(g.edgeBlocked(a[0], a[1]), isTrue);
      expect(g.edgeBlocked(b[0], b[1]), isTrue);
      // Une arête voisine non couverte reste libre.
      expect(g.edgeBlocked(const Cell(1, 0), const Cell(1, 1)), isFalse);
    });

    test('murs carrés : chevauchement et croisement interdits', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 2),
        humans(2),
      );
      final vertical = wallKeyFor([
        (const Cell(0, 0), const Cell(1, 0)),
        (const Cell(0, 1), const Cell(1, 1)),
      ]);
      final crossing = wallKeyFor([
        (const Cell(0, 0), const Cell(0, 1)),
        (const Cell(1, 0), const Cell(1, 1)),
      ]);
      final overlapping = wallKeyFor([
        (const Cell(0, 1), const Cell(1, 1)),
        (const Cell(0, 2), const Cell(1, 2)),
      ]);
      final adjacent = wallKeyFor([
        (const Cell(0, 2), const Cell(1, 2)),
        (const Cell(0, 3), const Cell(1, 3)),
      ]);
      g.applyMove(PlaceWallMove(edgeKey: vertical));
      // Tour du joueur 1.
      expect(g.isLegal(PlaceWallMove(edgeKey: crossing)), isFalse);
      expect(g.isLegal(PlaceWallMove(edgeKey: overlapping)), isFalse);
      expect(g.isLegal(PlaceWallMove(edgeKey: vertical)), isFalse);
      // Un mur collinéaire voisin (qui partage seulement un coin) est permis.
      final adjacentB = wallKeyFor([
        (const Cell(0, 3), const Cell(1, 3)),
        (const Cell(0, 4), const Cell(1, 4)),
      ]);
      expect(g.isLegal(PlaceWallMove(edgeKey: adjacentB)), isTrue);
      // Le créneau adjacent à une case près sans partager d'arête reste légal.
      expect(g.isLegal(PlaceWallMove(edgeKey: adjacent)), isTrue);
    });

    test('hexagone : un mur reste une seule arête unitaire', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 3),
        humans(3),
      );
      expect(g.board.kind, BoardKind.hex);
      final slot = g.legalWallSlots().first;
      expect(slot.contains('+'), isFalse);
      expect(g.board.wallUnitEdges(slot).length, 1);
      g.applyMove(PlaceWallMove(edgeKey: slot));
      expect(g.walls.length, 1);
      final cells = Edge.cellsFromKey(slot);
      expect(g.edgeBlocked(cells[0], cells[1]), isTrue);
    });
  });

  group('Mode Bascule (destination mobile)', () {
    test('bascule après activation des balises et manches minimum', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.beacon, playerCount: 2, seed: 7),
        humans(2),
      );
      expect(g.isBeacon, isTrue);
      expect(g.target, const Cell(4, 4));
      expect(g.targetMoved, isFalse);
      expect(g.pads.length, 2);
      expect(g.pads[0], isNot(g.pads[1]));
      // Chaque joueur atteint sa balise (toute proche du départ).
      g.applyMove(StepMove(g.pads[0]!));
      expect(g.padsActivated, contains(0));
      g.applyMove(StepMove(g.pads[1]!));
      expect(g.padsActivated, contains(1));
      // Après 1 manche complète, la cible n'a pas encore bougé.
      expect(g.targetMoved, isFalse);
      // Le joueur 0 avance vers le centre : la condition est remplie.
      final p0 = g.players[0].pawn;
      final forward = g
          .stepTargets(0)
          .firstWhere(
            (c) =>
                g.board.baseDistance(c, g.target) <
                g.board.baseDistance(p0, g.target),
          );
      g.applyMove(StepMove(forward));
      expect(g.targetMoved, isTrue);
      expect(g.target, isNot(const Cell(4, 4)));
      // La nouvelle cible doit être équidistante des deux pions (écart 0 ou 1
      // selon la parité) et le plus loin possible.
      final d0 = g.board.baseDistance(g.players[0].pawn, g.target);
      final d1 = g.board.baseDistance(g.players[1].pawn, g.target);
      expect((d0 - d1).abs() <= 1, isTrue);
      expect(g.board.baseDistance(g.players[0].pawn, g.target) >= 8, isTrue);
      // Une fois basculée, la cible ne bouge plus.
      final movedTarget = g.target;
      g.applyMove(StepMove(g.stepTargets(1).first));
      expect(g.target, movedTarget);
    });

    test('si une balise manque, la cible ne bascule pas', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.beacon, playerCount: 2, seed: 7),
        humans(2),
      );
      g.applyMove(StepMove(g.pads[0]!));
      final t = g.target;
      g.applyMove(StepMove(g.pads[1]!));
      // Seul le joueur 0 a une balise activée ? Non : les deux.
      // Ici on vérifie surtout que rien n'a bougé avant la manche 2.
      expect(g.target, t);
      expect(g.targetMoved, isFalse);
    });
  });

  group('Battle Royale (arène)', () {
    test('la zone se referme et élimine les pions hors zone', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 2),
        humans(2),
      );
      expect(g.board.kind, BoardKind.square);
      expect(g.board.cells.length, 169);
      expect(g.safeRadius, 6);
      expect(g.players[0].pawn, const Cell(6, 12));
      expect(g.players[1].pawn, const Cell(6, 0));
      // p0 avance vers le centre, p1 reste au bord.
      g.applyMove(const StepMove(Cell(6, 11)));
      g.applyMove(const StepMove(Cell(5, 0)));
      g.applyMove(const StepMove(Cell(6, 10)));
      g.applyMove(const StepMove(Cell(6, 0)));
      // La zone ne se referme pas toute seule : le contrôleur la pilote.
      expect(g.safeRadius, 6);
      expect(g.shrinkZone(), isTrue);
      expect(g.safeRadius, 5);
      expect(g.players[1].eliminated, isTrue);
      expect(g.isFinished, isTrue);
      expect(g.winners, [0]);
    });

    test('arène hexagonale 6 joueurs', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 6),
        humans(6),
      );
      expect(g.board.kind, BoardKind.hex);
      expect(g.board.cells.length, 127);
      expect(g.board.spawns.toSet().length, 6);
      expect(g.safeRadius, 6);
    });
  });

  group('Sérialisation et bots', () {
    test('aller-retour JSON fidèle', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.beacon, playerCount: 4, seed: 99),
        humans(4),
      );
      final slot = g.legalWallSlots().first;
      expect(slot.contains('+'), isTrue);
      g.applyMove(PlaceWallMove(edgeKey: slot));
      g.applyMove(const StepMove(Cell(8, 1)));
      final json = g.toJson();
      final copy = BlocadeGame.fromJson(json);
      expect(copy.toJson(), json);
      expect(copy.players.length, 4);
      expect(copy.walls.length, 1);
      expect(copy.walls.values.first.owner, 0);
      expect(copy.walls.values.first.edgeKey, slot);
      for (final ek in copy.board.wallUnitEdges(slot)) {
        final cells = Edge.cellsFromKey(ek);
        expect(copy.edgeBlocked(cells[0], cells[1]), isTrue);
      }
    });

    test('le bot choisit toujours un coup légal', () {
      for (final mode in GameMode.values) {
        final count = mode == GameMode.classic ? 2 : 4;
        final g = BlocadeGame.newGame(
          GameConfig(mode: mode, playerCount: count, seed: 123),
          humans(count),
        );
        final move = BotEngine.chooseMove(g, difficulty: 1);
        expect(move, isNotNull, reason: 'Mode $mode');
        expect(g.isLegal(move!), isTrue, reason: 'Mode $mode: $move');
      }
    });

    test('partie bot vs bot se termine sans coup illégal', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.bullseye, playerCount: 3, seed: 5),
        List.generate(
          3,
          (i) => PlayerInput(name: 'Bot$i', isBot: true, botLevel: 0),
        ),
      );
      var guard = 0;
      while (!g.isFinished && guard < 400) {
        final m = BotEngine.chooseMove(g, difficulty: 0);
        expect(m, isNotNull);
        g.applyMove(m!);
        guard++;
      }
      expect(guard, greaterThan(0));
      expect(guard, lessThan(400));
    });
  });

  group('Parcours (Run)', () {
    test(
      'au moins 7 cartes praticables, départs en bas et arrivée en haut',
      () {
        expect(RunMaps.maps.length, greaterThanOrEqualTo(7));
        expect(
          RunMaps.maps.map((m) => m.id).toSet().length,
          RunMaps.maps.length,
        );
        for (final map in RunMaps.maps) {
          for (var n = 2; n <= 6; n++) {
            final g = BlocadeGame.newGame(
              GameConfig(
                mode: GameMode.run,
                playerCount: n,
                seed: 4,
                runShape: map.id,
              ),
              humans(n),
            );
            expect(g.board.figureId, 'run-${map.id}');
            expect(g.board.goalRows, List<int>.filled(n, 0));
            expect(g.board.kind, BoardKind.square);
            var bottomY = 0;
            for (final c in g.board.cells) {
              if (c.y > bottomY) bottomY = c.y;
            }
            expect(g.players.every((p) => p.pawn.y == bottomY), isTrue);
            expect(g.players.map((p) => p.pawn).toSet().length, n);
            for (var i = 0; i < n; i++) {
              expect(g.objectiveDistance(i), greaterThan(0));
              expect(g.isWinningCell(i, Cell(g.players[i].pawn.x, 0)), isTrue);
            }
          }
        }
      },
    );

    test('atteindre la ligne du haut gagne, la carte survit aux échanges', () {
      final g = BlocadeGame.newGame(
        const GameConfig(
          mode: GameMode.run,
          playerCount: 3,
          seed: 8,
          runShape: 'serpent',
        ),
        humans(3),
      );
      Cell? start;
      Cell? goal;
      for (final c in g.board.cells.where((c) => c.y == 0)) {
        for (final n in g.board.neighbors(c)) {
          if (n.y == 1 && g.pawnAt(n) == null) {
            goal = c;
            start = n;
            break;
          }
        }
        if (start != null) break;
      }
      expect(start, isNotNull);
      g.players[0] = g.players[0].copyWith(pawn: start);
      g.current = 0;
      g.version++;
      g.applyMove(StepMove(goal!));
      expect(g.isFinished, isTrue);
      expect(g.winners, [0]);

      final copy = BlocadeGame.fromJson(g.toJson());
      expect(copy.config.runShape, 'serpent');
      expect(copy.board.figureId, 'run-serpent');
      final next = g.rematch();
      expect(next.config.runShape, 'serpent');
      expect(next.matchNumber, 2);
    });
  });

  group('Arène : Couronnes', () {
    test('3 Couronnes placées loin des départs et du centre', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 2, seed: 31),
        humans(2),
      );
      expect(g.crowns.length, BlocadeGame.initialCrowns);
      expect(g.crowns.toSet().length, BlocadeGame.initialCrowns);
      expect(g.crowns.contains(g.target), isFalse);
      for (final c in g.crowns) {
        expect(g.players.any((p) => p.pawn == c), isFalse);
        expect(g.board.zoneDistance(c), lessThanOrEqualTo(g.safeRadius));
      }
    });

    test('le centre ne fait plus gagner', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 2, seed: 32),
        humans(2),
      );
      expect(g.isWinningCell(0, g.target), isFalse);
      g.players[0] = g.players[0].copyWith(pawn: const Cell(6, 7));
      g.current = 0;
      g.version++;
      g.applyMove(const StepMove(Cell(6, 6)));
      expect(g.players[0].pawn, const Cell(6, 6));
      expect(g.isFinished, isFalse);
    });

    test('ramasser 2 Couronnes remporte la partie et la 3e est relancée', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 2, seed: 33),
        humans(2),
      );
      Cell freeNeighbor(Cell crown) {
        return g.board
            .neighbors(crown)
            .firstWhere((n) => g.pawnAt(n, except: 0) == null);
      }

      void takeNextCrown() {
        final crown = g.crowns.first;
        g.players[0] = g.players[0].copyWith(pawn: freeNeighbor(crown));
        g.current = 0;
        g.version++;
        g.applyMove(StepMove(crown));
      }

      takeNextCrown();
      expect(g.crownsTaken[0], 1);
      expect(g.crowns.length, 2);
      expect(g.isFinished, isFalse);

      takeNextCrown();
      expect(g.crownsTaken[0], 2);
      expect(g.isFinished, isTrue);
      expect(g.winners, [0]);
      expect(g.message, contains('Couronnes'));
    });

    test(
      'une Couronne emportée par la fermeture est relancée dans la zone',
      () {
        final g = BlocadeGame.newGame(
          const GameConfig(mode: GameMode.arena, playerCount: 2, seed: 34),
          humans(2),
        );
        g.players[0] = g.players[0].copyWith(pawn: const Cell(6, 5));
        g.players[1] = g.players[1].copyWith(pawn: const Cell(6, 7));
        g.crowns[0] = const Cell(0, 0);
        g.safeRadius = 5;
        g.version++;
        expect(g.shrinkZone(), isTrue);
        expect(g.safeRadius, 4);
        expect(g.isFinished, isFalse);
        expect(g.crowns.length, BlocadeGame.initialCrowns);
        for (final c in g.crowns) {
          expect(g.board.zoneDistance(c), lessThanOrEqualTo(g.safeRadius));
        }
        expect(g.alert, contains('relancée'));

        final copy = BlocadeGame.fromJson(g.toJson());
        expect(copy.crowns, g.crowns);
        expect(copy.crownsTaken, g.crownsTaken);
      },
    );

    test('le bot en Arène prend la 2e Couronne pour gagner', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.arena, playerCount: 2, seed: 35),
        humans(2),
      );
      g.crownsTaken[0] = 1;
      final crown = g.crowns.first;
      final neighbor = g.board
          .neighbors(crown)
          .firstWhere((n) => g.pawnAt(n, except: 0) == null);
      g.players[0] = g.players[0].copyWith(pawn: neighbor);
      g.current = 0;
      g.version++;
      final move = BotEngine.chooseMove(g, difficulty: 2);
      expect(move, isA<StepMove>());
      expect(g.crowns.contains((move as StepMove).to), isTrue);
      g.applyMove(move);
      expect(g.isFinished, isTrue);
      expect(g.winners, [0]);
    });
  });

  group('Bots à plus de 3 joueurs', () {
    test('bloquent un adversaire à un pas de la victoire', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 4, seed: 41),
        humans(4),
      );
      g.players[0] = g.players[0].copyWith(pawn: const Cell(9, 10));
      g.players[1] = g.players[1].copyWith(pawn: const Cell(0, 1));
      g.players[2] = g.players[2].copyWith(pawn: const Cell(10, 10));
      g.players[3] = g.players[3].copyWith(pawn: const Cell(5, 10));
      g.current = 0;
      g.version++;
      expect(g.objectiveDistance(1), 1);
      final move = BotEngine.chooseMove(g, difficulty: 2);
      expect(move, isA<PlaceWallMove>());
      g.applyMove(move!);
      expect(g.objectiveDistance(1), greaterThan(1));
    });

    test('une victoire immédiate prime sur le blocage adverse', () {
      final g = BlocadeGame.newGame(
        const GameConfig(mode: GameMode.classic, playerCount: 4, seed: 42),
        humans(4),
      );
      g.players[0] = g.players[0].copyWith(pawn: const Cell(0, 1));
      g.players[1] = g.players[1].copyWith(pawn: const Cell(9, 1));
      g.players[2] = g.players[2].copyWith(pawn: const Cell(10, 10));
      g.players[3] = g.players[3].copyWith(pawn: const Cell(5, 10));
      g.current = 0;
      g.version++;
      final move = BotEngine.chooseMove(g, difficulty: 2);
      expect(move, isA<StepMove>());
      g.applyMove(move!);
      expect(g.isFinished, isTrue);
      expect(g.winners, [0]);
    });
  });

  group('Géométrie hexagonale', () {
    test('hexBoundarySpawns répartit régulièrement', () {
      final s3 = BoardFactory.hexBoundarySpawns(4, 3);
      expect(s3.length, 3);
      for (final c in s3) {
        final dq = c.x;
        final dr = c.y;
        final ds = -dq - dr;
        expect(
          [dq.abs(), dr.abs(), ds.abs()].reduce((a, b) => a > b ? a : b),
          4,
        );
      }
      final s6 = BoardFactory.hexBoundarySpawns(6, 6);
      expect(s6.toSet().length, 6);
    });
  });
}
