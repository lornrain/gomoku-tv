import 'package:flutter_test/flutter_test.dart';
import 'package:gomoku_tv/game/gomoku.dart';

void main() {
  group('胜负判定', () {
    test('横向五连判胜', () {
      final g = Gomoku(start: Stone.black);
      for (var c = 3; c < 8; c++) {
        g.place(7, c);
        g.place(0, c);
      }
      expect(g.checkWin(7, 7), Stone.black);
    });

    test('纵向五连判胜', () {
      final g = Gomoku(start: Stone.black);
      for (var r = 3; r < 8; r++) {
        g.place(r, 7);
        g.place(0, r);
      }
      expect(g.checkWin(7, 7), Stone.black);
    });

    test('主对角五连判胜', () {
      final g = Gomoku(start: Stone.black);
      for (var i = 0; i < 5; i++) {
        g.place(i, i);
        g.place(0, i + 5);
      }
      expect(g.checkWin(4, 4), Stone.black);
    });

    test('副对角五连判胜', () {
      final g = Gomoku(start: Stone.black);
      for (var i = 0; i < 5; i++) {
        g.place(i, 14 - i);
        g.place(14, i);
      }
      expect(g.checkWin(4, 10), Stone.black);
    });

    test('四连不算胜', () {
      final g = Gomoku(start: Stone.black);
      for (var c = 3; c < 7; c++) {
        g.place(7, c);
        g.place(0, c);
      }
      expect(g.checkWin(7, 6), isNull);
    });

    test('五连中间被白子阻断不算胜', () {
      final g = Gomoku(start: Stone.black);
      g.place(7, 3);
      g.place(7, 4);
      g.place(0, 0);
      g.place(7, 6);
      g.place(0, 1);
      g.place(7, 7);
      g.place(0, 2);
      g.place(7, 5); // 白子阻断
      expect(g.checkWin(7, 7), isNull);
    });

    test('两段各四子被隔断不算胜', () {
      final g = Gomoku(start: Stone.black);
      for (final c in [3, 4, 6, 7]) {
        g.place(7, c);
        g.place(0, 0);
      }
      g.place(7, 5); // 白子隔断
      expect(g.checkWin(7, 7), isNull);
    });
  });

  group('走子规则', () {
    test('落子后轮次交替', () {
      final g = Gomoku(start: Stone.black);
      expect(g.current, Stone.black);
      expect(g.place(7, 7), isTrue);
      expect(g.current, Stone.white);
      expect(g.place(7, 8), isTrue);
      expect(g.current, Stone.black);
    });

    test('不能落在已有子的位置', () {
      final g = Gomoku(start: Stone.black);
      g.place(7, 7);
      expect(g.place(7, 7), isFalse);
    });

    test('越界落子失败', () {
      final g = Gomoku();
      expect(g.place(-1, 0), isFalse);
      expect(g.place(0, 15), isFalse);
    });

    test('wouldWin 只能用于空点', () {
      final g = Gomoku(start: Stone.black);
      g.place(7, 3);
      g.place(0, 0);
      g.place(7, 4);
      g.place(0, 1);
      g.place(7, 5);
      g.place(0, 2);
      g.place(7, 6);
      g.place(0, 3);
      expect(g.wouldWin(7, 7, Stone.black), isTrue);
      expect(g.wouldWin(7, 6, Stone.black), isFalse);
    });

    test('toggleCurrent 翻转轮次（悔棋用）', () {
      final g = Gomoku(start: Stone.black);
      expect(g.current, Stone.black);
      g.toggleCurrent();
      expect(g.current, Stone.white);
      g.toggleCurrent();
      expect(g.current, Stone.black);
    });
  });

  group('AI 选点', () {
    test('会堵住对方的四连', () {
      final g = Gomoku(start: Stone.white);
      final whiteSpots = [(0, 0), (2, 2), (4, 4), (12, 12)];
      for (var i = 0; i < 4; i++) {
        g.place(7, 5 + i);
        g.place(whiteSpots[i].$1, whiteSpots[i].$2);
      }
      final move = g.pickAiMove();
      expect(
          (move.row == 7 && move.col == 4) ||
              (move.row == 7 && move.col == 9),
          isTrue);
    });

    test('空盘时落在中心附近', () {
      final g = Gomoku();
      final move = g.pickAiMove();
      expect((move.row - 7).abs() <= 1, isTrue);
      expect((move.col - 7).abs() <= 1, isTrue);
    });

    test('不会落在已有子的位置', () {
      final g = Gomoku(start: Stone.white);
      g.place(7, 7);
      g.place(0, 0);
      final move = g.pickAiMove();
      expect(g.at(move.row, move.col), Stone.empty);
    });
  });

  group('重开', () {
    test('reset 清空棋盘并重置轮次', () {
      final g = Gomoku(start: Stone.black);
      g.place(7, 7);
      g.reset(start: Stone.black);
      expect(g.at(7, 7), Stone.empty);
      expect(g.current, Stone.black);
      expect(g.isFull, isFalse);
    });
  });

  group('难度分级', () {
    test('三个难度都能选点且不落已有子', () {
      for (final d in Difficulty.values) {
        final g = Gomoku(start: Stone.white, difficulty: d);
        g.place(7, 7);
        g.place(0, 0);
        final move = g.pickAiMove();
        expect(g.at(move.row, move.col), Stone.empty,
            reason: '难度 ${d.label} 不应落在已有子上');
      }
    });

    test('困难难度会堵住对方的四连', () {
      final g = Gomoku(start: Stone.white, difficulty: Difficulty.hard);
      final whiteSpots = [(0, 0), (2, 2), (4, 4), (12, 12)];
      for (var i = 0; i < 4; i++) {
        g.place(7, 5 + i);
        g.place(whiteSpots[i].$1, whiteSpots[i].$2);
      }
      final move = g.pickAiMove();
      expect(move.row == 7 && (move.col == 4 || move.col == 9), isTrue,
          reason: '困难难度必须堵四连，实际落在 (${move.row},${move.col})');
    });

    test('难度标签中文正确', () {
      expect(Difficulty.easy.label, '入门');
      expect(Difficulty.normal.label, '普通');
      expect(Difficulty.hard.label, '困难');
    });
  });
}
