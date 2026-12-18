import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/material.dart';

import '../controllers/game_controller.dart';
import '../core/chat.dart';
import '../core/page_transitions.dart';
import '../core/ranking_points.dart';
import '../core/theme.dart';
import '../engine/game.dart';
import '../engine/models.dart';
import '../services/local_rankings.dart';
import '../services/room_service.dart';
import '../services/session.dart';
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
  int _seenMatchNumber = 1;
  int? _recordedLocalMatch;
  final ValueNotifier<List<ChatMessage>> _chatNotifier =
      ValueNotifier<List<ChatMessage>>(const []);
  int _unreadChat = 0;
  bool _chatOpen = false;
  int _lastChatCount = 0;
  ChatMessage? _chatToast;
  Timer? _chatToastTimer;
  final Set<String> _friendRequested = {};
  final Set<String> _friendSending = {};
  bool _allowExit = false;
  bool _abandoning = false;

  /// Glisser-déposer des murs : clé du plateau, outil tiré depuis la barre
  /// d'actions et emplacement de mur survolé (aperçu fantôme).
  final GlobalKey _boardKey = GlobalKey();
  String? _previewWallKey;
  BoardTool? _externalDragTool;

  // -------------------------------------------------------------------------
  // Zoom et déplacement de la vue du plateau
  //
  // Les cases sont affichées 2,5× plus grandes que la vue d'ensemble pour
  // rester faciles à viser au doigt sur téléphone, quelle que soit la carte.
  // Un glissement à un doigt (sans outil mur) déplace la vue, deux doigts
  // zooment/déplacent, et les boutons dans le plateau restent disponibles.
  // -------------------------------------------------------------------------
  static const double _boardDefaultZoom = 2.5;
  static const double _boardMinZoom = 1.0;
  static const double _boardMaxZoom = 5.0;
  double _boardZoom = _boardDefaultZoom;
  Offset _boardPan = Offset.zero;
  Size _boardViewport = Size.zero;
  String? _boardViewKey;
  String? _boardFollowKey;
  double _gestureBaseScale = 1.0;
  double _gestureBaseZoom = _boardDefaultZoom;
  Offset _gestureBasePan = Offset.zero;
  Offset _gestureBaseFocal = Offset.zero;
  int _gesturePointers = 0;
  bool _wallDragActive = false;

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
        _showChatToast(messages.last);
      }
      _lastChatCount = messages.length;
    }
    _chatNotifier.value = List<ChatMessage>.unmodifiable(messages);
    final matchNumber = _controller.game.matchNumber;
    if (matchNumber != _seenMatchNumber) {
      _seenMatchNumber = matchNumber;
      _notifiedFinished = false;
      _tool = BoardTool.none;
      _previewWallKey = null;
      _externalDragTool = null;
    }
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
    if (finished && !_controller.isOnline && _controller.recordsRankings) {
      final game = _controller.game;
      final matchNumber = game.matchNumber;
      if (_recordedLocalMatch != matchNumber) {
        _recordedLocalMatch = matchNumber;
        unawaited(LocalRankingsStore.instance.recordGame(game));
      }
    }
  }

  /// Affiche le dernier message reçu en bas de l'écran pendant 3 s, sans
  /// intercepter les touches ni décaler la grille.
  void _showChatToast(ChatMessage message) {
    _chatToast = message;
    _chatToastTimer?.cancel();
    _chatToastTimer = Timer(const Duration(seconds: 3), () {
      _chatToastTimer = null;
      if (mounted && !_disposed) {
        setState(() => _chatToast = null);
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _chatToastTimer?.cancel();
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
    return game.currentPlayer.wallsLeft > 0;
  }

  /// Rotation du plateau pour que le joueur affiché voie son côté en bas.
  double _viewRotation(BlocadeGame game) {
    final idx = _controller.viewPlayerIndex;
    if (idx == null || idx < 0 || idx >= game.board.spawns.length) return 0;
    return BoardLayout.rotationForPlayer(game.board, idx);
  }

  /// Vrai quand le plateau est tourné d'un quart de tour : un mur horizontal
  /// du plateau apparaît alors vertical à l'écran.
  bool _viewSwapsAxes(BlocadeGame game) {
    final idx = _controller.viewPlayerIndex;
    if (idx == null) return false;
    final rot = BoardLayout.rotationForPlayer(game.board, idx);
    return ((rot / (pi / 2)).round()).isOdd;
  }

  /// Orientation choisie à l'écran -> orientation côté plateau.
  String? _boardOrientation(BoardTool tool, BlocadeGame game) {
    final o = tool.orientation;
    if (o == null || !_viewSwapsAxes(game)) return o;
    return o == 'h' ? 'v' : 'h';
  }

  /// Emplacements légaux pour l'outil donné, filtrés par orientation quand
  /// elle est précisée (mur horizontal ou vertical sur grille carrée).
  ///
  /// L'orientation choisie dans la barre d'actions est celle que le joueur
  /// voit à l'écran, pas celle des coordonnées internes du plateau.
  List<String> _legalSlotsFor(BoardTool? tool, BlocadeGame game) {
    if (!_canPlaceTiles(tool, game)) return const [];
    final slots = game.legalWallSlots();
    final orientation = _boardOrientation(tool!, game);
    if (orientation == null) return slots;
    return slots
        .where((k) => game.board.wallOrientation(k) == orientation)
        .toList(growable: false);
  }

  void _onTapUp(Offset pos, BoardLayout layout, int current) {
    final game = _controller.game;
    if (!_controller.canAct || game.isFinished) return;
    switch (_tool) {
      case BoardTool.none:
        final cell = layout.cellAt(pos);
        if (cell != null && game.stepTargets(current).contains(cell)) {
          _submit(StepMove(cell));
        }
      default:
        if (!_tool.isWallPlacement) return;
        final slots = _legalSlotsFor(_tool, game);
        final slot = layout.nearestWallSlot(pos, slots);
        if (slot != null) {
          _submit(PlaceWallMove(edgeKey: slot));
        }
    }
  }

  // -------------------------------------------------------------------------
  // Glisser-déposer d'un mur : on choisit d'abord l'orientation, puis on
  // glisse le mur sur la grille — soit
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
    if (slot != _previewWallKey) {
      setState(() => _previewWallKey = slot);
    }
  }

  void _commitWallDrag() {
    final game = _controller.game;
    final key = _previewWallKey;
    if (key != null && _canPlaceTiles(_tool, game)) {
      _submit(PlaceWallMove(edgeKey: key));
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
      local + _boardPan,
      _legalSlotsFor(tool, game),
      tolerance: layout.cellSpacing * 0.95,
    );
    if (slot != _previewWallKey || _externalDragTool != tool) {
      setState(() {
        _externalDragTool = tool;
        _previewWallKey = slot;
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
          local + _boardPan,
          _legalSlotsFor(tool, game),
          tolerance: layout.cellSpacing * 0.95,
        );
      }
    }
    if (key != null) {
      _submit(PlaceWallMove(edgeKey: key));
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
    if (_controller.canRematch) {
      _notifiedFinished = false;
      unawaited(_controller.requestRematch());
      return;
    }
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

  Future<void> _confirmResign() async {
    final game = _controller.game;
    if (game.isFinished || !_controller.canResign) return;
    final idx = _controller.isOnline
        ? (_controller.myPlayerIndex ?? game.current)
        : game.current;
    if (idx < 0 || idx >= game.players.length) return;
    final leaver = game.players[idx];
    final opponents = game.players
        .where((p) => p.index != idx && !p.eliminated)
        .map((p) => p.name)
        .toList();
    final String content;
    if (opponents.isEmpty) {
      content = 'La partie va se terminer.';
    } else if (opponents.length == 1) {
      content = _controller.isOnline
          ? 'Tu vas déclarer forfait : ${opponents.first} remporte la victoire.'
          : '${leaver.name} déclare forfait : ${opponents.first} remporte la victoire.';
    } else {
      final names = opponents.join(', ');
      content = _controller.isOnline
          ? 'Tu vas déclarer forfait : $names remportent la victoire.'
          : '${leaver.name} déclare forfait : $names remportent la victoire.';
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Déclarer forfait ?'),
        content: Text(content),
        actions: [
          TextButton(
            key: const ValueKey('resign-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continuer'),
          ),
          FilledButton(
            key: const ValueKey('resign-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: const Color(0xFFFFF8F0),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Resigner'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _controller.resign();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Forfait impossible : ${describeOnlineError(e)}'),
        ),
      );
    }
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
                                          _actionBar(game),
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
                              _actionBar(game),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
                if (_chatToast != null) _chatToastOverlay(_chatToast!),
                if (game.isFinished) _gameOverOverlay(game),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Offset _clampBoardPan(Offset pan, Rect boardBounds, Size content, Size view) {
    double clampAxis(
      double value,
      double boardStart,
      double boardExtent,
      double contentExtent,
      double viewExtent,
    ) {
      double result;
      if (boardExtent <= viewExtent) {
        // Le plateau est plus petit que la fenêtre : on le centre.
        result = boardStart + (boardExtent - viewExtent) / 2;
      } else {
        result = value.clamp(boardStart, boardStart + boardExtent - viewExtent);
      }
      final maxPan = contentExtent - viewExtent;
      if (maxPan <= 0.001) return 0;
      return result.clamp(0.0, maxPan);
    }

    return Offset(
      clampAxis(
        pan.dx,
        boardBounds.left,
        boardBounds.width,
        content.width,
        view.width,
      ),
      clampAxis(
        pan.dy,
        boardBounds.top,
        boardBounds.height,
        content.height,
        view.height,
      ),
    );
  }

  Offset _centerBoardPan(Offset point, BoardLayout layout, Size view) {
    return _clampBoardPan(
      Offset(point.dx - view.width / 2, point.dy - view.height / 2),
      layout.contentBounds,
      layout.size,
      view,
    );
  }

  Rect _scaledBoardBounds(BoardLayout layout, double zoom) {
    final scale = zoom / _boardZoom;
    final content = Size(
      _boardViewport.width * zoom,
      _boardViewport.height * zoom,
    );
    return Rect.fromCenter(
      center: content.center(Offset.zero),
      width: layout.contentBounds.width * scale,
      height: layout.contentBounds.height * scale,
    );
  }

  bool _isBoardPointVisible(Offset point, Size view) {
    final p = point - _boardPan;
    const margin = 28.0;
    return p.dx >= margin &&
        p.dx <= view.width - margin &&
        p.dy >= margin &&
        p.dy <= view.height - margin;
  }

  void _zoomBoardTo(
    double target, {
    required BoardLayout layout,
    required Size view,
  }) {
    final next = target.clamp(_boardMinZoom, _boardMaxZoom).toDouble();
    if ((next - _boardZoom).abs() < 0.001) return;
    final focal = Offset(view.width / 2, view.height / 2);
    final oldContent = layout.size;
    if (oldContent.isEmpty) {
      setState(() => _boardZoom = next);
      return;
    }
    final newContent = Size(view.width * next, view.height * next);
    final ux = (focal.dx + _boardPan.dx) / oldContent.width;
    final uy = (focal.dy + _boardPan.dy) / oldContent.height;
    final nextBounds = Rect.fromCenter(
      center: newContent.center(Offset.zero),
      width: layout.contentBounds.width * next / _boardZoom,
      height: layout.contentBounds.height * next / _boardZoom,
    );
    final pan = _clampBoardPan(
      Offset(
        ux * newContent.width - focal.dx,
        uy * newContent.height - focal.dy,
      ),
      nextBounds,
      newContent,
      view,
    );
    setState(() {
      _boardZoom = next;
      _boardPan = pan;
    });
  }

  void _centerBoardOnActive(BoardLayout layout, Size view) {
    final game = _controller.game;
    if (game.players.isEmpty) return;
    final idx = game.current.clamp(0, game.players.length - 1);
    final pi = game.players[idx].index.clamp(0, game.players.length - 1);
    final pan = _centerBoardPan(
      layout.center(game.players[pi].pawn),
      layout,
      view,
    );
    setState(() => _boardPan = pan);
  }

  Widget _zoomIconButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 30,
        height: 30,
        child: IconButton(
          key: key,
          padding: EdgeInsets.zero,
          iconSize: 17,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          color: AppColors.text,
          disabledColor: AppColors.textMuted.withValues(alpha: 0.35),
          onPressed: enabled ? onTap : null,
          icon: Icon(icon),
        ),
      ),
    );
  }

  Widget _boardZoomControls(BoardLayout layout, Size view) {
    final zoomText = (_boardZoom - _boardZoom.roundToDouble()).abs() < 0.05
        ? _boardZoom.toStringAsFixed(0)
        : _boardZoom.toStringAsFixed(1).replaceAll('.', ',');
    return Container(
      key: const ValueKey('board-zoom-controls'),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.borderStrong.withValues(alpha: 0.6),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _zoomIconButton(
            key: const ValueKey('board-zoom-out'),
            icon: Icons.remove_rounded,
            tooltip: 'Zoom arrière',
            enabled: _boardZoom > _boardMinZoom + 0.001,
            onTap: () =>
                _zoomBoardTo(_boardZoom - 0.5, layout: layout, view: view),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 38),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            child: Text(
              '×$zoomText',
              key: const ValueKey('board-zoom-label'),
              style: const TextStyle(
                fontFamily: AppText.sans,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ),
          _zoomIconButton(
            key: const ValueKey('board-zoom-in'),
            icon: Icons.add_rounded,
            tooltip: 'Zoom avant',
            enabled: _boardZoom < _boardMaxZoom - 0.001,
            onTap: () =>
                _zoomBoardTo(_boardZoom + 0.5, layout: layout, view: view),
          ),
          Container(
            width: 1,
            height: 18,
            color: AppColors.borderStrong.withValues(alpha: 0.55),
          ),
          _zoomIconButton(
            key: const ValueKey('board-zoom-fit'),
            icon: Icons.fit_screen_rounded,
            tooltip: 'Vue entière du plateau',
            enabled: _boardZoom > _boardMinZoom + 0.001,
            onTap: () =>
                _zoomBoardTo(_boardMinZoom, layout: layout, view: view),
          ),
          _zoomIconButton(
            key: const ValueKey('board-center'),
            icon: Icons.my_location_rounded,
            tooltip: 'Recentrer sur le pion actif',
            enabled: true,
            onTap: () => _centerBoardOnActive(layout, view),
          ),
        ],
      ),
    );
  }

  Widget _boardArea({
    required BlocadeGame game,
    required int current,
    required BoardTool tool,
    required List<Cell> steps,
    required List<String> legalEdges,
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
            final view = Size(constraints.maxWidth, constraints.maxHeight);
            if (!view.width.isFinite ||
                !view.height.isFinite ||
                view.width <= 0 ||
                view.height <= 0) {
              return const SizedBox.shrink();
            }
            final rotation = _viewRotation(game);
            final viewKey = '${game.matchNumber}|${board.figureId}';
            final followKey =
                '$viewKey|${game.current}|${game.round}|${rotation.toStringAsFixed(4)}';
            final isNewView = _boardViewKey != viewKey;
            final sizeChanged = _boardViewport != view;
            if (isNewView) {
              _boardViewKey = viewKey;
              _boardZoom = _boardDefaultZoom;
              _boardPan = Offset.zero;
              _boardFollowKey = null;
            }
            _boardViewport = view;
            final contentSize = Size(
              view.width * _boardZoom,
              view.height * _boardZoom,
            );
            final layout = BoardLayout.compute(
              board,
              contentSize,
              rotation: rotation,
              // Arène : la caméra zoome sur la zone sûre au fil des
              // fermetures, au lieu de laisser les cases rétrécir.
              focusRadius: game.isArena ? (game.safeRadius + 2.0) : null,
            );
            _boardPan = _clampBoardPan(
              _boardPan,
              layout.contentBounds,
              layout.size,
              view,
            );
            final followChanged = _boardFollowKey != followKey;
            if (isNewView || followChanged || sizeChanged) {
              final active =
                  game.players[current.clamp(0, game.players.length - 1)];
              if (isNewView ||
                  sizeChanged ||
                  !_isBoardPointVisible(layout.center(active.pawn), view)) {
                _boardPan = _centerBoardPan(
                  layout.center(active.pawn),
                  layout,
                  view,
                );
              }
              _boardFollowKey = followKey;
            }

            void handleScaleStart(ScaleStartDetails details) {
              _gestureBaseScale = 1.0;
              _gestureBaseZoom = _boardZoom;
              _gestureBasePan = _boardPan;
              _gestureBaseFocal = details.localFocalPoint;
              _gesturePointers = details.pointerCount;
              _wallDragActive =
                  details.pointerCount == 1 &&
                  tool.isWallPlacement &&
                  _canPlaceTiles(tool, game);
              if (_wallDragActive) {
                _previewOnBoard(
                  details.localFocalPoint + _boardPan,
                  tool,
                  layout,
                );
              }
            }

            void handleScaleUpdate(ScaleUpdateDetails details) {
              final pointers = details.pointerCount;
              if (pointers != _gesturePointers) {
                _gesturePointers = pointers;
                _gestureBaseScale = details.scale == 0 ? 1.0 : details.scale;
                _gestureBaseZoom = _boardZoom;
                _gestureBasePan = _boardPan;
                _gestureBaseFocal = details.localFocalPoint;
                if (pointers > 1 && _wallDragActive) {
                  _wallDragActive = false;
                  _clearPreview();
                }
              }
              if (_wallDragActive && pointers == 1) {
                _previewOnBoard(
                  details.localFocalPoint + _boardPan,
                  tool,
                  layout,
                );
                return;
              }
              final viewport = _boardViewport;
              if (viewport.isEmpty) return;
              if (pointers >= 2) {
                final factor = _gestureBaseScale == 0
                    ? 1.0
                    : details.scale / _gestureBaseScale;
                final newZoom = (_gestureBaseZoom * factor)
                    .clamp(_boardMinZoom, _boardMaxZoom)
                    .toDouble();
                final baseContent = Size(
                  viewport.width * _gestureBaseZoom,
                  viewport.height * _gestureBaseZoom,
                );
                final newContent = Size(
                  viewport.width * newZoom,
                  viewport.height * newZoom,
                );
                final ux = baseContent.width == 0
                    ? 0.0
                    : (_gestureBaseFocal.dx + _gestureBasePan.dx) /
                          baseContent.width;
                final uy = baseContent.height == 0
                    ? 0.0
                    : (_gestureBaseFocal.dy + _gestureBasePan.dy) /
                          baseContent.height;
                final newPan = _clampBoardPan(
                  Offset(
                    ux * newContent.width - details.localFocalPoint.dx,
                    uy * newContent.height - details.localFocalPoint.dy,
                  ),
                  _scaledBoardBounds(layout, newZoom),
                  newContent,
                  viewport,
                );
                if ((newZoom - _boardZoom).abs() > 0.0001 ||
                    (newPan - _boardPan).distance > 0.01) {
                  setState(() {
                    _boardZoom = newZoom;
                    _boardPan = newPan;
                  });
                }
              } else if (!tool.isWallPlacement) {
                final newPan = _clampBoardPan(
                  _gestureBasePan -
                      (details.localFocalPoint - _gestureBaseFocal),
                  layout.contentBounds,
                  layout.size,
                  viewport,
                );
                if ((newPan - _boardPan).distance > 0.01) {
                  setState(() => _boardPan = newPan);
                }
              }
            }

            void handleScaleEnd(ScaleEndDetails details) {
              if (_wallDragActive) {
                _wallDragActive = false;
                _commitWallDrag();
              } else {
                _clearPreview();
              }
              _gesturePointers = 0;
            }

            final boardView = Semantics(
              key: const ValueKey('board-viewport'),
              label:
                  'Plateau ${board.figureLabel}, ${modeLabel(game.config.mode)}',
              hint: canAct
                  ? (tool.isWallPlacement
                        ? 'Glisse le mur sur la grille pour le poser'
                        : 'Touche une case pour déplacer ton pion, glisse pour '
                              'déplacer la vue, pince pour zoomer')
                  : 'En attente du prochain coup',
              child: GestureDetector(
                key: _boardKey,
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) =>
                    _onTapUp(d.localPosition + _boardPan, layout, current),
                onScaleStart: handleScaleStart,
                onScaleUpdate: handleScaleUpdate,
                onScaleEnd: handleScaleEnd,
                child: ClipRect(
                  child: Stack(
                    children: [
                      Positioned(
                        left: -_boardPan.dx,
                        top: -_boardPan.dy,
                        width: layout.size.width,
                        height: layout.size.height,
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (context, _) {
                            return CustomPaint(
                              size: layout.size,
                              painter: BoardPainter(
                                game: game,
                                layout: layout,
                                tool: tool,
                                legalSteps: {for (final c in steps) c.key},
                                legalWallEdges: legalEdges,
                                canAct: canAct,
                                pulse: _pulse.value,
                                previewWallKey: _previewWallKey,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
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
              builder: (context, candidateData, rejectedData) => Stack(
                fit: StackFit.expand,
                children: [
                  boardView,
                  Positioned(
                    top: 8,
                    right: 8,
                    child: _boardZoomControls(layout, view),
                  ),
                ],
              ),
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
              text: _arenaPill(game),
              color: AppColors.orange,
              icon: Icons.local_fire_department_rounded,
            )
          else
            Pill(
              text: 'TOUR ${game.current + 1}',
              color: AppColors.playerColor(game.current),
            ),
          if (!game.isFinished) ...[
            const SizedBox(width: 6),
            _chronoBadges(game),
          ],
        ],
      ),
    );
  }

  String _formatClock(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Widget _chronoBadges(BlocadeGame game) {
    final turn = _controller.turnSecondsLeft;
    final think = _controller.thinkSecondsLeft;
    if (turn == null && think == null) return const SizedBox.shrink();
    Widget badge(Key key, IconData icon, String text, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
            Text(
              text,
              key: key,
              style: TextStyle(
                fontFamily: AppText.sans,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1.0,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (turn != null)
          badge(
            const ValueKey('chrono-turn'),
            Icons.hourglass_bottom_rounded,
            _formatClock(turn),
            turn <= 10 ? AppColors.red : AppColors.mint,
          ),
        if (think != null) ...[
          if (turn != null) const SizedBox(height: 3),
          badge(
            const ValueKey('chrono-think'),
            Icons.psychology_alt_rounded,
            _formatClock(think),
            think <= 20 ? AppColors.red : AppColors.blue,
          ),
        ],
      ],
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
                    color: AppColors.playerColor(i),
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
                  if (game.isArena) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.workspace_premium_rounded,
                      size: 14,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${game.crownsTaken[i] ?? 0}/${BlocadeGame.crownsToWin}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.gold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _chatToastOverlay(ChatMessage message) {
    return Positioned(
      left: 12,
      right: 12,
      bottom: 10,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Material(
              color: Colors.transparent,
              child: Container(
                key: const ValueKey('chat-toast'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.ink.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.blue.withValues(alpha: 0.7),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.forum_rounded,
                      size: 15,
                      color: AppColors.blue,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${message.name} : ${message.text}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.25,
                        ),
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
    if (game.isArena) {
      return 'Ramasse ${BlocadeGame.crownsToWin} Couronnes dorées pour gagner, '
          'ou sois le dernier survivant hors de la tempête.';
    }
    if (game.config.mode == GameMode.classic) {
      return 'Atteins le bord opposé avant ton adversaire.';
    }
    if (game.isRun) {
      return 'Atteins la ligne d’arrivée en haut avant tes adversaires.';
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
      feedback: _WallDragFeedback(color: color, orientation: tool.orientation),
      childWhenDragging: Opacity(opacity: 0.35, child: button),
      child: button,
    );
  }

  Widget _toolGroup({
    required BlocadeGame game,
    required String title,
    required int count,
    required Color color,
    required bool enabled,
  }) {
    final hex = game.board.kind == BoardKind.hex;
    final tools = hex
        ? [(BoardTool.wall, 'Mur')]
        : [
            (BoardTool.wallH, '$title horizontal'),
            (BoardTool.wallV, '$title vertical'),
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

  Widget _actionBar(BlocadeGame game) {
    final canAct = _controller.canAct;
    final p = game.currentPlayer;
    final onlineWaiting = _controller.isOnline && !canAct && !game.isFinished;
    final canUseWalls = canAct && !game.isFinished && p.wallsLeft > 0;
    final effectiveTool = _externalDragTool ?? _tool;

    String? hint;
    if (canAct && !game.isFinished) {
      if (effectiveTool.isWallPlacement) {
        hint =
            'Glisse le mur sur la grille : il se cale sur le créneau le plus '
            'proche, relâche pour poser.';
      } else {
        hint = game.board.kind == BoardKind.square
            ? 'Déplace ton pion (points verts), ou choisis un mur — ou | puis glisse-le sur la grille.'
            : 'Déplace ton pion (points verts), ou choisis Mur puis glisse-le sur la grille.';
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
                  color: AppColors.playerColor(game.current),
                  enabled: canUseWalls,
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
          if (_controller.supportsResign && !game.isFinished) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: _ActionButton(
                key: const ValueKey('resign-button'),
                icon: Icons.flag_rounded,
                label: _controller.resignPending
                    ? 'Forfait envoyé…'
                    : 'Resigner',
                color: AppColors.red,
                active: false,
                enabled: _controller.canResign,
                height: 36,
                onTap: _confirmResign,
              ),
            ),
          ],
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

  String _arenaPill(BlocadeGame game) {
    final left = _controller.shrinkSecondsLeft;
    if (left == null) return 'ZONE ${game.safeRadius}';
    final m = left ~/ 60;
    final sec = (left % 60).toString().padLeft(2, '0');
    return 'ZONE ${game.safeRadius} · $m:$sec';
  }

  Future<void> _addFriend(PlayerState player) async {
    final uid = player.userId;
    final client = AppSession.instance.client;
    if (uid == null || uid.isEmpty || _friendSending.contains(uid)) return;
    if (client == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connecte-toi en ligne pour envoyer une invitation.'),
        ),
      );
      return;
    }
    setState(() => _friendSending.add(uid));
    try {
      await RoomService(client).sendFriendRequestToUser(uid);
      if (!mounted) return;
      setState(() => _friendRequested.add(uid));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invitation d’ami envoyée à ${player.name}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ajout impossible : ${describeOnlineError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _friendSending.remove(uid));
    }
  }

  Widget _friendsAfterGame(BlocadeGame game) {
    final session = AppSession.instance;
    final myId = session.userId;
    final myIndex = _controller.myPlayerIndex;
    final opponents = game.players
        .where(
          (p) =>
              p.userId != null &&
              p.userId!.isNotEmpty &&
              (myId != null && myId.isNotEmpty
                  ? p.userId != myId
                  : p.index != myIndex),
        )
        .toList();
    if (opponents.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'INVITER MES ADVERSAIRES',
            textAlign: TextAlign.center,
            style: AppText.sectionLabel,
          ),
          const SizedBox(height: 6),
          for (final p in opponents)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  PlayerDot(index: p.index, size: 11),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      p.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    key: ValueKey('add-friend-${p.userId}'),
                    onPressed:
                        _friendRequested.contains(p.userId) ||
                            _friendSending.contains(p.userId)
                        ? null
                        : () => _addFriend(p),
                    icon: Icon(
                      _friendRequested.contains(p.userId)
                          ? Icons.check_rounded
                          : Icons.person_add_alt_1_rounded,
                      size: 15,
                    ),
                    label: Text(
                      _friendRequested.contains(p.userId)
                          ? 'Invitée'
                          : _friendSending.contains(p.userId)
                          ? 'Envoi…'
                          : 'Inviter',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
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
                    if (_controller.isOnline && myIndex != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const ValueKey('ranking-points-gain'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.stars_rounded,
                              size: 16,
                              color: AppColors.gold,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Classement · +${RankingPoints.pointsFor(mode: game.config.mode, playerCount: game.players.length, won: iWon)} points',
                              style: const TextStyle(
                                fontFamily: AppText.sans,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (game.seriesWins.values.any((v) => v > 0)) ...[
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
                        child: Column(
                          children: [
                            Text(
                              'DUEL · MATCH ${game.matchNumber}',
                              style: AppText.sectionLabel,
                            ),
                            const SizedBox(height: 6),
                            for (final p in game.players)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    PlayerDot(index: p.index, size: 11),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        p.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${game.seriesWins[p.index] ?? 0}',
                                      style: AppText.display(size: 17),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    _friendsAfterGame(game),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        if (_controller.canRematch ||
                            widget.replayFactory != null)
                          FilledButton.icon(
                            onPressed: _replay,
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Revanche'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () {
                            _allowExit = true;
                            if (_controller.canRematch ||
                                widget.replayFactory != null) {
                              Navigator.of(context).pop();
                            } else {
                              Navigator.of(context).maybePop();
                            }
                          },
                          icon: const Icon(Icons.home_rounded, size: 18),
                          label: Text(
                            _controller.canRematch ||
                                    widget.replayFactory != null
                                ? 'Quitter'
                                : 'Retour',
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
  final String? orientation;

  const _WallDragFeedback({required this.color, this.orientation});

  @override
  Widget build(BuildContext context) {
    final vertical = orientation == 'v';
    final width = vertical ? 22.0 : (orientation == 'h' ? 96.0 : 58.0);
    final height = vertical ? 96.0 : 22.0;
    return Transform.translate(
      // L'aperçu flotte au-dessus du doigt pour rester lisible pendant le
      // glisser-déposer (le doigt ne le masque plus).
      offset: Offset(-width / 2, -height - 26),
      child: Material(
        key: const ValueKey('wall-drag-feedback'),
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
  final Color color;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;
  final double height;

  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.active,
    required this.enabled,
    required this.onTap,
    this.height = 40,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: label,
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
              height: height,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
