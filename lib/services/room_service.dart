import 'package:supabase_flutter/supabase_flutter.dart';

import '../engine/models.dart';

/// Salle renvoyée par Supabase.
class RoomData {
  final String id;
  final String code;
  final String hostId;
  final String status;
  final Map<String, dynamic> settings;
  final Map<String, dynamic>? state;
  final int version;
  final DateTime? updatedAt;

  const RoomData({
    required this.id,
    required this.code,
    required this.hostId,
    required this.status,
    required this.settings,
    required this.state,
    required this.version,
    this.updatedAt,
  });

  factory RoomData.fromMap(Map<String, dynamic> map) {
    return RoomData(
      id: map['id'] as String,
      code: map['code'] as String,
      hostId: map['host_id'] as String,
      status: map['status'] as String? ?? 'lobby',
      settings: Map<String, dynamic>.from(
        map['settings'] as Map? ?? const <String, dynamic>{},
      ),
      state: map['state'] == null
          ? null
          : Map<String, dynamic>.from(map['state'] as Map),
      version: (map['version'] as num?)?.toInt() ?? 1,
      updatedAt: map['updated_at'] is String
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }

  GameMode get mode {
    final raw = settings['mode'] as String? ?? 'bullseye';
    return GameMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => GameMode.bullseye,
    );
  }

  int get maxPlayers => (settings['maxPlayers'] as num?)?.toInt() ?? 2;
  int get seed => (settings['seed'] as num?)?.toInt() ?? 42;
  String get runShape => settings['runShape'] as String? ?? 'bouteille';
  bool get isTournament => settings['tournament'] == true;
  String? get tournamentMatchId => settings['tournamentMatchId'] as String?;
}

class LeaderboardEntry {
  final String userId;
  final String displayName;
  final GameMode mode;
  final int wins;
  final int games;
  final int points;
  final DateTime? updatedAt;

  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    required this.mode,
    required this.wins,
    required this.games,
    this.points = 0,
    this.updatedAt,
  });

  factory LeaderboardEntry.fromMap(Map<String, dynamic> map) {
    final modeRaw = map['mode'] as String? ?? 'bullseye';
    final wins = (map['wins'] as num?)?.toInt() ?? 0;
    return LeaderboardEntry(
      userId: map['user_id'] as String,
      displayName: map['display_name'] as String? ?? 'Joueur',
      mode: GameMode.values.firstWhere(
        (m) => m.name == modeRaw,
        orElse: () => GameMode.bullseye,
      ),
      wins: wins,
      games: (map['games'] as num?)?.toInt() ?? 0,
      points: (map['points'] as num?)?.toInt() ?? wins * 30,
      updatedAt: map['updated_at'] is String
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }
}

class RoomPlayer {
  final String userId;
  final int seat;
  final String displayName;

  const RoomPlayer({
    required this.userId,
    required this.seat,
    required this.displayName,
  });

  factory RoomPlayer.fromMap(Map<String, dynamic> map) => RoomPlayer(
    userId: map['user_id'] as String,
    seat: (map['seat'] as num).toInt(),
    displayName: map['display_name'] as String? ?? 'Joueur',
  );
}

class TournamentEntry {
  final String userId;
  final String displayName;
  final int seed;

  const TournamentEntry({
    required this.userId,
    required this.displayName,
    required this.seed,
  });

  factory TournamentEntry.fromMap(Map<String, dynamic> map) => TournamentEntry(
    userId: map['user_id'] as String,
    displayName: map['display_name'] as String? ?? 'Joueur',
    seed: (map['seed'] as num).toInt(),
  );
}

class TournamentMatch {
  final String id;
  final int round;
  final int slot;
  final String? player1Id;
  final String? player2Id;
  final String? winnerId;
  final String? roomId;
  final String status;

  const TournamentMatch({
    required this.id,
    required this.round,
    required this.slot,
    required this.player1Id,
    required this.player2Id,
    required this.winnerId,
    required this.roomId,
    required this.status,
  });

  factory TournamentMatch.fromMap(Map<String, dynamic> map) => TournamentMatch(
    id: map['id'] as String,
    round: (map['round'] as num).toInt(),
    slot: (map['slot'] as num).toInt(),
    player1Id: map['player1_id'] as String?,
    player2Id: map['player2_id'] as String?,
    winnerId: map['winner_id'] as String?,
    roomId: map['room_id'] as String?,
    status: map['status'] as String? ?? 'pending',
  );
}

class RoomInvite {
  final String id;
  final String roomId;
  final String roomCode;
  final String inviterId;
  final String inviterName;
  final GameMode mode;
  final int maxPlayers;
  final DateTime? createdAt;

  const RoomInvite({
    required this.id,
    required this.roomId,
    required this.roomCode,
    required this.inviterId,
    required this.inviterName,
    required this.mode,
    required this.maxPlayers,
    this.createdAt,
  });
}

class FriendshipEntry {
  final String id;
  final String otherId;
  final String otherName;
  final String status; // pending | accepted
  final bool incoming;

  const FriendshipEntry({
    required this.id,
    required this.otherId,
    required this.otherName,
    required this.status,
    required this.incoming,
  });
}

/// Champion d'une édition de L'Arène du Vendredi.
class FridayChampion {
  final String weekKey;
  final String displayName;
  final DateTime? crownedAt;

  const FridayChampion({
    required this.weekKey,
    required this.displayName,
    this.crownedAt,
  });

  factory FridayChampion.fromMap(Map<String, dynamic> map) => FridayChampion(
    weekKey: map['week_key']?.toString() ?? '',
    displayName: map['display_name'] as String? ?? 'Joueur',
    crownedAt: map['crowned_at'] is String
        ? DateTime.tryParse(map['crowned_at'] as String)
        : null,
  );
}

/// Toutes les opérations réseau passent par ce service.
class RoomService {
  RoomService(this.client);

  final SupabaseClient client;

  String? get userId => client.auth.currentUser?.id;

  // -------------------------------------------------------------------------
  // Salles
  // -------------------------------------------------------------------------

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw StateError('Réponse serveur inattendue: $value');
  }

  Future<Map<String, dynamic>> _rpc(
    String fn,
    Map<String, dynamic> params,
  ) async {
    final result = await client.rpc(fn, params: params);
    return _map(result);
  }

  Future<RoomData> createRoom({
    required GameMode mode,
    required int maxPlayers,
    required String name,
    int? seed,
    String? runShape,
  }) async {
    final settings = <String, dynamic>{
      'mode': mode.name,
      'maxPlayers': maxPlayers,
      'seed': seed ?? DateTime.now().millisecondsSinceEpoch % 1000000,
      if (mode == GameMode.run) 'runShape': runShape ?? 'bouteille',
    };
    final res = await _rpc('create_room', {
      'p_settings': settings,
      'p_name': name,
    });
    return fetchRoom(res['room_id'] as String);
  }

  Future<RoomData> joinRoom({
    required String code,
    required String name,
  }) async {
    final res = await _rpc('join_room', {
      'p_code': code.trim().toUpperCase(),
      'p_name': name,
    });
    return fetchRoom(res['room_id'] as String);
  }

  /// Renvoie une salle si un match est formé, sinon `null` (le joueur est en
  /// file d'attente). À rappeler toutes les ~1,5 s.
  Future<RoomData?> quickMatch({
    required GameMode mode,
    required int maxPlayers,
    required String name,
    String? runShape,
  }) async {
    final result = await client.rpc(
      'matchmake',
      params: {
        'p_mode': mode.name,
        'p_max_players': maxPlayers,
        'p_name': name,
        'p_run_shape': mode == GameMode.run ? (runShape ?? 'bouteille') : null,
      },
    );
    if (result == null) return null;
    final map = _map(result);
    return fetchRoom(map['room_id'] as String);
  }

  Future<void> cancelQueue() async {
    await client.rpc('cancel_queue');
  }

  Future<void> leaveRoom(String roomId) async {
    await client.rpc('leave_room', params: {'p_room_id': roomId});
  }

  /// Quitte proprement une salle ou abandonne une partie en cours
  /// (migration 0004_abandon.sql). En lobby, retire simplement le joueur ;
  /// en partie, déclare le forfait et clôt proprement la salle.
  Future<void> abandonRoom(String roomId) async {
    await client.rpc('abandon_room', params: {'p_room_id': roomId});
  }

  Future<RoomData> fetchRoom(String roomId) async {
    final row = await client
        .from('rooms')
        .select()
        .eq('id', roomId)
        .maybeSingle();
    if (row == null) {
      throw StateError('ROOM_NOT_FOUND');
    }
    return RoomData.fromMap(Map<String, dynamic>.from(row));
  }

  Future<List<RoomPlayer>> fetchPlayers(String roomId) async {
    final rows = await client
        .from('room_players')
        .select()
        .eq('room_id', roomId)
        .order('seat', ascending: true);
    return (rows as List)
        .map((r) => RoomPlayer.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Salles récentes (salon ou partie en cours) où l'utilisateur a une place :
  /// sert à proposer la reprise après une fermeture de l'application.
  Future<List<RoomData>> fetchResumableRooms(String userId) async {
    final rows = await client
        .from('room_players')
        .select('room_id')
        .eq('user_id', userId);
    final ids = (rows as List)
        .map((r) => (r as Map)['room_id'] as String)
        .toSet()
        .toList();
    if (ids.isEmpty) return const [];
    final cutoff = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 6))
        .toIso8601String();
    final rooms = await client
        .from('rooms')
        .select()
        .inFilter('id', ids)
        .inFilter('status', ['lobby', 'playing'])
        .gte('updated_at', cutoff)
        .order('updated_at', ascending: false);
    return (rooms as List)
        .map((r) => RoomData.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Démarre la partie (réservé à l'hôte) et persiste l'état initial.
  Future<void> startRoom({
    required String roomId,
    required Map<String, dynamic> settings,
    required Map<String, dynamic> state,
  }) async {
    await client
        .from('rooms')
        .update({
          'status': 'playing',
          'settings': settings,
          'state': state,
          'version': state['version'] ?? 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', roomId);
  }

  /// Persiste l'état courant (hôte uniquement, RLS).
  Future<void> persistState({
    required String roomId,
    required Map<String, dynamic> state,
    String? status,
  }) async {
    final payload = <String, dynamic>{
      'state': state,
      'version': state['version'] ?? 1,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (status != null) payload['status'] = status;
    await client.from('rooms').update(payload).eq('id', roomId);
  }

  // -------------------------------------------------------------------------
  // Classements en ligne (migrations 0005/0007/0009)
  // -------------------------------------------------------------------------

  /// Top des joueurs pour un mode par points (parties en ligne, bots inclus).
  Future<List<LeaderboardEntry>> fetchLeaderboard(
    GameMode mode, {
    int limit = 50,
  }) async {
    final rows = await client
        .from('mode_rankings')
        .select()
        .eq('mode', mode.name)
        .order('points', ascending: false)
        .order('wins', ascending: false)
        .order('games', ascending: false)
        .limit(limit);
    return (rows as List)
        .map(
          (r) => LeaderboardEntry.fromMap(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
  }

  /// Enregistre le résultat d'un match terminé (idempotent par salle et
  /// numéro de match). Réservé à l'hôte côté SQL.
  Future<void> recordRoomResult({required String roomId}) async {
    await client.rpc('record_room_result', params: {'p_room_id': roomId});
  }

  /// Enregistre le résultat d'une partie locale (bots compris) dans le
  /// classement du mode. Idempotent par (compte, clientId) côté SQL.
  Future<void> recordLocalResult({
    required String clientId,
    required String mode,
    required int selfIndex,
    required List<Map<String, dynamic>> players,
    required List<int> winners,
  }) async {
    await client.rpc(
      'record_local_result',
      params: {
        'p_client_id': clientId,
        'p_mode': mode,
        'p_self_index': selfIndex,
        'p_players': players,
        'p_winners': winners,
      },
    );
  }

  // -------------------------------------------------------------------------
  // Amis
  // -------------------------------------------------------------------------

  Future<List<FriendshipEntry>> fetchFriendships(String userId) async {
    final rows = await client
        .from('friendships')
        .select()
        .or('requester_id.eq.$userId,addressee_id.eq.$userId')
        .order('updated_at', ascending: false);
    final list = (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();
    if (list.isEmpty) return const [];
    final otherIds = <String>{};
    for (final r in list) {
      final requester = r['requester_id'] as String;
      final addressee = r['addressee_id'] as String;
      otherIds.add(requester == userId ? addressee : requester);
    }
    final profiles = await client
        .from('profiles')
        .select('id, display_name')
        .inFilter('id', otherIds.toList());
    final names = <String, String>{
      for (final p in (profiles as List))
        (p as Map)['id'] as String: (p['display_name'] as String?) ?? 'Joueur',
    };
    return list.map((r) {
      final requester = r['requester_id'] as String;
      final addressee = r['addressee_id'] as String;
      final other = requester == userId ? addressee : requester;
      return FriendshipEntry(
        id: r['id'] as String,
        otherId: other,
        otherName: names[other] ?? 'Joueur',
        status: r['status'] as String? ?? 'pending',
        incoming: addressee == userId,
      );
    }).toList();
  }

  Future<void> sendFriendRequest(String code) async {
    await client.rpc('send_friend_request', params: {'p_code': code.trim()});
  }

  /// Code ami public d'un profil (pour proposer l'ajout après une partie).
  Future<String?> fetchFriendCodeForUser(String userId) async {
    final row = await client
        .from('profiles')
        .select('friend_code')
        .eq('id', userId)
        .maybeSingle();
    final code = row?['friend_code'] as String?;
    if (code == null || code.trim().isEmpty) return null;
    return code.trim();
  }

  /// Envoie une demande d'ami à un joueur rencontré en partie (via son id).
  Future<void> sendFriendRequestToUser(String userId) async {
    final code = await fetchFriendCodeForUser(userId);
    if (code == null || code.isEmpty) {
      throw StateError('FRIEND_CODE_MISSING');
    }
    await sendFriendRequest(code);
  }

  Future<void> respondFriendRequest(String friendshipId, bool accept) async {
    await client.rpc(
      'respond_friend_request',
      params: {'p_friendship_id': friendshipId, 'p_accept': accept},
    );
  }

  Future<void> removeFriend(String friendUserId) async {
    await client.rpc('remove_friend', params: {'p_friend_id': friendUserId});
  }

  // -------------------------------------------------------------------------
  // Invitations de salon entre amis
  // -------------------------------------------------------------------------

  /// Invitations en attente reçues par [userId] (moins de 6 h, salon ouvert).
  Future<List<RoomInvite>> fetchPendingInvites(String userId) async {
    final cutoff = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 6))
        .toIso8601String();
    final rows = await client
        .from('room_invites')
        .select()
        .eq('invitee_id', userId)
        .eq('status', 'pending')
        .gte('created_at', cutoff)
        .order('created_at', ascending: false);
    final list = (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();
    if (list.isEmpty) return const [];

    final roomIds = {for (final r in list) r['room_id'] as String}.toList();
    final inviterIds = {
      for (final r in list) r['inviter_id'] as String,
    }.toList();
    final rooms = await client
        .from('rooms')
        .select('id, code, status, settings')
        .inFilter('id', roomIds)
        .eq('status', 'lobby');
    final roomMap = <String, Map<String, dynamic>>{
      for (final r in (rooms as List))
        (r as Map)['id'] as String: Map<String, dynamic>.from(r),
    };
    final profiles = await client
        .from('profiles')
        .select('id, display_name')
        .inFilter('id', inviterIds);
    final names = <String, String>{
      for (final p in (profiles as List))
        (p as Map)['id'] as String: (p['display_name'] as String?) ?? 'Joueur',
    };

    final result = <RoomInvite>[];
    for (final r in list) {
      final roomId = r['room_id'] as String;
      final room = roomMap[roomId];
      if (room == null) continue;
      final settings = Map<String, dynamic>.from(
        room['settings'] as Map? ?? const <String, dynamic>{},
      );
      final modeRaw = settings['mode'] as String? ?? 'bullseye';
      final mode = GameMode.values.firstWhere(
        (m) => m.name == modeRaw,
        orElse: () => GameMode.bullseye,
      );
      result.add(
        RoomInvite(
          id: r['id'] as String,
          roomId: roomId,
          roomCode: room['code'] as String? ?? '',
          inviterId: r['inviter_id'] as String,
          inviterName: names[r['inviter_id'] as String] ?? 'Joueur',
          mode: mode,
          maxPlayers: (settings['maxPlayers'] as num?)?.toInt() ?? 2,
          createdAt: r['created_at'] is String
              ? DateTime.tryParse(r['created_at'] as String)
              : null,
        ),
      );
    }
    return result;
  }

  Future<void> sendRoomInvite(String roomId, String friendId) async {
    await client.rpc(
      'send_room_invite',
      params: {'p_room_id': roomId, 'p_friend_id': friendId},
    );
  }

  /// Accepte ou refuse une invitation. Si acceptée, renvoie la salle rejointe.
  Future<RoomData?> respondRoomInvite(
    String inviteId, {
    required bool accept,
  }) async {
    final raw = await client.rpc(
      'respond_room_invite',
      params: {'p_invite_id': inviteId, 'p_accept': accept},
    );
    if (!accept) return null;
    final map = _map(raw);
    final roomId = map['room_id'] as String?;
    if (roomId == null) return null;
    return fetchRoom(roomId);
  }

  // -------------------------------------------------------------------------
  // Tournois Royale
  // -------------------------------------------------------------------------

  Future<Map<String, dynamic>> getDailyTournament({int maxPlayers = 8}) async {
    return _rpc('get_daily_tournament', {'p_max_players': maxPlayers});
  }

  Future<Map<String, dynamic>> joinTournament({
    required String tournamentId,
    required String name,
  }) async {
    return _rpc('join_tournament', {
      'p_tournament_id': tournamentId,
      'p_name': name,
    });
  }

  Future<List<TournamentEntry>> fetchTournamentEntries(
    String tournamentId,
  ) async {
    final rows = await client
        .from('tournament_entries')
        .select()
        .eq('tournament_id', tournamentId)
        .order('seed', ascending: true);
    return (rows as List)
        .map(
          (r) => TournamentEntry.fromMap(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
  }

  Future<List<TournamentMatch>> fetchTournamentMatches(
    String tournamentId,
  ) async {
    final rows = await client
        .from('tournament_matches')
        .select()
        .eq('tournament_id', tournamentId)
        .order('round', ascending: true)
        .order('slot', ascending: true);
    return (rows as List)
        .map(
          (r) => TournamentMatch.fromMap(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
  }

  Future<RoomData> openTournamentMatch(String matchId) async {
    final res = await _rpc('open_tournament_match', {'p_match_id': matchId});
    return fetchRoom(res['room_id'] as String);
  }

  Future<void> reportTournamentWinner(String matchId, String winnerId) async {
    await client.rpc(
      'report_tournament_winner',
      params: {'p_match_id': matchId, 'p_winner_id': winnerId},
    );
  }

  // -------------------------------------------------------------------------
  // L'Arène du Vendredi (migration 0008_friday_arena.sql)
  // -------------------------------------------------------------------------

  /// Réclame le ticket gratuit de la semaine (idempotent) et renvoie
  /// `{week_key, tickets}`.
  Future<Map<String, dynamic>> claimFridayTicket() async {
    return _rpc('claim_friday_ticket', const {});
  }

  /// Consomme un Ticket du Vendredi pour participer : renvoie
  /// `{entered, tickets, week_key}`.
  Future<Map<String, dynamic>> enterFridayArena({required String name}) async {
    return _rpc('enter_friday_arena', {'p_name': name});
  }

  /// Couronne le champion du vendredi (le premier couronnement est conservé).
  Future<Map<String, dynamic>> crownFridayChampion({
    required String name,
    String? weekKey,
  }) async {
    return _rpc('crown_friday_champion', {
      'p_week_key': weekKey,
      'p_name': name,
    });
  }

  /// Palmarès des derniers vendredis.
  Future<List<FridayChampion>> fetchFridayChampions({int limit = 12}) async {
    final rows = await client
        .from('friday_champions')
        .select()
        .order('week_key', ascending: false)
        .limit(limit);
    return (rows as List)
        .map((r) => FridayChampion.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }
}

/// Traduit les erreurs Supabase/Postgres en messages lisibles.
String describeOnlineError(Object error) {
  var msg = error.toString();
  if (error is PostgrestException) {
    msg = error.message;
  } else if (error is AuthException) {
    msg = error.message;
  }
  if (msg.contains('ROOM_NOT_FOUND')) {
    return 'Salle introuvable. Vérifie le code.';
  }
  if (msg.contains('ROOM_FULL')) return 'Cette salle est complète.';
  if (msg.contains('ROOM_ALREADY_STARTED')) {
    return 'La partie a déjà commencé dans cette salle.';
  }
  if (msg.contains('ROOM_NOT_LOBBY')) {
    return 'Cette salle n’est plus en attente : impossible d’y inviter.';
  }
  if (msg.contains('TOURNAMENT_FULL')) return 'Le tournoi est complet.';
  if (msg.contains('TOURNAMENT_ALREADY_STARTED')) {
    return 'Le tournoi a déjà démarré.';
  }
  if (msg.contains('MATCH_FINISHED')) return 'Ce match est terminé.';
  if (msg.contains('NOT_AUTHENTICATED')) {
    return 'Session expirée, relance l’application.';
  }
  if (msg.contains('NOT_IN_MATCH')) {
    return 'Tu ne participes pas à ce match.';
  }
  if (msg.contains('FRIEND_NOT_FOUND')) {
    return 'Code ami introuvable. Vérifie les 6 caractères.';
  }
  if (msg.contains('FRIEND_CODE_MISSING')) {
    return 'Ce joueur n’a pas encore de code ami à ajouter.';
  }
  if (msg.contains('CANNOT_ADD_SELF')) {
    return 'Tu ne peux pas t’ajouter toi-même.';
  }
  if (msg.contains('ALREADY_FRIENDS')) {
    return 'Vous êtes déjà amis.';
  }
  if (msg.contains('REQUEST_PENDING')) {
    return 'Demande déjà envoyée, en attente de réponse.';
  }
  if (msg.contains('REQUEST_NOT_FOUND')) {
    return 'Cette demande n’existe plus.';
  }
  if (msg.contains('NOT_ADDRESSEE')) {
    return 'Action non autorisée.';
  }
  if (msg.contains('friend_code') && msg.contains('column')) {
    return 'La migration 0002_friends.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('CANNOT_INVITE_SELF')) {
    return 'Tu ne peux pas t’inviter toi-même.';
  }
  if (msg.contains('NOT_FRIENDS')) {
    return 'Tu peux inviter uniquement un ami.';
  }
  if (msg.contains('NOT_IN_ROOM')) {
    return 'Tu n’es plus dans ce salon.';
  }
  if (msg.contains('ALREADY_IN_ROOM')) {
    return 'Ce joueur est déjà dans le salon.';
  }
  if (msg.contains('NOT_INVITEE')) {
    return 'Action non autorisée.';
  }
  if (msg.contains('INVITE_NOT_FOUND')) {
    return 'Cette invitation n’est plus valide.';
  }
  if (msg.contains('room_invites') && msg.contains('relation')) {
    return 'La migration 0003_room_invites.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('points') &&
      (msg.contains('mode_rankings') || msg.contains('record_room_result'))) {
    return 'La migration 0009_rankings_points.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('record_local_result') ||
      msg.contains('ranked_local_matches')) {
    return 'La migration 0010_local_rankings.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('mode_rankings') && msg.contains('relation')) {
    return 'La migration 0005_rankings.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('record_room_result') || msg.contains('fetch_leaderboard')) {
    return 'La migration 0005_rankings.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('matchmake') || msg.contains('p_run_shape')) {
    return 'La migration 0006_run_matchmaking.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('friday_') ||
      msg.contains('claim_friday_ticket') ||
      msg.contains('enter_friday_arena') ||
      msg.contains('crown_friday_champion')) {
    return 'La migration 0008_friday_arena.sql n’a pas encore été appliquée.';
  }
  if (msg.contains('Failed host lookup') ||
      msg.contains('SocketException') ||
      msg.contains('ClientException')) {
    return 'Pas de connexion réseau.';
  }
  return msg.replaceFirst('PostgrestException(message: ', '').split(',').first;
}
