# Flash-and-Lock Correct Words Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an off-by-default assist mode to Crux that flashes a correct word green (~350ms) and locks its cells read-only, persisting locks and the assist flag across app restart.

**Architecture:** Two new columns in the existing progress DB (`progress.locked`, `puzzle_state.assist`) with a guarded ALTER-TABLE migration so existing installs survive. `SolveProvider` gains lock/assist state, guards edits on locked cells, and reports newly-locked cells for the flash. The `CustomPaint` grid recolors locked letters and lerps a green flash overlay; the solve screen drives a single-shot AnimationController and adds an assist toggle beside the pencil button.

**Tech Stack:** Flutter 3.41.6 / Dart 3.11.4, `sqlite3`, `provider`. Existing files under `app/`.

**Spec:** `docs/superpowers/specs/2026-07-21-flash-and-lock-design.md`

## Global Constraints

- Flutter 3.41.6, Dart SDK `>=3.11.0 <4.0.0`. App name/title: **Crux**.
- Fully offline; no network calls.
- Pack DB opened **read-only**; all writes go to the separate `progress.sqlite`.
- Autosave on every letter entry (unchanged) — locks persist the same way.
- **Assist is OFF by default.** Locks are permanent once earned; toggling assist off leaves existing locks in place.
- A cell is lockable iff its entered letter equals the solution; in practice lock the cells of a word once that whole word is complete and correct.
- Locked cell = read-only: `typeLetter` writes nothing on a locked cell but the cursor still advances; `backspace` will not clear a locked cell.
- **Migration is load-bearing:** existing `progress.sqlite` files (already on the user's phone) lack the new columns. SQLite has no `ADD COLUMN IF NOT EXISTS`; guard with `PRAGMA table_info`. Both columns default 0 so existing rows upgrade cleanly.
- `const` where possible; business logic in providers not widgets; check `mounted` after async gaps; no `print` (use `debugPrint`).
- Verify with `flutter test` only (run from `app/`). Do NOT attempt `flutter build` (Android toolchain / Linux desktop builds are not verified in this environment). `flutter analyze` must be clean.

## File structure

```
app/lib/data/progress_database.dart      # + locked/assist columns, migration, new methods (Task 1)
app/lib/providers/solve_provider.dart    # + lock/assist state, edit guards, justLocked (Task 2)
app/lib/screens/solve/widgets/grid_view.dart   # + locked/flash rendering (Task 3)
app/lib/screens/solve/solve_screen.dart  # + assist toggle, flash AnimationController (Task 4)
app/test/progress_database_test.dart     # + migration + lock/assist tests (Task 1)
app/test/solve_provider_test.dart        # + lock/assist behavior tests (Task 2)
app/test/solve_screen_test.dart          # + assist toggle test (Task 4)
```

---

### Task 1: Progress DB — locked/assist columns, migration, accessors

**Files:**
- Modify: `app/lib/data/progress_database.dart`
- Test: `app/test/progress_database_test.dart`

**Interfaces:**
- Consumes: existing `ProgressDatabase` (tables `progress`, `puzzle_state`).
- Produces:
  - `setLetter(int puzzleId, int cellIndex, String letter, {bool pencil = false, bool locked = false})` — `locked` param added, existing calls unaffected.
  - `void lockCells(int puzzleId, Set<int> cells)` — sets `locked = 1` for those cells (rows must already exist).
  - `Set<int> lockedCellsFor(int puzzleId)` — cells with `locked = 1`.
  - `void setAssist(int puzzleId, bool on)` / `bool assistFor(int puzzleId)`.

- [ ] **Step 1: Write the failing tests**

Append to `app/test/progress_database_test.dart` (inside the existing `main()`, after the last test):

```dart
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
    legacy.dispose();

    final migrated = ProgressDatabase.openAt(path);
    expect(migrated.entriesFor(1), {0: 'T'});      // old data survives
    expect(migrated.lockedCellsFor(1), isEmpty);   // new column, default 0
    expect(migrated.assistFor(1), isFalse);        // new column, default 0
    migrated.setLetter(1, 1, 'E', locked: true);   // new column is writable
    expect(migrated.lockedCellsFor(1), {1});
    migrated.dispose();

    dir.deleteSync(recursive: true);
  });
```

Add these imports at the top of the test file if not already present:

```dart
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/progress_database_test.dart`
Expected: FAIL — `lockCells`/`lockedCellsFor`/`assistFor`/`setAssist` undefined, and `setLetter` has no `locked` param.

- [ ] **Step 3: Add the migration to the constructor**

In `app/lib/data/progress_database.dart`, replace the constructor body so that after the two `CREATE TABLE IF NOT EXISTS` statements it runs the guarded migration:

```dart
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
```

- [ ] **Step 4: Extend `setLetter` and add the new methods**

Change `setLetter` to accept and persist `locked`:

```dart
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
```

Add these methods to the class (e.g. after `pencilCellsFor`):

```dart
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
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `cd app && flutter test test/progress_database_test.dart`
Expected: PASS (all existing tests plus the 6 new ones).

- [ ] **Step 6: Run analyze and commit**

Run: `cd app && flutter analyze` — expect `No issues found!`.

```bash
git add app/lib/data/progress_database.dart app/test/progress_database_test.dart
git commit -m "feat: progress DB lock/assist columns with legacy migration"
```

---

### Task 2: SolveProvider — lock/assist state, edit guards, justLocked

**Files:**
- Modify: `app/lib/providers/solve_provider.dart`
- Test: `app/test/solve_provider_test.dart`

**Interfaces:**
- Consumes: `ProgressDatabase.lockCells/lockedCellsFor/setAssist/assistFor` (Task 1); existing `PackDatabase`, `GridGeometry`, `Clue.cells`, `Clue.answer`, `Puzzle.solution/size`.
- Produces (new public surface on `SolveProvider`):
  - `Set<int> get lockedCells` (unmodifiable)
  - `Set<int> get justLocked` (unmodifiable) — cells locked by the most recent `typeLetter`, empty otherwise
  - `bool get assistMode`
  - `void setAssistMode(bool value)`

- [ ] **Step 1: Write the failing tests**

Append to `app/test/solve_provider_test.dart` (inside `main()`, after the last test). These use the real pack already loaded by the existing `setUp`; the first fillable cell and its across clue come from the pack:

```dart
  test('assist off by default and locks nothing', () {
    final puzzle = pack.puzzleById(puzzleId);
    // Fill the across clue at the first fillable cell correctly.
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    for (final cell in clue.cells(puzzle.size)) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    expect(solve.assistMode, isFalse);
    expect(solve.lockedCells, isEmpty);
    expect(solve.justLocked, isEmpty);
  });

  test('assist on locks a word once it is filled correctly', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    for (final cell in cells) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    expect(solve.lockedCells, containsAll(cells));
    // The last typeLetter that completed the word reports it in justLocked.
    expect(solve.justLocked, containsAll(cells));
  });

  test('a wrong word does not lock', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    // Fill correctly except deliberately wrong on the first cell.
    for (final cell in cells) {
      solve.selectCell(cell);
      final correct = puzzle.solution[cell];
      final wrong = correct == 'A' ? 'B' : 'A';
      solve.typeLetter(cell == cells.first ? wrong : correct);
    }
    expect(solve.lockedCells, isEmpty);
  });

  test('typing on a locked cell does not change it but cursor advances', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    for (final cell in cells) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    final locked = cells.first;
    solve.selectCell(locked);
    final before = solve.entries[locked];
    solve.typeLetter('Z');
    expect(solve.entries[locked], before);      // unchanged
    expect(solve.selectedCell, isNot(locked));  // cursor moved on
  });

  test('backspace does not clear a locked cell', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    for (final cell in cells) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    final locked = cells.first;
    solve.selectCell(locked);
    solve.backspace();
    expect(solve.entries[locked], puzzle.solution[locked]); // still there
  });

  test('locks and assist survive reopening', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    for (final cell in cells) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    final reopened = SolveProvider(pack: pack, progress: progress)
      ..open(puzzleId);
    expect(reopened.assistMode, isTrue);
    expect(reopened.lockedCells, containsAll(cells));
  });

  test('turning assist off keeps existing locks', () {
    final puzzle = pack.puzzleById(puzzleId);
    solve.setAssistMode(true);
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    final cells = clue.cells(puzzle.size);
    for (final cell in cells) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }
    solve.setAssistMode(false);
    expect(solve.lockedCells, containsAll(cells));
  });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/solve_provider_test.dart`
Expected: FAIL — `assistMode`/`setAssistMode`/`lockedCells`/`justLocked` undefined.

- [ ] **Step 3: Add state, getters, and assist setter**

In `app/lib/providers/solve_provider.dart`, add fields alongside the existing ones (`_pencilCells` etc.):

```dart
  Set<int> _lockedCells = {};
  Set<int> _justLocked = {};
  bool _assistMode = false;
```

Add getters (near the other getters):

```dart
  Set<int> get lockedCells => Set.unmodifiable(_lockedCells);
  Set<int> get justLocked => Set.unmodifiable(_justLocked);
  bool get assistMode => _assistMode;

  void setAssistMode(bool value) {
    final puzzle = _puzzle;
    _assistMode = value;
    if (puzzle != null) _progress.setAssist(puzzle.id, value);
    notifyListeners();
  }
```

In `open()`, load the new state (add these lines where `_entries`/`_pencilCells` are loaded):

```dart
    _lockedCells = _progress.lockedCellsFor(puzzleId);
    _justLocked = {};
    _assistMode = _progress.assistFor(puzzleId);
```

- [ ] **Step 4: Add the lock helper and guard the editors**

Add a private helper (e.g. after `_jumpClue`) that returns the cells newly locked by filling `cellIndex`:

```dart
  /// When assist is on, any across/down word through [cellIndex] that is now
  /// complete and equals its answer gets locked. Returns the cells newly
  /// locked so the UI can flash them. A cell's solution letter is the same
  /// across and down, so locking a correct word can never trap a needed fix.
  Set<int> _lockCompletedWordsAt(int cellIndex) {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return {};
    final newly = <int>{};
    for (final across in [true, false]) {
      final clue = geometry.clueAt(cellIndex, across: across);
      if (clue == null) continue;
      final cells = clue.cells(puzzle.size);
      final buffer = StringBuffer();
      var complete = true;
      for (final cell in cells) {
        final letter = _entries[cell];
        if (letter == null || letter.isEmpty) {
          complete = false;
          break;
        }
        buffer.write(letter);
      }
      if (complete && buffer.toString() == clue.answer) {
        for (final cell in cells) {
          if (_lockedCells.add(cell)) newly.add(cell);
        }
      }
    }
    if (newly.isNotEmpty) _progress.lockCells(puzzle.id, newly);
    return newly;
  }
```

Rewrite `typeLetter` to clear `_justLocked` at the start, guard locked cells, and lock completed words when assist is on:

```dart
  void typeLetter(String letter) {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return;
    if (puzzle.isBlack(_selectedCell)) return;

    _justLocked = {};

    // Locked cells are read-only, but the cursor still advances through them.
    if (_lockedCells.contains(_selectedCell)) {
      final next = geometry.nextCell(_selectedCell, across: _across);
      if (next != null) _selectedCell = next;
      notifyListeners();
      return;
    }

    final upper = letter.toUpperCase();
    _entries[_selectedCell] = upper;
    if (_pencilMode) {
      _pencilCells.add(_selectedCell);
    } else {
      _pencilCells.remove(_selectedCell);
    }

    // Autosave on every keystroke: leaving mid-solve must never lose state.
    _progress.setLetter(puzzle.id, _selectedCell, upper, pencil: _pencilMode);

    final filledCell = _selectedCell;
    final next = geometry.nextCell(_selectedCell, across: _across);
    if (next != null) _selectedCell = next;

    if (_assistMode) {
      _justLocked = _lockCompletedWordsAt(filledCell);
    }

    if (geometry.isCorrect(_entries)) {
      _progress.markCompleted(puzzle.id);
    }
    notifyListeners();
  }
```

Guard `backspace` so it never clears a locked cell (change both branches):

```dart
  void backspace() {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return;

    if (_entries.containsKey(_selectedCell)) {
      if (_lockedCells.contains(_selectedCell)) {
        notifyListeners();
        return;
      }
      _entries.remove(_selectedCell);
      _pencilCells.remove(_selectedCell);
      _progress.clearLetter(puzzle.id, _selectedCell);
    } else {
      final previous = geometry.previousCell(_selectedCell, across: _across);
      if (previous != null) {
        _selectedCell = previous;
        if (_lockedCells.contains(previous)) {
          notifyListeners();
          return;
        }
        _entries.remove(previous);
        _pencilCells.remove(previous);
        _progress.clearLetter(puzzle.id, previous);
      }
    }
    notifyListeners();
  }
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `cd app && flutter test test/solve_provider_test.dart`
Expected: PASS (existing tests plus the 7 new ones).

- [ ] **Step 6: Run analyze and commit**

Run: `cd app && flutter analyze` — expect `No issues found!`.

```bash
git add app/lib/providers/solve_provider.dart app/test/solve_provider_test.dart
git commit -m "feat: solve provider lock/assist state and edit guards"
```

---

### Task 3: Grid painter — locked letters and flash overlay

**Files:**
- Modify: `app/lib/screens/solve/widgets/grid_view.dart`

**Interfaces:**
- Consumes: `SolveProvider.lockedCells` (Task 2); a flash set + value supplied by the solve screen (Task 4).
- Produces: `CrosswordGrid` and `_GridPainter` accept `Set<int> lockedCells`, `Set<int> flashingCells`, `double flashValue` (0.0–1.0).

No dedicated widget test here — the painter has no testable public logic beyond rendering, and Task 4's widget test covers that the screen builds with locked cells present. This task is a pure rendering change verified by the full suite still passing plus `flutter analyze`.

- [ ] **Step 1: Add the new parameters to `CrosswordGrid`**

In `app/lib/screens/solve/widgets/grid_view.dart`, add three fields to
`CrosswordGrid` and its constructor (alongside `pencilCells`). They are
optional-with-defaults so the existing `solve_screen.dart` keeps compiling
until Task 4 wires real values:

```dart
    this.lockedCells = const {},
    this.flashingCells = const {},
    this.flashValue = 0.0,
```

```dart
  final Set<int> lockedCells;
  final Set<int> flashingCells;
  final double flashValue;
```

Pass them into `_GridPainter` in `build` (alongside `pencilCells: pencilCells,`):

```dart
                  lockedCells: lockedCells,
                  flashingCells: flashingCells,
                  flashValue: flashValue,
```

- [ ] **Step 2: Add the fields to `_GridPainter`**

Add to `_GridPainter`'s constructor and fields (alongside `pencilCells`):

```dart
    required this.lockedCells,
    required this.flashingCells,
    required this.flashValue,
```

```dart
  final Set<int> lockedCells;
  final Set<int> flashingCells;
  final double flashValue;
```

- [ ] **Step 3: Paint the flash overlay and recolor locked letters**

In `paint`, after the existing `canvas.drawRect(rect, fill);` and
`canvas.drawRect(rect, line);` pair, and after the `if (puzzle.isBlack(index)) continue;`
guard, add a flash overlay before the number/letter painting:

```dart
      if (flashingCells.contains(index) && flashValue > 0) {
        // Single green pulse: rise and ease out via flashValue (0->1->0 is
        // driven by the controller in the solve screen). Painted over the base
        // fill so the letter and grid lines still show through faintly.
        final flash = Paint()
          ..style = PaintingStyle.fill
          ..color = Colors.green.withValues(alpha: 0.55 * flashValue);
        canvas.drawRect(rect, flash);
      }
```

Then change the letter color so locked cells use the tertiary (locked) color.
Replace the existing letter-color expression:

```dart
      final letter = entries[index];
      if (letter != null && letter.isNotEmpty) {
        final isPencil = pencilCells.contains(index);
        final isLocked = lockedCells.contains(index);
        final color = isLocked
            ? theme.colorScheme.tertiary
            : isPencil
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface;
        _paintText(
          canvas,
          letter,
          Offset(rect.left, rect.top + cellSize * 0.22),
          cellSize * 0.58,
          color,
          width: cellSize,
          center: true,
        );
      }
```

- [ ] **Step 4: Update `shouldRepaint`**

Extend `_GridPainter.shouldRepaint` to repaint when locks or the flash change:

```dart
  @override
  bool shouldRepaint(_GridPainter old) =>
      old.selectedCell != selectedCell ||
      old.highlighted != highlighted ||
      old.flashValue != flashValue ||
      old.flashingCells != flashingCells ||
      old.lockedCells != lockedCells ||
      !identical(old.entries, entries) ||
      old.entries.length != entries.length;
```

- [ ] **Step 5: Run the full suite to confirm no regression**

Because the new `CrosswordGrid` params (Step 1) are optional-with-defaults and
`_GridPainter`'s are `required` but always passed by `CrosswordGrid.build`, the
existing `solve_screen.dart` still compiles unchanged — nothing calls the new
params yet, so the test count is unchanged; this task is a pure rendering
change.

Run: `cd app && flutter test` and `cd app && flutter analyze`.
Expected: full suite PASS (same count as before this task), analyze clean.

- [ ] **Step 6: Commit**

```bash
git add app/lib/screens/solve/widgets/grid_view.dart
git commit -m "feat: render locked letters and green flash overlay in grid"
```

---

### Task 4: Solve screen — assist toggle and flash animation

**Files:**
- Modify: `app/lib/screens/solve/solve_screen.dart`
- Test: `app/test/solve_screen_test.dart`

**Interfaces:**
- Consumes: `SolveProvider.assistMode/setAssistMode/lockedCells/justLocked` (Task 2); `CrosswordGrid`'s `lockedCells/flashingCells/flashValue` (Task 3).
- Produces: an assist toggle AppBar action; a ~350ms single-shot flash driven by an `AnimationController`.

- [ ] **Step 1: Write the failing test**

Append to `app/test/solve_screen_test.dart` (inside `main()`, after the last test). It taps the assist toggle and asserts the provider flips:

```dart
  testWidgets('assist toggle flips assist mode', (tester) async {
    await tester.pumpWidget(_wrap(solve));
    expect(solve.assistMode, isFalse);

    // The assist action shows a lock icon; tap it.
    await tester.tap(find.byIcon(Icons.lock_open_outlined));
    await tester.pumpAndSettle();

    expect(solve.assistMode, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/solve_screen_test.dart`
Expected: FAIL — no `Icons.lock_open_outlined` widget found (toggle not built yet).

- [ ] **Step 3: Add the AnimationController and flash state**

In `app/lib/screens/solve/solve_screen.dart`, make `_SolveScreenState` a
`TickerProvider` and add the controller + flash set. Change the class header:

```dart
class _SolveScreenState extends State<SolveScreen>
    with SingleTickerProviderStateMixin {
```

Add fields (alongside `_timer`, `_elapsed`, `_solve`):

```dart
  late final AnimationController _flashController;
  Set<int> _flashing = {};
```

In `initState`, create the controller and repaint on each tick:

```dart
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )..addListener(() {
        if (mounted) setState(() {});
      });
```

In `dispose`, dispose it before `super.dispose()`:

```dart
    _flashController.dispose();
```

- [ ] **Step 4: Trigger the flash when the provider reports newly-locked cells**

Add a method that starts a single-shot pulse, and call it from `didChangeDependencies`
via a provider listener. Simplest robust approach: in `build`, after reading the
provider, check `justLocked` and kick the animation with a post-frame callback so
we never call setState during build.

Add this helper to the state:

```dart
  void _maybeFlash(Set<int> justLocked) {
    if (justLocked.isEmpty) return;
    _flashing = justLocked;
    _flashController
      ..reset()
      ..forward();
  }
```

In `build`, after `final solve = context.watch<SolveProvider>();`, schedule the
flash for any newly-locked cells (guard so it only fires once per new set):

```dart
    final justLocked = solve.justLocked;
    if (justLocked.isNotEmpty && !setEquals(justLocked, _flashing)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeFlash(justLocked);
      });
    }
```

Add the import for `setEquals`:

```dart
import 'package:flutter/foundation.dart';
```

- [ ] **Step 5: Add the assist toggle and pass flash/lock data to the grid**

Add a second AppBar action after the pencil `IconButton`:

```dart
          IconButton(
            tooltip: solve.assistMode ? 'Assist on' : 'Assist off',
            icon: Icon(solve.assistMode ? Icons.lock : Icons.lock_open_outlined),
            onPressed: () => solve.setAssistMode(!solve.assistMode),
          ),
```

Pass the lock/flash data into `CrosswordGrid` (add alongside the existing args):

```dart
                lockedCells: solve.lockedCells,
                flashingCells: _flashing,
                flashValue: _flashController.value,
```

- [ ] **Step 6: Run test to verify it passes**

Run: `cd app && flutter test test/solve_screen_test.dart`
Expected: PASS (existing solve-screen tests plus the new toggle test).

- [ ] **Step 7: Run the full suite and analyze**

Run: `cd app && flutter test`
Expected: all tests pass across every file.
Run: `cd app && flutter analyze`
Expected: `No issues found!`.

- [ ] **Step 8: Commit**

```bash
git add app/lib/screens/solve/solve_screen.dart app/test/solve_screen_test.dart
git commit -m "feat: assist toggle and correct-word flash in solve screen"
```

---

### Task 5: Manual check (user, optional)

Not automatable here (no device/browser verified in this environment). When
convenient, rebuild and sideload the APK (same split-per-abi flow as before),
then: enable the lock/assist toggle in a puzzle, fill a word correctly, confirm
it flashes green once and its letters turn the locked color; confirm typing on a
locked cell moves the cursor without changing the letter; leave and reopen the
puzzle and confirm the locks and the assist setting persisted.

## Deferred / out of scope

- Global hard-mode toggle (this assist is off-by-default and is the hook for it).
- Unlock UI (locks are permanent by design).
- Any other check/reveal tools.
