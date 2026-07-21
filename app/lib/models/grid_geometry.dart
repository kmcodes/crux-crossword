import 'puzzle.dart';

/// Cell and clue navigation for one puzzle. Pure Dart on purpose: this is the
/// logic most prone to off-by-one bugs, so it is tested without any widgets.
class GridGeometry {
  GridGeometry(this.puzzle, this.clues) {
    for (final clue in clues) {
      for (final cell in clue.cells(puzzle.size)) {
        (clue.isAcross ? _acrossAt : _downAt)[cell] = clue;
      }
    }
    _across = clues.where((c) => c.isAcross).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    _down = clues.where((c) => !c.isAcross).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  final Puzzle puzzle;
  final List<Clue> clues;

  final Map<int, Clue> _acrossAt = {};
  final Map<int, Clue> _downAt = {};
  late final List<Clue> _across;
  late final List<Clue> _down;

  Clue? clueAt(int cellIndex, {required bool across}) =>
      across ? _acrossAt[cellIndex] : _downAt[cellIndex];

  int firstCellOf(Clue clue) => clue.row * puzzle.size + clue.col;

  int? nextCell(int from, {required bool across}) {
    final clue = clueAt(from, across: across);
    if (clue == null) return null;
    final cells = clue.cells(puzzle.size);
    final position = cells.indexOf(from);
    if (position < 0 || position + 1 >= cells.length) return null;
    return cells[position + 1];
  }

  int? previousCell(int from, {required bool across}) {
    final clue = clueAt(from, across: across);
    if (clue == null) return null;
    final cells = clue.cells(puzzle.size);
    final position = cells.indexOf(from);
    if (position <= 0) return null;
    return cells[position - 1];
  }

  Clue? nextClue(Clue current) => _step(current, 1);

  Clue? previousClue(Clue current) => _step(current, -1);

  Clue? _step(Clue current, int delta) {
    final list = current.isAcross ? _across : _down;
    final index = list.indexWhere((c) => c.number == current.number);
    if (index < 0) return null;
    final target = index + delta;
    if (target < 0 || target >= list.length) return null;
    return list[target];
  }

  /// Fraction of fillable cells that hold a letter, 0.0 to 1.0.
  double completion(Map<int, String> entries) {
    final total = puzzle.fillableCount;
    if (total == 0) return 0;
    var filled = 0;
    for (final entry in entries.entries) {
      if (!puzzle.isBlack(entry.key) && entry.value.isNotEmpty) filled++;
    }
    return filled / total;
  }

  bool isCorrect(Map<int, String> entries) {
    for (var i = 0; i < puzzle.grid.length; i++) {
      if (puzzle.isBlack(i)) continue;
      if (entries[i] != puzzle.solution[i]) return false;
    }
    return true;
  }
}
