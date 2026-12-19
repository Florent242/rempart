import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/bot_names.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/geometry.dart';
import '../engine/models.dart';
import '../widgets/board_preview.dart';
import '../widgets/common.dart';
import 'game_screen.dart';

class _SeatConfig {
  bool isBot;
  int botLevel;
  _SeatConfig({this.isBot = true, this.botLevel = 1});
}

/// Hub « Partie locale » : chaque mode ouvre son écran dédié avec ses options.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                        'Partie locale',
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
                      text: 'Passé-plat / Bots',
                      color: AppColors.mint,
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
                        'Chaque mode a son propre écran de réglages : nombre '
                        'de joueurs, sièges et niveau des bots.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final mode in GameMode.values) ...[
                        _LocalModeCard(mode: mode),
                        const SizedBox(height: 10),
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
}

class _LocalModeCard extends StatelessWidget {
  final GameMode mode;
  const _LocalModeCard({required this.mode});

  @override
  Widget build(BuildContext context) {
    final color = modeColor(mode);
    return SectionCard(
      onTap: () => Navigator.of(
        context,
      ).push(appPageRoute((_) => LocalModeSetupScreen(mode: mode))),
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

/// Écran dédié à un mode local : ses options spécifiques et le lancement.
class LocalModeSetupScreen extends StatefulWidget {
  final GameMode mode;
  const LocalModeSetupScreen({super.key, required this.mode});

  @override
  State<LocalModeSetupScreen> createState() => _LocalModeSetupScreenState();
}

class _LocalModeSetupScreenState extends State<LocalModeSetupScreen> {
  late int _count;
  late List<_SeatConfig> _seats;
  String _runShape = RunMaps.maps.first.id;

  GameMode get _mode => widget.mode;

  @override
  void initState() {
    super.initState();
    _count = _mode == GameMode.arena ? 4 : 2;
    _resetSeats();
  }

  void _resetSeats() {
    _seats = List.generate(_count, (i) {
      if (i == 0) return _SeatConfig(isBot: false);
      return _SeatConfig(isBot: true, botLevel: 1);
    });
  }

  void _setCount(int count) {
    setState(() {
      _count = count;
      _resetSeats();
    });
  }

  List<int> get _allowedCounts {
    if (_mode == GameMode.classic) return const [2, 3, 4, 5];
    return const [2, 3, 4, 5, 6];
  }

  BoardGeometry? get _preview {
    try {
      return BoardFactory.build(
        _mode,
        _count,
        runShape: _mode == GameMode.run ? _runShape : null,
      );
    } catch (_) {
      return null;
    }
  }

  List<PlayerInput> _buildInputs() {
    return List.generate(_count, (i) {
      final seat = _seats[i];
      if (seat.isBot) {
        return PlayerInput(
          name: botPlayerNames[i % botPlayerNames.length],
          isBot: true,
          botLevel: seat.botLevel,
        );
      }
      return PlayerInput(name: i == 0 ? 'Vous' : 'Joueur ${i + 1}');
    });
  }

  void _start(GameConfig config, List<PlayerInput> inputs) {
    final controller = LocalGameController(BlocadeGame.newGame(config, inputs));
    pushAppPage(
      context,
      GameScreen(
        controller: controller,
        replayFactory: () => LocalGameController(
          BlocadeGame.newGame(
            GameConfig(
              mode: config.mode,
              playerCount: config.playerCount,
              seed: DateTime.now().millisecondsSinceEpoch % 1000000,
              runShape: config.runShape,
            ),
            inputs,
          ),
        ),
      ),
    );
  }

  String _figureSummary(BoardGeometry preview) {
    final cells = '${preview.cells.length} cases';
    switch (_mode) {
      case GameMode.arena:
        return '$cells · zone refermée toutes les 30 s';
      case GameMode.beacon:
        return '$cells · balises + bascule unique';
      case GameMode.classic:
        return '$cells · ${_count == 2 ? 'bords opposés' : 'départ commun en bas'}';
      case GameMode.bullseye:
        return '$cells · course au centre';
      case GameMode.run:
        return '$cells · départ en bas, arrivée en haut';
    }
  }

  String _modeBrief(GameMode mode) {
    switch (mode) {
      case GameMode.classic:
        return '2 joueurs : chacun court vers le bord opposé. '
            '3 à 5 joueurs : tous partent du bas et visent la ligne du haut.';
      case GameMode.bullseye:
        return 'Le premier pion à atteindre la case dorée du centre gagne. '
            'La figure et la taille du plateau s’adaptent au nombre de joueurs.';
      case GameMode.beacon:
        return 'Active ta balise, puis cours vers le centre : la destination '
            'bascule une seule fois, au point le plus loin et équidistant.';
      case GameMode.arena:
        return 'Battle Royale : ramasse 2 Couronnes dorées (ou reste le dernier '
            'survivant). La zone sûre se referme toutes les 30 secondes.';
      case GameMode.run:
        return 'Parcours biscornu : tous les pions partent de la ligne du bas '
            'et courent vers la ligne d’arrivée en haut. Choisis ta carte.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final color = modeColor(_mode);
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
                    Pill(text: 'LOCAL', color: color),
                  ],
                ),
              ),
              Expanded(
                child: MaxWidthScroll(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(modeIcon(_mode), color: color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _modeBrief(_mode),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textMuted,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _Label('Nombre de joueurs'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final n in _allowedCounts)
                            ChoiceChip(
                              label: Text('$n'),
                              selected: _count == n,
                              onSelected: (_) => _setCount(n),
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
                        const SizedBox(height: 18),
                        const _Label('Carte du parcours'),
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
                      const SizedBox(height: 12),
                      if (preview != null)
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
                                height: 188,
                                showPawnNumbers: false,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Icon(
                                      preview.kind == BoardKind.hex
                                          ? Icons.hexagon_outlined
                                          : Icons.crop_square_rounded,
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
                                          preview.figureLabel,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          _figureSummary(preview),
                                          style: const TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 12,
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
                      const SizedBox(height: 18),
                      const _Label('Joueurs'),
                      const SizedBox(height: 5),
                      const Text(
                        'Niveau des bots — Facile : se trompe parfois · '
                        'Moyen : solide · Difficile : calcule loin.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < _count; i++) ...[
                        _SeatTile(
                          index: i,
                          seat: _seats[i],
                          canBeHuman: true,
                          onChanged: () => setState(() {}),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bg.withValues(alpha: 0.94),
                  border: const Border(
                    top: BorderSide(color: AppColors.border),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 728),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        key: const ValueKey('setup-start'),
                        onPressed: () {
                          final inputs = _buildInputs();
                          final config = GameConfig.create(
                            _mode,
                            _count,
                            runShape: _mode == GameMode.run ? _runShape : null,
                          );
                          _start(config, inputs);
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Lancer la partie'),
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
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _SeatTile extends StatelessWidget {
  final int index;
  final _SeatConfig seat;
  final bool canBeHuman;
  final VoidCallback onChanged;

  const _SeatTile({
    required this.index,
    required this.seat,
    required this.canBeHuman,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final fixedHuman = index == 0 || !canBeHuman;
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          PlayerDot(index: index, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              fixedHuman
                  ? (index == 0 ? 'Vous' : 'Joueur ${index + 1}')
                  : (seat.isBot
                        ? botPlayerNames[index % botPlayerNames.length]
                        : 'Joueur ${index + 1}'),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
          if (fixedHuman)
            Container(
              key: ValueKey('seat-human-$index'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.mint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.mint.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_rounded, size: 13, color: AppColors.mint),
                  SizedBox(width: 4),
                  Text(
                    'Humain',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.mint,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (seat.isBot)
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: seat.botLevel,
                  dropdownColor: AppColors.surface,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Facile')),
                    DropdownMenuItem(value: 1, child: Text('Moyen')),
                    DropdownMenuItem(value: 2, child: Text('Difficile')),
                  ],
                  onChanged: (v) {
                    seat.botLevel = v ?? 1;
                    onChanged();
                  },
                ),
              ),
            const SizedBox(width: 6),
            Text(
              seat.isBot ? 'Bot' : 'Humain',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
            Switch(
              value: seat.isBot,
              activeThumbColor: AppColors.mint,
              onChanged: (v) {
                seat.isBot = v;
                onChanged();
              },
            ),
          ],
        ],
      ),
    );
  }
}
