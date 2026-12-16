import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Extrait les identifiants utilisateurs d'un état Realtime Presence.
/// Fonction pure pour être testable sans serveur.
Set<String> onlineUserIdsFromPresence(List<SinglePresenceState> states) {
  final ids = <String>{};
  for (final state in states) {
    var found = false;
    for (final presence in state.presences) {
      final uid = presence.payload['user_id'];
      if (uid is String && uid.isNotEmpty) {
        ids.add(uid);
        found = true;
      }
    }
    if (!found && state.key.isNotEmpty) ids.add(state.key);
  }
  return ids;
}

/// Présence globale de l'application : un seul canal Realtime partagé par
/// tous les écrans pour savoir quels amis sont en ligne.
class OnlinePresence {
  OnlinePresence._();

  static final OnlinePresence instance = OnlinePresence._();

  final ValueNotifier<Set<String>> onlineUsers = ValueNotifier(const {});

  RealtimeChannel? _channel;
  String? _clientUserId;
  bool _starting = false;

  bool isOnline(String userId) => onlineUsers.value.contains(userId);

  Future<void> start(SupabaseClient client, String userId) async {
    if (_clientUserId == userId && _channel != null) return;
    if (_starting) return;
    _starting = true;
    try {
      await stop();
      _clientUserId = userId;
      final channel = client.channel(
        'presence:blocade-online',
        opts: const RealtimeChannelConfig(self: true),
      );
      channel.onPresenceSync((_) => _update(channel));
      channel.onPresenceJoin((_) => _update(channel));
      channel.onPresenceLeave((_) => _update(channel));
      _channel = channel;
      channel.subscribe((status, _) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          unawaited(_track(channel, userId));
        }
      });
    } catch (_) {
      // La présence est optionnelle : en cas d'échec on reste hors-ligne.
    } finally {
      _starting = false;
    }
  }

  Future<void> _track(RealtimeChannel channel, String userId) async {
    try {
      await channel.track({
        'user_id': userId,
        'online_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  void _update(RealtimeChannel channel) {
    try {
      onlineUsers.value = onlineUserIdsFromPresence(channel.presenceState());
    } catch (_) {}
  }

  Future<void> stop() async {
    final ch = _channel;
    final client = _clientUserId == null ? null : _clientOrNull();
    _channel = null;
    _clientUserId = null;
    onlineUsers.value = const {};
    if (ch != null && client != null) {
      try {
        await ch.unsubscribe();
        await client.removeChannel(ch);
      } catch (_) {}
    }
  }

  SupabaseClient? _clientOrNull() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> restart(SupabaseClient client, String userId) =>
      start(client, userId);
}
