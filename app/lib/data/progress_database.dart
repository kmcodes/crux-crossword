import 'package:sqlite3/sqlite3.dart';

class ProgressSummary {
  const ProgressSummary({
    required this.puzzleId,
    required this.filledCells,
    required this.elapsedSeconds,
    required this.lastPlayed,
    required this.completed,
  });

  final int puzzleId;
  final int filledCells;
  final int elapsedSeconds;
  final DateTime lastPlayed;
  final bool completed;
}

/// Writable solve state, deliberately separate from the puzzle pack so that
/// replacing the pack cannot destroy in-progress solves.
class ProgressDatabase {
  ProgressDatabase._(this._db) {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS progress (
        puzzle_id  INTEGER NOT NULL,
        cell_index INTEGER NOT NULL,
        letter     TEXT    NOT NULL,
        pencil     INTEGER NOT NULL DEFAULT 0,
        locked     INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (puzzle_id, cell_index)
      );
      CREATE TABLE IF NOT EXISTS puzzle_state (
        puzzle_id       INTEGER PRIMARY KEY,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0,
        last_played     TEXT    NOT NULL,
        completed_at    TEXT,
        assist          INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS meta (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');
    _addColumnIfMissing('progress', 'locked', 'INTEGER NOT NULL DEFAULT 0');
    _addColumnIfMissing('puzzle_state', 'assist', 'INTEGER NOT NULL DEFAULT 0');
  }

  /// SQLite has no ADD COLUMN IF NOT EXISTS. Legacy databases created before
  /// this feature lack these columns; add them without disturbing existing
  /// rows (both default 0). The CREATE TABLE statements above cover brand-new
  /// databases; this covers upgrades of existing installs.
  void _addColumnIfMissing(String table, String column, String definition) {
    final columns = _db.select('PRAGMA table_info($table)');
    final present = columns.any((r) => r['name'] == column);
    if (!present) {
      _db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  final Database _db;

  factory ProgressDatabase.openAt(String path) =>
      ProgressDatabase._(sqlite3.open(path));

  factory ProgressDatabase.inMemory() =>
      ProgressDatabase._(sqlite3.openInMemory());

  void setLetter(int puzzleId, int cellIndex, String letter,
      {bool pencil = false, bool locked = false}) {
    _db.execute(
      'INSERT INTO progress (puzzle_id, cell_index, letter, pencil, locked) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(puzzle_id, cell_index) DO UPDATE SET '
      'letter = excluded.letter, pencil = excluded.pencil, '
      'locked = excluded.locked',
      [puzzleId, cellIndex, letter, pencil ? 1 : 0, locked ? 1 : 0],
    );
    _touch(puzzleId);
  }

  void clearLetter(int puzzleId, int cellIndex) {
    _db.execute(
      'DELETE FROM progress WHERE puzzle_id = ? AND cell_index = ?',
      [puzzleId, cellIndex],
    );
    _touch(puzzleId);
  }

  Map<int, String> entriesFor(int puzzleId) {
    final rows = _db.select(
      'SELECT cell_index, letter FROM progress WHERE puzzle_id = ?',
      [puzzleId],
    );
    return {
      for (final r in rows) r['cell_index'] as int: r['letter'] as String,
    };
  }

  Set<int> pencilCellsFor(int puzzleId) {
    final rows = _db.select(
      'SELECT cell_index FROM progress WHERE puzzle_id = ? AND pencil = 1',
      [puzzleId],
    );
    return {for (final r in rows) r['cell_index'] as int};
  }

  void lockCells(int puzzleId, Set<int> cells) {
    if (cells.isEmpty) return;
    for (final cell in cells) {
      _db.execute(
        'UPDATE progress SET locked = 1 '
        'WHERE puzzle_id = ? AND cell_index = ?',
        [puzzleId, cell],
      );
    }
    _touch(puzzleId);
  }

  Set<int> lockedCellsFor(int puzzleId) {
    final rows = _db.select(
      'SELECT cell_index FROM progress WHERE puzzle_id = ? AND locked = 1',
      [puzzleId],
    );
    return {for (final r in rows) r['cell_index'] as int};
  }

  void setAssist(int puzzleId, bool on) {
    _touch(puzzleId); // ensures the puzzle_state row exists
    _db.execute(
      'UPDATE puzzle_state SET assist = ? WHERE puzzle_id = ?',
      [on ? 1 : 0, puzzleId],
    );
  }

  bool assistFor(int puzzleId) {
    final rows = _db.select(
      'SELECT assist FROM puzzle_state WHERE puzzle_id = ?',
      [puzzleId],
    );
    if (rows.isEmpty) return false;
    return (rows.first['assist'] as int) == 1;
  }

  void saveElapsed(int puzzleId, int seconds) {
    _touch(puzzleId);
    _db.execute(
      'UPDATE puzzle_state SET elapsed_seconds = ? WHERE puzzle_id = ?',
      [seconds, puzzleId],
    );
  }

  void markCompleted(int puzzleId) {
    _touch(puzzleId);
    _db.execute(
      'UPDATE puzzle_state SET completed_at = ? WHERE puzzle_id = ?',
      [DateTime.now().toIso8601String(), puzzleId],
    );
  }

  List<ProgressSummary> inProgress() {
    final rows = _db.select('''
      SELECT s.puzzle_id,
             s.elapsed_seconds,
             s.last_played,
             s.completed_at,
             (SELECT COUNT(*) FROM progress p
               WHERE p.puzzle_id = s.puzzle_id) AS filled
      FROM puzzle_state s
      ORDER BY s.last_played DESC
    ''');
    return rows
        .map((r) => ProgressSummary(
              puzzleId: r['puzzle_id'] as int,
              filledCells: r['filled'] as int,
              elapsedSeconds: r['elapsed_seconds'] as int,
              lastPlayed: DateTime.parse(r['last_played'] as String),
              completed: r['completed_at'] != null,
            ))
        .toList();
  }

  int installedPackVersion() {
    final rows = _db.select(
      "SELECT value FROM meta WHERE key = 'pack_version'",
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String) ?? 0;
  }

  void setInstalledPackVersion(int version) {
    _db.execute(
      "INSERT INTO meta (key, value) VALUES ('pack_version', ?) "
      "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
      ['$version'],
    );
  }

  void _touch(int puzzleId) {
    _db.execute(
      'INSERT INTO puzzle_state (puzzle_id, elapsed_seconds, last_played) '
      'VALUES (?, 0, ?) '
      'ON CONFLICT(puzzle_id) DO UPDATE SET last_played = excluded.last_played',
      [puzzleId, DateTime.now().toIso8601String()],
    );
  }

  // sqlite3 deprecated Database.dispose() in favour of close().
  void dispose() => _db.close();
}
