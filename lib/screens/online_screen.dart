import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../controllers/game_controller.dart';
import '../core/bot_names.dart';
import '../core/chat.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/geometry.dart';
import '../engine/models.dart';
import '../services/presence.dart';
import '../services/room_service.dart';
import '../services/session.dart';
import '../widgets/chat_sheet.dart';
import '../widgets/board_preview.dart';
import '../widgets/common.dart';
import 'game_screen.dart';
import 'leaderboard_screen.dart';

/// Hub « Partie en ligne » : chaque mode ouvre son écran dédié.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key});

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  void _editName() {
    final controller = TextEditingController(
      text: AppSession.instance.displayName,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ton pseudo'),
        content: TextField(
          controller: controller,
          maxLength: 20,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom affiché'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              AppSession.instance.updateDisplayName(controller.text);
              Navigator.pop(ctx);
              if (mounted) setState(() {});
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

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
                        'Partie en ligne',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const Pill(
                      text: 'LIVE',
                      color: AppColors.blue,
                      icon: Icons.wifi_rounded,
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
                      _PseudoCard(name: session.displayName, onEdit: _editName),
                      const SizedBox(height: 12),
                      SectionCard(
                        onTap: () => Navigator.of(
                          context,
                        ).push(appPageRoute((_) => const LeaderboardScreen())),
                        padding: const EdgeInsets.all(14),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.leaderboard_rounded,
                              color: AppColors.gold,
                              size: 24,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Classements en ligne',
                                    style: TextStyle(
                                      fontFamily: AppText.serif,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16.5,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Points par mode : toutes les parties '
                                    'terminées comptent, bots inclus.',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: AppColors.textMuted,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Choisis un mode',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Chaque mode ouvre son écran dédié : nombre de joueurs, '
                        'salon privé, code ou matchmaking.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final mode in GameMode.values) ...[
                        _OnlineModeCard(mode: mode),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        'L’hôte crée la partie et fait autorité sur les coups. '
                        'L’état est synchronisé en temps réel via Supabase '
                        'Realtime et sauvegardé dans la salle.',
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

class _OnlineModeCard extends StatelessWidget {
  final GameMode mode;
  const _OnlineModeCard({required this.mode});

  @override
  Widget build(BuildContext context) {
    final color = modeColor(mode);
    return SectionCard(
      onTap: () => Navigator.of(
        context,
      ).push(appPageRoute((_) => OnlineModeScreen(mode: mode))),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          BoardPreview(
            mode: mode,
            width: 92,
            height: 92,
            showPawnNumbers: false,
            badgeIcon: modeIcon(mode),
            accent: color,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  modeLabel(mode),
                  style: const TextStyle(
                    fontFamily: AppText.serif,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  modeDescription(mode),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.arrow_forward_rounded,
            color: color.withValues(alpha: 0.85),
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _PseudoCard extends StatelessWidget {
  final String name;
  final VoidCallback onEdit;
  const _PseudoCard({required this.name, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const Icon(Icons.person_rounded, color: AppColors.blue, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tu joues sous le pseudo « $name »',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(onPressed: onEdit, child: const Text('Changer')),
        ],
      ),
    );
  }
}

/// Écran dédié à un mode en ligne : ses options de salon et de matchmaking.
class OnlineModeScreen extends StatefulWidget {
  final GameMode mode;
  const OnlineModeScreen({super.key, required this.mode});

  @override
  State<OnlineModeScreen> createState() => _OnlineModeScreenState();
}

class _OnlineModeScreenState extends State<OnlineModeScreen> {
  late int _count;
  late String _runShape;
  bool _busy = false;

  GameMode get _mode => widget.mode;

  @override
  void initState() {
    super.initState();
    _count = _mode == GameMode.arena ? 4 : 2;
    _runShape = RunMaps.maps.first.id;
  }

  RoomService get _service => RoomService(AppSession.instance.client!);

  List<int> get _allowedCounts =>
      _mode == GameMode.classic ? const [2, 3, 4, 5] : const [2, 3, 4, 5, 6];

  Future<void> _openRoom(RoomData room) async {
    if (!mounted) return;
    if (room.status == 'playing' && room.state != null) {
      try {
        final game = BlocadeGame.fromJson(
          Map<String, dynamic>.from(room.state!),
        );
        final controller = OnlineGameController(
          service: _service,
          room: room,
          myUserId: AppSession.instance.userId ?? '',
          initialGame: game,
        );
        await Navigator.of(
          context,
        ).push(appPageRoute((_) => GameScreen(controller: controller)));
        return;
      } catch (_) {
        // Si l'état est illisible, le salon prendra le relais.
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      appPageRoute(
        (_) => OnlineLobbyScreen(service: _service, initialRoom: room),
      ),
    );
  }

  Future<void> _createRoom() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final room = await _service.createRoom(
        mode: _mode,
        maxPlayers: _count,
        name: AppSession.instance.displayName,
        runShape: _mode == GameMode.run ? _runShape : null,
      );
      await _openRoom(room);
    } catch (e) {
      _showError('Création impossible : ${describeOnlineError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinWithCode() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rejoindre une salle'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 6,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: 6,
          ),
          decoration: const InputDecoration(
            labelText: 'Code à 6 caractères',
            counterText: '',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Rejoindre'),
          ),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final room = await _service.joinRoom(
        code: code.trim(),
        name: AppSession.instance.displayName,
      );
      await _openRoom(room);
    } catch (e) {
      _showError(describeOnlineError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quickMatch() async {
    if (_busy) return;
    setState(() => _busy = true);
    final room = await Navigator.of(context).push<RoomData>(
      appPageRoute(
        (_) => MatchmakingScreen(
          service: _service,
          mode: _mode,
          maxPlayers: _count,
          runShape: _mode == GameMode.run ? _runShape : null,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (room == null) return;
    await _openRoom(room);
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _modeBrief(GameMode mode) {
    switch (mode) {
      case GameMode.classic:
        return '2 joueurs : bords opposés. 3 à 5 joueurs : départ commun en '
            'bas, ligne du haut à atteindre.';
      case GameMode.bullseye:
        return 'Course au centre, 2 à 6 joueurs. La figure et la taille du '
            'plateau s’adaptent au nombre de joueurs.';
      case GameMode.beacon:
        return 'Active ta balise puis cours vers le centre : la destination '
            'bascule une seule fois, au point le plus loin et équidistant.';
      case GameMode.arena:
        return 'Battle Royale : ramasse 2 Couronnes dorées (ou reste le '
            'dernier survivant). La zone sûre se referme toutes les 30 s '
            'avec zoom automatique.';
      case GameMode.run:
        return 'Parcours biscornu : tous les pions partent de la ligne du bas '
            'et courent vers la ligne d’arrivée en haut. Choisis ta carte.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = modeColor(_mode);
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
                    Expanded(
                      child: Text(
                        modeLabel(_mode),
                        style: const TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    Pill(
                      text: 'EN LIGNE',
                      color: color,
                      icon: Icons.wifi_rounded,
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
                      SectionCard(
                        padding: const EdgeInsets.all(12),
                        highlight: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            BoardPreview(
                              mode: _mode,
                              playerCount: _count,
                              runShape: _mode == GameMode.run
                                  ? _runShape
                                  : null,
                              height: 180,
                              showPawnNumbers: false,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    modeIcon(_mode),
                                    color: color,
                                    size: 21,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Pseudo : ${session.displayName}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _modeBrief(_mode),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textMuted,
                                          height: 1.3,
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
                      const SizedBox(height: 16),
                      const Text(
                        'NOMBRE DE JOUEURS',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final n in _allowedCounts)
                            ChoiceChip(
                              label: Text('$n'),
                              selected: _count == n,
                              onSelected: (_) => setState(() => _count = n),
                              selectedColor: color.withValues(alpha: 0.22),
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _count == n ? color : AppColors.text,
                              ),
                              side: BorderSide(
                                color: _count == n ? color : AppColors.border,
                              ),
                              backgroundColor: AppColors.surface,
                            ),
                        ],
                      ),
                      if (_mode == GameMode.run) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'CARTE DU PARCOURS',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final map in RunMaps.maps)
                              ChoiceChip(
                                label: Text(map.label),
                                selected: _runShape == map.id,
                                onSelected: (_) =>
                                    setState(() => _runShape = map.id),
                                selectedColor: color.withValues(alpha: 0.22),
                                labelStyle: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _runShape == map.id
                                      ? color
                                      : AppColors.text,
                                ),
                                side: BorderSide(
                                  color: _runShape == map.id
                                      ? color
                                      : AppColors.border,
                                ),
                                backgroundColor: AppColors.surface,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                      FilledButton.icon(
                        onPressed: _busy ? null : _createRoom,
                        icon: const Icon(Icons.add_home_work_rounded),
                        label: const Text('Créer une salle privée'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _joinWithCode,
                        icon: const Icon(Icons.key_rounded),
                        label: const Text('Rejoindre avec un code'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _quickMatch,
                        icon: const Icon(Icons.flash_on_rounded),
                        label: const Text('Matchmaking rapide'),
                      ),
                      if (_busy) ...[
                        const SizedBox(height: 14),
                        const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Text(
                        'L’hôte crée la partie et fait autorité sur les coups. '
                        'L’état est synchronisé en temps réel via Supabase '
                        'Realtime et sauvegardé dans la salle.',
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

// ---------------------------------------------------------------------------
// Matchmaking
// ---------------------------------------------------------------------------

/// Construit les sièges d'une partie de matchmaking complétée dès qu'aucun
/// autre joueur n'est trouvé : l'hôte humain puis des adversaires aux pseudos
/// élégants avec des niveaux variés (majoritairement exigeants).
List<PlayerInput> buildFallbackArenaInputs({
  required String hostName,
  String? hostUserId,
  required int playerCount,
}) {
  final inputs = <PlayerInput>[PlayerInput(name: hostName, userId: hostUserId)];
  final botCount = playerCount - 1;
  const levels = [2, 1, 2, 2, 1];
  final names = pickBotNames(
    count: botCount,
    exclude: [hostName],
    seed: DateTime.now().microsecondsSinceEpoch,
  );
  for (var i = 0; i < botCount; i++) {
    final name = i < names.length
        ? names[i]
        : botPlayerNames[(i + 3) % botPlayerNames.length];
    inputs.add(
      PlayerInput(name: name, isBot: true, botLevel: levels[i % levels.length]),
    );
  }
  return inputs;
}

class MatchmakingScreen extends StatefulWidget {
  final RoomService service;
  final GameMode mode;
  final int maxPlayers;
  final String? runShape;

  const MatchmakingScreen({
    super.key,
    required this.service,
    required this.mode,
    required this.maxPlayers,
    this.runShape,
  });

  @override
  State<MatchmakingScreen> createState() => _MatchmakingScreenState();
}

class _MatchmakingScreenState extends State<MatchmakingScreen> {
  /// Si aucun participant réel n'est trouvé, la partie est complétée
  /// silencieusement après ce délai pour ne jamais laisser le joueur bloqué.
  static const int _fallbackAfterSeconds = 10;

  bool _searching = false;
  bool _fallbacking = false;
  String? _error;
  int _elapsed = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _tick?.cancel();
    setState(() {
      _searching = true;
      _fallbacking = false;
      _error = null;
      _elapsed = 0;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed++);
      if (_searching && !_fallbacking && _elapsed >= _fallbackAfterSeconds) {
        unawaited(_startFallback());
      }
    });
    var matched = false;
    while (mounted && _searching) {
      try {
        final room = await widget.service.quickMatch(
          mode: widget.mode,
          maxPlayers: widget.maxPlayers,
          name: AppSession.instance.displayName,
          runShape: widget.mode == GameMode.run ? widget.runShape : null,
        );
        if (!mounted || !_searching) break;
        if (room != null) {
          matched = true;
          _tick?.cancel();
          Navigator.of(context).pop(room);
          break;
        }
      } catch (e) {
        if (!mounted) break;
        setState(() {
          _error = describeOnlineError(e);
          _searching = false;
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    _tick?.cancel();
    if (!matched && mounted && !_searching) {
      // File annulée ou erreur.
    }
  }

  /// Complète la partie avec des adversaires aux pseudos d'utilisateurs,
  /// sans aucun signalement visible côté interface.
  Future<void> _startFallback() async {
    if (_fallbacking || !_searching || !mounted) return;
    _fallbacking = true;
    _searching = false;
    _tick?.cancel();
    setState(() {});
    try {
      await widget.service.cancelQueue();
    } catch (_) {}
    try {
      final room = await widget.service.createRoom(
        mode: widget.mode,
        maxPlayers: widget.maxPlayers,
        name: AppSession.instance.displayName,
        runShape: widget.mode == GameMode.run ? widget.runShape : null,
      );
      final inputs = buildFallbackArenaInputs(
        hostName: AppSession.instance.displayName,
        hostUserId: widget.service.userId,
        playerCount: widget.maxPlayers,
      );
      final config = GameConfig(
        mode: widget.mode,
        playerCount: inputs.length,
        seed: DateTime.now().millisecondsSinceEpoch % 1000000,
        runShape: widget.mode == GameMode.run
            ? (widget.runShape ?? 'bouteille')
            : 'bouteille',
      );
      final game = BlocadeGame.newGame(config, inputs);
      final settings = Map<String, dynamic>.from(room.settings);
      settings['maxPlayers'] = inputs.length;
      await widget.service.startRoom(
        roomId: room.id,
        settings: settings,
        state: game.toJson(),
      );
      final started = await widget.service.fetchRoom(room.id);
      if (!mounted) return;
      Navigator.of(context).pop(started);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeOnlineError(e);
        _searching = false;
        _fallbacking = false;
      });
    }
  }

  Future<void> _cancel() async {
    _tick?.cancel();
    setState(() => _searching = false);
    try {
      await widget.service.cancelQueue();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (_searching && !_fallbacking) {
      unawaited(widget.service.cancelQueue().catchError((_) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = modeColor(widget.mode);
    final elapsed = _elapsed;
    final mm = elapsed ~/ 60;
    final ss = (elapsed % 60).toString().padLeft(2, '0');
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SectionCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(modeIcon(widget.mode), color: color, size: 44),
                    const SizedBox(height: 12),
                    Text(
                      _fallbacking
                          ? 'Préparation de la partie'
                          : 'Recherche d’une partie',
                      style: const TextStyle(
                        fontFamily: AppText.serif,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${modeLabel(widget.mode)} · ${widget.maxPlayers} joueurs',
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 20),
                    if (_error == null)
                      const SizedBox(
                        width: 42,
                        height: 42,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                    else
                      Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.red,
                        size: 42,
                      ),
                    const SizedBox(height: 16),
                    if (_error != null) ...[
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.text),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _start,
                        child: const Text('Réessayer'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Retour'),
                      ),
                    ] else if (_fallbacking) ...[
                      const Text(
                        'Préparation du plateau…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ] else ...[
                      Text(
                        '$mm:$ss',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'En attente d’autres joueurs…',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'La partie se lance automatiquement dès que la salle '
                        'est prête.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        onPressed: _cancel,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Annuler'),
                      ),
                    ],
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

// ---------------------------------------------------------------------------
// Salon d'attente
// ---------------------------------------------------------------------------

class OnlineLobbyScreen extends StatefulWidget {
  final RoomService service;
  final RoomData initialRoom;

  const OnlineLobbyScreen({
    super.key,
    required this.service,
    required this.initialRoom,
  });

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  late RoomData _room;
  List<RoomPlayer> _players = [];
  RealtimeChannel? _channel;
  Timer? _poll;
  bool _starting = false;
  bool _navigated = false;
  bool _leaving = false;
  bool _allowPop = false;
  String? _note;
  final ValueNotifier<List<ChatMessage>> _chatNotifier =
      ValueNotifier<List<ChatMessage>>(const []);
  final List<ChatMessage> _chat = [];
  int _unreadChat = 0;
  bool _chatOpen = false;
  List<FriendshipEntry> _friends = [];
  final Set<String> _invited = {};
  bool _sendingInvite = false;

  String get _myId => widget.service.userId ?? '';
  bool get _isHost => _room.hostId == _myId;

  @override
  void initState() {
    super.initState();
    _room = widget.initialRoom;
    _refresh();
    _subscribe();
    _loadFriends();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_navigated && !_leaving) _refresh();
    });
  }

  Future<void> _loadFriends() async {
    final myId = _myId;
    if (myId.isEmpty) return;
    try {
      final entries = await widget.service.fetchFriendships(myId);
      if (!mounted) return;
      setState(() {
        _friends = entries.where((e) => e.status == 'accepted').toList()
          ..sort((a, b) => a.otherName.compareTo(b.otherName));
      });
    } catch (_) {
      // Les invitations restent optionnelles si la liste d'amis échoue.
    }
  }

  Future<void> _openInviteSheet() async {
    await _loadFriends();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final full = _players.length >= _room.maxPlayers;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.person_add_alt_1_rounded,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Inviter un ami',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Fermer',
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      if (full)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Le salon est complet.',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      if (_friends.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                            'Aucun ami pour l’instant. Ajoute des amis depuis '
                            'l’écran Amis pour les inviter directement ici.',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: AnimatedBuilder(
                            animation: OnlinePresence.instance.onlineUsers,
                            builder: (context, _) {
                              return ListView.separated(
                                shrinkWrap: true,
                                itemCount: _friends.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, i) {
                                  final f = _friends[i];
                                  final online = OnlinePresence.instance
                                      .isOnline(f.otherId);
                                  final invited = _invited.contains(f.otherId);
                                  return SectionCard(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            CircleAvatar(
                                              radius: 16,
                                              backgroundColor: AppColors.mint
                                                  .withValues(alpha: 0.18),
                                              child: Text(
                                                f.otherName.isNotEmpty
                                                    ? f.otherName[0]
                                                          .toUpperCase()
                                                    : 'J',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  color: AppColors.mint,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              right: -1,
                                              bottom: -1,
                                              child: Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: online
                                                      ? AppColors.mint
                                                      : AppColors.textMuted,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: AppColors.surface,
                                                    width: 1.6,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                f.otherName,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Text(
                                                online
                                                    ? 'En ligne'
                                                    : 'Hors ligne',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: online
                                                      ? AppColors.mint
                                                      : AppColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        FilledButton.tonal(
                                          onPressed:
                                              full || invited || _sendingInvite
                                              ? null
                                              : () async {
                                                  setSheetState(() {
                                                    _sendingInvite = true;
                                                  });
                                                  final messenger =
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      );
                                                  String? err;
                                                  try {
                                                    await widget.service
                                                        .sendRoomInvite(
                                                          _room.id,
                                                          f.otherId,
                                                        );
                                                    _invited.add(f.otherId);
                                                  } catch (e) {
                                                    err = describeOnlineError(
                                                      e,
                                                    );
                                                  }
                                                  if (!mounted) return;
                                                  setState(() {
                                                    _sendingInvite = false;
                                                  });
                                                  if (ctx.mounted) {
                                                    setSheetState(() {});
                                                  }
                                                  messenger.showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        err ??
                                                            'Invitation envoyée à ${f.otherName}.',
                                                      ),
                                                    ),
                                                  );
                                                },
                                          child: Text(
                                            invited ? 'Invité' : 'Inviter',
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Text(
                        'Ton ami recevra une invitation à rejoindre ce salon '
                        'directement depuis son accueil.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _refresh() async {
    try {
      final room = await widget.service.fetchRoom(_room.id);
      final players = await widget.service.fetchPlayers(_room.id);
      if (!mounted || _navigated || _leaving) return;
      setState(() {
        _room = room;
        _players = players;
      });
      if (room.status == 'playing' && room.state != null) {
        _enterGame(room, host: false);
      } else if (room.status == 'finished') {
        _note = 'Cette partie est déjà terminée.';
        if (mounted) setState(() {});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _note = describeOnlineError(e));
    }
  }

  void _subscribe() {
    try {
      final ch = widget.service.client.channel('lobby:${_room.id}');
      ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'room_players',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'room_id',
          value: _room.id,
        ),
        callback: (_) => _refresh(),
      );
      ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'rooms',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: _room.id,
        ),
        callback: (_) => _refresh(),
      );
      ch.onBroadcast(event: 'chat', callback: _onLobbyChat);
      ch.subscribe();
      _channel = ch;
    } catch (_) {
      // Le polling prend le relais.
    }
  }

  void _onLobbyChat(Map<String, dynamic> payload) {
    if (!mounted) return;
    final msg = ChatMessage.fromPayload(payload);
    if (msg.text.isEmpty || msg.userId == _myId) return;
    _chat.add(msg);
    if (_chat.length > 100) _chat.removeAt(0);
    _chatNotifier.value = List<ChatMessage>.unmodifiable(_chat);
    if (!_chatOpen) setState(() => _unreadChat++);
  }

  Future<void> _sendLobbyChat(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    final msg = ChatMessage(
      userId: _myId,
      name: AppSession.instance.displayName,
      text: cleaned.length > 240 ? cleaned.substring(0, 240) : cleaned,
      sentAt: DateTime.now(),
    );
    _chat.add(msg);
    if (_chat.length > 100) _chat.removeAt(0);
    _chatNotifier.value = List<ChatMessage>.unmodifiable(_chat);
    if (mounted) setState(() {});
    try {
      await _channel?.sendBroadcastMessage(
        event: 'chat',
        payload: msg.toPayload(),
      );
    } catch (_) {}
  }

  void _openLobbyChat() {
    _chatOpen = true;
    setState(() => _unreadChat = 0);
    showRoomChatSheet(
      context,
      messages: _chatNotifier,
      myUserId: _myId,
      title: 'Chat du salon',
      onSend: _sendLobbyChat,
    ).whenComplete(() {
      _chatOpen = false;
      if (mounted) setState(() => _unreadChat = 0);
    });
  }

  Future<void> _start() async {
    if (_starting || !_isHost || _players.length < 2) return;
    setState(() {
      _starting = true;
      _note = null;
    });
    try {
      final inputs = _players
          .map((p) => PlayerInput(name: p.displayName, userId: p.userId))
          .toList();
      final config = GameConfig(
        mode: _room.mode,
        playerCount: inputs.length,
        seed: _room.seed,
        runShape: _room.runShape,
      );
      final game = BlocadeGame.newGame(config, inputs);
      final state = game.toJson();
      final settings = Map<String, dynamic>.from(_room.settings);
      settings['maxPlayers'] = inputs.length;
      await widget.service.startRoom(
        roomId: _room.id,
        settings: settings,
        state: state,
      );
      if (!mounted) return;
      _enterGameFromState(game, host: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _note = 'Lancement impossible : ${describeOnlineError(e)}';
      });
    }
  }

  void _enterGame(RoomData room, {required bool host}) {
    try {
      final game = BlocadeGame.fromJson(Map<String, dynamic>.from(room.state!));
      _enterGameFromState(game, host: host);
    } catch (_) {
      // État pas encore prêt (ou corrompu) : on retentera au prochain tick.
    }
  }

  void _enterGameFromState(BlocadeGame game, {required bool host}) {
    if (_navigated || !mounted) return;
    _navigated = true;
    _poll?.cancel();
    final controller = OnlineGameController(
      service: widget.service,
      room: _room,
      myUserId: _myId,
      initialGame: game,
    );
    Navigator.of(
      context,
    ).pushReplacement(appPageRoute((_) => GameScreen(controller: controller)));
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _allowPop = true;
    _poll?.cancel();
    if (_room.status == 'lobby' && !_navigated) {
      try {
        await widget.service.leaveRoom(_room.id);
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmLeave() async {
    if (_navigated) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter le salon ?'),
        content: const Text('Tu seras retiré de la salle d’attente.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rester'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (leave == true) await _leave();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _chatNotifier.dispose();
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        ch.unsubscribe();
        widget.service.client.removeChannel(ch);
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = modeColor(_room.mode);
    final max = _room.maxPlayers;
    final canStart = _isHost && _players.length >= 2 && !_starting;
    return PopScope(
      canPop: _navigated || _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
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
                        onPressed: _confirmLeave,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      Expanded(
                        child: Text(
                          _room.isTournament
                              ? 'Match de tournoi'
                              : 'Salon d’attente',
                          style: const TextStyle(
                            fontFamily: AppText.serif,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            height: 1.1,
                          ),
                        ),
                      ),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          IconButton(
                            tooltip: 'Chat du salon',
                            onPressed: _openLobbyChat,
                            icon: const Icon(
                              Icons.forum_rounded,
                              color: AppColors.blue,
                              size: 22,
                            ),
                          ),
                          if (_unreadChat > 0)
                            Positioned(
                              right: 2,
                              top: 2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.red,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$_unreadChat',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      Pill(
                        text: '${_players.length}/$max',
                        color: color,
                        icon: Icons.group_rounded,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SectionCard(
                              padding: const EdgeInsets.all(16),
                              highlight: true,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        modeIcon(_room.mode),
                                        color: color,
                                        size: 34,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              modeLabel(_room.mode),
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              modeDescription(_room.mode),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textMuted,
                                                height: 1.3,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'CODE DE LA SALLE',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      letterSpacing: 1.4,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      Clipboard.setData(
                                        ClipboardData(text: _room.code),
                                      );
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('Code copié !'),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 22,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.bgDeep,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AppColors.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _room.code,
                                            style: const TextStyle(
                                              fontSize: 30,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 8,
                                              color: AppColors.text,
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
                                    'Partage ce code à tes amis pour qu’ils rejoignent la salle.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: _openInviteSheet,
                                    icon: const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Inviter un ami'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'JOUEURS (${_players.length}/$max)',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final p in _players) ...[
                              _LobbyPlayerTile(
                                player: p,
                                isMe: p.userId == _myId,
                                isHost: p.userId == _room.hostId,
                              ),
                              const SizedBox(height: 8),
                            ],
                            for (var i = _players.length; i < max; i++) ...[
                              _EmptySeatTile(seat: i),
                              const SizedBox(height: 8),
                            ],
                            if (_note != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _note!,
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            if (_isHost)
                              FilledButton.icon(
                                onPressed: canStart ? _start : null,
                                icon: _starting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  _players.length < 2
                                      ? 'En attente d’au moins un joueur'
                                      : 'Lancer la partie',
                                ),
                              )
                            else
                              const SectionCard(
                                padding: EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'En attente du lancement par l’hôte…',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _leave,
                              icon: const Icon(Icons.logout_rounded),
                              label: const Text('Quitter le salon'),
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
      ),
    );
  }
}

class _LobbyPlayerTile extends StatelessWidget {
  final RoomPlayer player;
  final bool isMe;
  final bool isHost;

  const _LobbyPlayerTile({
    required this.player,
    required this.isMe,
    required this.isHost,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppColors.playerColor(player.seat);
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      highlight: isMe,
      child: Row(
        children: [
          PlayerDot(index: player.seat, size: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${player.displayName}${isMe ? ' (toi)' : ''}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
          ),
          if (isHost)
            Pill(
              text: 'HÔTE',
              color: color,
              icon: Icons.workspace_premium_rounded,
            ),
        ],
      ),
    );
  }
}

class _EmptySeatTile extends StatelessWidget {
  final int seat;
  const _EmptySeatTile({required this.seat});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.border.withValues(alpha: 0.6),
          style: BorderStyle.solid,
        ),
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
            'En attente d’un joueur…',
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
