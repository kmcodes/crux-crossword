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
}
