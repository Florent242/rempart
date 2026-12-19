import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/common.dart';
import 'account_screen.dart';
import 'auth_screen.dart';
import 'friends_screen.dart';
import 'friday_arena_screen.dart';
import 'game_screen.dart';
import 'leaderboard_screen.dart';
import 'online_screen.dart';
import 'royale_screen.dart';
import 'rules_screen.dart';
import 'setup_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<RoomData> _resumable = [];
  List<RoomInvite> _invites = [];
  bool _loadingResume = false;
  String? _resumeError;
  String? _resumeUserId;
  Timer? _poll;

  AppSession get session => AppSession.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session.addListener(_onSessionChanged);
    _loadResumable();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && session.online && !_loadingResume) _loadResumable();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_onSessionChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadResumable();
  }

  void _onSessionChanged() {
    if (!session.online) {
      if (_resumable.isNotEmpty ||
          _invites.isNotEmpty ||
          _resumeError != null) {
        setState(() {
          _resumable = [];
          _invites = [];
          _resumeError = null;
          _resumeUserId = null;
        });
      }
      return;
    }
    if (session.userId != _resumeUserId) {
      _resumeUserId = session.userId;
      _loadResumable();
    }
  }

  Future<void> _loadResumable() async {
    final client = session.client;
    final userId = session.userId;
    if (!session.online || client == null || userId == null) return;
    if (_loadingResume) return;
    _loadingResume = true;
    try {
      final service = RoomService(client);
      final rooms = await service.fetchResumableRooms(userId);
      var invites = const <RoomInvite>[];
      try {
        invites = await service.fetchPendingInvites(userId);
      } catch (_) {
        // La table room_invites peut ne pas encore exister (migration 0003).
      }
      if (!mounted) return;
      setState(() {
        // Une partie « playing » sans état sauvegardé n'est pas reprenable.
        _resumable = rooms
            .where((r) => r.status == 'lobby' || r.state != null)
            .toList();
        _invites = invites;
        _resumeError = null;
        _resumeUserId = userId;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // Tableau de reprise silencieux si le réseau est indisponible.
        _resumeError = session.online ? describeOnlineError(e) : null;
      });
    } finally {
      _loadingResume = false;
    }
  }

  Future<void> _resume(RoomData room) async {
    final client = session.client;
    final userId = session.userId;
    if (client == null || userId == null) return;
    final service = RoomService(client);
    try {
      if (room.status == 'lobby') {
        await Navigator.of(context).push(
          appPageRoute(
            (_) => OnlineLobbyScreen(service: service, initialRoom: room),
          ),
        );
      } else if (room.status == 'playing' && room.state != null) {
        final game = BlocadeGame.fromJson(
          Map<String, dynamic>.from(room.state!),
        );
        final controller = OnlineGameController(
          service: service,
          room: room,
          myUserId: userId,
          initialGame: game,
        );
        await Navigator.of(
          context,
        ).push(appPageRoute((_) => GameScreen(controller: controller)));
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cette partie n’est plus disponible.'),
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reprise impossible : ${describeOnlineError(e)}'),
        ),
      );
    }
    if (mounted) await _loadResumable();
  }

  Future<void> _respondInvite(RoomInvite invite, {required bool accept}) async {
    final client = session.client;
    final userId = session.userId;
    if (client == null || userId == null) return;
    final service = RoomService(client);
    try {
      final room = await service.respondRoomInvite(invite.id, accept: accept);
      if (!mounted) return;
      setState(() {
        _invites = _invites.where((i) => i.id != invite.id).toList();
      });
      if (room != null) {
        await Navigator.of(context).push(
          appPageRoute(
            (_) => OnlineLobbyScreen(service: service, initialRoom: room),
          ),
        );
        if (mounted) await _loadResumable();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invitation impossible : ${describeOnlineError(e)}'),
        ),
      );
      await _loadResumable();
    }
  }

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(appPageRoute((_) => page));
    if (mounted) await _loadResumable();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: AnimatedBuilder(
            animation: session,
            builder: (context, _) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(context, session),
                        const SizedBox(height: 18),
                        _StatusCard(session: session),
                        if (_invites.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _InvitesSection(
                            invites: _invites,
                            onAccept: (i) => _respondInvite(i, accept: true),
                            onDecline: (i) => _respondInvite(i, accept: false),
                          ),
                        ],
                        if (_resumable.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _ResumeSection(
                            rooms: _resumable,
                            onResume: _resume,
                            onRefresh: _loadResumable,
                          ),
                        ] else if (_resumeError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Reprise indisponible : $_resumeError',
                            style: AppText.body(size: 11.5),
                          ),
                        ],
                        const SizedBox(height: 16),
                        _MenuIndex(
                          entries: [
                            _MenuEntry(
                              index: '01',
                              icon: Icons.sports_esports_rounded,
                              title: 'Jouer en local',
                              subtitle:
                                  'Passé-plat ou contre des bots · 5 modes',
                              color: AppColors.mint,
                              onTap: () => _openPage(const SetupScreen()),
                            ),
                            _MenuEntry(
                              index: '02',
                              icon: Icons.public_rounded,
                              title: 'Partie en ligne',
                              subtitle:
                                  'Salon privé, code ou matchmaking rapide',
                              color: AppColors.blue,
                              trailing: session.online
                                  ? 'En ligne'
                                  : 'Hors-ligne',
                              trailingColor: session.online
                                  ? AppColors.mint
                                  : AppColors.textMuted,
                              onTap: session.online
                                  ? () => _openPage(const OnlineScreen())
                                  : () => _showOfflineDialog(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const Text('AUTRES MODES', style: AppText.sectionLabel),
                        const SizedBox(height: 8),
                        _MenuIndex(
                          entries: [
                            _MenuEntry(
                              index: '03',
                              icon: Icons.people_alt_rounded,
                              title: 'Amis',
                              subtitle: 'Code ami, demandes et invitations',
                              color: AppColors.purple,
                              trailing: session.friendCode.isNotEmpty
                                  ? session.friendCode
                                  : null,
                              trailingColor: AppColors.purple,
                              onTap: () => _openPage(const FriendsScreen()),
                            ),
                            _MenuEntry(
                              index: '04',
                              icon: Icons.emoji_events_rounded,
                              title: 'Battle Royale',
                              subtitle:
                                  'Arène refermante et tournoi à élimination',
                              color: AppColors.orange,
                              onTap: () => _openPage(const RoyaleScreen()),
                            ),
                            _MenuEntry(
                              index: '05',
                              icon: Icons.leaderboard_rounded,
                              title: 'Classements',
                              subtitle: 'Points par mode, bots inclus',
                              color: AppColors.blue,
                              onTap: () => _openPage(const LeaderboardScreen()),
                            ),
                            _MenuEntry(
                              index: '06',
                              icon: Icons.menu_book_rounded,
                              title: 'Règles & figures',
                              subtitle:
                                  'Tous les modes, la Bascule et les murs',
                              color: AppColors.gold,
                              onTap: () => _openPage(const RulesScreen()),
                            ),
                            _MenuEntry(
                              index: '07',
                              icon: Icons.calendar_month_rounded,
                              title: 'Arène du Vendredi',
                              subtitle:
                                  'Vendredi 20h30 · assister ou participer',
                              color: AppColors.orange,
                              trailing: '2 tickets/sem.',
                              trailingColor: AppColors.gold,
                              onTap: () => _openPage(const FridayArenaScreen()),
                            ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        const Center(
                          child: Text(
                            '2 grilles · 5 modes · 2 à 6 joueurs',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Center(
                          child: Text(
                            'Rempart — jeu de course et de murs',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppSession session) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Image.asset(
                'assets/branding/logo.png',
                width: 34,
                height: 34,
                filterQuality: FilterQuality.medium,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Rempart',
              style: AppText.display(
                size: 27,
                weight: FontWeight.w700,
                height: 1,
              ),
            ),
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: _openAccount,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: AppColors.surfaceLight,
                      child: Text(
                        session.displayName.isNotEmpty
                            ? session.displayName[0].toUpperCase()
                            : 'J',
                        style: const TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        session.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppText.sans,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 15,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          'Bloque la voie.',
          style: AppText.display(
            size: 31,
            weight: FontWeight.w700,
            height: 1.05,
          ),
        ),
        Text(
          'Trouve ton chemin.',
          style: AppText.display(
            size: 31,
            weight: FontWeight.w600,
            color: AppColors.mint,
            height: 1.15,
            italic: true,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Jeu de course et de murs pour 2 à 6 joueurs, sur grille carrée ou hexagonale.',
          style: AppText.body(
            size: 13,
            height: 1.45,
          ).copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 18),
        const Divider(),
      ],
    );
  }

  void _openAccount() {
    if (session.online && session.isAnonymous) {
      _openPage(const AuthScreen(asPage: true));
    } else {
      _openPage(const AccountScreen());
    }
  }

  void _showOfflineDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Online non configuré'),
        content: const SingleChildScrollView(
          child: Text(
            'Pour activer le multijoueur, lance l’application avec :\n\n'
            'flutter run \\\n'
            '  --dart-define=SUPABASE_URL=https://ton-projet.supabase.co \\\n'
            '  --dart-define=SUPABASE_ANON_KEY=ta_cle_anon\n\n'
            'Puis exécute les migrations supabase/migrations/*.sql dans le '
            'SQL Editor Supabase et active les connexions anonymes, e-mail, '
            'Google (Apple est désactivée pour le moment) dans Authentication > '
            'Sign In / Providers.\n\n'
            'En attendant, tous les modes locaux (bots, passé-plat, arène, '
            'parcours, tournoi local) fonctionnent.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final AppSession session;
  const _StatusCard({required this.session});

  @override
  Widget build(BuildContext context) {
    if (!session.configured || session.guestLocal) {
      return Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 15,
            color: AppColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              session.configured
                  ? 'Mode hors-ligne · parties locales et bots disponibles.'
                  : 'Hors-ligne : parties locales et bots disponibles. Configure Supabase pour le online.',
              style: AppText.body(size: 12, color: AppColors.textMuted),
            ),
          ),
        ],
      );
    }
    if (session.error != null) {
      return SectionCard(
        color: AppColors.red.withValues(alpha: 0.08),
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
                session.error!,
                style: AppText.body(size: 12.5, color: AppColors.text),
              ),
            ),
            TextButton(
              onPressed: () => session.retry(),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: AppColors.mint,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            session.isAnonymous
                ? 'Connecté en invité · parties en ligne disponibles'
                : 'Connecté · matchs en ligne disponibles',
            style: AppText.body(size: 12, color: AppColors.textMuted),
          ),
        ),
        if (!session.ready)
          const SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
      ],
    );
  }
}

class _MenuEntry {
  final String index;
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;
  final String? trailing;
  final Color? trailingColor;

  const _MenuEntry({
    required this.index,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
    this.trailing,
    this.trailingColor,
  });
}

class _MenuIndex extends StatelessWidget {
  final List<_MenuEntry> entries;
  const _MenuIndex({required this.entries});

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              _MenuRow(entry: entries[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final _MenuEntry entry;
  const _MenuRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final enabled = entry.onTap != null;
    return InkWell(
      onTap: entry.onTap,
      splashColor: AppColors.ink.withValues(alpha: 0.05),
      highlightColor: AppColors.ink.withValues(alpha: 0.03),
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  entry.index,
                  style: TextStyle(
                    fontFamily: AppText.serif,
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: AppColors.borderStrong,
                  ),
                ),
              ),
              Icon(entry.icon, color: entry.color, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: AppText.display(size: 17.5, height: 1.1),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      entry.subtitle,
                      style: AppText.body(size: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              if (entry.trailing != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: (entry.trailingColor ?? AppColors.textMuted)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    entry.trailing!,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: entry.trailingColor ?? AppColors.textMuted,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 17,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvitesSection extends StatelessWidget {
  final List<RoomInvite> invites;
  final void Function(RoomInvite invite) onAccept;
  final void Function(RoomInvite invite) onDecline;

  const _InvitesSection({
    required this.invites,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.mail_rounded, size: 16, color: AppColors.purple),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'INVITATIONS À UN SALON (${invites.length})',
                style: AppText.sectionLabel.copyWith(color: AppColors.purple),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final invite in invites) ...[
          SectionCard(
            highlight: true,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.purple.withValues(alpha: 0.2),
                      child: const Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 17,
                        color: AppColors.purple,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${invite.inviterName} t’invite à rejoindre son salon',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${modeLabel(invite.mode)} · salle ${invite.roomCode}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => onDecline(invite),
                        child: const Text('Refuser'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => onAccept(invite),
                        child: const Text('Rejoindre'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ResumeSection extends StatelessWidget {
  final List<RoomData> rooms;
  final void Function(RoomData room) onResume;
  final VoidCallback onRefresh;

  const _ResumeSection({
    required this.rooms,
    required this.onResume,
    required this.onRefresh,
  });

  String _ago(DateTime? d) {
    if (d == null) return 'récemment';
    final diff = DateTime.now().toUtc().difference(d.toUtc());
    if (diff.inMinutes < 1) return 'à l’instant';
    if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
    return 'il y a ${diff.inDays} j';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.history_rounded, size: 16, color: AppColors.blue),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'REPRENDRE UNE PARTIE',
                style: AppText.sectionLabel.copyWith(color: AppColors.blue),
              ),
            ),
            Semantics(
              button: true,
              label: 'Rafraîchir les parties à reprendre',
              child: InkWell(
                onTap: onRefresh,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 17,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final room in rooms.take(3)) ...[
          _ResumeCard(
            room: room,
            ago: _ago(room.updatedAt),
            onTap: () => onResume(room),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ResumeCard extends StatelessWidget {
  final RoomData room;
  final String ago;
  final VoidCallback onTap;

  const _ResumeCard({
    required this.room,
    required this.ago,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLobby = room.status == 'lobby';
    final color = isLobby ? AppColors.purple : AppColors.blue;
    return SectionCard(
      onTap: onTap,
      highlight: true,
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Icon(
              isLobby ? Icons.meeting_room_rounded : Icons.play_circle_rounded,
              color: color,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLobby
                      ? 'Salon en attente · ${modeLabel(room.mode)}'
                      : 'Partie en cours · ${modeLabel(room.mode)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Salle ${room.code} · ${isLobby ? '${room.maxPlayers} joueurs max' : 'reprends ton tour'} · $ago',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.replay_rounded, color: color, size: 20),
        ],
      ),
    );
  }
}
