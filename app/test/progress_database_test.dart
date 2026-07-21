import 'dart:io';

import 'package:crux/data/progress_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late ProgressDatabase progress;

  setUp(() => progress = ProgressDatabase.inMemory());
  tearDown(() => progress.dispose());

  test('stores and reads back letters', () {
    progress.setLetter(1, 0, 'T');
    progress.setLetter(1, 1, 'E');
    expect(progress.entriesFor(1), {0: 'T', 1: 'E'});
  });

  test('overwrites a letter in the same cell', () {
    progress.setLetter(1, 0, 'T');
    progress.setLetter(1, 0, 'X');
    expect(progress.entriesFor(1), {0: 'X'});
  });

  test('clears a letter', () {
    progress.setLetter(1, 0, 'T');
    progress.clearLetter(1, 0);
    expect(progress.entriesFor(1), isEmpty);
  });

  test('tracks pencil cells separately from letters', () {
    progress.setLetter(1, 0, 'T', pencil: true);
    progress.setLetter(1, 1, 'E');
    expect(progress.pencilCellsFor(1), {0});
    expect(progress.entriesFor(1), {0: 'T', 1: 'E'});
  });

  test('keeps puzzles separate', () {
    progress.setLetter(1, 0, 'T');
    progress.setLetter(2, 0, 'A');
    expect(progress.entriesFor(1), {0: 'T'});
    expect(progress.entriesFor(2), {0: 'A'});
  });

  test('lists in-progress puzzles with filled counts', () {
    progress.setLetter(1, 0, 'T');
    progress.setLetter(1, 1, 'E');
    progress.setLetter(2, 5, 'A');

    final summaries = progress.inProgress();
    expect(summaries.length, 2);

    final one = summaries.firstWhere((s) => s.puzzleId == 1);
    expect(one.filledCells, 2);
    expect(one.completed, isFalse);
  });

  test('records elapsed time and completion', () {
    progress.setLetter(1, 0, 'T');
    progress.saveElapsed(1, 125);
    progress.markCompleted(1);

    final summary = progress.inProgress().firstWhere((s) => s.puzzleId == 1);
    expect(summary.elapsedSeconds, 125);
    expect(summary.completed, isTrue);
  });

  test('locks cells and reads them back', () {
    progress.setLetter(1, 0, 'T');
    progress.setLetter(1, 1, 'E');
    progress.setLetter(1, 2, 'N');
    progress.lockCells(1, {0, 1, 2});
    expect(progress.lockedCellsFor(1), {0, 1, 2});
  });

  test('lockCells only affects existing rows', () {
    progress.setLetter(1, 0, 'T');
    progress.lockCells(1, {0, 5}); // cell 5 has no row yet
    expect(progress.lockedCellsFor(1), {0});
  });

  test('setLetter can set locked directly', () {
    progress.setLetter(1, 0, 'T', locked: true);
    expect(progress.lockedCellsFor(1), {0});
  });

  test('clearing a locked cell removes it from locked set', () {
    progress.setLetter(1, 0, 'T', locked: true);
    progress.clearLetter(1, 0);
    expect(progress.lockedCellsFor(1), isEmpty);
  });

  test('assist flag round-trips per puzzle, default false', () {
    expect(progress.assistFor(1), isFalse);
    progress.setAssist(1, true);
    expect(progress.assistFor(1), isTrue);
    expect(progress.assistFor(2), isFalse);
    progress.setAssist(1, false);
    expect(progress.assistFor(1), isFalse);
  });

  test('migrates a legacy DB missing the new columns', () {
    // Build a DB with the OLD schema (no locked / no assist columns),
    // insert a row, then open ProgressDatabase on the same file and confirm
    // the row survives and the new columns exist with defaults.
    final dir = Directory.systemTemp.createTempSync('crux_migrate');
    final path = p.join(dir.path, 'legacy.sqlite');
    final legacy = sqlite3.open(path);
    legacy.execute('''
      CREATE TABLE progress (
        puzzle_id  INTEGER NOT NULL,
        cell_index INTEGER NOT NULL,
        letter     TEXT    NOT NULL,
        pencil     INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (puzzle_id, cell_index)
      );
      CREATE TABLE puzzle_state (
        puzzle_id       INTEGER PRIMARY KEY,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0,
        last_played     TEXT    NOT NULL,
        completed_at    TEXT
      );
    ''');
    legacy.execute(
      "INSERT INTO progress (puzzle_id, cell_index, letter, pencil) "
      "VALUES (1, 0, 'T', 0)",
    );
    legacy.execute(
      "INSERT INTO puzzle_state (puzzle_id, elapsed_seconds, last_played) "
      "VALUES (1, 42, '2026-07-21T00:00:00.000')",
    );
    legacy.close();

    final migrated = ProgressDatabase.openAt(path);
    expect(migrated.entriesFor(1), {0: 'T'});      // old data survives
    expect(migrated.lockedCellsFor(1), isEmpty);   // new column, default 0
    expect(migrated.assistFor(1), isFalse);        // new column, default 0
    migrated.setLetter(1, 1, 'E', locked: true);   // new column is writable
    expect(migrated.lockedCellsFor(1), {1});
    migrated.dispose();

    dir.deleteSync(recursive: true);
  });

  test('installed pack version defaults to 0 and round-trips', () {
    expect(progress.installedPackVersion(), 0);
    progress.setInstalledPackVersion(2);
    expect(progress.installedPackVersion(), 2);
    progress.setInstalledPackVersion(5);
    expect(progress.installedPackVersion(), 5);
  });

  test('migrates a legacy DB missing the meta table', () {
    final dir = Directory.systemTemp.createTempSync('crux_meta_migrate');
    final path = p.join(dir.path, 'legacy.sqlite');
    final legacy = sqlite3.open(path);
    // Old schema: progress + puzzle_state only, no meta table.
    legacy.execute('''
      CREATE TABLE progress (
        puzzle_id  INTEGER NOT NULL,
        cell_index INTEGER NOT NULL,
        letter     TEXT    NOT NULL,
        pencil     INTEGER NOT NULL DEFAULT 0,
        locked     INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (puzzle_id, cell_index)
      );
      CREATE TABLE puzzle_state (
        puzzle_id       INTEGER PRIMARY KEY,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0,
        last_played     TEXT    NOT NULL,
        completed_at    TEXT,
        assist          INTEGER NOT NULL DEFAULT 0
      );
    ''');
    legacy.execute(
      "INSERT INTO progress (puzzle_id, cell_index, letter) VALUES (1, 0, 'T')",
    );
    legacy.close();

    final migrated = ProgressDatabase.openAt(path);
    expect(migrated.entriesFor(1), {0: 'T'});        // old data survives
    expect(migrated.installedPackVersion(), 0);       // new table, default
    migrated.setInstalledPackVersion(3);
    expect(migrated.installedPackVersion(), 3);
    migrated.dispose();

    dir.deleteSync(recursive: true);
  });
}
