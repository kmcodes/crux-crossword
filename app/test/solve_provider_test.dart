import 'package:crux/data/pack_database.dart';
import 'package:crux/data/progress_database.dart';
import 'package:crux/providers/solve_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PackDatabase pack;
  late ProgressDatabase progress;
  late SolveProvider solve;
  late int puzzleId;

  setUp(() {
    pack = PackDatabase.open('assets/puzzles.sqlite');
    progress = ProgressDatabase.inMemory();
    solve = SolveProvider(pack: pack, progress: progress);
    puzzleId = pack.allPuzzles().first.id;
    solve.open(puzzleId);
  });

  tearDown(() {
    pack.dispose();
    progress.dispose();
  });

  test('opens a puzzle with an empty board', () {
    expect(solve.completion, 0.0);
    expect(solve.solved, isFalse);
    expect(solve.currentClue, isNotNull);
  });

  test('typing advances to the next cell in the word', () {
    final start = solve.selectedCell;
    solve.typeLetter('A');
    expect(solve.selectedCell, isNot(start));
    expect(solve.entries[start], 'A');
  });

  test('typing persists immediately for resume', () {
    final cell = solve.selectedCell;
    solve.typeLetter('A');
    expect(progress.entriesFor(puzzleId)[cell], 'A');
  });

  test('backspace clears the letter', () {
    final cell = solve.selectedCell;
    solve.typeLetter('A');
    solve.selectCell(cell);
    solve.backspace();
    expect(solve.entries[cell], isNull);
  });

  test('toggling direction changes the current clue', () {
    final before = solve.currentClue;
    solve.toggleDirection();
    expect(solve.currentClue, isNot(before));
  });

  test('filling the whole solution marks the puzzle solved', () {
    final puzzle = pack.puzzleById(puzzleId);
    for (var i = 0; i < puzzle.grid.length; i++) {
      if (puzzle.isBlack(i)) continue;
      solve.selectCell(i);
      solve.typeLetter(puzzle.solution[i]);
    }
    expect(solve.completion, 1.0);
    expect(solve.solved, isTrue);
  });

  test('reopening restores the saved board', () {
    final cell = solve.selectedCell;
    solve.typeLetter('A');

    final reopened = SolveProvider(pack: pack, progress: progress)
      ..open(puzzleId);
    expect(reopened.entries[cell], 'A');
  });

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
}
