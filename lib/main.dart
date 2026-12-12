import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/gomoku.dart';

const _keyChannel = MethodChannel('com.rain.gomoku_tv/keys');

/// 播放落子/胜利音效（原生层代码合成，无外部资源）
void _playSound(String type) {
  _keyChannel.invokeMethod('playSound', {'type': type});
}

void main() => runApp(const GomokuApp());

class GomokuApp extends StatelessWidget {
  const GomokuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '五子棋',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD4A574),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF16130F),
      ),
      home: const GomokuScreen(),
    );
  }
}

class GomokuScreen extends StatefulWidget {
  const GomokuScreen({super.key});

  @override
  State<GomokuScreen> createState() => _GomokuScreenState();
}

class _GomokuScreenState extends State<GomokuScreen>
    with SingleTickerProviderStateMixin {
  final Gomoku _game = Gomoku();
  final FocusNode _keyNode = FocusNode(debugLabel: 'gomoku');

  /// 棋谱历史：每项为一步落子（行、列、棋子色）
  final List<({int row, int col, Stone stone})> _history = [];

  int _cursorRow = Gomoku.size ~/ 2;
  int _cursorCol = Gomoku.size ~/ 2;
  Stone _humanStone = Stone.black;
  Difficulty _difficulty = Difficulty.normal;
  Stone? _winner;
  bool _draw = false;
  bool _aiThinking = false;
  ({int row, int col})? _lastMove;

  /// 方向键去抖：Android 长按会连发 Down 事件
  DateTime _lastMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const int _moveIntervalMs = 90;

  /// 礼花动画
  late AnimationController _confetti;
  final List<_Particle> _particles = [];

  @override
  void initState() {
    super.initState();
    _confetti = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );
    RawKeyboard.instance.addListener(_onRawKey);
    _keyChannel.setMethodCallHandler((call) async {
      if (call.method == 'restartGame') _startNewGame();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _startNewGame());
  }

  @override
  void dispose() {
    RawKeyboard.instance.removeListener(_onRawKey);
    _keyChannel.setMethodCallHandler(null);
    _confetti.dispose();
    _keyNode.dispose();
    super.dispose();
  }

  void _startNewGame() {
    setState(() {
      _game.reset(start: Stone.black);
      _game.difficulty = _difficulty;
      _humanStone = Stone.black;
      _history.clear();
      _cursorRow = Gomoku.size ~/ 2;
      _cursorCol = Gomoku.size ~/ 2;
      _winner = null;
      _draw = false;
      _aiThinking = false;
      _lastMove = null;
    });
    _confetti.reset();
  }

  void _cycleDifficulty() {
    final next = switch (_difficulty) {
      Difficulty.easy => Difficulty.normal,
      Difficulty.normal => Difficulty.hard,
      Difficulty.hard => Difficulty.easy,
    };
    setState(() {
      _difficulty = next;
      _game.difficulty = next;
    });
    _showHint('难度：${next.label}');
  }

  /// 落子（统一入口：记历史 + 音效）
  void _doMove(int row, int col, Stone stone) {
    _game.place(row, col);
    _history.add((row: row, col: col, stone: stone));
    _lastMove = (row: row, col: col);
    _playSound(stone == Stone.black ? 'black' : 'white');
    _afterMove(row, col);
  }

  void _humanMove() {
    if (_winner != null || _draw) return;
    if (_game.current != _humanStone) return;
    if (_game.at(_cursorRow, _cursorCol) != Stone.empty) {
      _showHint('这里已经有子了');
      return;
    }
    _doMove(_cursorRow, _cursorCol, _humanStone);
    if (_winner == null && !_draw) _aiMove();
  }

  void _aiMove() {
    setState(() => _aiThinking = true);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final ai = _game.current;
      final move = _game.pickAiMove();
      _doMove(move.row, move.col, ai);
      setState(() => _aiThinking = false);
    });
  }

  void _afterMove(int row, int col) {
    final w = _game.checkWin(row, col);
    if (w != null) {
      setState(() => _winner = w);
      if (w == _humanStone) _celebrate();
      return;
    }
    if (_game.isFull) setState(() => _draw = true);
  }

  /// 礼花：生成彩色粒子并启动动画
  void _celebrate() {
    final rnd = math.Random();
    final colors = [
      Colors.red, Colors.amber, Colors.green, Colors.blue,
      Colors.pink, Colors.cyan, Colors.orange, Colors.yellow,
    ];
    _particles.clear();
    for (var i = 0; i < 160; i++) {
      _particles.add(_Particle(
        x: rnd.nextDouble(),
        y: 1.05 + rnd.nextDouble() * 0.3,
        vx: (rnd.nextDouble() - 0.5) * 0.02,
        vy: -(0.012 + rnd.nextDouble() * 0.025),
        size: 3 + rnd.nextDouble() * 6,
        color: colors[rnd.nextInt(colors.length)],
        spin: rnd.nextDouble() * math.pi * 2,
      ));
    }
    _playSound('win');
    _confetti.forward(from: 0);
  }

  /// 悔棋：退回玩家上一手 + AI 应手（共两步），旗鼓相当
  void _undo() {
    if (_history.isEmpty) {
      _showHint('还没有棋子可悔');
      return;
    }
    setState(() {
      // 弹掉最后 1~2 步：至少退玩家一手
      final times = _history.length >= 2 ? 2 : 1;
      for (var i = 0; i < times; i++) {
        final last = _history.removeLast();
        _game.board[last.row][last.col] = Stone.empty;
      }
      // 轮次直接翻回玩家：current 只有黑白两色，撤销偶数步后颜色自然回到玩家
      if (_game.current != _humanStone) _game.toggleCurrent();
      _winner = null;
      _draw = false;
      final lm = _history.isEmpty ? null : _history.last;
      _lastMove = lm == null ? null : (row: lm.row, col: lm.col);
      _confetti.reset();
      _particles.clear();
    });
    _showHint('已悔棋');
  }

  void _showHint(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 18)),
        duration: const Duration(milliseconds: 1200),
        backgroundColor: Colors.black87,
      ));
  }

  void _moveCursor(int dr, int dc) {
    if (_winner != null || _draw) return;
    final now = DateTime.now();
    if (now.difference(_lastMoveAt).inMilliseconds < _moveIntervalMs) return;
    _lastMoveAt = now;
    setState(() {
      _cursorRow = (_cursorRow + dr).clamp(0, Gomoku.size - 1);
      _cursorCol = (_cursorCol + dc).clamp(0, Gomoku.size - 1);
    });
  }

  void _onRawKey(RawKeyEvent event) {
    if (event is! RawKeyDownEvent) return;
    final key = event.logicalKey;
    debugPrint('[KEY] ${key.keyLabel}');

    // OK 落子
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButton1) {
      if (_winner != null || _draw) {
        _startNewGame();
      } else {
        _humanMove();
      }
      return;
    }
    // 返回键：对局中悔棋；结束后重开
    // 注意：Android 原生层 onKeyDown 会拦截 BACK 并调 restartGame，
    // 这里再处理一次 goBack 用于非 Android 源的事件。
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.backspace) {
      if (_winner != null || _draw) {
        _startNewGame();
      } else {
        _undo();
      }
      return;
    }
    // 菜单切难度
    if (key == LogicalKeyboardKey.contextMenu ||
        key == LogicalKeyboardKey.f1 ||
        key == LogicalKeyboardKey.help) {
      _cycleDifficulty();
      return;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _moveCursor(-1, 0);
        break;
      case LogicalKeyboardKey.arrowDown:
        _moveCursor(1, 0);
        break;
      case LogicalKeyboardKey.arrowLeft:
        _moveCursor(0, -1);
        break;
      case LogicalKeyboardKey.arrowRight:
        _moveCursor(0, 1);
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final boardSize = (size.height * 0.70).clamp(200.0, 900.0);
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                _buildHeader(size),
                Expanded(child: Center(child: _buildBoard(boardSize))),
                _buildFooter(size),
              ],
            ),
          ),
          // 礼花覆盖层
          if (_confetti.isAnimating || _particles.isNotEmpty)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _confetti,
                builder: (_, __) => CustomPaint(
                  painter: _ConfettiPainter(_particles, _confetti.value),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(Size size) {
    final fs = size.width * 0.022;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          Text(
            '五子棋',
            style: TextStyle(
              fontSize: size.width * 0.035,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFD4A574),
              letterSpacing: 4,
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Text(
              _statusText(),
              style: TextStyle(
                fontSize: fs,
                color: _winner != null
                    ? const Color(0xFF7FD1A0)
                    : Colors.white70,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '难度：${_difficulty.label} · 你执黑',
            style: TextStyle(fontSize: fs * 0.9, color: Colors.white54),
          ),
        ],
      ),
    );
  }

  String _statusText() {
    if (_winner != null) {
      final who = _winner == _humanStone ? '你赢了！' : 'AI 获胜';
      return '$who 按「返回」再来一局';
    }
    if (_draw) return '平局！按「返回」再来一局';
    if (_aiThinking) return 'AI 思考中…';
    return '轮到你落子';
  }

  Widget _buildFooter(Size size) {
    final fs = size.width * 0.019;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _keyHint('方向键', '移动光标', fs),
          const SizedBox(width: 22),
          _keyHint('OK', '落子', fs),
          const SizedBox(width: 22),
          _keyHint('返回', '悔棋', fs),
          const SizedBox(width: 22),
          _keyHint('菜单', '切难度', fs),
        ],
      ),
    );
  }

  Widget _keyHint(String key, String desc, double fs) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(key,
              style: TextStyle(
                  fontSize: fs * 0.95,
                  fontWeight: FontWeight.bold,
                  color: Colors.white70)),
        ),
        const SizedBox(width: 8),
        Text(desc, style: TextStyle(fontSize: fs, color: Colors.white38)),
      ],
    );
  }

  Widget _buildBoard(double boardSize) {
    return SizedBox(
      width: boardSize,
      height: boardSize,
      child: CustomPaint(
        painter: _BoardPainter(
          board: _game.board,
          cursorRow: _cursorRow,
          cursorCol: _cursorCol,
          showCursor: _winner == null && !_draw,
          lastMove: _lastMove,
        ),
      ),
    );
  }
}

class _Particle {
  final double x, y, vx, vy, size, spin;
  final Color color;
  _Particle({
    required this.x, required this.y, required this.vx, required this.vy,
    required this.size, required this.color, required this.spin,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  _ConfettiPainter(this.particles, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * 3.0; // 3 秒
    for (final p in particles) {
      final x = (p.x + p.vx * t) * size.width;
      final y = (p.y + p.vy * t + 0.006 * t * t) * size.height;
      if (y < -20 || y > size.height + 20) continue;
      final paint = Paint()..color = p.color.withValues(alpha: 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin + t * 3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-p.size / 2, -p.size / 2, p.size, p.size * 0.6),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => true;
}

class _BoardPainter extends CustomPainter {
  final List<List<Stone>> board;
  final int cursorRow;
  final int cursorCol;
  final bool showCursor;
  final ({int row, int col})? lastMove;

  _BoardPainter({
    required this.board,
    required this.cursorRow,
    required this.cursorCol,
    required this.showCursor,
    this.lastMove,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = Gomoku.size;
    final pad = size.width * 0.045;
    final cell = (size.width - pad * 2) / (n - 1);
    final origin = Offset(pad, pad);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Radius.circular(size.width * 0.02),
      ),
      Paint()..color = const Color(0xFFE8C89A),
    );

    Offset at(int r, int c) => Offset(origin.dx + c * cell, origin.dy + r * cell);

    final grid = Paint()
      ..color = const Color(0xFF6B4A2A)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < n; i++) {
      canvas.drawLine(at(i, 0), at(i, n - 1), grid);
      canvas.drawLine(at(0, i), at(n - 1, i), grid);
    }

    final starPaint = Paint()..color = const Color(0xFF5A3C20);
    for (final s in {(3, 3), (3, 11), (7, 7), (11, 3), (11, 11)}) {
      canvas.drawCircle(at(s.$1, s.$2), cell * 0.13, starPaint);
    }

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final stone = board[r][c];
        if (stone == Stone.empty) continue;
        final p = at(r, c);
        final radius = cell * 0.42;
        canvas.drawCircle(
            p.translate(1.5, 2.0), radius, Paint()..color = Colors.black26);
        final g = Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.35),
            radius: 0.9,
            colors: stone == Stone.black
                ? const [Color(0xFF4A4A4A), Color(0xFF0B0B0B)]
                : const [Color(0xFFFFFFFF), Color(0xFFE2E2E2)],
          ).createShader(Rect.fromCircle(center: p, radius: radius));
        canvas.drawCircle(p, radius, g);
      }
    }

    final lm = lastMove;
    if (lm != null) {
      canvas.drawCircle(
        at(lm.row, lm.col),
        cell * 0.13,
        Paint()
          ..color = const Color(0xFFD94F4F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    if (showCursor) {
      final p = at(cursorRow, cursorCol);
      final half = cell * 0.46;
      final len = cell * 0.28;
      final stroke = Paint()
        ..color = const Color(0xFF3FA9F5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2;
      void corner(Offset o, double dx, double dy) {
        canvas.drawLine(o, o.translate(dx * len, 0), stroke);
        canvas.drawLine(o, o.translate(0, dy * len), stroke);
      }
      corner(p.translate(-half, -half), 1, 1);
      corner(p.translate(half, -half), -1, 1);
      corner(p.translate(-half, half), 1, -1);
      corner(p.translate(half, half), -1, -1);
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
