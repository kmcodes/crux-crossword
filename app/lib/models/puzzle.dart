class Puzzle {
  const Puzzle({
    required this.id,
    required this.size,
    required this.difficulty,
    required this.grid,
    required this.solution,
  });

  final int id;
  final int size;
  final int difficulty;

  /// Black-square pattern: '#' for black, '.' for fillable.
  final String grid;

  /// Correct letters, same indexing as [grid].
  final String solution;

  bool isBlack(int index) => grid[index] == '#';

  int get fillableCount =>
      grid.split('').where((ch) => ch != '#').length;
}

class Clue {
  const Clue({
    required this.direction,
    required this.number,
    required this.row,
    required this.col,
    required this.length,
    required this.text,
    required this.answer,
  });

  /// 'A' for across, 'D' for down.
  final String direction;
  final int number;
  final int row;
  final int col;
  final int length;
  final String text;
  final String answer;

  bool get isAcross => direction == 'A';

  /// Flat cell indices this clue covers, for a grid of [size] columns.
  List<int> cells(int size) => [
        for (var i = 0; i < length; i++)
          isAcross ? row * size + col + i : (row + i) * size + col,
      ];
}
