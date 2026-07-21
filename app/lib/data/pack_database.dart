import 'package:sqlite3/sqlite3.dart';

import '../models/puzzle.dart';

/// Read-only access to the generated puzzle pack.
///
/// The pack is never written to; all mutable state lives in
/// [ProgressDatabase] so regenerating the pack cannot destroy progress.
class PackDatabase {
  PackDatabase._(this._db);

  final Database _db;

  factory PackDatabase.open(String path) =>
      PackDatabase._(sqlite3.open(path, mode: OpenMode.readOnly));

  List<Puzzle> allPuzzles() {
    final rows = _db.select(
      'SELECT id, size, difficulty, grid, solution FROM puzzles '
      'ORDER BY difficulty, id',
    );
    return rows.map(_puzzleFrom).toList();
  }

  Puzzle puzzleById(int id) {
    final rows = _db.select(
      'SELECT id, size, difficulty, grid, solution FROM puzzles WHERE id = ?',
      [id],
    );
    if (rows.isEmpty) {
      throw StateError('No puzzle with id $id in pack');
    }
    return _puzzleFrom(rows.first);
  }

  List<Clue> cluesFor(int puzzleId) {
    final rows = _db.select(
      'SELECT direction, number, row, col, length, clue, answer '
      'FROM puzzle_clues WHERE puzzle_id = ? ORDER BY number, direction',
      [puzzleId],
    );
    return rows
        .map((r) => Clue(
              direction: r['direction'] as String,
              number: r['number'] as int,
              row: r['row'] as int,
              col: r['col'] as int,
              length: r['length'] as int,
              text: r['clue'] as String,
              answer: r['answer'] as String,
            ))
        .toList();
  }

  Puzzle _puzzleFrom(Row r) => Puzzle(
        id: r['id'] as int,
        size: r['size'] as int,
        difficulty: r['difficulty'] as int,
        grid: r['grid'] as String,
        solution: r['solution'] as String,
      );

  // sqlite3 deprecated Database.dispose() in favour of close().
  void dispose() => _db.close();
}
