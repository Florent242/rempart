import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  /// Message d'état (envoi en cours, connexion…).
  String? get statusNote => null;

  /// Messages de chat échangés dans la salle (éphémères).
  List<ChatMessage> get chatMessages => const [];

  Future<void> start() async {}

  void submitMove(Move move);

  /// Envoie un message de chat (no-op en local).
  void sendChat(String text) {}

  /// Vrai si quitter la partie en cours doit passer par un abandon explicite.
  bool get requiresExitConfirmation => false;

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

  final BlocadeGame _game;
  Timer? _botTimer;
  bool _disposed = false;

  @override
  BlocadeGame get game => _game;

  @override
  bool get canAct => !_game.isFinished && !_game.currentPlayer.isBot;

  @override
  Future<void> start() async {
    _maybeScheduleBot();
  }

  @override
  void submitMove(Move move) {
    if (!canAct) return;
    try {
      _game.applyMove(move);
      notifyListeners();
      _maybeScheduleBot();
    } on IllegalMoveException {
      // Coup refusé : l'UI se resynchronise simplement sur l'état courant.
      notifyListeners();
    }
  }

  void _maybeScheduleBot() {
    _botTimer?.cancel();
    if (_disposed || _game.isFinished || !_game.currentPlayer.isBot) return;
    _botTimer = Timer(const Duration(milliseconds: 550), () {
      if (_disposed || _game.isFinished || !_game.currentPlayer.isBot) return;
      final move = BotEngine.chooseMove(_game);
      if (move != null) {
        try {
          _game.applyMove(move);
        } on IllegalMoveException {
          // Ne devrait pas arriver : le bot ne propose que des coups légaux.
        }
      }
      if (_disposed) return;
      notifyListeners();
      _maybeScheduleBot();
    });
  }

  @override
  Future<void> disposeController() async {
    _disposed = true;
    _botTimer?.cancel();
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
  String? _note;
  Timer? _pendingTimer;
  Timer? _syncTimer;
  final List<ChatMessage> _chat = [];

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
      }
      _channel = ch;
      ch.subscribe();
      // Laisse le temps au canal Realtime de rejoindre le topic.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (_disposed) return;
      _connected = true;
      if (_host) {
        await _broadcastAndPersist();
      } else {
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
      _game = parsed;
      _pending = false;
      _note = null;
      _pendingTimer?.cancel();
      notifyListeners();
    } catch (_) {}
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
    _game.abandonPlayer(idx);
    notifyListeners();
    unawaited(_broadcastAndPersist());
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
      _game.applyMove(move);
    } on IllegalMoveException {
      unawaited(_broadcastState());
      return;
    } catch (_) {
      unawaited(_broadcastState());
      return;
    }
    notifyListeners();
    unawaited(_broadcastAndPersist());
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
    } catch (e) {
      if (!_disposed) {
        _note = 'Synchronisation retardée : ${describeOnlineError(e)}';
        notifyListeners();
      }
    }
  }

  @override
  void submitMove(Move move) {
    if (!canAct) return;
    if (_host) {
      if (!_game.isLegal(move)) return;
      try {
        _game.applyMove(move);
      } on IllegalMoveException {
        return;
      }
      _note = null;
      notifyListeners();
      unawaited(_broadcastAndPersist());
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
        return;
      }
      unawaited(
        ch.sendBroadcastMessage(
          event: 'move',
          payload: {'userId': _myUserId, 'move': move.toJson()},
        ),
      );
    }
  }

  @override
  Future<void> disposeController() async {
    if (_disposed) return;
    _disposed = true;
    _pendingTimer?.cancel();
    _syncTimer?.cancel();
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
