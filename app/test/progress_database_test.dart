import 'package:crux/data/progress_database.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
