import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/share_link.dart';
import '../core/theme.dart';
import '../services/presence.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/common.dart';

/// Gestion des amis : code ami personnel, demande par code, acceptation.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _codeController = TextEditingController();
  List<FriendshipEntry> _entries = [];
  RoomData? _hostedLobby;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _info;
  Timer? _poll;

  AppSession get _session => AppSession.instance;
  RoomService? get _service {
    final c = _session.client;
    return c == null ? null : RoomService(c);
  }

  @override
  void initState() {
    super.initState();
    final incoming = AppLinks.takePendingFriendCode();
    if (incoming != null && incoming.isNotEmpty) {
      _codeController.text = incoming;
      _info = 'Code ami $incoming détecté depuis le lien : touche Ajouter.';
    }
    _load(refreshProfile: true);
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !_busy) _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load({bool refreshProfile = false}) async {
    final service = _service;
    final userId = _session.userId;
    if (service == null || userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      if (refreshProfile) await _session.refreshProfile();
      final entries = await service.fetchFriendships(userId);
      RoomData? hosted;
      try {
        final rooms = await service.fetchResumableRooms(userId);
        for (final r in rooms) {
          if (r.status == 'lobby' && r.hostId == userId) {
            hosted = r;
            break;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _hostedLobby = hosted;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = describeOnlineError(e);
      });
    }
  }

  Future<void> _addFriend() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _busy) return;
    final service = _service;
    if (service == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await service.sendFriendRequest(code);
      _codeController.clear();
      if (mounted) {
        setState(
          () => _info =
              'Demande envoyée à $code. Elle sera acceptée dès que possible.',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeOnlineError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(FriendshipEntry entry, bool accept) async {
    final service = _service;
    if (service == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await service.respondFriendRequest(entry.id, accept);
      if (mounted) {
        setState(
          () => _info = accept
              ? '${entry.otherName} fait maintenant partie de tes amis.'
              : 'Demande refusée.',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeOnlineError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(FriendshipEntry entry) async {
    final service = _service;
    if (service == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retirer cet ami ?'),
        content: Text('${entry.otherName} sera retiré de ta liste d’amis.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await service.removeFriend(entry.otherId);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeOnlineError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite(FriendshipEntry entry) async {
    final room = _hostedLobby;
    final service = _service;
    if (room == null || service == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await service.sendRoomInvite(room.id, entry.otherId);
      if (mounted) {
        setState(() {
          _info =
              'Invitation envoyée à ${entry.otherName} '
              '(salon ${room.code}).';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeOnlineError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copyCode() {
    final code = _session.friendCode;
    if (code.isEmpty) return;
    Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Code ami copié !')));
  }

  Future<void> _copyShareLink() async {
    final code = _session.friendCode;
    if (code.isEmpty) return;
    final link = AppLinks.friendShareLink(code);
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Lien d’invitation copié !')));
  }

  Future<void> _copyShareMessage() async {
    final code = _session.friendCode;
    if (code.isEmpty) return;
    final message = AppLinks.friendShareMessage(code);
    await Clipboard.setData(ClipboardData(text: message));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Message avec lien copié !')));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: OnlinePresence.instance.onlineUsers,
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final session = _session;
    final friends = _entries.where((e) => e.status == 'accepted').toList();
    final incoming = _entries
        .where((e) => e.status == 'pending' && e.incoming)
        .toList();
    final outgoing = _entries
        .where((e) => e.status == 'pending' && !e.incoming)
        .toList();

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Amis',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rafraîchir',
                      onPressed: _busy ? null : () => _load(),
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: !session.online
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(28),
                          child: Text(
                            'Les amis nécessitent une connexion Supabase.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _codeCard(session),
                                const SizedBox(height: 14),
                                _addFriendCard(),
                                if (_info != null) ...[
                                  const SizedBox(height: 12),
                                  SectionCard(
                                    color: AppColors.mint.withValues(
                                      alpha: 0.1,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: AppColors.mint,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _info!,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  SectionCard(
                                    color: AppColors.red.withValues(
                                      alpha: 0.12,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.error_outline_rounded,
                                          color: AppColors.red,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _error!,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (incoming.isNotEmpty) ...[
                                  const SizedBox(height: 18),
                                  _SectionTitle(
                                    'DEMANDES REÇUES (${incoming.length})',
                                  ),
                                  const SizedBox(height: 8),
                                  for (final e in incoming) ...[
                                    _requestTile(e, incoming: true),
                                    const SizedBox(height: 8),
                                  ],
                                ],
                                if (outgoing.isNotEmpty) ...[
                                  const SizedBox(height: 18),
                                  _SectionTitle(
                                    'DEMANDES ENVOYÉES (${outgoing.length})',
                                  ),
                                  const SizedBox(height: 8),
                                  for (final e in outgoing) ...[
                                    _requestTile(e, incoming: false),
                                    const SizedBox(height: 8),
                                  ],
                                ],
                                const SizedBox(height: 18),
                                _SectionTitle('AMIS (${friends.length})'),
                                const SizedBox(height: 8),
                                if (_loading)
                                  const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    ),
                                  )
                                else if (friends.isEmpty)
                                  const SectionCard(
                                    padding: EdgeInsets.all(16),
                                    child: Text(
                                      'Aucun ami pour l’instant. Partage ton code '
                                      'ami pour commencer.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  )
                                else
                                  for (final e in friends) ...[
                                    _friendTile(e),
                                    const SizedBox(height: 8),
                                  ],
                                const SizedBox(height: 18),
                                Text(
                                  _hostedLobby != null
                                      ? 'Tu as un salon ouvert (${_hostedLobby!.code}) : '
                                            'touche l’icône d’invitation sur un ami '
                                            'pour l’y inviter directement.'
                                      : 'Les amis peuvent partager un salon privé '
                                            'via son code, ou t’inviter directement '
                                            'depuis un salon.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _codeCard(AppSession session) {
    final code = session.friendCode;
    return SectionCard(
      highlight: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text(
            'TON CODE AMI',
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          if (code.isEmpty)
            const Text(
              'Code indisponible — vérifie que la migration 0002_friends.sql '
              'est appliquée dans Supabase.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.gold),
            )
          else
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _copyCode,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bgDeep,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      code,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 7,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'Partage ce code à 6 caractères pour qu’on t’ajoute en ami.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
          if (code.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.link_rounded,
                    size: 16,
                    color: AppColors.blue,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: SelectableText(
                      AppLinks.friendShareLink(code),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copyShareLink,
                    icon: const Icon(Icons.link_rounded, size: 17),
                    label: const Text('Copier le lien'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _copyShareMessage,
                    icon: const Icon(Icons.share_rounded, size: 17),
                    label: const Text('Partager'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Le lien ouvre Rempart avec ton code déjà repéré pour '
              't’ajouter directement en ami.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _addFriendCard() {
    return SectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'AJOUTER UN AMI PAR SON CODE',
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  maxLength: 6,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addFriend(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'ABC123',
                    counterText: '',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _addFriend,
                child: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Ajouter'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _requestTile(FriendshipEntry e, {required bool incoming}) {
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: (incoming ? AppColors.gold : AppColors.blue)
                .withValues(alpha: 0.2),
            child: Icon(
              incoming
                  ? Icons.person_add_alt_1_rounded
                  : Icons.hourglass_top_rounded,
              size: 16,
              color: incoming ? AppColors.gold : AppColors.blue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.otherName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Text(
                  incoming ? 'Veut t’ajouter en ami' : 'En attente de réponse',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (incoming) ...[
            IconButton(
              tooltip: 'Refuser',
              onPressed: _busy ? null : () => _respond(e, false),
              icon: const Icon(Icons.close_rounded, color: AppColors.red),
            ),
            IconButton.filled(
              tooltip: 'Accepter',
              onPressed: _busy ? null : () => _respond(e, true),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.mint,
                foregroundColor: const Color(0xFFFFFDF8),
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
            ),
          ],
        ],
      ),
    );
  }

  Widget _friendTile(FriendshipEntry e) {
    final online = OnlinePresence.instance.isOnline(e.otherId);
    final canInvite = _hostedLobby != null;
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.mint.withValues(alpha: 0.18),
                child: Text(
                  e.otherName.isNotEmpty ? e.otherName[0].toUpperCase() : 'J',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppColors.mint,
                    fontSize: 14,
                  ),
                ),
              ),
              Positioned(
                right: -1,
                bottom: -1,
                child: Semantics(
                  label: online ? 'En ligne' : 'Hors ligne',
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: online ? AppColors.mint : AppColors.textMuted,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.bg, width: 1.8),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.otherName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  online ? 'En ligne' : 'Hors ligne',
                  style: TextStyle(
                    fontSize: 11,
                    color: online ? AppColors.mint : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (canInvite)
            IconButton(
              tooltip: 'Inviter dans mon salon',
              onPressed: _busy ? null : () => _invite(e),
              icon: const Icon(
                Icons.person_add_alt_1_rounded,
                color: AppColors.blue,
                size: 21,
              ),
            ),
          const Pill(
            text: 'AMI',
            color: AppColors.mint,
            icon: Icons.check_circle_rounded,
          ),
          IconButton(
            tooltip: 'Retirer',
            onPressed: _busy ? null : () => _remove(e),
            icon: const Icon(
              Icons.person_remove_rounded,
              color: AppColors.textMuted,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
    );
  }
}
