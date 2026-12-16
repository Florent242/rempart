import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/geometry.dart';
import '../engine/models.dart';
import '../widgets/common.dart';
import 'game_screen.dart';

class _SeatConfig {
  bool isBot;
  int botLevel;
  _SeatConfig({this.isBot = true, this.botLevel = 1});
}

class SetupScreen extends StatefulWidget {
  final GameMode initialMode;
  const SetupScreen({super.key, this.initialMode = GameMode.classic});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late GameMode _mode;
  int _count = 2;
  List<_SeatConfig> _seats = [];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _count = 2;
    _resetSeats();
  }

  void _resetSeats() {
    _seats = List.generate(_count, (i) {
      if (i == 0) return _SeatConfig(isBot: false);
      return _SeatConfig(isBot: true, botLevel: 1);
    });
  }

  void _setMode(GameMode mode) {
    setState(() {
      _mode = mode;
      if (mode == GameMode.classic) _count = 2;
      if (_count < 2) _count = 2;
      _resetSeats();
    });
  }

  void _setCount(int count) {
    setState(() {
      _count = count;
      _resetSeats();
    });
  }

  List<int> get _allowedCounts {
    if (_mode == GameMode.classic) return const [2];
    return const [2, 3, 4, 5, 6];
  }

  BoardGeometry? get _preview {
    try {
      return BoardFactory.build(_mode, _count);
    } catch (_) {
      return null;
    }
  }

  List<PlayerInput> _buildInputs() {
    return List.generate(_count, (i) {
      final seat = _seats[i];
      if (seat.isBot) {
        return PlayerInput(
          name: 'Bot ${i + 1}',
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
            ),
            inputs,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Label('Mode de jeu'),
                      const SizedBox(height: 8),
                      for (final mode in GameMode.values) ...[
                        _ModeTile(
                          mode: mode,
                          selected: mode == _mode,
                          onTap: () => _setMode(mode),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 10),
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
                              selectedColor: AppColors.mint.withValues(
                                alpha: 0.25,
                              ),
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _count == n
                                    ? AppColors.mint
                                    : AppColors.text,
                              ),
                              side: BorderSide(
                                color: _count == n
                                    ? AppColors.mint
                                    : AppColors.border,
                              ),
                              backgroundColor: AppColors.surface,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (preview != null)
                        SectionCard(
                          padding: const EdgeInsets.all(14),
                          highlight: true,
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.mint.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  preview.kind == BoardKind.hex
                                      ? Icons.hexagon_outlined
                                      : Icons.crop_square_rounded,
                                  color: AppColors.mint,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      '${preview.cells.length} cases · '
                                      '${GameConfig.create(_mode, _count).mode == GameMode.arena
                                          ? 'zone qui se referme'
                                          : _mode == GameMode.beacon
                                          ? 'balises + bascule unique'
                                          : _mode == GameMode.classic
                                          ? 'bords opposés'
                                          : 'course au centre'}',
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
                        ),
                      const SizedBox(height: 18),
                      const _Label('Joueurs'),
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
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () {
                          final inputs = _buildInputs();
                          final config = GameConfig.create(_mode, _count);
                          _start(config, inputs);
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Lancer la partie'),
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

class _ModeTile extends StatelessWidget {
  final GameMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTile({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = modeColor(mode);
    return SectionCard(
      onTap: onTap,
      highlight: selected,
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(modeIcon(mode), color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  modeLabel(mode),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  modeDescription(mode),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? AppColors.mint : AppColors.textMuted,
          ),
        ],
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
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          PlayerDot(index: index, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              seat.isBot
                  ? (index == 0 ? 'Bot 1' : 'Bot ${index + 1}')
                  : (index == 0 ? 'Vous' : 'Joueur ${index + 1}'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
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
      ),
    );
  }
}
