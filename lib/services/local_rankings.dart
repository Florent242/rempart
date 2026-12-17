import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/ranking_points.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import 'room_service.dart';
import 'session.dart';

/// Classements locaux (parties contre des bots ou en passé-plat sur cet
/// appareil) et file d'attente de synchronisation vers Supabase.
///
/// Chaque partie locale terminée alimente immédiatement le classement local
/// par mode (le joueur et les bots rencontrés cumulent leurs points). Si une
/// session en ligne est disponible, le résultat est aussi envoyé à la RPC
/// `record_local_result` (migration `0010_local_rankings.sql`) ; en cas
/// d'échec ou de partie hors-ligne, il reste en attente et est renvoyé à la
/// prochaine ouverture du classement en ligne. Les bots reçoivent la même
/// identité déterministe que dans `record_room_result`, ce qui les fait
/// cumuler leurs points avec les parties en ligne.
class LocalRankingsStore {
  LocalRankingsStore._();

  static final LocalRankingsStore instance = LocalRankingsStore._();

  static const String _entriesKey = 'rempart_local_rankings_v1';
  static const String _pendingKey = 'rempart_pending_local_rankings_v1';
  static const int _maxPending = 200;

  Map<String, Map<String, _StoredEntry>>? _entries;
  List<Map<String, dynamic>>? _pending;
  Future<void>? _loading;
  Future<void>? _flushing;
  int _clientCounter = 0;

  Future<void> _ensureLoaded() {
    if (_entries != null && _pending != null) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    final entries = <String, Map<String, _StoredEntry>>{};
    final pending = <Map<String, dynamic>>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawEntries = prefs.getString(_entriesKey);
      if (rawEntries != null && rawEntries.isNotEmpty) {
        final decoded = jsonDecode(rawEntries);
        if (decoded is Map) {
          for (final modeEntry in decoded.entries) {
            final mode = modeEntry.key.toString();
            final rows = modeEntry.value;
            if (rows is! Map) continue;
            final byId = <String, _StoredEntry>{};
            for (final rowEntry in rows.entries) {
              if (rowEntry.value is! Map) continue;
              final map = Map<String, dynamic>.from(rowEntry.value as Map);
              byId[rowEntry.key.toString()] = _StoredEntry.fromMap(map);
            }
            if (byId.isNotEmpty) entries[mode] = byId;
          }
        }
      }
      final rawPending = prefs.getString(_pendingKey);
      if (rawPending != null && rawPending.isNotEmpty) {
        final decoded = jsonDecode(rawPending);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              pending.add(Map<String, dynamic>.from(item));
            }
          }
        }
      }
    } catch (_) {
      // Stockage local indisponible (tests, plateforme sans prefs) : on
      // continue avec un classement en mémoire.
    }
    _entries ??= entries;
    _pending ??= pending;
    _loading = null;
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _entriesKey,
        jsonEncode({
          for (final mode in (_entries ?? const {}).entries)
            mode.key: {
              for (final e in mode.value.entries) e.key: e.value.toMap(),
            },
        }),
      );
      await prefs.setString(_pendingKey, jsonEncode(_pending ?? const []));
    } catch (_) {
      // Le classement local reste disponible en mémoire pour la session.
    }
  }

  /// Réinitialise les caches mémoire (tests uniquement).
  void debugReset() {
    _entries = null;
    _pending = null;
    _loading = null;
    _flushing = null;
    _clientCounter = 0;
  }

  static String _slug(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Identité locale d'un joueur : le compte connecté s'il s'agit de la
  /// première place humaine, sinon un identifiant stable par pseudo (les
  /// bots gardent la même clé d'un appareil à l'autre).
  String _localIdFor(PlayerState p, String displayName) {
    if (p.isBot) return 'bot:${_slug(displayName)}';
    if (p.index == 0) {
      final uid = AppSession.instance.userId;
      if (uid != null && uid.isNotEmpty) return 'user:$uid';
    }
    return 'local:${_slug(displayName)}';
  }

  /// Nom affiché au classement : en local, la place 0 s'appelle « Vous » dans
  /// l'interface ; on enregistre plutôt le pseudo du compte connecté.
  String _rankingNameFor(PlayerState p) {
    final raw = p.name.trim();
    if (p.isBot || p.index != 0 || raw.toLowerCase() != 'vous') return p.name;
    final sessionName = AppSession.instance.displayName.trim();
    return sessionName.isEmpty ? 'Joueur' : sessionName;
  }

  /// Enregistre une partie locale terminée (une seule fois par match).
  Future<void> recordGame(BlocadeGame game) async {
    if (!game.isFinished) return;
    // Les parties 100 % bots (simulations de tournoi) ne polluent pas le
    // classement.
    if (!game.players.any((p) => !p.isBot)) return;
    await _ensureLoaded();

    final mode = game.config.mode;
    final byId = _entries!.putIfAbsent(
      mode.name,
      () => <String, _StoredEntry>{},
    );
    final now = DateTime.now().toUtc();

    for (final p in game.players) {
      final won = game.winners.contains(p.index);
      final points = RankingPoints.pointsFor(
        mode: mode,
        playerCount: game.players.length,
        won: won,
      );
      final name = _rankingNameFor(p);
      final id = _localIdFor(p, name);
      final existing = byId[id];
      if (existing == null) {
        byId[id] = _StoredEntry(
          id: id,
          displayName: name,
          wins: won ? 1 : 0,
          games: 1,
          points: points,
          updatedAt: now,
        );
      } else {
        byId[id] = existing.copyWith(
          displayName: name,
          wins: existing.wins + (won ? 1 : 0),
          games: existing.games + 1,
          points: existing.points + points,
          updatedAt: now,
        );
      }
    }

    _clientCounter++;
    final clientId =
        'local-${now.microsecondsSinceEpoch}-'
        '${game.config.seed}-${game.matchNumber}-$_clientCounter';
    final selfIndex = game.players
        .firstWhere((p) => !p.isBot, orElse: () => game.players.first)
        .index;
    final pending = _pending!;
    pending.add({
      'clientId': clientId,
      'mode': mode.name,
      'selfIndex': selfIndex,
      'winners': List<int>.from(game.winners),
      'players': [
        for (final p in game.players)
          {'index': p.index, 'name': _rankingNameFor(p), 'isBot': p.isBot},
      ],
    });
    if (pending.length > _maxPending) {
      pending.removeRange(0, pending.length - _maxPending);
    }
    await _save();
    await flushPending();
  }

  /// Retourne le classement local agrégé d'un mode, trié par points.
  Future<List<LeaderboardEntry>> entriesFor(GameMode mode) async {
    await _ensureLoaded();
    final byId = _entries?[mode.name];
    if (byId == null || byId.isEmpty) return const [];
    final list = byId.values
        .map(
          (e) => LeaderboardEntry(
            userId: e.id,
            displayName: e.displayName,
            mode: mode,
            wins: e.wins,
            games: e.games,
            points: e.points,
            updatedAt: e.updatedAt,
          ),
        )
        .toList();
    _sortEntries(list);
    return list;
  }

  /// Ajoute au classement en ligne les parties locales encore en attente de
  /// synchronisation, pour qu'elles soient visibles immédiatement.
  Future<List<LeaderboardEntry>> mergePending(
    List<LeaderboardEntry> serverEntries,
    GameMode mode,
  ) async {
    await _ensureLoaded();
    final pending = _pending ?? const <Map<String, dynamic>>[];
    final relevant = pending
        .where((item) => item['mode'] == mode.name)
        .toList();
    if (relevant.isEmpty) return serverEntries;

    final byName = <String, LeaderboardEntry>{
      for (final entry in serverEntries) _slug(entry.displayName): entry,
    };
    for (final item in relevant) {
      final playersRaw = item['players'];
      final winnersRaw = item['winners'];
      if (playersRaw is! List || winnersRaw is! List) continue;
      final winners = winnersRaw.map((e) => (e as num).toInt()).toSet();
      final selfIndex = (item['selfIndex'] as num?)?.toInt() ?? 0;
      final playerCount = playersRaw.length;
      for (final raw in playersRaw) {
        if (raw is! Map) continue;
        final p = Map<String, dynamic>.from(raw);
        final index = (p['index'] as num?)?.toInt() ?? -1;
        final isBot = p['isBot'] == true;
        if (index != selfIndex && !isBot) continue;
        final name = (p['name'] as String?)?.trim();
        if (name == null || name.isEmpty) continue;
        final won = winners.contains(index);
        final points = RankingPoints.pointsFor(
          mode: mode,
          playerCount: playerCount,
          won: won,
        );
        final key = _slug(name);
        final existing = byName[key];
        if (existing == null) {
          byName[key] = LeaderboardEntry(
            userId: 'pending:$key',
            displayName: name,
            mode: mode,
            wins: won ? 1 : 0,
            games: 1,
            points: points,
            updatedAt: DateTime.now().toUtc(),
          );
        } else {
          byName[key] = LeaderboardEntry(
            userId: existing.userId,
            displayName: existing.displayName,
            mode: mode,
            wins: existing.wins + (won ? 1 : 0),
            games: existing.games + 1,
            points: existing.points + points,
            updatedAt: existing.updatedAt,
          );
        }
      }
    }
    final merged = byName.values.toList();
    _sortEntries(merged);
    return merged;
  }

  /// Envoie les résultats locaux en attente à Supabase (idempotent par
  /// `clientId` côté SQL).
  Future<void> flushPending() {
    final current = _flushing;
    if (current != null) return current;
    final future = _flushPending();
    _flushing = future;
    return future.whenComplete(() {
      if (identical(_flushing, future)) _flushing = null;
    });
  }

  Future<void> _flushPending() async {
    await _ensureLoaded();
    final pending = _pending;
    if (pending == null || pending.isEmpty) return;
    final client = AppSession.instance.client;
    if (client == null) return;
    final service = RoomService(client);
    final remaining = <Map<String, dynamic>>[];
    var blocked = false;
    for (final item in pending) {
      if (blocked) {
        remaining.add(item);
        continue;
      }
      try {
        final playersRaw = item['players'];
        final winnersRaw = item['winners'];
        if (playersRaw is! List || winnersRaw is! List) continue;
        await service.recordLocalResult(
          clientId: item['clientId'] as String,
          mode: item['mode'] as String,
          selfIndex: (item['selfIndex'] as num?)?.toInt() ?? 0,
          players: [
            for (final raw in playersRaw)
              if (raw is Map) Map<String, dynamic>.from(raw),
          ],
          winners: [
            for (final raw in winnersRaw)
              if (raw is num) raw.toInt(),
          ],
        );
      } catch (_) {
        // Réessayera à la prochaine ouverture du classement / connexion.
        blocked = true;
        remaining.add(item);
      }
    }
    _pending = remaining;
    await _save();
  }

  static void _sortEntries(List<LeaderboardEntry> list) {
    list.sort((a, b) {
      final pts = b.points.compareTo(a.points);
      if (pts != 0) return pts;
      final wins = b.wins.compareTo(a.wins);
      if (wins != 0) return wins;
      return b.games.compareTo(a.games);
    });
  }
}

class _StoredEntry {
  final String id;
  final String displayName;
  final int wins;
  final int games;
  final int points;
  final DateTime updatedAt;

  const _StoredEntry({
    required this.id,
    required this.displayName,
    required this.wins,
    required this.games,
    required this.points,
    required this.updatedAt,
  });

  _StoredEntry copyWith({
    String? displayName,
    int? wins,
    int? games,
    int? points,
    DateTime? updatedAt,
  }) => _StoredEntry(
    id: id,
    displayName: displayName ?? this.displayName,
    wins: wins ?? this.wins,
    games: games ?? this.games,
    points: points ?? this.points,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'displayName': displayName,
    'wins': wins,
    'games': games,
    'points': points,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory _StoredEntry.fromMap(Map<String, dynamic> map) => _StoredEntry(
    id: map['id'] as String? ?? '',
    displayName: map['displayName'] as String? ?? 'Joueur',
    wins: (map['wins'] as num?)?.toInt() ?? 0,
    games: (map['games'] as num?)?.toInt() ?? 0,
    points: (map['points'] as num?)?.toInt() ?? 0,
    updatedAt:
        DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}
