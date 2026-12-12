// 五子棋游戏核心逻辑（与 UI 解耦，便于测试）

/// 棋子
enum Stone { empty, black, white }

/// AI 难度
enum Difficulty {
  /// 入门：只顾进攻，容易被堵
  easy,

  /// 普通：会找四、会堵三
  normal,

  /// 困难：防守优先，绝不给对手成五的机会
  hard,
}

extension DifficultyLabel on Difficulty {
  String get label {
    switch (this) {
      case Difficulty.easy:
        return '入门';
      case Difficulty.normal:
        return '普通';
      case Difficulty.hard:
        return '困难';
    }
  }
}

/// 五子棋棋盘与规则引擎
class Gomoku {
  /// 棋盘边长（15 标准）
  static const int size = 15;

  /// 获胜连子数
  static const int winLength = 5;

  final List<List<Stone>> _board;
  Stone _current;

  /// AI 难度
  Difficulty difficulty;

  Gomoku({Stone? start, this.difficulty = Difficulty.normal})
      : _board = List.generate(size, (_) => List.filled(size, Stone.empty)),
        _current = start ?? Stone.black;

  /// 当前该谁下
  Stone get current => _current;

  /// 棋盘快照
  List<List<Stone>> get board => _board;

  /// 指定位置是否有子
  Stone at(int row, int col) => _board[row][col];

  /// 翻转轮次（悔棋用）
  void toggleCurrent() {
    _current = _current == Stone.black ? Stone.white : Stone.black;
  }

  /// 坐标是否在盘内
  static bool inBounds(int row, int col) =>
      row >= 0 && row < size && col >= 0 && col < size;

  /// 在 (row, col) 落子。返回落子是否成功（位置非法则失败）
  bool place(int row, int col) {
    if (!inBounds(row, col)) return false;
    if (_board[row][col] != Stone.empty) return false;
    _board[row][col] = _current;
    _current = _current == Stone.black ? Stone.white : Stone.black;
    return true;
  }

  /// 指定坐标在某个方向上的连续同色子数（含自身）
  int _countFrom(int row, int col, int dr, int dc, Stone stone) {
    var count = 1;
    var r = row + dr;
    var c = col + dc;
    while (inBounds(r, c) && _board[r][c] == stone) {
      count++;
      r += dr;
      c += dc;
    }
    return count;
  }

  /// 以 (row,col) 为已落子状态，检查四个方向是否连成 >= winLength 子
  /// （不要求该点为空，用于落子后的胜负判定）
  bool _formsLine(int row, int col, Stone stone) {
    if (!inBounds(row, col)) return false;
    const dirs = [
      [1, 0], // 横
      [0, 1], // 竖
      [1, 1], // 主对角
      [1, -1], // 副对角
    ];
    for (final d in dirs) {
      final total = _countFrom(row, col, d[0], d[1], stone) +
          _countFrom(row, col, -d[0], -d[1], stone) -
          1;
      if (total >= winLength) return true;
    }
    return false;
  }

  /// 该点若落下 stone，是否形成 >= winLength 连子（该点必须为空）
  bool wouldWin(int row, int col, Stone stone) {
    if (!inBounds(row, col) || _board[row][col] != Stone.empty) return false;
    return _formsLine(row, col, stone);
  }

  /// 检查落子后是否获胜，返回获胜方（无则 null）
  Stone? checkWin(int row, int col) {
    final stone = _board[row][col];
    if (stone == Stone.empty) return null;
    // 注意：不能用 wouldWin（它要求该点为空），落子后该点已有子
    if (_formsLine(row, col, stone)) return stone;
    return null;
  }

  /// 棋盘是否已下满
  bool get isFull {
    for (final row in _board) {
      for (final s in row) {
        if (s == Stone.empty) return false;
      }
    }
    return true;
  }

  /// 重开一局
  void reset({Stone? start}) {
    for (final row in _board) {
      for (var i = 0; i < row.length; i++) {
        row[i] = Stone.empty;
      }
    }
    _current = start ?? Stone.black;
  }

  /// 计算某个空点的威胁分（供 AI 使用）
  int _scorePoint(int row, int col, Stone stone) {
    if (_board[row][col] != Stone.empty) return 0;
    var score = 0;
    const dirs = [
      [1, 0],
      [0, 1],
      [1, 1],
      [1, -1],
    ];
    for (final d in dirs) {
      var count = 1;
      var openEnds = 0;
      var blocked = 0;
      for (final sign in [1, -1]) {
        var r = row + d[0] * sign;
        var c = col + d[1] * sign;
        var run = 0;
        while (inBounds(r, c) && _board[r][c] == stone) {
          run++;
          r += d[0] * sign;
          c += d[1] * sign;
        }
        count += run;
        if (inBounds(r, c)) {
          if (_board[r][c] == Stone.empty) {
            openEnds++;
          } else {
            blocked++;
          }
        }
      }
      // 四连只被堵一端 = 对手下一点就赢，必须优先防守，权重给足
      if (count >= 5) {
        score += 1000000;
      } else if (count == 4) {
        if (openEnds == 2) {
          score += 100000; // 两端开放：再下一手直接赢
        } else if (openEnds == 1) {
          score += 50000; // 一端开放：对手下一手即成五，必须堵
        }
      } else if (count == 3) {
        if (openEnds == 2) {
          score += 5000;
        } else if (openEnds == 1) {
          score += 800;
        }
      } else if (count == 2) {
        score += openEnds == 2 ? 200 : 60;
      } else {
        score += 10;
      }
      if (blocked == 2) score = score ~/ 2;
    }
    return score;
  }

  /// AI 选点（按难度加权进攻/防守）
  ({int row, int col}) pickAiMove() {
    final ai = _current;
    final human = ai == Stone.black ? Stone.white : Stone.black;

    var bestRow = size ~/ 2;
    var bestCol = size ~/ 2;
    var bestScore = -1.0;

    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (_board[r][c] != Stone.empty) continue;

        // 进攻分：该点被自己占住能形成多大威胁
        final attack = _scorePoint(r, c, ai);
        // 防守分：该点被对手占住能挡住多大威胁
        final defense = _scorePoint(r, c, human);

        double total;
        switch (difficulty) {
          case Difficulty.easy:
            // 入门：只顾进攻，防守权重低，容易被对手连成五
            total = attack * 1.0 + defense * 0.35;
            break;
          case Difficulty.normal:
            // 普通：进攻为主，防守够用
            total = attack * 1.1 + defense * 0.9;
            break;
          case Difficulty.hard:
            // 困难：防守优先于进攻，绝不给对手成五的机会
            total = attack * 1.05 + defense * 1.5;
            break;
        }

        // 靠近中心加分，让开局更自然
        final dist = ((size ~/ 2 - r).abs() + (size ~/ 2 - c).abs());
        final centerBonus = (size - dist) * 2;
        final score = total + centerBonus;

        if (score > bestScore) {
          bestScore = score;
          bestRow = r;
          bestCol = c;
        }
      }
    }
    return (row: bestRow, col: bestCol);
  }
}
