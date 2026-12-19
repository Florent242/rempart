import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/game_controller.dart';
import '../core/bot_names.dart';
import '../core/friday_arena.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/board_preview.dart';
import '../widgets/common.dart';
import 'game_screen.dart';

/// Hub de L'Arène du Vendredi : compte à rebours jusqu'au vendredi 20h30
/// (heure de Paris), ticket hebdomadaire, accès spectateur gratuit ou
/// participation, et palmarès des champions.
class FridayArenaScreen extends StatefulWidget {
  final RoomService? service;
  final DateTime Function()? now;

  const FridayArenaScreen({super.key, this.service, this.now});

  @override
  State<FridayArenaScreen> createState() => _FridayArenaScreenState();
}

class _FridayArenaScreenState extends State<FridayArenaScreen> {
  /// Deux tickets gratuits par semaine et par compte.
  static const int weeklyTickets = 2;
  static const String _localTicketsPrefix = 'friday_local_tickets_';
  static const String _legacyLocalTicketPrefix = 'friday_local_ticket_';

  RoomService? _service;
  Timer? _ticker;
  Duration _remaining = Duration.zero;
  bool _live = false;
  late String _weekKey;
  int _tickets = 0;
  bool _busy = false;
  String? _error;
  List<FridayChampion> _champions = const [];

  DateTime get _now => (widget.now?.call() ?? DateTime.now()).toUtc();

  @override
  void initState() {
    super.initState();
    final client = AppSession.instance.client;
    _service = widget.service ?? (client == null ? null : RoomService(client));
    _refreshClock();
    unawaited(_load());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_refreshClock);
    });
  }

  void _refreshClock() {
    final now = _now;
    _remaining = FridayArenaSchedule.nextEventUtc(now).difference(now);
    _live = FridayArenaSchedule.isLive(now);
    _weekKey = FridayArenaSchedule.weekKey(now);
  }

  Future<void> _load() async {
    final service = _service;
    if (service == null) {
      await _loadLocal();
      return;
    }
    try {
      final res = await service.claimFridayTicket();
      final champions = await service.fetchFridayChampions();
      if (!mounted) return;
      setState(() {
        _weekKey = (res['week_key'] ?? _weekKey).toString();
        _tickets = (res['tickets'] as num?)?.toInt() ?? 0;
        _champions = champions;
        _error = null;
      });
    } catch (e) {
      await _loadLocal(fallbackError: describeOnlineError(e));
    }
  }

  Future<void> _loadLocal({String? fallbackError}) async {
    final prefs = await SharedPreferences.getInstance();
    final remaining = await _readLocalTickets(prefs, _weekKey);
    final champions = <FridayChampion>[];
    for (final key in prefs.getKeys()) {
      if (!key.startsWith('friday_local_champion_')) continue;
      final week = key.substring('friday_local_champion_'.length);
      final name = prefs.getString(key);
      if (name == null || name.isEmpty) continue;
      champions.add(FridayChampion(weekKey: week, displayName: name));
    }
    champions.sort((a, b) => b.weekKey.compareTo(a.weekKey));
    if (!mounted) return;
    setState(() {
      _tickets = remaining;
      _champions = champions;
      _error = fallbackError;
    });
  }

  /// Solde local des tickets pour [weekKey].
  ///
  /// Les versions précédentes ne stockaient qu'un booléen « ticket utilisé » :
  /// on le convertit en un solde d'un ticket restant pour ne pas en offrir
  /// deux d'un coup à ceux qui avaient déjà joué cette semaine.
  Future<int> _readLocalTickets(SharedPreferences prefs, String weekKey) async {
    final key = '$_localTicketsPrefix$weekKey';
    final stored = prefs.getInt(key);
    if (stored != null) return stored;
    final legacyKey = '$_legacyLocalTicketPrefix$weekKey';
    final used = prefs.getBool(legacyKey) ?? false;
    final remaining = used ? weeklyTickets - 1 : weeklyTickets;
    await prefs.setInt(key, remaining);
    await prefs.remove(legacyKey);
    return remaining;
  }

  Future<bool> _consumeLocalTicket(SharedPreferences prefs) async {
    final remaining = await _readLocalTickets(prefs, _weekKey);
    if (remaining <= 0) return false;
    await prefs.setInt('$_localTicketsPrefix$_weekKey', remaining - 1);
    if (mounted) setState(() => _tickets = remaining - 1);
    return true;
  }

  Future<bool> _consumeTicket() async {
    final service = _service;
    if (service != null) {
      try {
        final res = await service.enterFridayArena(
          name: AppSession.instance.displayName,
        );
        if (!mounted) return false;
        setState(() {
          _tickets = (res['tickets'] as num?)?.toInt() ?? 0;
          _error = null;
        });
        return res['entered'] == true;
      } catch (e) {
        if (!mounted) return false;
        setState(() => _error = describeOnlineError(e));
        // Bascule locale si la migration n'est pas encore appliquée.
      }
    }
    final prefs = await SharedPreferences.getInstance();
    return _consumeLocalTicket(prefs);
  }

  Future<void> _participate() async {
    if (_busy || _tickets <= 0 || !_live) return;
    setState(() => _busy = true);
    final entered = await _consumeTicket();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!entered) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aucun Ticket du Vendredi disponible : deux nouveaux tickets '
            'arrivent lundi prochain.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      appPageRoute(
        (_) => FridayParticipationScreen(
          service: _service,
          weekKey: _weekKey,
          onChampion: _saveLocalChampion,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _saveLocalChampion(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('friday_local_champion_$_weekKey', name);
  }

  void _watch() {
    if (!_live) return;
    Navigator.of(
      context,
    ).push(appPageRoute((_) => const FridaySpectatorScreen()));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = AppSession.instance;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Retour',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const Expanded(
                          child: Text(
                            'L’Arène du Vendredi',
                            style: TextStyle(
                              fontFamily: AppText.serif,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                              height: 1.1,
                            ),
                          ),
                        ),
                        const Pill(
                          text: 'VENDREDI 20:30',
                          color: AppColors.gold,
                          icon: Icons.local_fire_department_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SectionCard(
                      highlight: true,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.calendar_month_rounded,
                                color: _live ? AppColors.red : AppColors.gold,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _live
                                    ? 'EN DIRECT · VENDREDI 20H30'
                                    : 'PROCHAINE ÉDITION',
                                style: AppText.sectionLabel.copyWith(
                                  color: _live
                                      ? AppColors.red
                                      : AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            FridayArenaSchedule.formatCountdown(_remaining),
                            key: const ValueKey('friday-countdown'),
                            textAlign: TextAlign.center,
                            style: AppText.display(
                              size: 36,
                              weight: FontWeight.w700,
                              color: _live ? AppColors.red : AppColors.gold,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Chaque vendredi à 20h30, heure de Paris. '
                            '3 manches qualificatives puis la Grande Finale.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const BoardPreview(
                            mode: GameMode.arena,
                            playerCount: 6,
                            height: 144,
                            showPawnNumbers: false,
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.ink.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.confirmation_number_rounded,
                                  color: AppColors.gold,
                                  size: 20,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    _tickets > 0
                                        ? '$_tickets ${_tickets > 1 ? 'Tickets du Vendredi disponibles' : 'Ticket du Vendredi disponible'} cette semaine'
                                        : 'Aucun ticket restant — 2 nouveaux tickets lundi',
                                    key: const ValueKey('friday-ticket-count'),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  key: const ValueKey('friday-watch'),
                                  onPressed: _live ? _watch : null,
                                  icon: const Icon(
                                    Icons.visibility_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Assister · gratuit'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  key: const ValueKey('friday-play'),
                                  onPressed: _live && _tickets > 0 && !_busy
                                      ? _participate
                                      : null,
                                  icon: const Icon(
                                    Icons.sports_martial_arts_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _busy ? 'Entrée…' : 'Participer · 1 ticket',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            !_live
                                ? 'L’Arène ouvre uniquement le vendredi de '
                                      '20h30 à 23h30 (heure de Paris). '
                                      'Reviens pendant le direct pour assister '
                                      'ou participer.'
                                : _tickets > 0
                                ? 'Assister est gratuit (spectateur, lecture seule). '
                                      'Participer consomme un Ticket du Vendredi '
                                      '($_tickets restant${_tickets > 1 ? 's' : ''}).'
                                : 'Tes tickets de la semaine ont été utilisés. '
                                      'Tu peux toujours assister gratuitement '
                                      'pendant le direct.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                              height: 1.35,
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.red,
                              ),
                            ),
                          ],
                          if (session.friendCode.isEmpty) ...[
                            const SizedBox(height: 4),
                            const Text(
                              'Mode hors-ligne : le ticket reste local à cet appareil.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'DÉROULÉ DU VENDREDI',
                            style: AppText.sectionLabel,
                          ),
                          SizedBox(height: 8),
                          _ArenaBullet(
                            icon: Icons.looks_one_rounded,
                            text:
                                '3 manches qualificatives en Arène à Couronnes ; '
                                'chaque manche gagnée ouvre la suivante.',
                          ),
                          _ArenaBullet(
                            icon: Icons.emoji_events_rounded,
                            text:
                                'Grande Finale à 6 joueurs : le vainqueur devient '
                                'Champion du Vendredi et entre au palmarès.',
                          ),
                          _ArenaBullet(
                            icon: Icons.visibility_rounded,
                            text:
                                'Assister est gratuit pendant le direct du '
                                'vendredi : tu observes la partie en lecture '
                                'seule, sans ticket.',
                          ),
                          _ArenaBullet(
                            icon: Icons.confirmation_number_rounded,
                            text:
                                'Participer demande un Ticket du Vendredi : '
                                '2 tickets gratuits offerts chaque semaine.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.military_tech_rounded,
                                color: AppColors.gold,
                                size: 18,
                              ),
                              SizedBox(width: 7),
                              Text('PALMARÈS', style: AppText.sectionLabel),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_champions.isEmpty)
                            const Text(
                              'Aucun champion encore couronné. Sois le premier '
                              'vendredi à soulever la couronne !',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                                height: 1.35,
                              ),
                            )
                          else
                            for (final c in _champions.take(8))
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.workspace_premium_rounded,
                                      size: 16,
                                      color: AppColors.gold,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        c.displayName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      c.weekKey,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textMuted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArenaBullet extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ArenaBullet({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.text,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Contrôleur de démonstration pour Assister : aucun humain ne peut jouer,
/// les bots de l'arène s'affrontent automatiquement et la partie est en
/// lecture seule.
class SpectatorGameController extends LocalGameController {
  SpectatorGameController(super.game);

  @override
  bool get canAct => false;

  @override
  bool get supportsResign => false;

  @override
  bool get canResign => false;

  @override
  bool get canRematch => false;

  @override
  bool get recordsRankings => false;

  @override
  Future<void> requestRematch() async {}
}

/// Assister gratuitement : observation en lecture seule d'une Arène du
/// Vendredi (partie de bots qui se déroule automatiquement).
class FridaySpectatorScreen extends StatefulWidget {
  const FridaySpectatorScreen({super.key});

  @override
  State<FridaySpectatorScreen> createState() => _FridaySpectatorScreenState();
}

class _FridaySpectatorScreenState extends State<FridaySpectatorScreen> {
  late final SpectatorGameController _controller;

  @override
  void initState() {
    super.initState();
    final week = FridayArenaSchedule.weekKey(DateTime.now().toUtc());
    final seed = week.hashCode.abs() % 900000 + 1000;
    final names = pickBotNames(count: 6, seed: seed);
    final inputs = <PlayerInput>[];
    for (var i = 0; i < 6; i++) {
      inputs.add(
        PlayerInput(
          name: names[i],
          isBot: true,
          botLevel: const [2, 1, 2, 2, 1, 2][i],
        ),
      );
    }
    final game = BlocadeGame.newGame(
      GameConfig(mode: GameMode.arena, playerCount: 6, seed: seed),
      inputs,
    );
    _controller = SpectatorGameController(game);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Assister · Arène du Vendredi',
                            style: TextStyle(
                              fontFamily: AppText.serif,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                          Text(
                            'Lecture seule · les combattants jouent seuls',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Pill(
                      text: 'SPECTATEUR',
                      color: AppColors.blue,
                      icon: Icons.visibility_rounded,
                    ),
                  ],
                ),
              ),
              Expanded(child: GameScreen(controller: _controller)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Participer avec un Ticket du Vendredi : 3 manches qualificatives puis la
/// Grande Finale. Le joueur humain occupe le siège 0.
class FridayParticipationScreen extends StatefulWidget {
  final RoomService? service;
  final String weekKey;
  final Future<void> Function(String name)? onChampion;

  const FridayParticipationScreen({
    super.key,
    this.service,
    required this.weekKey,
    this.onChampion,
  });

  @override
  State<FridayParticipationScreen> createState() =>
      _FridayParticipationScreenState();
}

class _FridayParticipationScreenState extends State<FridayParticipationScreen> {
  int _stage = 0;
  int _attempt = 0;
  LocalGameController? _controller;
  BlocadeGame? _finishedGame;
  bool? _won;
  bool _crownBusy = false;
  bool _crowned = false;
  String? _crownError;

  static const int _finalStage = 3;

  String get _stageLabel =>
      _stage >= _finalStage ? 'Grande Finale' : 'Manche ${_stage + 1}/3';

  @override
  void initState() {
    super.initState();
    _startStage(0);
  }

  BlocadeGame _buildGame(int stage, int attempt) {
    final session = AppSession.instance;
    final humanName = session.displayName.trim().isEmpty
        ? 'Joueur'
        : session.displayName.trim();
    final playerCount = stage >= _finalStage ? 6 : 4;
    final seed =
        (widget.weekKey.hashCode ^ (stage * 7919) ^ attempt * 31).abs() %
            900000 +
        100;
    final inputs = <PlayerInput>[PlayerInput(name: humanName)];
    final names = pickBotNames(
      count: playerCount - 1,
      exclude: [humanName],
      seed: seed,
    );
    for (var offset = 0; offset < playerCount - 1; offset++) {
      inputs.add(
        PlayerInput(
          name: names[offset],
          isBot: true,
          botLevel: const [2, 1, 2, 3, 2][offset % 5],
        ),
      );
    }
    return BlocadeGame.newGame(
      GameConfig(mode: GameMode.arena, playerCount: playerCount, seed: seed),
      inputs,
    );
  }

  void _startStage(int stage) {
    setState(() {
      _stage = stage;
      _attempt++;
      _finishedGame = null;
      _won = null;
      _crowned = false;
      _crownBusy = false;
      _crownError = null;
      _controller = LocalGameController(_buildGame(stage, _attempt));
    });
  }

  void _onFinished(BlocadeGame game) {
    if (!mounted || _finishedGame != null) return;
    final won = game.winners.contains(0);
    setState(() {
      _finishedGame = game;
      _won = won;
    });
    if (won && _stage >= _finalStage) {
      unawaited(_crown());
    }
  }

  Future<void> _crown() async {
    if (_crownBusy || _crowned) return;
    setState(() {
      _crownBusy = true;
      _crownError = null;
    });
    final name = AppSession.instance.displayName;
    String? error;
    final service = widget.service;
    if (service != null) {
      try {
        await service.crownFridayChampion(name: name, weekKey: widget.weekKey);
      } catch (e) {
        error = describeOnlineError(e);
      }
    }
    try {
      await widget.onChampion?.call(name);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _crownBusy = false;
      _crowned = true;
      _crownError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final finished = _finishedGame;
    if (finished == null) {
      final controller = _controller;
      if (controller == null) return const SizedBox.shrink();
      return Scaffold(
        body: AppBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: AppColors.gold,
                        size: 18,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Arène du Vendredi · $_stageLabel',
                          style: AppText.sectionLabel.copyWith(
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                      const Pill(
                        text: '3 MANCHES + FINALE',
                        color: AppColors.orange,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GameScreen(
                    key: ValueKey('friday-stage-$_stage-$_attempt'),
                    controller: controller,
                    onFinished: _onFinished,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _resultView();
  }

  Widget _resultView() {
    final won = _won ?? false;
    final isFinal = _stage >= _finalStage;
    final sessionName = AppSession.instance.displayName;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SectionCard(
                  highlight: true,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        won
                            ? (isFinal
                                  ? Icons.emoji_events_rounded
                                  : Icons.check_circle_rounded)
                            : Icons.cancel_rounded,
                        size: 54,
                        color: won
                            ? (isFinal ? AppColors.gold : AppColors.mint)
                            : AppColors.red,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        won
                            ? (isFinal
                                  ? 'Champion du Vendredi !'
                                  : '$_stageLabel remportée !')
                            : (isFinal
                                  ? 'Grande Finale perdue'
                                  : 'Éliminé en $_stageLabel'),
                        textAlign: TextAlign.center,
                        style: AppText.display(size: 24),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        won
                            ? (isFinal
                                  ? '$sessionName remporte la Grande Finale et '
                                        'décroche le badge de Champion du '
                                        'Vendredi (édition ${widget.weekKey}).'
                                  : 'Bien joué ! Tu passes à ${_stage + 2 > 3 ? 'la Grande Finale' : 'la manche ${_stage + 2}/3'}.')
                            : (isFinal
                                  ? 'La Grande Finale se joue sans toi cette '
                                        'semaine. Reviens vendredi prochain !'
                                  : 'Cette manche ne te qualifie pas pour la '
                                        'suivante. Tu peux retenter avec un '
                                        'ticket ou revenir vendredi prochain.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                          height: 1.4,
                        ),
                      ),
                      if (won && isFinal) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.military_tech_rounded,
                                size: 16,
                                color: AppColors.gold,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'BADGE CHAMPION DU VENDREDI',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.gold,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_crownBusy) ...[
                          const SizedBox(height: 10),
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ],
                        if (_crownError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Palmarès en ligne indisponible : $_crownError',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.red,
                            ),
                          ),
                        ] else if (_crowned) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Palmarès mis à jour.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          if (won && !isFinal)
                            FilledButton.icon(
                              key: const ValueKey('friday-next-stage'),
                              onPressed: () => _startStage(_stage + 1),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(
                                _stage + 1 >= _finalStage
                                    ? 'Lancer la Grande Finale'
                                    : 'Manche ${_stage + 2}/3',
                              ),
                            ),
                          OutlinedButton.icon(
                            key: const ValueKey('friday-exit'),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.home_rounded, size: 18),
                            label: const Text('Retour'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
