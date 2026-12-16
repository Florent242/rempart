import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/chat.dart';
import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import '../widgets/board_layout.dart';
import '../widgets/board_painter.dart';
import '../widgets/chat_sheet.dart';
import '../widgets/common.dart';

class GameScreen extends StatefulWidget {
  final GameController controller;
  final GameController Function()? replayFactory;
  final void Function(BlocadeGame game)? onFinished;

  const GameScreen({
    super.key,
    required this.controller,
    this.replayFactory,
    this.onFinished,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late GameController _controller;
  late AnimationController _pulse;
  BoardTool _tool = BoardTool.none;
  bool _disposed = false;
  bool _notifiedFinished = false;
  final ValueNotifier<List<ChatMessage>> _chatNotifier =
      ValueNotifier<List<ChatMessage>>(const []);
  int _unreadChat = 0;
  bool _chatOpen = false;
  int _lastChatCount = 0;
  bool _allowExit = false;
  bool _abandoning = false;

  /// Glisser-déposer des murs : clé du plateau, outil tiré depuis la barre
  /// d'actions et emplacement de mur survolé (aperçu fantôme).
  final GlobalKey _boardKey = GlobalKey();
  String? _previewWallKey;
  bool _previewFragile = false;
  BoardTool? _externalDragTool;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addObserver(this);
    _bind(widget.controller);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.onAppResumed());
    }
  }

  void _openChat() {
    if (!_controller.isOnline) return;
    _chatOpen = true;
    setState(() {
      _unreadChat = 0;
      _lastChatCount = _controller.chatMessages.length;
    });
    showRoomChatSheet(
      context,
      messages: _chatNotifier,
      myUserId: _myUserIdForChat(),
      title: 'Chat de la partie',
      onSend: (text) async => _controller.sendChat(text),
    ).whenComplete(() {
      _chatOpen = false;
      if (mounted) setState(() => _unreadChat = 0);
    });
  }

  String _myUserIdForChat() {
    final mine = _controller.myPlayerIndex;
    final game = _controller.game;
    if (mine != null && mine < game.players.length) {
      return game.players[mine].userId ?? '';
    }
    return '';
  }

  void _bind(GameController c) {
    _controller = c;
    _controller.addListener(_onChanged);
    unawaited(_controller.start());
  }

  void _onChanged() {
    if (!mounted || _disposed) return;
    final finished = _controller.game.isFinished;
    final messages = _controller.chatMessages;
    if (messages.length != _lastChatCount) {
      if (messages.length > _lastChatCount && !_chatOpen) {
        _unreadChat += messages.length - _lastChatCount;
      }
      _lastChatCount = messages.length;
    }
    _chatNotifier.value = List<ChatMessage>.unmodifiable(messages);
    setState(() {
      if (!_controller.canAct) {
        _tool = BoardTool.none;
        _previewWallKey = null;
        _externalDragTool = null;
      }
    });
    if (finished && !_notifiedFinished && widget.onFinished != null) {
      _notifiedFinished = true;
      final game = _controller.game;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFinished!(game);
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _chatNotifier.dispose();
    _controller.removeListener(_onChanged);
    unawaited(_controller.disposeController());
    _pulse.dispose();
    super.dispose();
  }

  void _submit(Move move) {
    setState(() {
      _tool = BoardTool.none;
      _previewWallKey = null;
      _externalDragTool = null;
    });
    _controller.submitMove(move);
  }

  bool _canPlaceTiles(BoardTool? tool, BlocadeGame game) {
    if (tool == null || !tool.isWallPlacement) return false;
    if (!_controller.canAct || game.isFinished) return false;
    return tool.isFragile
        ? game.currentPlayer.fragileWallsLeft > 0
        : game.currentPlayer.wallsLeft > 0;
  }

  /// Emplacements légaux pour l'outil donné, filtrés par orientation quand
  /// elle est précisée (mur horizontal ou vertical sur grille carrée).
  List<String> _legalSlotsFor(BoardTool? tool, BlocadeGame game) {
    if (!_canPlaceTiles(tool, game)) return const [];
    final slots = game.legalWallSlots();
    final orientation = tool!.orientation;
    if (orientation == null) return slots;
    return slots
        .where((k) => game.board.wallOrientation(k) == orientation)
        .toList(growable: false);
  }

  void _onTapUp(TapUpDetails details, BoardLayout layout, int current) {
    final game = _controller.game;
    if (!_controller.canAct || game.isFinished) return;
    final pos = details.localPosition;
    switch (_tool) {
      case BoardTool.none:
        final cell = layout.cellAt(pos);
        if (cell != null && game.stepTargets(current).contains(cell)) {
          _submit(StepMove(cell));
        }
      case BoardTool.breakWall:
        final walls = game.legalBreakWalls();
        final wall = layout.nearestWallSlot(
          pos,
          walls,
          tolerance: layout.cellSpacing * 0.9,
        );
        if (wall != null) _submit(BreakWallMove(wall));
      default:
        if (!_tool.isWallPlacement) return;
        final slots = _legalSlotsFor(_tool, game);
        final slot = layout.nearestWallSlot(pos, slots);
        if (slot != null) {
          _submit(PlaceWallMove(edgeKey: slot, fragile: _tool.isFragile));
        }
    }
  }

  // -------------------------------------------------------------------------
  // Glisser-déposer d'un mur : on choisit d'abord l'orientation (ou Mur /
  // Fragile sur hexagone), puis on glisse le mur sur la grille — soit
  // directement sur le plateau, soit depuis le bouton de la barre d'actions.
  // -------------------------------------------------------------------------
  void _previewOnBoard(Offset local, BoardTool tool, BoardLayout layout) {
    final game = _controller.game;
    if (!_canPlaceTiles(tool, game)) {
      _clearPreview();
      return;
    }
    final slot = layout.nearestWallSlot(
      local,
      _legalSlotsFor(tool, game),
      tolerance: layout.cellSpacing * 0.95,
    );
    final fragile = tool.isFragile;
    if (slot != _previewWallKey || fragile != _previewFragile) {
      setState(() {
        _previewWallKey = slot;
        _previewFragile = fragile;
      });
    }
  }

  void _onWallPanStart(DragStartDetails details, BoardLayout layout) {
    if (!_tool.isWallPlacement) return;
    _previewOnBoard(details.localPosition, _tool, layout);
  }

  void _onWallPanUpdate(DragUpdateDetails details, BoardLayout layout) {
    if (!_tool.isWallPlacement) return;
    _previewOnBoard(details.localPosition, _tool, layout);
  }

  void _onWallPanEnd(BoardLayout layout) {
    final game = _controller.game;
    final key = _previewWallKey;
    final fragile = _previewFragile;
    if (key != null && _canPlaceTiles(_tool, game)) {
      _submit(PlaceWallMove(edgeKey: key, fragile: fragile));
    } else if (_previewWallKey != null) {
      setState(() => _previewWallKey = null);
    }
  }

  void _clearPreview() {
    if (_previewWallKey != null) {
      setState(() => _previewWallKey = null);
    }
  }

  void _onWallDragStarted(BoardTool tool) {
    setState(() {
      _externalDragTool = tool;
      _previewWallKey = null;
      _previewFragile = tool.isFragile;
    });
  }

  void _onWallDragEnd() {
    if (!mounted) return;
    if (_externalDragTool != null || _previewWallKey != null) {
      setState(() {
        _externalDragTool = null;
        _previewWallKey = null;
      });
    }
  }

  Offset? _boardLocal(Offset global) {
    final ctx = _boardKey.currentContext;
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.globalToLocal(global);
  }

  void _onExternalDragMove(
    DragTargetDetails<BoardTool> details,
    BoardLayout layout,
  ) {
    final game = _controller.game;
    final tool = details.data;
    if (!_canPlaceTiles(tool, game)) return;
    final local = _boardLocal(details.offset);
    if (local == null) return;
    final slot = layout.nearestWallSlot(
      local,
      _legalSlotsFor(tool, game),
      tolerance: layout.cellSpacing * 0.95,
    );
    final fragile = tool.isFragile;
    if (slot != _previewWallKey ||
        _externalDragTool != tool ||
        fragile != _previewFragile) {
      setState(() {
        _externalDragTool = tool;
        _previewWallKey = slot;
        _previewFragile = fragile;
      });
    }
  }

  void _onExternalDrop(
    DragTargetDetails<BoardTool> details,
    BoardLayout layout,
  ) {
    final game = _controller.game;
    final tool = details.data;
    if (!_canPlaceTiles(tool, game)) {
      _onWallDragEnd();
      return;
    }
    var key = _previewWallKey;
    if (key == null) {
      final local = _boardLocal(details.offset);
      if (local != null) {
        key = layout.nearestWallSlot(
          local,
          _legalSlotsFor(tool, game),
          tolerance: layout.cellSpacing * 0.95,
        );
      }
    }
    if (key != null) {
      _submit(PlaceWallMove(edgeKey: key, fragile: tool.isFragile));
    } else {
      _onWallDragEnd();
    }
  }

  void _toggleTool(BoardTool tool) {
    setState(() {
      _tool = _tool == tool ? BoardTool.none : tool;
      _previewWallKey = null;
      _externalDragTool = null;
    });
  }

  void _replay() {
    final factory = widget.replayFactory;
    if (factory == null) return;
    final next = factory();
    replaceAppPage(
      context,
      GameScreen(controller: next, replayFactory: factory),
    );
  }

  Future<void> _handleBack() async {
    if (_controller.requiresExitConfirmation && !_controller.game.isFinished) {
      await _confirmAbandon();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _confirmAbandon() async {
    if (_abandoning) return;
    final game = _controller.game;
    if (!_controller.requiresExitConfirmation || game.isFinished) {
      _allowExit = true;
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    final isHost = _controller.isHost;
    final myIndex = _controller.myPlayerIndex;
    final opponents = game.players
        .where((p) => p.index != myIndex && !p.eliminated)
        .map((p) => p.name)
        .toList();
    final content = isHost
        ? (opponents.isEmpty
              ? 'Tu es l’hôte : la partie va être abandonnée.'
              : 'Tu es l’hôte : la partie va être abandonnée et '
                    '${opponents.join(', ')} '
                    '${opponents.length == 1 ? 'remporte' : 'remportent'} '
                    'la victoire.')
        : 'Tu vas déclarer forfait. La partie continuera sans toi '
              '(ou ton adversaire gagnera s’il ne reste que lui).';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter la partie ?'),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rester'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: const Color(0xFFFFF8F0),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitter la partie'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _abandoning = true);
    try {
      await _controller.abandon();
    } catch (_) {}
    if (!mounted) return;
    _allowExit = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final game = _controller.game;
    final current = game.current;
    final canAct = _controller.canAct;

    final effectiveTool = _externalDragTool ?? _tool;
    final steps = canAct && effectiveTool == BoardTool.none
        ? game.stepTargets(current)
        : const <Cell>[];
    final legalEdges = canAct && effectiveTool.isWallPlacement
        ? _legalSlotsFor(effectiveTool, game)
        : const <String>[];
    final breakEdges = canAct && effectiveTool.isBreak
        ? game.legalBreakWalls().toSet()
        : const <String>{};
    final canBreakNow =
        canAct &&
        game.currentPlayer.breakTokens > 0 &&
        game.legalBreakWalls().isNotEmpty;

    final bannerText = _bannerText(game);
    final bannerAlert =
        (game.alert ?? '').isNotEmpty ||
        (_controller.statusNote ?? '').contains('impossible') ||
        (_controller.statusNote ?? '').contains('retardée');

    return PopScope(
      canPop: !_controller.requiresExitConfirmation || _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmAbandon());
      },
      child: Scaffold(
        body: AppBackground(
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final wide =
                            constraints.maxWidth >= 760 &&
                            constraints.maxWidth > constraints.maxHeight * 1.15;
                        final boardArea = _boardArea(
                          game: game,
                          current: current,
                          tool: effectiveTool,
                          steps: steps,
                          legalEdges: legalEdges,
                          breakEdges: breakEdges,
                          canAct: canAct,
                        );
                        return Column(
                          children: [
                            _topBar(game),
                            if (wide)
                              Expanded(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        children: [
                                          Expanded(child: boardArea),
                                          _banner(
                                            bannerText,
                                            alert: bannerAlert,
                                          ),
                                          _actionBar(
                                            game,
                                            canBreakNow: canBreakNow,
                                            stepsCount: steps.length,
                                          ),
                                        ],
                                      ),
                                    ),
                                    _playersPanel(game),
                                  ],
                                ),
                              )
                            else ...[
                              _playersStrip(game),
                              const SizedBox(height: 4),
                              Expanded(child: boardArea),
                              _banner(bannerText, alert: bannerAlert),
                              _actionBar(
                                game,
                                canBreakNow: canBreakNow,
                                stepsCount: steps.length,
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
                if (game.isFinished) _gameOverOverlay(game),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _boardArea({
    required BlocadeGame game,
    required int current,
    required BoardTool tool,
    required List<Cell> steps,
    required List<String> legalEdges,
    required Set<String> breakEdges,
    required bool canAct,
  }) {
    final board = game.board;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.wood, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final layout = BoardLayout.compute(board, size);
            final boardView = Semantics(
              label:
                  'Plateau ${board.figureLabel}, ${modeLabel(game.config.mode)}',
              hint: canAct
                  ? (tool.isWallPlacement
                        ? 'Glisse le mur sur la grille pour le poser'
                        : (tool.isBreak
                              ? 'Touche un mur fragile en surbrillance pour le casser'
                              : 'Touche une case pour déplacer ton pion'))
                  : 'En attente du prochain coup',
              child: GestureDetector(
                key: _boardKey,
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTapUp(d, layout, current),
                onPanStart: (d) => _onWallPanStart(d, layout),
                onPanUpdate: (d) => _onWallPanUpdate(d, layout),
                onPanEnd: (_) => _onWallPanEnd(layout),
                onPanCancel: _clearPreview,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) {
                    return CustomPaint(
                      size: size,
                      painter: BoardPainter(
                        game: game,
                        layout: layout,
                        tool: tool,
                        legalSteps: {for (final c in steps) c.key},
                        legalWallEdges: legalEdges,
                        legalBreakEdges: breakEdges,
                        canAct: canAct,
                        pulse: _pulse.value,
                        previewWallKey: _previewWallKey,
                        previewFragile: _previewFragile,
                      ),
                    );
                  },
                ),
              ),
            );
            return DragTarget<BoardTool>(
              onWillAcceptWithDetails: (details) =>
                  _canPlaceTiles(details.data, game),
              onMove: (details) => _onExternalDragMove(details, layout),
              onLeave: (_) => _clearPreview(),
              onAcceptWithDetails: (details) =>
                  _onExternalDrop(details, layout),
              builder: (context, candidateData, rejectedData) => boardView,
            );
          },
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Barre supérieure
  // -------------------------------------------------------------------------
  Widget _topBar(BlocadeGame game) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 2),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Retour',
            onPressed: _handleBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        modeLabel(game.config.mode),
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(size: 19),
                      ),
                    ),
                    if (_controller.isOnline) ...[
                      const SizedBox(width: 8),
                      Pill(
                        text: _controller.isHost
                            ? 'EN LIGNE · HÔTE'
                            : 'EN LIGNE',
                        color: AppColors.blue,
                        icon: Icons.wifi_rounded,
                      ),
                    ],
                  ],
                ),
                Text(
                  '${game.board.figureLabel} · Manche ${game.round}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (_controller.isOnline)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Chat',
                    onPressed: _openChat,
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
            ),
          if (game.isArena)
            Pill(
              text: 'ZONE ${game.safeRadius}',
              color: AppColors.orange,
              icon: Icons.local_fire_department_rounded,
            )
          else
            Pill(
              text: 'TOUR ${game.current + 1}',
              color: AppColors.playerColor(game.current),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Cartes joueurs
  // -------------------------------------------------------------------------
  Widget _playersStrip(BlocadeGame game) {
    return SizedBox(
      height: 68,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: game.players.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) => _playerCard(game, i, width: 142),
      ),
    );
  }

  Widget _playersPanel(BlocadeGame game) {
    return SizedBox(
      width: 248,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 10),
        itemCount: game.players.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _playerCard(game, i, height: 68),
      ),
    );
  }

  Widget _playerCard(BlocadeGame game, int i, {double? width, double? height}) {
    final p = game.players[i];
    final color = AppColors.playerColor(i);
    final isCurrent = i == game.current && !game.isFinished;
    final isMe = _controller.isOnline && i == _controller.myPlayerIndex;
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.eliminated
            ? AppColors.surfaceLight.withValues(alpha: 0.6)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent ? color : AppColors.border,
          width: isCurrent ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              PlayerDot(index: i, size: 11),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${p.name}${isMe ? ' (toi)' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: p.eliminated ? AppColors.textMuted : AppColors.text,
                    decoration: p.eliminated
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
              if (isCurrent)
                Icon(Icons.play_arrow_rounded, size: 16, color: color),
            ],
          ),
          const SizedBox(height: 5),
          if (p.eliminated)
            const Text(
              'Éliminé',
              style: TextStyle(fontSize: 10.5, color: AppColors.red),
            )
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniStat(
                    icon: Icons.view_module_rounded,
                    value: '${p.wallsLeft}',
                    color: AppColors.woodLight,
                  ),
                  const SizedBox(width: 7),
                  _MiniStat(
                    icon: Icons.bolt_rounded,
                    value: '${p.fragileWallsLeft}',
                    color: AppColors.fragile,
                  ),
                  const SizedBox(width: 7),
                  _MiniStat(
                    icon: Icons.gavel_rounded,
                    value: '${p.breakTokens}',
                    color: AppColors.gold,
                  ),
                  if (game.isBeacon) ...[
                    const SizedBox(width: 6),
                    Icon(
                      game.padsActivated.contains(i)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: game.padsActivated.contains(i)
                          ? AppColors.mint
                          : AppColors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Bandeau d'information
  // -------------------------------------------------------------------------
  String _bannerText(BlocadeGame game) {
    final note = _controller.statusNote;
    if (note != null && !_controller.canAct && !game.isFinished) {
      if (!_controller.isOnline ||
          note.contains('Connexion') ||
          note.contains('impossible') ||
          note.contains('retardée') ||
          note.contains('Envoi') ||
          note.contains('attente')) {
        if (!(_controller.isOnline &&
            !_controller.isHost &&
            game.currentPlayer.userId ==
                _controller.myPlayerIndex?.toString())) {
          // On affiche le message d'état réseau en priorité s'il est utile.
          if (note != 'À toi de jouer') return note;
        }
      }
    }
    final alert = game.alert;
    if (alert != null && alert.isNotEmpty) return alert;
    if (game.message != null && game.message!.isNotEmpty) return game.message!;
    if (game.isBeacon && !game.targetMoved) {
      return 'Atteins ta balise : ${game.padsActivated.length}/${game.activeCount} '
          'activée(s). La destination bascule quand toutes le sont (manche ≥ ${game.config.beaconMinRound}).';
    }
    if (game.config.mode == GameMode.classic) {
      return 'Atteins le bord opposé avant ton adversaire.';
    }
    return 'Atteins la destination dorée.';
  }

  Widget _banner(String text, {required bool alert}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: Container(
          key: ValueKey(text),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: alert
                ? AppColors.gold.withValues(alpha: 0.12)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: alert
                  ? AppColors.gold.withValues(alpha: 0.6)
                  : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: alert ? AppColors.gold : AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: alert ? AppColors.text : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Barre d'actions : murs par orientation (horizontal / vertical)
  // -------------------------------------------------------------------------
  Widget _orientationGlyph(String? orientation, Color color) {
    if (orientation == 'v') {
      return Container(
        width: 5,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2.5),
        ),
      );
    }
    return Container(
      width: 20,
      height: 5,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
  }

  Widget _toolButton({
    required BoardTool tool,
    required String label,
    required Color color,
    required bool enabled,
    required int count,
  }) {
    final active = _tool == tool;
    final button = Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: '$label ($count restants)',
      child: Tooltip(
        message: label,
        child: Opacity(
          opacity: enabled ? 1 : 0.35,
          child: Material(
            color: active
                ? color.withValues(alpha: 0.18)
                : AppColors.surfaceLight,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(
                color: active ? color : AppColors.borderStrong,
                width: active ? 1.6 : 1.0,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: enabled ? () => _toggleTool(tool) : null,
              child: SizedBox(
                width: 42,
                height: 42,
                child: Center(
                  child: _orientationGlyph(tool.orientation, color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!enabled) {
      return KeyedSubtree(key: ValueKey('tool-${tool.name}'), child: button);
    }
    return Draggable<BoardTool>(
      key: ValueKey('tool-${tool.name}'),
      data: tool,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () => _onWallDragStarted(tool),
      onDragEnd: (_) => _onWallDragEnd(),
      onDraggableCanceled: (_, _) => _onWallDragEnd(),
      feedback: _WallDragFeedback(
        color: color,
        fragile: tool.isFragile,
        orientation: tool.orientation,
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: button),
      child: button,
    );
  }

  Widget _toolGroup({
    required BlocadeGame game,
    required String title,
    required int count,
    required Color color,
    required bool fragile,
    required bool enabled,
  }) {
    final hex = game.board.kind == BoardKind.hex;
    final tools = hex
        ? [
            (
              fragile ? BoardTool.fragile : BoardTool.wall,
              fragile ? 'Fragile' : 'Mur',
            ),
          ]
        : [
            (
              fragile ? BoardTool.fragileH : BoardTool.wallH,
              '$title horizontal',
            ),
            (fragile ? BoardTool.fragileV : BoardTool.wallV, '$title vertical'),
          ];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title.toUpperCase(),
                    style: AppText.sectionLabel.copyWith(fontSize: 10),
                  ),
                ),
                const SizedBox(height: 1),
                Text('$count', style: AppText.display(size: 19, height: 1.0)),
              ],
            ),
          ),
          for (final (tool, label) in tools) ...[
            const SizedBox(width: 4),
            _toolButton(
              tool: tool,
              label: label,
              color: color,
              enabled: enabled,
              count: count,
            ),
          ],
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _actionBar(
    BlocadeGame game, {
    required bool canBreakNow,
    required int stepsCount,
  }) {
    final canAct = _controller.canAct;
    final p = game.currentPlayer;
    final onlineWaiting = _controller.isOnline && !canAct && !game.isFinished;
    final canUseWalls = canAct && !game.isFinished && p.wallsLeft > 0;
    final canUseFragile = canAct && !game.isFinished && p.fragileWallsLeft > 0;
    final effectiveTool = _externalDragTool ?? _tool;

    String? hint;
    if (canAct && !game.isFinished) {
      if (effectiveTool.isWallPlacement) {
        hint =
            'Glisse le mur sur la grille : il se cale sur le créneau le plus '
            'proche, relâche pour poser.';
      } else if (effectiveTool.isBreak) {
        hint = 'Touche un mur fragile entouré pour le casser.';
      } else {
        hint = game.board.kind == BoardKind.square
            ? 'Déplace ton pion (points verts), ou choisis un mur — ou | puis glisse-le sur la grille.'
            : 'Déplace ton pion (points verts), ou choisis Mur / Fragile puis glisse-le sur la grille.';
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onlineWaiting)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.playerColor(game.current),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _controller.statusNote ?? 'En attente…',
                    style: AppText.body(
                      size: 12,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else if (!canAct && !game.isFinished && !_controller.isOnline)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${p.name} réfléchit…',
                style: AppText.body(
                  size: 12,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _toolGroup(
                  game: game,
                  title: 'Mur',
                  count: p.wallsLeft,
                  color: AppColors.woodLight,
                  fragile: false,
                  enabled: canUseWalls,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _toolGroup(
                  game: game,
                  title: 'Fragile',
                  count: p.fragileWallsLeft,
                  color: AppColors.fragile,
                  fragile: true,
                  enabled: canUseFragile,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  key: const ValueKey('tool-breakWall'),
                  icon: Icons.gavel_rounded,
                  label: 'Casser un mur fragile',
                  count: p.breakTokens,
                  color: AppColors.gold,
                  active: _tool == BoardTool.breakWall,
                  enabled: canBreakNow,
                  onTap: () => _toggleTool(BoardTool.breakWall),
                ),
              ),
              if (_tool != BoardTool.none) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 84,
                  child: _ActionButton(
                    key: const ValueKey('tool-stop'),
                    icon: Icons.close_rounded,
                    label: 'Stop',
                    color: AppColors.textMuted,
                    active: false,
                    enabled: true,
                    onTap: () => setState(() {
                      _tool = BoardTool.none;
                      _previewWallKey = null;
                      _externalDragTool = null;
                    }),
                  ),
                ),
              ],
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                hint,
                textAlign: TextAlign.center,
                style: AppText.body(size: 11.5, color: AppColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Overlay de fin de partie
  // -------------------------------------------------------------------------
  Widget _gameOverOverlay(BlocadeGame game) {
    final winners = game.winners;
    final myIndex = _controller.myPlayerIndex;
    final iWon =
        _controller.isOnline && myIndex != null && winners.contains(myIndex);
    final title = winners.isEmpty
        ? 'Partie terminée'
        : (iWon
              ? 'Victoire !'
              : (winners.length > 1 ? 'Égalité' : 'Partie terminée'));
    final leadColor = winners.isEmpty
        ? AppColors.gold
        : AppColors.playerColor(winners.first);

    return Positioned.fill(
      child: Container(
        color: AppColors.ink.withValues(alpha: 0.58),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SectionCard(
                padding: const EdgeInsets.all(22),
                highlight: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.emoji_events_rounded,
                      color: leadColor,
                      size: 52,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppText.display(size: 26),
                    ),
                    const SizedBox(height: 10),
                    for (final w in winners)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlayerDot(index: w, size: 14),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                game.players[w].name,
                                style: AppText.display(size: 17),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (game.message != null && winners.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        game.message!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        if (widget.replayFactory != null)
                          FilledButton.icon(
                            onPressed: _replay,
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Rejouer'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () {
                            _allowExit = true;
                            if (widget.replayFactory != null) {
                              Navigator.of(context).pop();
                            } else {
                              Navigator.of(context).maybePop();
                            }
                          },
                          icon: const Icon(Icons.home_rounded, size: 18),
                          label: Text(
                            widget.replayFactory != null ? 'Quitter' : 'Retour',
                          ),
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
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final Color color;

  const _MiniStat({
    required this.icon,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          value,
          style: const TextStyle(
            fontFamily: AppText.sans,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}

class _WallDragFeedback extends StatelessWidget {
  final Color color;
  final bool fragile;
  final String? orientation;

  const _WallDragFeedback({
    required this.color,
    required this.fragile,
    this.orientation,
  });

  @override
  Widget build(BuildContext context) {
    final vertical = orientation == 'v';
    final width = vertical ? 22.0 : (orientation == 'h' ? 96.0 : 58.0);
    final height = vertical ? 96.0 : 22.0;
    return Transform.translate(
      offset: Offset(-width / 2, -height / 2),
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: LinearGradient(
              begin: vertical ? Alignment.centerLeft : Alignment.topCenter,
              end: vertical ? Alignment.centerRight : Alignment.bottomCenter,
              colors: [
                Color.lerp(color, Colors.white, 0.32)!,
                color,
                Color.lerp(color, Colors.black, 0.22)!,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
            border: Border.all(color: Colors.black.withValues(alpha: 0.35)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x38000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: vertical ? width * 0.55 : 2,
              height: vertical ? 2 : height * 0.55,
              color: Colors.black.withValues(alpha: 0.25),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int? count;
  final Color color;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.count,
    required this.color,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: count != null ? '$label ($count restants)' : label,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Material(
          color: active ? color.withValues(alpha: 0.16) : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: active ? color : AppColors.border,
              width: active ? 1.5 : 1.0,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: enabled ? onTap : null,
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: active ? color : AppColors.text,
                      ),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
