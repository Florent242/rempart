import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/bot_names.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/bot.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/board_preview.dart';
import '../widgets/common.dart';
import 'game_screen.dart';
import 'online_screen.dart';
import 'setup_screen.dart';

/// Hub Battle Royale : arène (locale/en ligne via salon), tournoi local et
/// tournoi en ligne à élimination.
class RoyaleScreen extends StatelessWidget {
  const RoyaleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppSession.instance;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Battle Royale',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const Pill(text: '2 VARIANTES', color: AppColors.orange),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionCard(
                        highlight: true,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const BoardPreview(
                              mode: GameMode.arena,
                              playerCount: 4,
                              height: 168,
                              showPawnNumbers: false,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppColors.orange.withValues(
                                      alpha: 0.18,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.local_fire_department_rounded,
                                    color: AppColors.orange,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ARÈNE — Zone qui se referme',
                                        style: TextStyle(
                                          fontFamily: AppText.serif,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text,
                                          height: 1.15,
                                        ),
                                      ),
                                      SizedBox(height: 5),
                                      Text(
                                        '2 à 6 joueurs sur grande arène. '
                                        'Ramasse 2 Couronnes dorées (ou reste '
                                        'le dernier survivant) : la zone sûre '
                                        'se referme toutes les 30 s avec zoom '
                                        'automatique.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textMuted,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      BigMenuButton(
                        icon: Icons.sports_esports_rounded,
                        title: 'Arène en local',
                        subtitle:
                            'Bots ou passé-plat · 2 à 6 joueurs · arène 13×13 ou hexagonale',
                        color: AppColors.orange,
                        onTap: () => Navigator.of(context).push(
                          appPageRoute(
                            (_) => const LocalModeSetupScreen(
                              mode: GameMode.arena,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      BigMenuButton(
                        icon: Icons.wifi_rounded,
                        title: 'Arène en ligne',
                        subtitle:
                            'Salon privé ou matchmaking · la zone se referme en temps réel',
                        color: AppColors.blue,
                        badge: session.online ? 'LIVE' : 'HORS-LIGNE',
                        onTap: session.online
                            ? () => Navigator.of(context).push(
                                appPageRoute(
                                  (_) => const OnlineModeScreen(
                                    mode: GameMode.arena,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'TOURNOI À ÉLIMINATION',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SectionCard(
                        padding: const EdgeInsets.all(14),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.account_tree_rounded,
                              color: AppColors.gold,
                              size: 22,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Bracket à élimination directe (2, 4 ou 8 '
                                'joueurs). Chaque confrontation est une partie '
                                'de Rempart ; le vainqueur passe au tour suivant '
                                'jusqu’à la finale.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textMuted,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      BigMenuButton(
                        icon: Icons.emoji_events_rounded,
                        title: 'Tournoi local contre bots',
                        subtitle:
                            '4 joueurs · demi-finale, finale, champion local',
                        color: AppColors.gold,
                        onTap: () => Navigator.of(context).push(
                          appPageRoute((_) => const LocalTournamentScreen()),
                        ),
                      ),
                      const SizedBox(height: 10),
                      BigMenuButton(
                        icon: Icons.public_rounded,
                        title: 'Tournoi en ligne',
                        subtitle:
                            'Rejoins un tournoi public · bracket géré par Supabase',
                        color: AppColors.purple,
                        badge: session.online ? 'LIVE' : 'HORS-LIGNE',
                        onTap: session.online
                            ? () => Navigator.of(context).push(
                                appPageRoute(
                                  (_) => const OnlineTournamentScreen(),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tournoi local (4 joueurs : Vous + 3 bots)
// ---------------------------------------------------------------------------

class LocalTournamentScreen extends StatefulWidget {
  const LocalTournamentScreen({super.key});

  @override
  State<LocalTournamentScreen> createState() => _LocalTournamentScreenState();
}

class _LocalTournamentScreenState extends State<LocalTournamentScreen> {
  static final List<String> _names = ['Vous', ...botPlayerNames.take(3)];

  int? _semi0Winner;
  int? _semi1Winner;
  int? _finalWinner;
  bool _simulatingSemi1 = false;

  bool get _finalReady => _semi0Winner != null && _semi1Winner != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _simulateOtherSemi());
  }

  PlayerInput _bot(int index) =>
      PlayerInput(name: _names[index], isBot: true, botLevel: 1);

  GameConfig _config() => GameConfig.create(GameMode.bullseye, 2);

  /// Simule le match 100 % bots (demi-finale 2).
  void _simulateOtherSemi() {
    if (_semi1Winner != null || _simulatingSemi1) return;
    _simulatingSemi1 = true;
    final game = BlocadeGame.newGame(_config(), [_bot(2), _bot(3)]);
    var guard = 0;
    while (!game.isFinished && guard < 800) {
      final move = BotEngine.chooseMove(game);
      if (move == null) break;
      try {
        game.applyMove(move);
      } on IllegalMoveException {
        break;
      }
      guard++;
    }
    if (!mounted) return;
    setState(() {
      _semi1Winner = game.winners.isNotEmpty && game.winners.first == 1 ? 3 : 2;
      _simulatingSemi1 = false;
    });
  }

  Future<void> _playMatch({
    required int a,
    required int b,
    required void Function(int winner) onDone,
  }) async {
    final game = BlocadeGame.newGame(_config(), [_bot(a), _bot(b)]);
    final controller = LocalGameController(game);
    int? finishedWinner;
    await Navigator.of(context).push(
      appPageRoute(
        (_) => GameScreen(
          controller: controller,
          onFinished: (g) {
            final w = g.winners.isNotEmpty ? g.winners.first : 0;
            finishedWinner = w == 0 ? a : b;
          },
        ),
      ),
    );
    if (!mounted) return;
    if (finishedWinner != null) {
      setState(() => onDone(finishedWinner!));
    }
  }

  Future<void> _playSemi0() async {
    await _playMatch(a: 0, b: 1, onDone: (w) => _semi0Winner = w);
  }

  Future<void> _playFinal() async {
    final a = _semi0Winner!;
    final b = _semi1Winner!;
    if (a == 0 || b == 0) {
      await _playMatch(a: a, b: b, onDone: (w) => _finalWinner = w);
    } else {
      // Finale 100 % bots.
      final game = BlocadeGame.newGame(_config(), [_bot(a), _bot(b)]);
      var guard = 0;
      while (!game.isFinished && guard < 800) {
        final move = BotEngine.chooseMove(game);
        if (move == null) break;
        try {
          game.applyMove(move);
        } on IllegalMoveException {
          break;
        }
        guard++;
      }
      setState(() {
        final w = game.winners.isNotEmpty ? game.winners.first : 0;
        _finalWinner = w == 0 ? a : b;
      });
    }
  }

  void _reset() {
    setState(() {
      _semi0Winner = null;
      _semi1Winner = null;
      _finalWinner = null;
    });
    _simulateOtherSemi();
  }

  @override
  Widget build(BuildContext context) {
    final champion = _finalWinner;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Tournoi local',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    Pill(
                      text: champion != null ? 'TERMINÉ' : '4 JOUEURS',
                      color: champion != null
                          ? AppColors.gold
                          : AppColors.purple,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (champion != null) ...[
                        SectionCard(
                          highlight: true,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.emoji_events_rounded,
                                color: AppColors.gold,
                                size: 46,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'CHAMPION DU TOURNOI',
                                style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: 1.4,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _names[champion],
                                style: const TextStyle(
                                  fontFamily: AppText.serif,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _reset,
                                icon: const Icon(Icons.replay_rounded),
                                label: const Text('Nouveau tournoi'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      const _RoundTitle('DEMI-FINALES'),
                      const SizedBox(height: 8),
                      _BracketMatch(
                        label: 'Demi-finale 1',
                        playerA: _names[0],
                        playerB: _names[1],
                        winner: _semi0Winner == null
                            ? null
                            : _names[_semi0Winner!],
                        actionLabel: 'Jouer',
                        onPlay: _semi0Winner == null ? _playSemi0 : null,
                      ),
                      const SizedBox(height: 10),
                      _BracketMatch(
                        label: 'Demi-finale 2',
                        playerA: _names[2],
                        playerB: _names[3],
                        winner: _semi1Winner == null
                            ? null
                            : _names[_semi1Winner!],
                        actionLabel: 'Simulée',
                        onPlay: null,
                      ),
                      const SizedBox(height: 18),
                      const _RoundTitle('FINALE'),
                      const SizedBox(height: 8),
                      _BracketMatch(
                        label: 'Finale',
                        playerA: _semi0Winner == null
                            ? 'Vainqueur DF1'
                            : _names[_semi0Winner!],
                        playerB: _semi1Winner == null
                            ? 'Vainqueur DF2'
                            : _names[_semi1Winner!],
                        winner: _finalWinner == null
                            ? null
                            : _names[_finalWinner!],
                        actionLabel: 'Jouer la finale',
                        onPlay: _finalReady && _finalWinner == null
                            ? _playFinal
                            : null,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Les matchs 100 % bots sont simulés automatiquement. '
                        'Tes parties se jouent en Bullseye 9×9 (2 joueurs).',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundTitle extends StatelessWidget {
  final String text;
  const _RoundTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _BracketMatch extends StatelessWidget {
  final String label;
  final String playerA;
  final String playerB;
  final String? winner;
  final String actionLabel;
  final VoidCallback? onPlay;

  const _BracketMatch({
    required this.label,
    required this.playerA,
    required this.playerB,
    required this.winner,
    required this.actionLabel,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(14),
      highlight: onPlay != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textMuted,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              if (winner != null)
                Pill(
                  text: 'VAINQUEUR : ${winner!.toUpperCase()}',
                  color: AppColors.mint,
                  icon: Icons.check_circle_rounded,
                ),
            ],
          ),
          const SizedBox(height: 10),
          _row(playerA, 0),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'VS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _row(playerB, 1),
          if (onPlay != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onPlay,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(actionLabel),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String name, int side) {
    final isWinner = winner == name;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isWinner
            ? AppColors.mint.withValues(alpha: 0.14)
            : AppColors.surfaceLight.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isWinner ? Icons.emoji_events_rounded : Icons.person_rounded,
            size: 16,
            color: isWinner ? AppColors.mint : AppColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tournoi en ligne
// ---------------------------------------------------------------------------

class OnlineTournamentScreen extends StatefulWidget {
  const OnlineTournamentScreen({super.key});

  @override
  State<OnlineTournamentScreen> createState() => _OnlineTournamentScreenState();
}

class _OnlineTournamentScreenState extends State<OnlineTournamentScreen> {
  int _size = 4;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _tournament;
  List<TournamentEntry> _entries = [];
  List<TournamentMatch> _matches = [];
  Timer? _poll;

  RoomService get _service => RoomService(AppSession.instance.client!);
  String get _myId => AppSession.instance.userId ?? '';

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final t = await _service.getDailyTournament(maxPlayers: _size);
      final id = t['id'] as String;
      await _service.joinTournament(
        tournamentId: id,
        name: AppSession.instance.displayName,
      );
      if (!mounted) return;
      setState(() => _tournament = t);
      await _refresh();
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeOnlineError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final t = _tournament;
    if (t == null) return;
    final id = t['id'] as String;
    try {
      final row = await _service.client
          .from('tournaments')
          .select()
          .eq('id', id)
          .maybeSingle();
      final entries = await _service.fetchTournamentEntries(id);
      final matches = await _service.fetchTournamentMatches(id);
      if (!mounted) return;
      setState(() {
        if (row != null) _tournament = Map<String, dynamic>.from(row);
        _entries = entries;
        _matches = matches;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = describeOnlineError(e));
    }
  }

  Future<void> _playMatch(TournamentMatch match) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final room = await _service.openTournamentMatch(match.id);
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context).push(
        appPageRoute(
          (_) => OnlineLobbyScreen(service: _service, initialRoom: room),
        ),
      );
      if (!mounted) return;
      await _refresh();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeOnlineError(e);
        });
      }
    }
  }

  String _nameOf(String? userId) {
    if (userId == null) return 'En attente';
    for (final e in _entries) {
      if (e.userId == userId) return e.displayName;
    }
    return 'Joueur';
  }

  TournamentMatch? get _myMatch {
    final active =
        _matches
            .where(
              (m) =>
                  m.status != 'finished' &&
                  (m.player1Id == _myId || m.player2Id == _myId) &&
                  m.player2Id != null,
            )
            .toList()
          ..sort((a, b) {
            final r = a.round.compareTo(b.round);
            return r != 0 ? r : a.slot.compareTo(b.slot);
          });
    return active.isEmpty ? null : active.first;
  }

  String? get _championId {
    if (_matches.isEmpty) return null;
    final last = _matches.reduce((a, b) {
      final r = a.round.compareTo(b.round);
      return r != 0 ? (r > 0 ? a : b) : (a.slot >= b.slot ? a : b);
    });
    return last.winnerId;
  }

  @override
  Widget build(BuildContext context) {
    final t = _tournament;
    final status = t?['status'] as String? ?? 'lobby';
    final maxPlayers = (t?['max_players'] as num?)?.toInt() ?? _size;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Tournoi en ligne',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    Pill(
                      text: t == null
                          ? 'ROYALE'
                          : (status == 'lobby'
                                ? 'INSCRIPTIONS'
                                : status == 'running'
                                ? 'EN COURS'
                                : 'TERMINÉ'),
                      color: status == 'finished'
                          ? AppColors.gold
                          : status == 'running'
                          ? AppColors.mint
                          : AppColors.purple,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (t == null) ...[
                        SectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Choisis la taille du bracket',
                                style: TextStyle(
                                  fontFamily: AppText.serif,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Dès que le tournoi est complet, le bracket '
                                'est généré automatiquement. Chaque match est '
                                'une partie de Rempart à 2 joueurs.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textMuted,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final n in const [2, 4, 8])
                                    ChoiceChip(
                                      label: Text('$n joueurs'),
                                      selected: _size == n,
                                      onSelected: (_) =>
                                          setState(() => _size = n),
                                      selectedColor: AppColors.purple
                                          .withValues(alpha: 0.25),
                                      labelStyle: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: _size == n
                                            ? AppColors.purple
                                            : AppColors.text,
                                      ),
                                      side: BorderSide(
                                        color: _size == n
                                            ? AppColors.purple
                                            : AppColors.border,
                                      ),
                                      backgroundColor: AppColors.surface,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              FilledButton.icon(
                                onPressed: _busy ? null : _join,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.emoji_events_rounded),
                                label: const Text('Rejoindre le tournoi'),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        SectionCard(
                          padding: const EdgeInsets.all(14),
                          highlight: status != 'finished',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.emoji_events_rounded,
                                color: AppColors.gold,
                                size: 26,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t['name'] as String? ?? 'Royale du jour',
                                      style: const TextStyle(
                                        fontFamily: AppText.serif,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                        height: 1.15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      status == 'lobby'
                                          ? 'En attente de joueurs : ${_entries.length}/$maxPlayers'
                                          : status == 'running'
                                          ? 'Bracket en cours · ${_entries.length} joueurs'
                                          : 'Tournoi terminé',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Rafraîchir',
                                onPressed: _refresh,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (status == 'lobby') ...[
                          const _RoundTitle('INSCRITS'),
                          const SizedBox(height: 8),
                          for (final e in _entries) ...[
                            SectionCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              highlight: e.userId == _myId,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: AppColors.purple
                                        .withValues(alpha: 0.2),
                                    child: Text(
                                      '${e.seed}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.purple,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      '${e.displayName}${e.userId == _myId ? ' (toi)' : ''}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          for (
                            var i = _entries.length;
                            i < maxPlayers;
                            i++
                          ) ...[
                            _EmptySeatTileTournament(),
                            const SizedBox(height: 8),
                          ],
                          const SizedBox(height: 8),
                          const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Le bracket démarre automatiquement quand le tournoi est complet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ] else ...[
                          if (status == 'finished' && _championId != null) ...[
                            SectionCard(
                              highlight: true,
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.emoji_events_rounded,
                                    color: AppColors.gold,
                                    size: 42,
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'CHAMPION DU TOURNOI',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      letterSpacing: 1.4,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _nameOf(_championId),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (_myMatch != null) ...[
                            SectionCard(
                              highlight: true,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'TON PROCHAIN MATCH',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      letterSpacing: 1.2,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${_nameOf(_myMatch!.player1Id)} vs ${_nameOf(_myMatch!.player2Id)}',
                                    style: const TextStyle(
                                      fontFamily: AppText.serif,
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.text,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Tour ${_myMatch!.round} · match ${_myMatch!.slot + 1}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _playMatch(_myMatch!),
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: const Text(
                                      'Ouvrir la salle du match',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ] else if (status == 'running') ...[
                            const SectionCard(
                              padding: EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.hourglass_top_rounded,
                                    color: AppColors.textMuted,
                                    size: 20,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Tu n’as pas de match à jouer pour le moment. '
                                      'Attends la fin des autres confrontations.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          const _RoundTitle('BRACKET'),
                          const SizedBox(height: 8),
                          for (final round in _rounds().entries) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 6),
                              child: Text(
                                'TOUR ${round.key}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.purple,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                            for (final m in round.value) ...[
                              _OnlineMatchTile(
                                match: m,
                                nameOf: _nameOf,
                                myId: _myId,
                                onPlay: m == _myMatch && !_busy
                                    ? () => _playMatch(m)
                                    : null,
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                          if (status == 'finished') ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () {
                                _poll?.cancel();
                                setState(() {
                                  _tournament = null;
                                  _entries = [];
                                  _matches = [];
                                });
                              },
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Rejoindre un nouveau tournoi'),
                            ),
                          ],
                        ],
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        SectionCard(
                          color: AppColors.red.withValues(alpha: 0.12),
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
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              TextButton(
                                onPressed: t == null ? _join : _refresh,
                                child: const Text('Réessayer'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<int, List<TournamentMatch>> _rounds() {
    final map = <int, List<TournamentMatch>>{};
    for (final m in _matches) {
      map.putIfAbsent(m.round, () => []).add(m);
    }
    for (final list in map.values) {
      list.sort((a, b) => a.slot.compareTo(b.slot));
    }
    final keys = map.keys.toList()..sort();
    return {for (final k in keys) k: map[k]!};
  }
}

class _EmptySeatTileTournament extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        color: AppColors.surface.withValues(alpha: 0.35),
      ),
      child: Row(
        children: [
          Icon(
            Icons.person_add_alt_1_rounded,
            size: 18,
            color: AppColors.textMuted.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 12),
          Text(
            'Place libre…',
            style: TextStyle(
              color: AppColors.textMuted.withValues(alpha: 0.8),
              fontSize: 13,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnlineMatchTile extends StatelessWidget {
  final TournamentMatch match;
  final String Function(String?) nameOf;
  final String myId;
  final VoidCallback? onPlay;

  const _OnlineMatchTile({
    required this.match,
    required this.nameOf,
    required this.myId,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final finished = match.status == 'finished';
    final p1 = nameOf(match.player1Id);
    final p2 = nameOf(match.player2Id);
    final involvesMe = match.player1Id == myId || match.player2Id == myId;
    return SectionCard(
      padding: const EdgeInsets.all(12),
      highlight: involvesMe && !finished,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$p1  vs  $p2',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: finished ? AppColors.textMuted : AppColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (finished)
                Pill(
                  text: nameOf(match.winnerId).toUpperCase(),
                  color: AppColors.mint,
                  icon: Icons.check_circle_rounded,
                )
              else
                Pill(
                  text: match.status == 'ready' ? 'SALLE PRÊTE' : 'À JOUER',
                  color: match.status == 'ready'
                      ? AppColors.gold
                      : AppColors.textMuted,
                ),
            ],
          ),
          if (onPlay != null) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: onPlay,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Jouer ce match'),
            ),
          ],
        ],
      ),
    );
  }
}
