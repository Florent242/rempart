import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../engine/models.dart';
import '../services/local_rankings.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/common.dart';

/// Résultat affiché par le classement : serveur (fusions des parties
/// locales en attente) ou classement local quand on joue hors-ligne.
class _BoardResult {
  final List<LeaderboardEntry> entries;
  final bool localOnly;
  final String? note;

  const _BoardResult({
    required this.entries,
    required this.localOnly,
    this.note,
  });
}

/// Classement par mode (points gagnés sur les parties terminées, bots inclus,
/// parties en ligne et parties locales contre des bots).
class LeaderboardScreen extends StatefulWidget {
  final RoomService? service;

  const LeaderboardScreen({super.key, this.service});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late GameMode _mode;
  Future<_BoardResult>? _future;
  RoomService? _service;

  @override
  void initState() {
    super.initState();
    _mode = GameMode.values.first;
    final client = AppSession.instance.client;
    _service = widget.service ?? (client == null ? null : RoomService(client));
    _load();
  }

  void _load() {
    setState(() {
      _future = _fetch(_mode);
    });
  }

  Future<_BoardResult> _fetch(GameMode mode) async {
    final local = await LocalRankingsStore.instance.entriesFor(mode);
    final service = _service;
    if (service == null) {
      return _BoardResult(entries: local, localOnly: true);
    }
    try {
      await LocalRankingsStore.instance.flushPending();
      final online = await service.fetchLeaderboard(mode, limit: 100);
      final merged = await LocalRankingsStore.instance.mergePending(
        online,
        mode,
      );
      return _BoardResult(entries: merged, localOnly: false);
    } catch (e) {
      if (local.isNotEmpty) {
        return _BoardResult(
          entries: local,
          localOnly: true,
          note:
              'Serveur indisponible : classement local affiché '
              '(${describeOnlineError(e)}).',
        );
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = modeColor(_mode);
    final myId = _service?.userId;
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
                        'Classements',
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
                      text: _service != null ? 'EN LIGNE' : 'LOCAL',
                      color: _service != null ? AppColors.gold : AppColors.mint,
                      icon: Icons.leaderboard_rounded,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Points par mode sur les parties terminées, en ligne '
                        'comme en local avec les bots. Une victoire rapporte '
                        'de +27 à +109 points selon le mode et le nombre de '
                        'joueurs, et une défaite 20 % de ce total. Les bots '
                        'rencontrés figurent au classement et cumulent leurs '
                        'points ; les parties locales sont synchronisées dès '
                        'que tu es connecté.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mode in GameMode.values)
                            ChoiceChip(
                              label: Text(modeLabel(mode)),
                              selected: _mode == mode,
                              onSelected: (_) {
                                setState(() => _mode = mode);
                                _load();
                              },
                              selectedColor: modeColor(
                                mode,
                              ).withValues(alpha: 0.22),
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _mode == mode
                                    ? modeColor(mode)
                                    : AppColors.text,
                              ),
                              side: BorderSide(
                                color: _mode == mode
                                    ? modeColor(mode)
                                    : AppColors.border,
                              ),
                              backgroundColor: AppColors.surface,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SectionCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(modeIcon(_mode), color: color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Top ${modeLabel(_mode)}',
                                    style: const TextStyle(
                                      fontFamily: AppText.serif,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    modeDescription(_mode),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      FutureBuilder<_BoardResult>(
                        future: _future,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            );
                          }
                          if (snapshot.hasError) {
                            final err = snapshot.error;
                            final message = describeOnlineError(
                              err ?? 'Erreur',
                            );
                            return SectionCard(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.leaderboard_outlined,
                                    color: AppColors.textMuted,
                                    size: 34,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    message,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: _load,
                                    child: const Text('Réessayer'),
                                  ),
                                ],
                              ),
                            );
                          }
                          final board =
                              snapshot.data ??
                              const _BoardResult(entries: [], localOnly: true);
                          final entries = board.entries;
                          if (entries.isEmpty) {
                            return SectionCard(
                              padding: const EdgeInsets.all(18),
                              child: Text(
                                board.localOnly
                                    ? 'Aucune partie terminée sur cet '
                                          'appareil pour le moment en '
                                          '${modeLabel(_mode)}. Termine une '
                                          'partie (même contre des bots) pour '
                                          'ouvrir le classement !'
                                    : 'Aucune partie terminée pour le '
                                          'moment en ${modeLabel(_mode)}. '
                                          'Termine une partie en ligne ou '
                                          'contre des bots pour ouvrir le '
                                          'classement !',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  height: 1.35,
                                ),
                              ),
                            );
                          }
                          return Column(
                            children: [
                              if (board.note != null) ...[
                                SectionCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(
                                    board.note!,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              for (var i = 0; i < entries.length; i++) ...[
                                _LeaderboardRow(
                                  rank: i + 1,
                                  entry: entries[i],
                                  isMe:
                                      myId != null &&
                                      (entries[i].userId == myId ||
                                          entries[i].userId == 'user:$myId'),
                                  color: color,
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                          );
                        },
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

class _LeaderboardRow extends StatelessWidget {
  final int rank;
  final LeaderboardEntry entry;
  final bool isMe;
  final Color color;

  const _LeaderboardRow({
    required this.rank,
    required this.entry,
    required this.isMe,
    required this.color,
  });

  Color get _medal {
    switch (rank) {
      case 1:
        return AppColors.gold;
      case 2:
        return const Color(0xFF8A9791);
      case 3:
        return const Color(0xFFB0703C);
      default:
        return AppColors.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ratio = entry.games == 0
        ? 0
        : (entry.wins * 100 / entry.games).round();
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      highlight: isMe,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _medal.withValues(alpha: rank <= 3 ? 0.18 : 0.08),
              shape: BoxShape.circle,
              border: Border.all(color: _medal.withValues(alpha: 0.55)),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
                color: rank <= 3 ? _medal : AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.displayName}${isMe ? ' (toi)' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.games} partie${entry.games > 1 ? 's' : ''} · '
                  '$ratio % de victoires · ${entry.wins} '
                  'victoire${entry.wins > 1 ? 's' : ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${entry.points}',
                style: TextStyle(
                  fontFamily: AppText.serif,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: color,
                  height: 1,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'points',
                style: TextStyle(
                  fontSize: 9.5,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
