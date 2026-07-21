import 'package:crux/data/pack_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PackDatabase pack;

  setUp(() => pack = PackDatabase.open('assets/puzzles.sqlite'));
  tearDown(() => pack.dispose());

  test('loads puzzles from the pack', () {
    final puzzles = pack.allPuzzles();
    expect(puzzles, isNotEmpty);
    final first = puzzles.first;
    expect(first.solution.length, first.size * first.size);
    expect(first.grid.length, first.size * first.size);
    expect(first.difficulty, inInclusiveRange(1, 5));
  });

  test('every clue answer matches the solution grid', () {
    final puzzle = pack.allPuzzles().first;
    final clues = pack.cluesFor(puzzle.id);
    expect(clues.length, greaterThan(60));

    for (final clue in clues) {
      final buffer = StringBuffer();
      for (var i = 0; i < clue.length; i++) {
        final index = clue.direction == 'A'
            ? clue.row * puzzle.size + clue.col + i
            : (clue.row + i) * puzzle.size + clue.col;
        buffer.write(puzzle.solution[index]);
      }
      expect(buffer.toString(), clue.answer,
          reason: 'mismatch at ${clue.direction}${clue.number}');
    }
  });

  test('across and down starting in the same cell share a number', () {
    final puzzle = pack.allPuzzles().first;
    final ones = pack.cluesFor(puzzle.id).where((c) => c.number == 1).toList();
    expect(ones.length, 2);
    expect(ones.map((c) => c.direction).toSet(), {'A', 'D'});
  });
}
