import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/bot_timing.dart';
import '../core/chat.dart';
import '../engine/bot.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import '../services/room_service.dart';

/// Contrat commun aux parties locales et en ligne.
abstract class GameController extends ChangeNotifier {
  BlocadeGame get game;
  bool get isOnline => false;
  bool get isHost => true;
  int? get myPlayerIndex => null;

  /// Vrai si CE terminal peut jouer le tour courant.
  bool get canAct;

  /// Indice du joueur dont la perspective est affichée (son côté de départ
  /// en bas du plateau). `null` = plateau dans son orientation neutre.
  int? get viewPlayerIndex => myPlayerIndex;

  /// Secondes restantes avant la prochaine fermeture de zone (arène).
  int? get shrinkSecondsLeft => null;

  /// Chronos : secondes restantes sur le tour courant (limite 1 min 10 s).
  int? get turnSecondsLeft => null;

  /// Chronos : secondes de réflexion cumulées restantes pour le joueur
  /// courant (limite 3 min par joueur).
  int? get thinkSecondsLeft => null;

  /// Chronos : secondes de réflexion restantes pour un joueur donné.
  int? thinkSecondsFor(int playerIndex) => null;

  /// Victoires cumulées du duel (revanches comprises), par indice joueur.
  Map<int, int> get seriesWins => game.seriesWins;

  /// Vrai si une revanche peut être lancée depuis l'écran de fin.
  bool get canRematch => false;

  /// Lance une revanche (mêmes joueurs, mêmes sièges).
  Future<void> requestRematch() async {}

  /// Message d'état (envoi en cours, connexion…).
  String? get statusNote => null;

  /// Messages de chat échangés dans la salle (éphémères).
  List<ChatMessage> get chatMessages => const [];

  Future<void> start() async {}

  /// Soumet un coup du joueur local. Retourne `null` si le coup est accepté
  /// (ou envoyé), sinon un message lisible expliquant le refus.
  String? submitMove(Move move);

  /// Envoie un message de chat (no-op en local).
  void sendChat(String text) {}

  /// Vrai si quitter la partie en cours doit passer par un abandon explicite.
  bool get requiresExitConfirmation => false;

  /// Vrai si l'écran de jeu propose le bouton « Resigner ».
  bool get supportsResign => true;

  /// Vrai si les parties terminées doivent alimenter le classement local.
  bool get recordsRankings => false;

  /// Vrai si le joueur peut déclarer forfait immédiatement.
  bool get canResign => false;

  /// Vrai si un forfait a été envoyé et attend la fin de partie.
  bool get resignPending => false;

  /// Déclare forfait en cours de partie et donne la victoire aux autres
  /// joueurs encore actifs, sans quitter la salle ni l'écran de jeu.
  Future<void> resign() async {}

  /// Abandonne proprement la partie (forfait/fermeture pour les autres).
  Future<void> abandon() async {}

  /// Appelé quand l'application revient au premier plan.
  Future<void> onAppResumed() async {}

  Future<void> disposeController() async {
    dispose();
  }
}

/// Partie locale : passé-plat + bots gérés automatiquement.
class LocalGameController extends GameController {
  LocalGameController(this._game);

  BlocadeGame _game;
  Timer? _botTimer;
  Timer? _arenaTimer;
  Timer? _clockTimer;
  int? _arenaSeconds;
  bool _disposed = false;
  int? _lastHumanView;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  BlocadeGame get game => _game;

  @override
  int? get shrinkSecondsLeft =>
      _game.isArena && !_game.isFinished ? _arenaSeconds : null;

  @override
  int? get turnSecondsLeft {
    if (_game.isFinished) return null;
    return (_game.remainingTurnMs(_now) / 1000).ceil();
  }

  @override
  int? get thinkSecondsLeft {
    if (_game.isFinished) return null;
    return (_game.remainingThinkMs(_game.current, _now) / 1000).ceil();
  }

  @override
  int? thinkSecondsFor(int playerIndex) {
    if (_game.isFinished ||
        playerIndex < 0 ||
        playerIndex >= _game.players.length) {
      return null;
    }
    return (_game.remainingThinkMs(playerIndex, _now) / 1000).ceil();
  }

  @override
  bool get canRematch => _game.isFinished;

  @override
  bool get recordsRankings => true;

  /// En local, chaque joueur humain voit son propre côté en bas de l'écran
  /// (pass-and-play) ; pendant les tours des bots, la vue reste sur le
  /// dernier humain qui a joué.
  @override
  int? get viewPlayerIndex {
    final humans = [
      for (final p in _game.players)
        if (!p.isBot) p.index,
    ];
    if (humans.isEmpty) return null;
    if (humans.length == 1) return humans.first;
    final cur = _game.current;
    if (!_game.players[cur].isBot) {
      _lastHumanView = cur;
      return cur;
    }
    return _lastHumanView ?? humans.first;
  }

  @override
  bool get canAct => !_game.isFinished && !_game.currentPlayer.isBot;

  @override
  bool get canResign => canAct && !_game.currentPlayer.isBot;

  @override
  Future<void> resign() async {
    if (_disposed || _game.isFinished || !canResign) return;
    final idx = _game.current;
    final leaver = _game.players[idx];
    _game.abandonPlayer(
      idx,
      endGame: true,
      reason: '${leaver.name} déclare forfait',
    );
    if (_disposed) return;
    _botTimer?.cancel();
    _arenaTimer?.cancel();
    _arenaTimer = null;
    _arenaSeconds = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    notifyListeners();
  }

  @override
  Future<void> start() async {
    _game.startClock(_now);
    _startClockTimer();
    _startArenaCountdown();
    _maybeScheduleBot();
  }

  void _startClockTimer() {
    _clockTimer ??= Timer.periodic(const Duration(seconds: 1), _clockTick);
  }

  void _clockTick(Timer timer) {
    if (_disposed || _game.isFinished) {
      timer.cancel();
      _clockTimer = null;
      return;
    }
    final now = _now;
    if (_game.turnStartedAtMs <= 0) _game.startClock(now);
    final timedOut = _game.checkTimeout(now);
    notifyListeners();
    if (timedOut) _maybeScheduleBot();
  }

  void _startArenaCountdown() {
    if (!_game.isArena || _game.isFinished || _game.safeRadius <= 0) {
      _arenaTimer?.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      return;
    }
    _arenaSeconds ??= 30;
    _arenaTimer ??= Timer.periodic(const Duration(seconds: 1), _arenaTick);
  }

  void _arenaTick(Timer timer) {
    if (_disposed || !_game.isArena || _game.isFinished) {
      timer.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      return;
    }
    if (_game.safeRadius <= 0) {
      timer.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      notifyListeners();
      return;
    }
    final left = (_arenaSeconds ?? 30) - 1;
    if (left > 0) {
      _arenaSeconds = left;
      notifyListeners();
      return;
    }
    // Fin du compte à rebours : la zone se referme, personne ne peut être
    // surpris (le décompte et le zoom sont visibles depuis 30 s).
    _game.shrinkZone();
    _arenaSeconds = 30;
    notifyListeners();
    _maybeScheduleBot();
  }

  @override
  String? submitMove(Move move) {
    if (!canAct) return null;
    try {
      _game.applyMove(move, nowMs: _now);
      _startArenaCountdown();
      notifyListeners();
      _maybeScheduleBot();
      return null;
    } on IllegalMoveException catch (e) {
      // Coup refusé : l'UI se resynchronise sur l'état courant et affiche un
      // léger retour visuel au joueur.
      notifyListeners();
      return e.message;
    }
  }

  void _maybeScheduleBot() {
    _botTimer?.cancel();
    if (_disposed || _game.isFinished || !_game.currentPlayer.isBot) return;
    final bot = _game.currentPlayer;
    _botTimer = Timer(BotTiming.nextDelay(level: bot.botLevel), () {
      if (_disposed || _game.isFinished || !_game.currentPlayer.isBot) return;
      final me = _game.current;
      final move = BotEngine.chooseMove(_game);
      if (move == null || BotEngine.shouldResign(_game)) {
        // Plus aucune solution : le bot déclare forfait au lieu de bloquer
        // la partie.
        _game.abandonPlayer(me);
        if (_disposed) return;
        if (!_game.isFinished) _game.startClock(_now);
        notifyListeners();
        _maybeScheduleBot();
        return;
      }
      try {
        _game.applyMove(move, nowMs: _now);
      } on IllegalMoveException {
        // Ne devrait pas arriver : le bot ne propose que des coups légaux.
      }
      if (_disposed) return;
      notifyListeners();
      _maybeScheduleBot();
    });
  }

  @override
  Future<void> requestRematch() async {
    if (_game.isFinished) {
      _game = _game.rematch();
      _botTimer?.cancel();
      _arenaTimer?.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      _lastHumanView = null;
      _clockTimer?.cancel();
      _clockTimer = null;
      _startClockTimer();
      _game.startClock(_now);
      _startArenaCountdown();
      notifyListeners();
      _maybeScheduleBot();
    }
  }

  @override
  Future<void> disposeController() async {
    _disposed = true;
    _botTimer?.cancel();
    _arenaTimer?.cancel();
    _clockTimer?.cancel();
    dispose();
  }
}

/// Partie en ligne : l'hôte est autoritaire, les autres clients envoient
/// leurs coups par Realtime Broadcast. L'état est persisté dans Supabase.
class OnlineGameController extends GameController {
  OnlineGameController({
    required this.service,
    required RoomData room,
    required String myUserId,
    required BlocadeGame initialGame,
  }) : _room = room,
       _myUserId = myUserId,
       _game = initialGame,
       _host = room.hostId == myUserId;

  final RoomService service;
  final RoomData _room;
  final String _myUserId;
  final bool _host;

  BlocadeGame _game;
  RealtimeChannel? _channel;
  bool _pending = false;
  bool _disposed = false;
  bool _connected = false;
  bool _abandoned = false;
  bool _resigned = false;
  String? _note;
  Timer? _pendingTimer;
  Timer? _syncTimer;
  Timer? _arenaTimer;
  Timer? _botTimer;
  Timer? _clockTimer;
  int? _arenaSeconds;
  final List<ChatMessage> _chat = [];

  int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  List<ChatMessage> get chatMessages => List.unmodifiable(_chat);

  @override
  BlocadeGame get game => _game;

  @override
  bool get isOnline => true;

  @override
  bool get isHost => _host;

  @override
  int? get myPlayerIndex {
    final i = _game.players.indexWhere((p) => p.userId == _myUserId);
    return i < 0 ? null : i;
  }

  @override
  bool get canAct {
    if (_game.isFinished || !_connected) return false;
    if (_host) {
      return _game.currentPlayer.userId == _myUserId;
    }
    return !_pending && _game.currentPlayer.userId == _myUserId;
  }

  @override
  bool get requiresExitConfirmation => !_game.isFinished;

  @override
  bool get canResign =>
      _connected && !_game.isFinished && !_resigned && myPlayerIndex != null;

  @override
  bool get resignPending => _resigned && !_game.isFinished;

  @override
  int? get shrinkSecondsLeft =>
      _host && _game.isArena && !_game.isFinished ? _arenaSeconds : null;

  @override
  int? get turnSecondsLeft {
    if (_game.isFinished) return null;
    return (_game.remainingTurnMs(_now) / 1000).ceil();
  }

  @override
  int? get thinkSecondsLeft {
    if (_game.isFinished) return null;
    return (_game.remainingThinkMs(_game.current, _now) / 1000).ceil();
  }

  @override
  int? thinkSecondsFor(int playerIndex) {
    if (_game.isFinished ||
        playerIndex < 0 ||
        playerIndex >= _game.players.length) {
      return null;
    }
    return (_game.remainingThinkMs(playerIndex, _now) / 1000).ceil();
  }

  @override
  bool get canRematch => _game.isFinished;

  @override
  String? get statusNote {
    if (_note != null) return _note;
    if (!_connected) return 'Connexion à la salle…';
    if (_pending) return 'Envoi du coup…';
    if (!_host && _game.currentPlayer.userId != _myUserId) {
      return 'En attente de ${_game.currentPlayer.name}…';
    }
    if (!_host) return 'À toi de jouer';
    return null;
  }

  @override
  Future<void> start() async {
    _connect();
  }

  Future<void> _connect() async {
    try {
      final ch = service.client.channel('room:${_room.id}');
      ch.onBroadcast(event: 'state', callback: _onState);
      ch.onBroadcast(event: 'chat', callback: _onChat);
      if (_host) {
        ch.onBroadcast(event: 'move', callback: _onMoveRequest);
        ch.onBroadcast(event: 'state_request', callback: _onStateRequest);
        ch.onBroadcast(event: 'forfeit', callback: _onForfeitRequest);
        ch.onBroadcast(event: 'rematch_request', callback: _onRematchRequest);
      }
      _channel = ch;
      ch.subscribe();
      // Laisse le temps au canal Realtime de rejoindre le topic.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (_disposed) return;
      _connected = true;
      if (_host) {
        _game.startClock(_now);
        _startClockTimer();
        await _broadcastAndPersist();
        _startArenaCountdown();
        _maybeScheduleBot();
      } else {
        _startClockTimer();
        await _requestState();
        _syncTimer = Timer.periodic(const Duration(seconds: 6), (_) {
          if (!_disposed && _connected) _requestState();
        });
      }
      notifyListeners();
    } catch (e) {
      _note = 'Connexion Realtime impossible : ${describeOnlineError(e)}';
      notifyListeners();
    }
  }

  Future<void> _requestState() async {
    try {
      await _channel?.sendBroadcastMessage(
        event: 'state_request',
        payload: {'userId': _myUserId},
      );
    } catch (_) {}
  }

  Future<void> _broadcastState() async {
    try {
      await _channel?.sendBroadcastMessage(
        event: 'state',
        payload: {'state': _game.toJson()},
      );
    } catch (_) {}
  }

  Future<void> _broadcastAndPersist() async {
    await _broadcastState();
    await _persist();
  }

  void _onState(Map<String, dynamic> payload) {
    if (_disposed) return;
    final raw = payload['state'];
    if (raw is! Map) return;
    try {
      final parsed = BlocadeGame.fromJson(Map<String, dynamic>.from(raw));
      // On ignore les états plus anciens (anti-désynchronisation).
      if (parsed.version < _game.version) return;
      // Une revanche (numéro de match supérieur) est toujours acceptée,
      // même si sa version repart de zéro.
      if (parsed.matchNumber < _game.matchNumber) return;
      final newMatch = parsed.matchNumber != _game.matchNumber;
      _game = parsed;
      if (newMatch) _resigned = false;
      _pending = false;
      _note = null;
      _pendingTimer?.cancel();
      if (!_host) _startClockTimer();
      _startArenaCountdown();
      _maybeScheduleBot();
      notifyListeners();
    } catch (_) {}
  }

  void _startClockTimer() {
    _clockTimer ??= Timer.periodic(const Duration(seconds: 1), _clockTick);
  }

  void _clockTick(Timer timer) {
    if (_disposed || _game.isFinished) {
      timer.cancel();
      _clockTimer = null;
      return;
    }
    if (!_host) {
      // Invité : l'horloge locale ne fait que rafraîchir l'affichage, le
      // décompte faisant foi étant celui de l'hôte.
      notifyListeners();
      return;
    }
    final now = _now;
    if (_game.turnStartedAtMs <= 0) _game.startClock(now);
    final timedOut = _game.checkTimeout(now);
    notifyListeners();
    if (timedOut) {
      unawaited(_broadcastAndPersist());
      _maybeScheduleBot();
      if (_game.isFinished) {
        timer.cancel();
        _clockTimer = null;
      }
    }
  }

  void _onStateRequest(Map<String, dynamic> payload) {
    if (_disposed || !_host) return;
    unawaited(_broadcastState());
  }

  void _onChat(Map<String, dynamic> payload) {
    if (_disposed) return;
    final msg = ChatMessage.fromPayload(payload);
    if (msg.text.isEmpty || msg.userId == _myUserId) return;
    _chat.add(msg);
    if (_chat.length > 100) _chat.removeAt(0);
    notifyListeners();
  }

  @override
  void sendChat(String text) {
    final cleaned = text.trim();
    if (cleaned.isEmpty || !_connected) return;
    final myIndex = myPlayerIndex;
    final myName = (myIndex != null && myIndex < _game.players.length)
        ? _game.players[myIndex].name
        : 'Joueur';
    final msg = ChatMessage(
      userId: _myUserId,
      name: myName,
      text: cleaned.length > 240 ? cleaned.substring(0, 240) : cleaned,
      sentAt: DateTime.now(),
    );
    _chat.add(msg);
    if (_chat.length > 100) _chat.removeAt(0);
    notifyListeners();
    final ch = _channel;
    if (ch != null) {
      unawaited(
        ch.sendBroadcastMessage(event: 'chat', payload: msg.toPayload()),
      );
    }
  }

  void _onForfeitRequest(Map<String, dynamic> payload) {
    if (_disposed || !_host || _game.isFinished) return;
    final sender = payload['userId'] as String?;
    if (sender == null) return;
    final idx = _game.players.indexWhere((p) => p.userId == sender);
    if (idx < 0) return;
    final resign = payload['resign'] == true;
    final leaver = _game.players[idx];
    _game.abandonPlayer(
      idx,
      endGame: resign,
      reason: resign ? '${leaver.name} déclare forfait' : null,
    );
    if (!_game.isFinished) _game.startClock(_now);
    _startClockTimer();
    notifyListeners();
    unawaited(_broadcastAndPersist());
    _maybeScheduleBot();
  }

  @override
  Future<void> resign() async {
    if (_disposed || !canResign) return;
    final idx = myPlayerIndex;
    if (idx == null) return;
    final leaver = _game.players[idx];
    if (_host) {
      _resigned = true;
      _game.abandonPlayer(
        idx,
        endGame: true,
        reason: '${leaver.name} déclare forfait',
      );
      _note = null;
      _botTimer?.cancel();
      _arenaTimer?.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      _clockTimer?.cancel();
      _clockTimer = null;
      notifyListeners();
      await _broadcastAndPersist();
      return;
    }
    // Invité : le forfait est transmis à l'hôte, qui clôt la partie.
    final ch = _channel;
    if (ch == null) {
      throw StateError('Connexion Realtime indisponible');
    }
    _resigned = true;
    notifyListeners();
    try {
      await ch.sendBroadcastMessage(
        event: 'forfeit',
        payload: {'userId': _myUserId, 'resign': true},
      );
    } catch (_) {
      _resigned = false;
      notifyListeners();
      rethrow;
    }
  }

  @override
  Future<void> abandon() async {
    if (_disposed || _game.isFinished || _abandoned) return;
    _abandoned = true;
    final idx = myPlayerIndex;
    if (_host) {
      if (idx != null) {
        _game.abandonPlayer(idx, endGame: true);
      }
      _note = null;
      notifyListeners();
      await _broadcastAndPersist();
      return;
    }
    // Invité : on signale le forfait à l'hôte qui met à jour l'état.
    try {
      await _channel?.sendBroadcastMessage(
        event: 'forfeit',
        payload: {'userId': _myUserId},
      );
    } catch (_) {}
    // Filet de sécurité : si l'hôte n'est pas joignable, la salle est
    // clôturée côté serveur pour ne pas laisser les autres bloqués.
    await Future<void>.delayed(const Duration(milliseconds: 650));
    try {
      await service.abandonRoom(_room.id);
    } catch (_) {}
  }

  @override
  Future<void> onAppResumed() async {
    if (_disposed || !_connected) return;
    if (_host) {
      await _broadcastAndPersist();
    } else {
      await _requestState();
    }
  }

  void _onMoveRequest(Map<String, dynamic> payload) {
    if (_disposed || !_host) return;
    final sender = payload['userId'] as String?;
    final rawMove = payload['move'];
    if (sender == null || rawMove is! Map) {
      unawaited(_broadcastState());
      return;
    }
    if (_game.isFinished) {
      unawaited(_broadcastState());
      return;
    }
    // Seul le joueur dont c'est le tour peut agir.
    if (_game.currentPlayer.userId != sender) {
      unawaited(_broadcastState());
      return;
    }
    try {
      final move = Move.fromJson(Map<String, dynamic>.from(rawMove));
      if (!_game.isLegal(move)) {
        unawaited(_broadcastState());
        return;
      }
      _game.applyMove(move, nowMs: _now);
      _startArenaCountdown();
    } on IllegalMoveException {
      unawaited(_broadcastState());
      return;
    } catch (_) {
      unawaited(_broadcastState());
      return;
    }
    notifyListeners();
    unawaited(_broadcastAndPersist());
    _maybeScheduleBot();
  }

  Future<void> _persist() async {
    try {
      await service.persistState(
        roomId: _room.id,
        state: _game.toJson(),
        status: _game.isFinished ? 'finished' : null,
      );
      if (_game.isFinished &&
          _host &&
          _room.tournamentMatchId != null &&
          _game.winners.isNotEmpty) {
        final winnerUserId = _game.players[_game.winners.first].userId;
        if (winnerUserId != null) {
          await service.reportTournamentWinner(
            _room.tournamentMatchId!,
            winnerUserId,
          );
        }
      }
      if (_game.isFinished && _host) {
        // Classement en ligne : idempotent par salle et numéro de match
        // (les revanches comptent comme de nouveaux matchs). Les parties
        // complétées par des adversaires de secours sont incluses.
        try {
          await service.recordRoomResult(roomId: _room.id);
        } catch (_) {
          // Migration 0005 pas encore appliquée : le jeu continue.
        }
      }
    } catch (e) {
      if (!_disposed) {
        _note = 'Synchronisation retardée : ${describeOnlineError(e)}';
        notifyListeners();
      }
    }
  }

  @override
  String? submitMove(Move move) {
    if (!canAct) return null;
    if (_host) {
      if (!_game.isLegal(move)) return 'Coup illégal.';
      try {
        _game.applyMove(move, nowMs: _now);
        _startArenaCountdown();
      } on IllegalMoveException catch (e) {
        return e.message;
      }
      _note = null;
      notifyListeners();
      unawaited(_broadcastAndPersist());
      _maybeScheduleBot();
      return null;
    } else {
      _pending = true;
      _note = null;
      notifyListeners();
      _pendingTimer?.cancel();
      _pendingTimer = Timer(const Duration(seconds: 5), () {
        if (_disposed || !_pending) return;
        _pending = false;
        notifyListeners();
        _requestState();
      });
      final ch = _channel;
      if (ch == null) {
        _pending = false;
        notifyListeners();
        return null;
      }
      unawaited(
        ch.sendBroadcastMessage(
          event: 'move',
          payload: {'userId': _myUserId, 'move': move.toJson()},
        ),
      );
      return null;
    }
  }

  void _startArenaCountdown() {
    if (!_host) return;
    if (!_game.isArena || _game.isFinished || _game.safeRadius <= 0) {
      _arenaTimer?.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      return;
    }
    _arenaSeconds ??= 30;
    _arenaTimer ??= Timer.periodic(const Duration(seconds: 1), _arenaTick);
  }

  /// Hôte uniquement : joue automatiquement les tours des bots de secours
  /// (ou des bots intégrés à une salle en ligne).
  void _maybeScheduleBot() {
    if (_disposed || !_host) return;
    _botTimer?.cancel();
    if (_game.isFinished || !_game.currentPlayer.isBot) return;
    final bot = _game.currentPlayer;
    _botTimer = Timer(BotTiming.nextDelay(level: bot.botLevel), () {
      if (_disposed ||
          !_host ||
          _game.isFinished ||
          !_game.currentPlayer.isBot) {
        return;
      }
      final me = _game.current;
      final move = BotEngine.chooseMove(_game);
      if (move == null || BotEngine.shouldResign(_game)) {
        _game.abandonPlayer(me);
        if (_disposed) return;
        if (!_game.isFinished) _game.startClock(_now);
        notifyListeners();
        unawaited(_broadcastAndPersist());
        _maybeScheduleBot();
        return;
      }
      try {
        _game.applyMove(move, nowMs: _now);
        _startArenaCountdown();
      } on IllegalMoveException {
        // Le bot ne propose que des coups légaux.
      }
      if (_disposed) return;
      notifyListeners();
      unawaited(_broadcastAndPersist());
      _maybeScheduleBot();
    });
  }

  void _arenaTick(Timer timer) {
    if (_disposed || !_host || !_game.isArena || _game.isFinished) {
      timer.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      return;
    }
    if (_game.safeRadius <= 0) {
      timer.cancel();
      _arenaTimer = null;
      _arenaSeconds = null;
      notifyListeners();
      return;
    }
    final left = (_arenaSeconds ?? 30) - 1;
    if (left > 0) {
      _arenaSeconds = left;
      notifyListeners();
      return;
    }
    _game.shrinkZone();
    _arenaSeconds = 30;
    notifyListeners();
    unawaited(_broadcastAndPersist());
  }

  void _onRematchRequest(Map<String, dynamic> payload) {
    if (_disposed || !_host || !_game.isFinished) return;
    unawaited(_restartMatch());
  }

  Future<void> _restartMatch() async {
    if (!_host || !_game.isFinished) return;
    _resigned = false;
    _game = _game.rematch();
    _game.startClock(_now);
    _arenaTimer?.cancel();
    _arenaTimer = null;
    _botTimer?.cancel();
    _botTimer = null;
    _arenaSeconds = null;
    _startArenaCountdown();
    _startClockTimer();
    _note = null;
    notifyListeners();
    try {
      await service.startRoom(
        roomId: _room.id,
        settings: Map<String, dynamic>.from(_room.settings),
        state: _game.toJson(),
      );
      await _broadcastState();
      _maybeScheduleBot();
    } catch (e) {
      if (!_disposed) {
        _note = 'Revanche non synchronisée : ${describeOnlineError(e)}';
        notifyListeners();
      }
    }
  }

  @override
  Future<void> requestRematch() async {
    if (!_game.isFinished) return;
    if (_host) {
      await _restartMatch();
      return;
    }
    _note = 'Revanche demandée à l’hôte…';
    notifyListeners();
    try {
      await _channel?.sendBroadcastMessage(
        event: 'rematch_request',
        payload: {'userId': _myUserId},
      );
    } catch (_) {}
  }

  @override
  Future<void> disposeController() async {
    if (_disposed) return;
    _disposed = true;
    _pendingTimer?.cancel();
    _syncTimer?.cancel();
    _arenaTimer?.cancel();
    _botTimer?.cancel();
    _clockTimer?.cancel();
    final ch = _channel;
    _channel = null;
    try {
      if (ch != null) {
        await ch.unsubscribe();
        await service.client.removeChannel(ch);
      }
    } catch (_) {}
    dispose();
  }
}
